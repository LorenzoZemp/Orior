"""Stage 7: reports/report.md, reviewed together after every rebuild.

Reads the *built app database*, so it also exercises the spine query the app uses.
Run: uv run python -m orior_etym.report
"""

from __future__ import annotations

import json
import sqlite3
from statistics import mean

from .paths import APP_DB, REPORTS

SPINE_SQL = """
WITH RECURSIVE spine(id, depth) AS (
  SELECT ?, 0
  UNION ALL
  SELECT l.parent_id, s.depth + 1 FROM links l JOIN spine s ON l.child_id = s.id
  WHERE l.is_base = 1 AND s.depth < 30
)
SELECT t.id, t.form, t.lang, lg.name, lg.reconstructed, coalesce(t.gloss, t.definition), t.flags
FROM spine s JOIN terms t ON t.id = s.id JOIN languages lg ON lg.code = t.lang
ORDER BY s.depth
"""

GOLDEN = ["salary", "muscle", "window", "nice", "disaster", "quarantine", "clue", "robot", "companion"]


def spine(db, term_id: int) -> list[tuple]:
    return db.execute(SPINE_SQL, (term_id,)).fetchall()


def render(db, term_id: int) -> str:
    rows = spine(db, term_id)
    parts = []
    for i, (tid, form, lang, name, recon, gloss, flags) in enumerate(rows):
        shown = f"*{form}*" if lang != "en" else f"**{form}**"
        g = f" “{gloss}”" if gloss and i else ""
        parts.append(f"{name} {shown}{g}")
    tail = " · *origin uncertain*" if rows and rows[-1][6] & 8 else ""
    sides = db.execute(
        "SELECT t.form FROM links l JOIN terms t ON t.id = l.parent_id WHERE l.child_id=? AND l.is_base=0 ORDER BY l.ord",
        (term_id,)).fetchall()
    side = f" (+ {', '.join(s[0] for s in sides)})" if sides else ""
    return " → ".join(parts) + side + tail


def satellites(db, term_id: int, limit: int = 6) -> list[str]:
    """The rule the app will use: English words that branch off this word's spine.

    Walk down from each spine ancestor through base links only, stopping at the first
    English word reached (so "salt-free" doesn't arrive via "salt"). Skip hyphenated
    forms, affixes, names and offensive words. Closer relatives come first, then
    more frequent ones.
    """
    ids = [r[0] for r in spine(db, term_id)]
    if len(ids) < 2:
        return []
    placeholders = ",".join("?" * len(ids))
    rows = db.execute(f"""
        WITH RECURSIVE ancestors(id, rank) AS (
          SELECT j.value, j.key FROM json_each(?) j JOIN terms a ON a.id = j.value
          WHERE j.key > 0 AND a.lang NOT IN ('enm', 'ang')
        ),
        down(id, rank, depth) AS (
          SELECT id, rank, 0 FROM ancestors
          UNION
          SELECT l.child_id, d.rank, d.depth + 1
          FROM links l JOIN down d ON l.parent_id = d.id
          JOIN terms p ON p.id = d.id
          WHERE l.is_base = 1 AND d.depth < 10 AND (p.lang != 'en' OR d.depth = 0)
            AND l.child_id NOT IN ({placeholders})
        )
        SELECT t.form, min(d.rank) AS r, t.frequency FROM down d JOIN terms t ON t.id = d.id
        WHERE t.lang = 'en' AND t.flags & 16 AND NOT t.flags & 3 AND t.frequency >= 1
          AND t.homonym = 1 AND t.fold != (SELECT fold FROM terms WHERE id = ?)
          AND t.id NOT IN ({placeholders})
          AND t.form NOT GLOB '*[-'' ./]*' AND t.form GLOB '[a-z]*' AND length(t.form) > 2
        GROUP BY t.form
        ORDER BY r, t.frequency DESC LIMIT ?""", (json.dumps(ids), *ids, term_id, *ids, limit)).fetchall()
    return [r[0] for r in rows]


def main() -> None:
    db = sqlite3.connect(APP_DB)
    meta = dict(db.execute("SELECT key, value FROM meta"))
    heads = db.execute(
        "SELECT id, form, frequency, flags, homonym FROM terms WHERE flags & 16 ORDER BY frequency DESC, id"
    ).fetchall()
    lengths = {}
    reaches_foreign = reaches_recon = uncertain = no_parent = 0
    for tid, form, freq, flags, hom in heads:
        rows = spine(db, tid)
        lengths[tid] = len(rows)
        if len(rows) == 1:
            no_parent += 1
        if any(r[2] != "en" for r in rows):
            reaches_foreign += 1
        if any(r[4] for r in rows):
            reaches_recon += 1
        if rows[-1][6] & 8:
            uncertain += 1
    n = len(heads)
    common = [h for h in heads if h[2] >= 3]

    def pct(x, total=n):
        return f"{100 * x / total:.1f}%"

    size_mb = APP_DB.stat().st_size / 1e6
    out = [
        "# Etymology database report",
        "",
        f"Source dump {meta.get('source_dump_date')} · built {meta.get('build_date')} · "
        f"{size_mb:.1f} MB · schema v{meta.get('schema_version')}",
        "",
        "## Coverage",
        "",
        "| | Headwords | Share |",
        "|---|---:|---:|",
        f"| English headwords | {n:,} | |",
        f"| Have at least one ancestor | {n - no_parent:,} | {pct(n - no_parent)} |",
        f"| Reach a non-English ancestor | {reaches_foreign:,} | {pct(reaches_foreign)} |",
        f"| Reach a reconstructed root | {reaches_recon:,} | {pct(reaches_recon)} |",
        f"| Marked origin uncertain/unknown | {uncertain:,} | {pct(uncertain)} |",
        f"| Mean spine length (nodes) | {mean(lengths.values()):.2f} | |",
        "",
        f"Common words (Zipf ≥ 3, {len(common):,}): "
        f"{pct(sum(1 for h in common if lengths[h[0]] > 1), len(common))} have an ancestor.",
        "",
        "## Golden words",
        "",
    ]
    by_form: dict[str, list] = {}
    for h in heads:
        by_form.setdefault(h[1], []).append(h)
    for w in GOLDEN:
        for tid, form, freq, flags, hom in sorted(by_form.get(w, []), key=lambda h: h[4])[:1]:
            out.append(f"- {render(db, tid)}")
            sats = satellites(db, tid)
            if sats:
                out.append(f"  - satellites: {', '.join(sats)}")
    out += [
        "",
        "## Suspected breaks",
        "",
        "Frequent words whose spine has no ancestor at all (top 100 by frequency).",
        "",
    ]
    breaks = [h for h in heads if lengths[h[0]] == 1 and not h[3] & 8 and h[4] == 1][:100]
    out.append(", ".join(f"{h[1]}" for h in breaks) or "None.")
    out += ["", "## 200 sample lineages", "", "Every 25th of the 5,000 most frequent headwords.", ""]
    sample = [h for h in heads if h[4] == 1][:5000:25]
    for tid, form, freq, flags, hom in sample:
        out.append(f"- {render(db, tid)}")

    REPORTS.mkdir(exist_ok=True)
    path = REPORTS / "report.md"
    path.write_text("\n".join(out) + "\n")
    print(f"report: {path} ({n:,} headwords, {pct(reaches_foreign)} reach a non-English ancestor)")


if __name__ == "__main__":
    main()
