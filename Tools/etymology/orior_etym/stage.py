"""Stage 2: one streaming pass over the 23 GB dump into work/stage.sqlite.

Keeps a small row per dictionary entry: English entries (with flags we need to
filter them later) and every other language's lemmas, which are the ancestors our
lineages walk through. Inflected forms of non-English words are dropped.

The dump is decompressed by `gzip` in its own process and parsed by a pool of
workers, so the pass takes minutes rather than hours.
Run: uv run python -m orior_etym.stage [--limit N]
"""

import argparse
import itertools
import multiprocessing as mp
import re
import sqlite3
import subprocess
import sys
import time

import orjson

from .paths import DUMP, STAGE_DB, WORK
from .text import fold

# Etymology templates the later stages understand. Everything else (cognates,
# references, formatting helpers) is dropped here to keep the stage small.
KEEP_TEMPLATES = {
    "inh", "inh+", "inh-lite", "inherited",
    "bor", "bor+", "bor-lite", "borrowed", "lbor", "learned borrowing", "slbor", "obor",
    "ubor", "der", "der+", "der-lite", "derived", "uder", "calque", "cal", "clq",
    "pcal", "partial calque", "sl", "semantic loan", "psm", "phono-semantic matching",
    "af", "affix", "prefix", "pre", "suffix", "suf", "compound", "com", "confix", "con",
    "blend", "clipping", "clip", "back-formation", "back-form", "bf", "univerbation", "univ",
    "etymon", "ety", "root", "unk", "unknown", "unc", "uncertain", "onomatopoeic", "onom",
}

NAME_CATEGORY_HINTS = ("given names", "surnames", "male given names", "female given names")
FADED_TAGS = {"obsolete", "archaic", "rare", "historical", "dated"}
OFFENSIVE_TAGS = {"offensive", "vulgar", "derogatory", "slur", "ethnic-slur", "pejorative"}

# Bit flags for English entries (the app's `flags` column reuses the low bits).
F_OFFENSIVE = 1
F_PROPER = 2
F_FORM_OF = 4
F_ALT_OF = 8
F_PERSON_NAME = 16
F_MULTIWORD = 32

SCHEMA = """
CREATE TABLE entries(
  id INTEGER PRIMARY KEY,
  lang TEXT NOT NULL,
  word TEXT NOT NULL,        -- page title without any 'Reconstruction:Lang/' prefix
  fold TEXT NOT NULL,
  etym INTEGER NOT NULL,     -- etymology number on the page (1 if only one)
  pos TEXT,
  canonical TEXT,            -- display form with macrons etc., when it differs
  recon INTEGER NOT NULL,    -- 1 for reconstructed (starred) entries
  ety_id TEXT,               -- sense id from {{etymon|id=...}}, used to disambiguate
  gloss TEXT,                -- first gloss of the first real sense
  flags INTEGER NOT NULL,    -- F_* bits (English only)
  alt_target TEXT,           -- English alt-of/form-of target word
  templates BLOB,            -- orjson [[name, args], ...] of KEEP_TEMPLATES only
  etext TEXT,                -- English etymology prose (for the review report)
  n_senses INTEGER NOT NULL  -- senses not tagged obsolete/archaic/rare/historical
);
"""


def _first_gloss(senses: list[dict]) -> str | None:
    for s in senses:
        tags = s.get("tags") or ()
        if "form-of" in tags or "alt-of" in tags:
            continue
        for g in s.get("glosses") or ():
            if g:
                return g
    return None


_SPELLING_OF = re.compile(r"\bspelling of ([^\s.,;:(“]+)\s*(?:\(|[.,;:]|$)")


def _spelling_target(gloss: str) -> str | None:
    """"UK standard spelling of program." -> "program" (single words only)."""
    m = _SPELLING_OF.search(gloss)
    return m.group(1) if m else None


def _english_flags(d: dict, senses: list[dict]) -> tuple[int, str | None]:
    flags = 0
    word = d.get("word", "")
    if " " in word:
        flags |= F_MULTIWORD
    if d.get("pos") == "name":
        flags |= F_PROPER
    real = [s for s in senses if s.get("glosses") or s.get("form_of") or s.get("alt_of")]
    target = None
    if real and all("form-of" in (s.get("tags") or ()) or s.get("form_of") for s in real):
        flags |= F_FORM_OF
        target = ((real[0].get("form_of") or [{}])[0]).get("word")
    if real and all("alt-of" in (s.get("tags") or ()) or s.get("alt_of") for s in real):
        flags |= F_ALT_OF
        target = ((real[0].get("alt_of") or [{}])[0]).get("word") or target
    elif real and not flags & F_FORM_OF:
        # "Commonwealth and Ireland standard spelling of color.": British and other
        # regional spellings often aren't tagged alt-of, only described in the gloss.
        spelled = {_spelling_target(g) for s in real for g in (s.get("glosses") or ())[:1]}
        if len(spelled) == 1 and None not in spelled:
            flags |= F_ALT_OF
            target = spelled.pop()
    for s in senses:
        if OFFENSIVE_TAGS & set(s.get("tags") or ()):
            flags |= F_OFFENSIVE
            break
    if flags & F_PROPER and real:
        def is_person(s: dict) -> bool:
            cats = s.get("categories") or ()
            return any(c.startswith("English") and c.endswith(NAME_CATEGORY_HINTS) for c in cats)
        if all(is_person(s) for s in real):
            flags |= F_PERSON_NAME
    return flags, target


