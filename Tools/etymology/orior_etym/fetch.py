"""Stage 1: download the Kaikki dump and Wiktionary's language modules.

Records the dump's size, date and sha256 in data/source.json so each build is traceable.
Run: uv run python -m orior_etym.fetch
"""

import email.utils
import hashlib
import json
import subprocess
import urllib.request

from . import languages
from .paths import DATA, DUMP, DUMP_URL, LANG_MODULES, RAW, SOURCE_JSON

USER_AGENT = "OriorEtymBuild/0.1 (offline dictionary app build script)"


def _head(url: str) -> dict[str, str]:
    req = urllib.request.Request(url, method="HEAD", headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req) as r:
        return dict(r.headers)


def fetch_dump() -> None:
    RAW.mkdir(exist_ok=True)
    headers = _head(DUMP_URL)
    size = int(headers["Content-Length"])
    if not DUMP.exists() or DUMP.stat().st_size != size:
        # curl resumes interrupted downloads (-C -), which matters for a 2.9 GB file.
        subprocess.run(["curl", "-sS", "-C", "-", "-o", str(DUMP), DUMP_URL], check=True)
    sha = hashlib.sha256()
    with DUMP.open("rb") as f:
        while chunk := f.read(1 << 24):
            sha.update(chunk)
    modified = email.utils.parsedate_to_datetime(headers["Last-Modified"])
    DATA.mkdir(exist_ok=True)
    SOURCE_JSON.write_text(json.dumps({
        "url": DUMP_URL,
        "bytes": size,
        "sha256": sha.hexdigest(),
        "dump_date": modified.date().isoformat(),
    }, indent=2) + "\n")
    print(f"dump ok: {size:,} bytes, {modified.date()}")


def fetch_language_modules() -> None:
    for name, module in LANG_MODULES.items():
        url = f"https://en.wiktionary.org/w/index.php?title=Module:{module}&action=raw"
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req) as r:
            (RAW / f"{name}.lua").write_bytes(r.read())
    # Per-language data pages hold each language's ancestors (enm -> ang -> ...).
    (RAW / "langdata").mkdir(exist_ok=True)
    pages = ["2", "exceptional"] + [f"3/{c}" for c in "abcdefghijklmnopqrstuvwxyz"]
    for page in pages:
        url = f"https://en.wiktionary.org/w/index.php?title=Module:languages/data/{page}&action=raw"
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(req) as r:
            (RAW / "langdata" / f"{page.replace('/', '_')}.lua").write_bytes(r.read())
    languages.main()


if __name__ == "__main__":
    fetch_language_modules()
    fetch_dump()
