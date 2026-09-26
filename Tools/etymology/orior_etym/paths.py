"""Where every stage reads and writes. All paths hang off the pipeline folder."""

from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "raw"          # downloads (gitignored)
WORK = ROOT / "work"        # intermediate databases (gitignored)
DATA = ROOT / "data"        # small committed inputs (languages.json, source.json)
OVERRIDES = ROOT / "overrides"
REPORTS = ROOT / "reports"

DUMP = RAW / "raw-wiktextract-data.jsonl.gz"
DUMP_URL = "https://kaikki.org/dictionary/raw-wiktextract-data.jsonl.gz"
LANG_MODULES = {
    "languages": "languages/code_to_canonical_name",
    "etymology_languages": "etymology_languages/data",
}
LANGUAGES_JSON = DATA / "languages.json"
SOURCE_JSON = DATA / "source.json"
STAGE_DB = WORK / "stage.sqlite"
GRAPH_DB = WORK / "graph.sqlite"

# The app bundles this file.
APP_DB = ROOT.parent.parent / "Orior" / "Resources" / "Etymology.sqlite"
# A small extract for the app's unit tests (uv run python -m orior_etym.build --reuse-graph --fixture).
FIXTURE_DB = ROOT.parent.parent / "OriorTests" / "Fixtures" / "EtymologyFixture.sqlite"
