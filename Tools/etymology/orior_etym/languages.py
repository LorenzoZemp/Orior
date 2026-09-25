"""Parse Wiktionary's Lua language modules into data/languages.json.

Two kinds of codes appear in etymology templates:
- full languages ("la", "fro", "ine-pro"), which have their own dictionary entries;
- etymology-only varieties ("la-lat" Late Latin, "xno" Anglo-Norman), which never
  appear as an entry's language. Their entries live under a parent full language,
  so we record that parent to know where to look words up.
"""

import json
import re

from .paths import LANGUAGES_JSON, RAW

_FULL = re.compile(r'^\s*\["([^"]+)"\]\s*=\s*"((?:[^"\\]|\\.)*)"', re.MULTILINE)
_ETY_BLOCK = re.compile(r'^m\["([^"]+)"\]\s*=\s*\{(.*?)^\}', re.MULTILINE | re.DOTALL)
_STRINGS = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*,', re.MULTILINE)


# Links the Lua data leaves implicit but English lineages depend on.
EXTRA_ANCESTORS = {"enm": ["ang"]}

_ANCESTORS = re.compile(r'ancestors\s*=\s*"([^"]*)"')


def _data_blocks(lua: str) -> dict[str, tuple[list[str], list[str]]]:
    """m["code"] = { "Name", 123, "family", ..., ancestors = "a, b" } -> strings, ancestors."""
    out = {}
    for code, body in _ETY_BLOCK.findall(lua):
        anc = _ANCESTORS.search(body)
        out[code] = (_STRINGS.findall(body), [a.strip() for a in anc.group(1).split(",")] if anc else [])
    return out


def parse(full_lua: str, ety_lua: str, data_luas: list[str] = ()) -> dict[str, dict]:
    langs: dict[str, dict] = {}
    for code, name in _FULL.findall(full_lua):
        langs[code] = {"name": name, "parent": code, "ancestors": []}

    # Direct ancestors of full languages. Without an explicit list, Wiktionary
    # uses the family's proto-language (family "gmw" -> "gmw-pro").
    for lua in data_luas:
        for code, (strings, ancestors) in _data_blocks(lua).items():
            if code not in langs:
                continue
            if not ancestors and len(strings) >= 2:
                # Walk up the family code until a proto-language exists:
                # "gmw-ang" -> "gmw-ang-pro" (none) -> "gmw-pro".
                family = strings[1]
                while family:
                    proto = family + "-pro"
                    if proto in langs and proto != code:
                        ancestors = [proto]
                        break
                    family = family.rsplit("-", 1)[0] if "-" in family else ""
            langs[code]["ancestors"] = ancestors + EXTRA_ANCESTORS.get(code, [])

    ety_parent: dict[str, str] = {}
    for code, body in _ETY_BLOCK.findall(ety_lua):
        strings = _STRINGS.findall(body)
        if len(strings) < 2:
            continue
        # Positional fields: canonical name, Wikidata id (a number, so skipped by the
        # string regex), then the parent code.
        anc = _ANCESTORS.search(body)
        ancestors = [a.strip() for a in anc.group(1).split(",")] if anc else [strings[1]]
        langs[code] = {"name": strings[0], "parent": strings[1], "ancestors": ancestors}
        ety_parent[code] = strings[1]

    # Resolve each etymology-only code to the full language whose entries hold it
    # (xno -> fro-nor -> fro).
    for code in ety_parent:
        seen = {code}
        parent = ety_parent[code]
        while parent in ety_parent and parent not in seen:
            seen.add(parent)
            parent = ety_parent[parent]
        langs[code]["parent"] = parent

    # Full transitive ancestry: en -> en-ear, enm, ang, gmw-pro, gem-pro, ine-pro.
    def lineage(code: str, seen: set[str]) -> set[str]:
        out: set[str] = set()
        for a in langs.get(code, {}).get("ancestors", []):
            if a in seen or a not in langs:
                continue
            seen.add(a)
            out |= {a} | lineage(a, seen)
        return out

    for code, info in langs.items():
        info["ancestors"] = sorted(lineage(code, {code}))

    for code, info in langs.items():
        info["reconstructed"] = code.endswith("-pro") or info["name"].startswith("Proto-")
    return dict(sorted(langs.items()))


def main() -> None:
    data = [p.read_text() for p in sorted((RAW / "langdata").glob("*.lua"))]
    langs = parse((RAW / "languages.lua").read_text(), (RAW / "etymology_languages.lua").read_text(), data)
    LANGUAGES_JSON.parent.mkdir(exist_ok=True)
    LANGUAGES_JSON.write_text(json.dumps(langs, ensure_ascii=False, indent=0, sort_keys=True) + "\n")
    print(f"languages: {len(langs):,} codes -> {LANGUAGES_JSON.name}")


def load() -> dict[str, dict]:
    return json.loads(LANGUAGES_JSON.read_text())


if __name__ == "__main__":
    main()
