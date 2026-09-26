"""Stage 6: write Orior/Resources/Etymology.sqlite from the lineage graph.

Only nodes reachable from an English headword (through base parents and side
parts) are kept. The file is VACUUMed and its size printed, since the app budget
was ~60 MB; on 2026-09-25 Lorenzo chose to ship every headword instead of trimming
(~111 MB installed, ~45 MB compressed download).
Run: uv run python -m orior_etym.build   (runs the lineage stage first unless --reuse-graph)
"""

from __future__ import annotations

import argparse
import datetime
import json
import os
import sqlite3

from . import enrich, inflection, lineage
from . import languages as languages_mod
from .lineage import N_HEADWORD, RELATION_CODES, Graph
from .paths import APP_DB, FIXTURE_DB, SOURCE_JSON, STAGE_DB
from .stage import F_FORM_OF
from .text import fold

SCHEMA_VERSION = 2

SCHEMA = """
CREATE TABLE languages(
  code TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  reconstructed INTEGER NOT NULL
) WITHOUT ROWID;

CREATE TABLE terms(
  id INTEGER PRIMARY KEY,
  key TEXT NOT NULL,            -- "lang:form:etym", stable across rebuilds; user data refers to this
  form TEXT NOT NULL,           -- display form: "salārium", "*sḗh₂l"
  fold TEXT NOT NULL,           -- lowercased, diacritic-free: search and lemma lookup
  lang TEXT NOT NULL,
  pos TEXT,
  gloss TEXT,                   -- one line, non-English terms
  definition TEXT,              -- one line, English terms
  etym INTEGER NOT NULL DEFAULT 1,
  homonym INTEGER NOT NULL DEFAULT 1,  -- display order among English words spelled alike
  frequency REAL NOT NULL DEFAULT 0,   -- wordfreq Zipf (English only)
  flags INTEGER NOT NULL DEFAULT 0,    -- 1 offensive, 2 proper noun, 4 reconstructed, 8 uncertain, 16 headword
  origin_term_id INTEGER               -- oldest attested ancestor, for the list origin line
);

CREATE TABLE links(
  child_id INTEGER NOT NULL,
  parent_id INTEGER NOT NULL,
  relation INTEGER NOT NULL,    -- see meta 'relations'
  is_base INTEGER NOT NULL,     -- 1 = the spine continues through this parent
  ord INTEGER NOT NULL,         -- part order for affixed words (un- 0, happy 1)
  PRIMARY KEY(child_id, parent_id)
) WITHOUT ROWID;

CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT) WITHOUT ROWID;

-- Irregular English forms the app's suffix rules can't undo ("geese" -> "goose").
CREATE TABLE inflections(
  fold TEXT PRIMARY KEY,        -- the inflected form, folded
  lemma TEXT NOT NULL           -- the headword's fold
) WITHOUT ROWID;
"""

INDEXES = """
CREATE INDEX links_parent ON links(parent_id);
CREATE INDEX terms_fold ON terms(lang, fold);
-- Search for short prefixes ("s") walks common words in frequency order and stops
-- after a screenful, instead of ranking every word that starts with "s".
CREATE INDEX terms_common ON terms(frequency DESC, fold)
  WHERE lang = 'en' AND flags & 16 AND homonym = 1 AND frequency > 0;
"""


def reachable(graph: Graph, min_zipf: float = 0) -> list[int]:
    keep: set[int] = set()
    stack = [n.id for n in graph.nodes if n.flags & N_HEADWORD and n.frequency >= min_zipf]
    while stack:
        nid = stack.pop()
        if nid in keep:
            continue
        keep.add(nid)
        if (p := graph.parents.get(nid)) is not None:
            stack.extend(p.parts)
    return sorted(keep)


