"""Run the whole pipeline: uv run python -m orior_etym [--skip-fetch]

fetch (download dump + language data) -> stage (dump -> work/stage.sqlite)
-> build (lineage walk + overrides -> Orior/Resources/Etymology.sqlite) -> report.
"""

import sys

from . import build, fetch, report, stage


def main() -> None:
    if "--skip-fetch" not in sys.argv:
        fetch.fetch_language_modules()
        fetch.fetch_dump()
    sys.argv = [sys.argv[0]]
    stage.main()
    build.main()
    report.main()


if __name__ == "__main__":
    main()
