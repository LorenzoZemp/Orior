# Orior etymology pipeline

Builds `Orior/Resources/Etymology.sqlite`, the read-only English etymology database
bundled in the app, from Wiktionary via [Kaikki.org](https://kaikki.org)'s wiktextract dump.

The built database is committed (Git LFS), so the app builds without Python. Run
this only to refresh the data or change how lineages are built.

## Rebuild

```bash
brew install uv            # once
cd Tools/etymology
uv sync                    # Python 3.13 + orjson, wordfreq, pytest
uv run python -m orior_etym            # fetch (2.9 GB) → stage → build → report, ~3 min after download
uv run python -m orior_etym --skip-fetch   # reuse raw/ downloads
uv run pytest              # parser unit tests + golden lineages against the built DB
```

Then review `reports/report.md` (coverage, suspected breaks, 200 sample lineages).

## Stages (`orior_etym/`)

| Module | What it does |
|---|---|
| `fetch` | Downloads the raw all-languages dump and Wiktionary's language modules; records size, date and sha256 in `data/source.json`. |
| `languages` | Parses the Lua modules into `data/languages.json`: names, etymology-only codes (xno → fro) and each language's ancestry. |
| `stage` | One parallel streaming pass over the 23 GB dump into `work/stage.sqlite` (≈40 s). |
| `templates` | Pure parser: legacy `inh`/`bor`/`der`/affix templates and the newer `ety`/`etymon` syntax → a typed chain of steps. |
| `lineage` | Walks every English word back through ancestor entries into one shared graph (one base parent per node). |
| `overrides` | Applies `overrides/*.toml` hand fixes inside the walk. |
| `enrich` | Glosses, origin line, homonym order. |
| `build` | Writes the app database, VACUUMs it, prints the size. |
| `report` | Writes `reports/report.md` from the built database. |

## How lineages are chosen

- Every word or ancestor is a node with at most one **base parent**; affixed words
  also get side parts (un- + *happy*). Nodes are shared, so *salary*, *salad* and
  *sauce* meet at Latin *sāl*: that's how the app finds satellites.
- Parent priority, strongest first: an English entry's own prose chain while it
  stays in English's own line (English, Middle English, Old English); a non-English
  node's own entry; English prose beyond that line; other prose chains.
- Guard rails: no cycles; a proto-language form never inherits from an attested
  word; root-to-root links inside one proto-language need the root's own entry;
  prose that returns to English's line or joins steps with "+", "and" or "or" is a
  list, not a chain. Homonym pages are disambiguated by `id=` sense ids, then by the
  English headword appearing in the ancestor's gloss.
- Anything unresolved ends the spine where it is. `{{unk}}`/`{{unc}}` mark a node
  "origin uncertain". Nothing is guessed.

## Fixing a word

Add a `[[word]]` table to `overrides/core.toml` with a short `note` explaining why,
rebuild, and add the word to `tests/test_golden.py` if it's worth protecting.

## Database schema

See `SCHEMA` in `orior_etym/build.py`. Keys (`lang:word:etym`) are stable across
rebuilds; row ids are not, so user data must store keys. Relation codes are in the
`meta` table under `relations`.

## Licence

See `LICENSE-DATA.md`. The pipeline code is part of the Orior app; the data it
produces is CC BY-SA 4.0.