# Words the app's unit tests use. The fixture keeps their spines, every word that
# branches off those spines (satellite candidates) and their homonyms.
FIXTURE_WORDS = [
    "salary", "salt", "sauce", "salad", "halogen", "muscle", "mouse", "robot", "window",
    "nice", "disaster", "star", "quarantine", "clue", "companion", "unhappy", "happy",
    "bank", "judgement", "mother", "London", "goose", "child",
    # Lookup cases: past tenses that collide with acronyms, a dialect homonym,
    # British spellings, words built on "set" and "new".
    "do", "DID", "tell", "TOLD", "ask", "asked", "colour", "color", "set", "setting", "new", "news",
]


def fixture_nodes(graph: Graph, words: list[str]) -> list[int]:
    children: dict[int, list[int]] = {}
    for child, p in graph.parents.items():
        children.setdefault(p.base_id, []).append(child)
    wanted = set(words)
    heads = [n.id for n in graph.nodes if n.flags & N_HEADWORD and n.group[1] in wanted]
    seeds = set(heads)
    for h in heads:
        for anc in graph.spine(h):
            frontier = [(anc, 0)]
            while frontier:
                nid, depth = frontier.pop()
                seeds.add(nid)
                if depth >= 10 or (graph.nodes[nid].lang == "en" and depth > 0):
                    continue
                frontier.extend((c, depth + 1) for c in children.get(nid, ()))
    keep: set[int] = set()
    stack = list(seeds)
    while stack:
        nid = stack.pop()
        if nid in keep:
            continue
        keep.add(nid)
        if (p := graph.parents.get(nid)) is not None:
            stack.extend(p.parts)
    return sorted(keep)


def irregular_inflections(headword_folds: set[str], lowercase_headwords: set[str],
                          stage_path=STAGE_DB) -> dict[str, str]:
    """Wiktionary form-of entries ("geese": plural of goose) that the suffix rules in
    inflection.py can't undo, limited to lemmas that are headwords and forms that
    aren't a lowercase headword themselves. ("did" stays in: only the acronym DID
    is a headword.)"""
    stage = sqlite3.connect(stage_path)
    pairs: dict[str, str] = {}
    for word, target in stage.execute(
        "SELECT word, alt_target FROM entries WHERE lang='en' AND flags & ? AND alt_target IS NOT NULL ORDER BY id",
        (F_FORM_OF,),
    ):
        form, lemma = fold(word), fold(target)
        if " " in form or form in lowercase_headwords or lemma not in headword_folds or form == lemma:
            continue
        if lemma in inflection.candidates(form):
            continue
        pairs.setdefault(form, lemma)
    return pairs


def node_key(node) -> str:
    if node.group:
        lang, word, etym = node.group
        return f"{lang}:{word}:{etym}"
    return f"{node.lang}:{node.form}:0"


