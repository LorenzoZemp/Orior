"""Small text helpers shared by every stage."""

import re
import unicodedata

_WS = re.compile(r"\s+")


def fold(s: str) -> str:
    """Lowercase and strip diacritics: 'Salārium' -> 'salarium', '*saltą' -> 'salta'.

    Used for lookup keys (search, lemma lookup, matching template terms to pages),
    never for display.
    """
    s = s.strip().lstrip("*")
    decomposed = unicodedata.normalize("NFD", s)  # NFD, not NFKD: keeps ₂ in *seh₂l
    stripped = "".join(ch for ch in decomposed if not unicodedata.combining(ch))
    return unicodedata.normalize("NFC", stripped).casefold()


def page_form(s: str) -> str:
    """The page title a term links to on Wiktionary, approximately.

    Latin, Old English and several other languages drop macrons and breves from
    page titles ('salārium' -> 'salarium'). Other accents (Greek, French) stay, so
    only those two marks are removed here; `fold` is the looser fallback.
    """
    s = s.strip().lstrip("*")
    decomposed = unicodedata.normalize("NFD", s)
    kept = "".join(ch for ch in decomposed if ch not in "̄̆")  # macron, breve
    return unicodedata.normalize("NFC", kept)


_ABBREVIATIONS = ("i.e", "e.g", "etc", "esp", "cf", "viz", "approx", "St", "Mr", "Dr", "vs")


def _first_clause(s: str, sep: str) -> str:
    """Text before the first `sep`, not counting full stops in "i.e." or "e.g."."""
    start = 0
    while (i := s.find(sep, start)) != -1:
        if sep == ". " and s[:i].endswith(_ABBREVIATIONS):
            start = i + 1
            continue
        return s[:i]
    return s


_PARENS = re.compile(r"\s*\([^()]*\)")
_BRACKETS = re.compile(r"\s*\[[^\[\]]*\]")


def one_line(s: str | None, limit: int = 80) -> str | None:
    """Trim a gloss to one calm line: no parenthetical asides, no trailing full stop,
    at most `limit` characters, cut at a word or clause boundary."""
    if not s:
        return None
    s = _WS.sub(" ", s).strip()
    s = _BRACKETS.sub("", s)
    # Remove parenthetical qualifiers, repeatedly for nested ones.
    for _ in range(3):
        trimmed = _PARENS.sub("", s)
        if trimmed == s:
            break
        s = trimmed
    s = s.strip(" ;:,")
    # Keep only the first sentence/clause if it's long.
    if len(s) > limit:
        for sep in ("; ", ": ", ". "):
            head = _first_clause(s, sep)
            if 3 <= len(head) <= limit:
                s = head
                break
    if len(s) > limit:
        cut = s[:limit].rsplit(" ", 1)[0].rstrip(" ,;:")
        s = cut + "…"
    if s.endswith(".") and not s.endswith("..."):
        s = s[:-1]
    return s or None


def strip_breves(s: str) -> str:
    """Ancient Greek canonical forms mark short vowels with breves (ᾰ̓́στρον); readers
    expect ἄστρον. Macrons stay: they're the familiar long-vowel marks."""
    decomposed = unicodedata.normalize("NFD", s)
    return unicodedata.normalize("NFC", decomposed.replace("\u0306", ""))