def _row(line: bytes) -> tuple | None:
    try:
        d = orjson.loads(line)
    except orjson.JSONDecodeError:
        return None
    lang = d.get("lang_code")
    word = d.get("word")
    if not lang or not word:
        return None
    senses = d.get("senses") or []
    is_en = lang == "en"

    title = d.get("original_title") or ""
    recon = 1 if title.startswith("Reconstruction:") else 0
    templates = [
        [t.get("name"), t.get("args") or {}]
        for t in d.get("etymology_templates") or ()
        if t.get("name") in KEEP_TEMPLATES
    ]
    gloss = _first_gloss(senses)

    flags, target = (0, None)
    if is_en:
        flags, target = _english_flags(d, senses)
    else:
        # Non-English inflected forms ("salariī") are never etymons; skip them.
        if gloss is None and not templates:
            return None

    canonical = None
    for f in d.get("forms") or ():
        if "canonical" in (f.get("tags") or ()):
            canonical = f.get("form")
            break
    if canonical == word:
        canonical = None

    ety_id = None
    for name, args in templates:
        if name in ("etymon", "ety") and args.get("id"):
            ety_id = args["id"]
            break

    # Usually an int; a few pages number sub-etymologies like "1.1".
    etym_raw = str(d.get("etymology_number") or 1)
    etym = int(etym_raw.split(".")[0]) if etym_raw.split(".")[0].isdigit() else 1
    etext = d.get("etymology_text") if is_en else None
    n_senses = sum(1 for s in senses if s.get("glosses") and not FADED_TAGS & set(s.get("tags") or ()))
    return (
        lang, word, fold(word), etym, d.get("pos"), canonical, recon, ety_id,
        gloss, flags, target, orjson.dumps(templates) if templates else None, etext, n_senses,
    )


def _rows(lines: list[bytes]) -> list[tuple]:
    return [r for line in lines if (r := _row(line)) is not None]


def _chunks(stream, size: int):
    it = iter(stream)
    while chunk := list(itertools.islice(it, size)):
        yield chunk


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, help="only read the first N lines (for quick checks)")
    ap.add_argument("--out", default=str(STAGE_DB))
    args = ap.parse_args()

    WORK.mkdir(exist_ok=True)
    out = args.out
    tmp = out + ".tmp"
    import os
    if os.path.exists(tmp):
        os.remove(tmp)
    db = sqlite3.connect(tmp)
    db.executescript("PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF;" + SCHEMA)

    gz = subprocess.Popen(["gzip", "-dc", str(DUMP)], stdout=subprocess.PIPE, bufsize=1 << 22)
    lines = gz.stdout
    if args.limit:
        lines = itertools.islice(lines, args.limit)

    start = time.time()
    n_rows = n_lines = 0
    workers = max(2, (os.cpu_count() or 4) - 1)
    with mp.Pool(workers) as pool:
        for i, rows in enumerate(pool.imap(_rows, _chunks(lines, 4000), chunksize=1)):
            n_lines += 4000
            db.executemany("INSERT INTO entries(lang,word,fold,etym,pos,canonical,recon,ety_id,gloss,flags,alt_target,templates,etext,n_senses) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)", rows)
            n_rows += len(rows)
            if i % 250 == 0:
                print(f"  {n_lines/1e6:5.1f}M lines, {n_rows:,} rows, {time.time()-start:5.0f}s", file=sys.stderr, flush=True)
    gz.kill()

    print("indexing…", file=sys.stderr)
    db.executescript("""
        CREATE INDEX entries_lang_fold ON entries(lang, fold);
        CREATE INDEX entries_lang_word ON entries(lang, word);
        ANALYZE;
    """)
    db.commit()
    db.close()
    os.replace(tmp, out)
    print(f"stage: {n_rows:,} entries in {time.time()-start:.0f}s -> {out}")


if __name__ == "__main__":
    main()