def write(graph: Graph, path=APP_DB, min_zipf: float = 0, rare_definitions: bool = True,
          keep: list[int] | None = None) -> dict:
    langs = languages_mod.load()
    keep = keep if keep is not None else reachable(graph, min_zipf)
    new_id = {old: i for i, old in enumerate(keep, 1)}
    homonym = enrich.homonym_order(graph)

    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = str(path) + ".tmp"
    if os.path.exists(tmp):
        os.remove(tmp)
    db = sqlite3.connect(tmp)
    db.executescript("PRAGMA journal_mode=OFF; PRAGMA synchronous=OFF; PRAGMA page_size=4096;" + SCHEMA)

    used_langs: set[str] = set()
    keys: set[str] = set()
    rows = []
    for old in keep:
        n = graph.nodes[old]
        key = node_key(n)
        while key in keys:  # two leaves can share a spelling; keep keys unique
            key += "'"
        keys.add(key)
        used_langs.add(n.lang)
        flags = n.flags
        if flags & N_HEADWORD and n.frequency < min_zipf:
            flags &= ~N_HEADWORD  # kept only as another word's ancestor or part
        origin = enrich.origin(graph, old) if flags & N_HEADWORD else None
        definition = n.definition if n.lang == "en" else None
        if not rare_definitions and n.frequency == 0:
            definition = None
        rows.append((
            new_id[old], key, n.form, fold(n.form), n.lang, n.pos if n.lang == "en" else None,
            enrich.gloss(n), definition, n.etym, homonym.get(old, 1),
            round(n.frequency, 2) if n.lang == "en" else 0, flags,
            new_id.get(origin) if origin is not None else None,
        ))
    db.executemany("INSERT INTO terms VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)", rows)

    links = []
    for old in keep:
        p = graph.parents.get(old)
        if p is None:
            continue
        rel = RELATION_CODES.get(p.relation, RELATION_CODES["der"])
        seen = set()
        for i, part in enumerate(p.parts):
            if part in seen:
                continue
            seen.add(part)
            links.append((new_id[old], new_id[part], rel, 1 if i == p.base else 0, i))
    db.executemany("INSERT INTO links VALUES (?,?,?,?,?)", links)

    headwords = [r for r in rows if r[4] == "en" and r[11] & N_HEADWORD]
    headword_folds = {r[3] for r in headwords}
    lowercase_headwords = {r[3] for r in headwords if r[2] == r[2].lower()}
    db.executemany("INSERT INTO inflections VALUES (?,?)",
                   sorted(irregular_inflections(headword_folds, lowercase_headwords).items()))

    db.executemany("INSERT INTO languages VALUES (?,?,?)", (
        (c, langs.get(c, {}).get("name", c), int(bool(langs.get(c, {}).get("reconstructed"))))
        for c in sorted(used_langs)))

    source = json.loads(SOURCE_JSON.read_text()) if SOURCE_JSON.exists() else {}
    meta = {
        "schema_version": str(SCHEMA_VERSION),
        "source_dump_date": source.get("dump_date", ""),
        "source_sha256": source.get("sha256", ""),
        "build_date": datetime.date.today().isoformat(),
        "relations": json.dumps(RELATION_CODES),
        "licence": "Wiktionary content, CC BY-SA 4.0 (and GFDL), via Kaikki.org / wiktextract. "
                   "Word frequencies from wordfreq (CC BY-SA 4.0).",
    }
    db.executemany("INSERT INTO meta VALUES (?,?)", meta.items())
    db.executescript(INDEXES + "ANALYZE;")
    db.commit()
    db.execute("VACUUM")
    db.close()
    os.replace(tmp, path)

    stats = {
        "terms": len(rows),
        "headwords": sum(1 for r in rows if r[11] & N_HEADWORD),
        "links": len(links),
        "languages": len(used_langs),
        "bytes": path.stat().st_size,
    }
    return stats


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--reuse-graph", action="store_true", help="skip the lineage walk; use work/graph.sqlite")
    ap.add_argument("--min-zipf", type=float, default=0, help="drop headwords rarer than this wordfreq Zipf value")
    ap.add_argument("--no-rare-definitions", action="store_true", help="omit definitions of words wordfreq doesn't know")
    ap.add_argument("--out", default=str(APP_DB))
    ap.add_argument("--fixture", action="store_true", help="write the small test fixture to OriorTests/Fixtures")
    args = ap.parse_args()
    if args.reuse_graph:
        graph = lineage.load()
    else:
        graph, _ = lineage.build()
        lineage.save(graph)
    from pathlib import Path
    if args.fixture:
        args.out = str(FIXTURE_DB)
        stats = write(graph, FIXTURE_DB, keep=fixture_nodes(graph, FIXTURE_WORDS))
    else:
        stats = write(graph, Path(args.out), args.min_zipf, not args.no_rare_definitions)
    mb = stats["bytes"] / 1e6
    print(f"built {Path(args.out).name}: {stats['terms']:,} terms ({stats['headwords']:,} headwords), "
          f"{stats['links']:,} links, {stats['languages']} languages, {mb:.1f} MB")


if __name__ == "__main__":
    main()
