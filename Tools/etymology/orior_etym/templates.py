"""Parse an entry's etymology templates into a typed chain of steps.

A *chain* is ordered nearest-first: for English "salary" it is
  [inh enm salarie] -> [der xno salarie] -> [der la salārium]
Each Step names where the previous form came from. Affix steps (un- + happy)
carry several parts, one of which is the *base* the spine follows.

Two template styles exist on Wiktionary:
- legacy one-step templates ({{inh|en|enm|salarie}}), listed in prose order;
- the newer {{ety}}/{{etymon}}: keywords (":inh", ":af") followed by term specs
  like "la:salārium<t:salt money><id:salary>", with optional nested chains
  ("enm:double<ety:der<fro:doble>>").

This module is pure (no database), so it's unit-tested directly.
"""

from __future__ import annotations

from dataclasses import dataclass, field

# Legacy template name -> relation.
RELATIONS = {
    "inh": "inh", "inh+": "inh", "inh-lite": "inh", "inherited": "inh",
    "bor": "bor", "bor+": "bor", "bor-lite": "bor", "borrowed": "bor",
    "lbor": "lbor", "learned borrowing": "lbor", "slbor": "slbor", "obor": "obor", "ubor": "ubor",
    "der": "der", "der+": "der", "der-lite": "der", "derived": "der", "uder": "uder",
    "calque": "calque", "cal": "calque", "clq": "calque",
    "pcal": "pcal", "partial calque": "pcal", "sl": "sl", "semantic loan": "sl",
    "psm": "psm", "phono-semantic matching": "psm",
}
AFFIX_TEMPLATES = {
    "af": "af", "affix": "af", "compound": "compound", "com": "compound",
    "prefix": "prefix", "pre": "prefix", "suffix": "suffix", "suf": "suffix",
    "confix": "confix", "con": "confix", "blend": "blend",
    "univerbation": "compound", "univ": "compound",
}
SINGLE_SOURCE = {"clipping": "clip", "clip": "clip", "back-formation": "bf", "back-form": "bf", "bf": "bf"}
UNKNOWN = {"unk": "unknown", "unknown": "unknown", "unc": "uncertain", "uncertain": "uncertain"}

# {{ety}}/{{etymon}} keywords -> relation. Anything unlisted (":influence",
# ":cog", ":doublet") doesn't describe where the word came from, so it's skipped.
ETY_KEYWORDS = {
    "inh": "inh", "bor": "bor", "lbor": "lbor", "slbor": "slbor", "obor": "obor", "ubor": "ubor",
    "der": "der", "uder": "uder", "from": "der", "calque": "calque", "pcal": "pcal",
    "sl": "sl", "psm": "psm", "af": "af", "affix": "af", "compound": "compound",
    "com": "compound", "univ": "compound", "blend": "blend", "clip": "clip", "clipping": "clip",
    "bf": "bf", "back-formation": "bf", "unk": "unknown", "unc": "uncertain",
    # Derivations within a language (nominalisations, reduplications, sound changes).
    "deverbal": "der", "denominal": "der", "denom": "der", "nom": "der", "nominalization": "der",
    "vrd": "der", "redup": "der", "reduplication": "der", "metathesis": "der", "meta": "der",
    "apheretic": "der", "apheresis": "der", "translit": "der", "transliteration": "der",
    "derived": "der", "affixation": "af", "sa-af": "af", "vrd-af": "af",
    # Shortenings.
    "abbr": "clip", "abbrev": "clip", "abbreviation": "clip", "acro": "clip", "acronym": "clip",
    "init": "clip", "sylabbr": "clip", "ellipsis": "clip", "ellip": "clip",
    # "Equivalent to X + Y" is a surface analysis; used only when nothing better exists.
    "afeq": "afeq",
    "semantic loan": "sl", "partial calque": "pcal",
}
AFFIX_RELATIONS = {"af", "compound", "prefix", "suffix", "confix", "blend"}

# {{inh|en|enm|-}}: "from Middle English", with the form written in the prose.
# The lineage stage recovers the form from the prose or skips the step.
PLACEHOLDER = "-"


@dataclass(frozen=True)
class Term:
    lang: str
    term: str
    gloss: str | None = None
    sense_id: str | None = None
    chain: tuple[Step, ...] = ()   # inline ancestry, from <ety:...>

    @property
    def is_placeholder(self) -> bool:
        return self.term == PLACEHOLDER

    @property
    def is_suffix(self) -> bool:
        return self.term.lstrip("*").startswith("-")

    @property
    def is_affix(self) -> bool:
        """Prefix, suffix or bound root ("un-", "-ness", "*sek-"). Reconstructed
        roots end in a hyphen too, so they count as bound here."""
        core = self.term.lstrip("*")
        return core.startswith("-") or core.endswith("-")


@dataclass(frozen=True)
class Step:
    relation: str
    sources: tuple[Term, ...] = ()
    base: int = 0                    # index into sources the spine follows

    @property
    def base_term(self) -> Term | None:
        return self.sources[self.base] if self.sources else None

    @property
    def is_affix(self) -> bool:
        return self.relation in AFFIX_RELATIONS

    @property
    def is_terminal(self) -> bool:
        """'Origin unknown/uncertain' steps end a chain on purpose."""
        return self.relation in ("unknown", "uncertain")


@dataclass
class Parsed:
    chain: list[Step] = field(default_factory=list)
    source: str = "none"             # "ety", "legacy" or "none"


# --------------------------------------------------------------------------
# Base choice for affixed words
# --------------------------------------------------------------------------

def choose_base(relation: str, parts: list[Term]) -> int:
    """Which part the spine follows.

    prefix -> the last part (un- + *happy*); suffix -> the first (*happy* + -ness);
    compound -> the head, i.e. the last free (non-affix) part (break + *fast*);
    blend -> the first part. Interfixes like "-o-" are never the base.
    """
    if not parts:
        return 0
    if relation == "prefix":
        return len(parts) - 1
    if relation == "suffix":
        return 0
    if relation == "blend":
        return 0
    free = [i for i, p in enumerate(parts) if not p.is_affix]
    if free:
        return free[-1]
    # Only bound parts: follow the last root or prefix rather than a suffix
    # (*sek- + *-éyti -> *sek-; a- + chondro- + -plasia -> chondro-).
    non_suffix = [i for i, p in enumerate(parts) if not p.is_suffix]
    return non_suffix[-1] if non_suffix else 0


# --------------------------------------------------------------------------
# Term specs: "la:salārium<t:salt money><ety:der<...>>"
# --------------------------------------------------------------------------

def _split_modifiers(spec: str) -> tuple[str, list[tuple[str, str]]]:
    """Split 'head<k:v><k2:v2>' into ('head', [(k, v), (k2, v2)]), respecting nesting."""
    head_end = spec.find("<")
    if head_end == -1:
        return spec.strip(), []
    head = spec[:head_end].strip()
    mods: list[tuple[str, str]] = []
    i = head_end
    while i < len(spec):
        if spec[i] != "<":
            i += 1
            continue
        depth = 0
        j = i
        while j < len(spec):
            if spec[j] == "<":
                depth += 1
            elif spec[j] == ">":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        inner = spec[i + 1 : j]
        key, _, value = inner.partition(":")
        mods.append((key.strip(), value))
        i = j + 1
    return head, mods


def _split_lang(head: str, default_lang: str, known_langs: set[str]) -> tuple[str, str]:
    """'la:salārium' -> ('la', 'salārium'); 'abortion' -> (default_lang, 'abortion')."""
    prefix, sep, rest = head.partition(":")
    if sep and prefix in known_langs:
        return prefix, rest
    return default_lang, head


def clean_term(term: str) -> str:
    """'robāt, robāte (also robbath)' -> 'robāt': templates sometimes list variants.
    Link anchors go too: 'new#Noun' -> 'new'."""
    return term.split(", ")[0].split(" (")[0].split("#")[0].strip()


def _parse_term(spec: str, default_lang: str, known: set[str]) -> Term | None:
    head, mods = _split_modifiers(spec)
    lang, term = _split_lang(head, default_lang, known)
    term = clean_term(term)
    if term == "-":
        term = PLACEHOLDER
    elif not term or not any(ch.isalpha() for ch in term):
        return None
    gloss = sense = None
    chain: tuple[Step, ...] = ()
    for key, value in mods:
        if key in ("t", "gloss") and not gloss:
            gloss = value.strip() or None
        elif key == "id":
            sense = value.strip() or None
        elif key == "ety":
            chain = tuple(_parse_inline_ety(value, lang, known))
    return Term(lang, term.strip(), gloss, sense, chain)


def _parse_inline_ety(value: str, lang: str, known: set[str]) -> list[Step]:
    """'der<fro:doble>' or 'from<-men>' -> the nested chain for one term."""
    # Break into keyword + bracketed specs: kw<spec><spec>,kw2<spec>
    groups: list[tuple[str, list[str]]] = []
    i = 0
    while i < len(value):
        j = i
        while j < len(value) and value[j] not in "<":
            j += 1
        keyword = value[i:j].strip(" ,;")
        specs: list[str] = []
        while j < len(value) and value[j] == "<":
            depth = 0
            k = j
            while k < len(value):
                if value[k] == "<":
                    depth += 1
                elif value[k] == ">":
                    depth -= 1
                    if depth == 0:
                        break
                k += 1
            specs.append(value[j + 1 : k])
            j = k + 1
        if keyword or specs:
            groups.append((keyword.lstrip(":"), specs))
        if j == i:
            break
        i = j
    return _groups_to_chain([(kw, [_parse_term(s, lang, known) for s in specs]) for kw, specs in groups])


def _groups_to_chain(groups: list[tuple[str, list[Term | None]]]) -> list[Step]:
    """Turn keyword groups into a chain: the first meaningful group is this entry's
    step; the chain then continues through that step's base term's inline ancestry.
    An "equivalent to" analysis (:afeq) is used only if nothing else is given."""
    fallback: list[Step] = []
    for keyword, terms in groups:
        relation = ETY_KEYWORDS.get(keyword.split("<")[0].strip())
        if relation is None:
            continue
        parts = [t for t in terms if t is not None]
        if relation in AFFIX_RELATIONS or relation == "afeq":
            parts = [t for t in parts if not t.is_placeholder]
            if len(parts) == 1 and parts[0].is_affix:
                continue  # a lone affix: the base was a dropped mention
        if relation in ("unknown", "uncertain"):
            return fallback or [Step(relation)]
        if not parts:
            continue
        if relation == "afeq":
            if not fallback:
                fallback = [Step("af", tuple(parts), choose_base("af", parts))]
            continue
        base = choose_base(relation, parts) if relation in AFFIX_RELATIONS else 0
        step = Step(relation, tuple(parts), base)
        return [step, *parts[base].chain]
    return fallback


def parse_ety(args: dict[str, str], known: set[str]) -> list[Step]:
    lang = args.get("1", "")
    items = []
    n = 2
    while str(n) in args:
        items.append(args[str(n)])
        n += 1
    groups: list[tuple[str, list[Term | None]]] = []
    for item in items:
        item = item.strip()
        if item.startswith(":"):
            keyword, _ = _split_modifiers(item[1:])
            groups.append((keyword, []))
        else:
            if not groups:
                groups.append(("from", []))
            groups[-1][1].append(_parse_term(item, lang, known))
    return _groups_to_chain(groups)


# --------------------------------------------------------------------------
# Legacy templates
# --------------------------------------------------------------------------

def _legacy_affix(name: str, args: dict[str, str], known: set[str]) -> Step | None:
    relation = AFFIX_TEMPLATES[name]
    lang = args.get("1", "")
    raw: list[tuple[int, str]] = []
    n = 2
    while str(n) in args or str(n + 1) in args:
        if str(n) in args:
            raw.append((n - 1, args[str(n)]))
        n += 1
    parts: list[Term] = []
    for idx, (i, value) in enumerate(raw):
        if not value.strip():
            continue
        # {{prefix|en|un|happy}} writes affixes without their hyphen.
        if relation == "prefix" and idx < len(raw) - 1 and not value.endswith("-"):
            value = value + "-"
        if relation == "suffix" and idx > 0 and not value.startswith("-"):
            value = "-" + value
        if relation == "confix" and idx == 0 and not value.endswith("-"):
            value = value + "-"
        if relation == "confix" and idx == len(raw) - 1 and idx > 0 and not value.startswith("-"):
            value = "-" + value
        part_lang = args.get(f"lang{i}", lang)
        t = _parse_term(value, part_lang, known)
        if t is None or t.is_placeholder:
            continue
        gloss = args.get(f"t{i}") or args.get(f"gloss{i}") or t.gloss
        sense = args.get(f"id{i}") or t.sense_id
        parts.append(Term(t.lang, t.term, gloss or None, sense, t.chain))
    # A lone prefix or suffix ({{af|la|con-}}: the base was a plain mention,
    # which wiktextract drops) says nothing about the word's base; ignore it.
    if not parts or (len(parts) == 1 and parts[0].is_affix):
        return None
    return Step(relation, tuple(parts), choose_base(relation, parts))


def _legacy_relation(name: str, args: dict[str, str]) -> Step | None:
    src_lang = args.get("2", "").strip()
    # An empty term with display text ({{der|en|la-vul||*salāta}}) is an unlinked
    # form; it still names the step.
    term = args.get("3", "").strip() or args.get("4", "").strip()
    if not src_lang or not term:
        return None
    if term == "-":
        return Step(RELATIONS[name], (Term(src_lang, PLACEHOLDER, args.get("t") or None),))
    gloss = args.get("5") or args.get("t") or args.get("gloss") or None
    head, _mods = _split_modifiers(term)
    head = clean_term(head)
    if not head or not any(ch.isalpha() for ch in head):
        return None
    return Step(RELATIONS[name], (Term(src_lang, head, gloss, args.get("id") or None),))


def parse_legacy(entry_lang: str, templates: list[tuple[str, dict]], known: set[str],
                 home: set[str] = frozenset(), siblings=None) -> list[Step]:
    """Read one-step templates in prose order as a chain.

    `home` is the entry language's own ancestry (English: enm, ang, …). Prose that
    leaves it ("from Medieval Latin …") and later returns to it ("… Middle English …")
    is listing alternatives, not a chain, so reading stops there.

    `siblings(a, b)` can say two consecutive steps are parts or alternatives
    ("Old English lang + Old Norse dalr") rather than a chain.
    """
    chain: list[Step] = []
    seen_langs = [entry_lang]
    home = set(home) | {entry_lang}
    left_home = False
    for name, args in templates:
        step: Step | None = None
        if name in AFFIX_TEMPLATES:
            # An affix template describes the entry itself (first step) or the form
            # the chain has just reached, when written in that form's language.
            last_lang = chain[-1].base_term.lang if chain and chain[-1].sources else entry_lang
            if args.get("1", entry_lang) != last_lang:
                # About some other form in the prose: the chain ends here.
                break
            step = _legacy_affix(name, args, known)
            if step is None:
                continue  # an incomplete analysis ({{af|en|-ure}}): read on
            chain.append(step)
            # The base's own entry continues the lineage; later templates in the
            # prose usually explain the other parts.
            break
        if args.get("1", entry_lang) != entry_lang:
            continue
        if name in RELATIONS:
            step = _legacy_relation(name, args)
            if step is None:
                # "from Latin" with no term: the chain can't continue past here.
                break
            lang = step.sources[0].lang
            # Returning to a language we already passed (other than staying in the
            # same one) means the prose has moved on to a side remark.
            if lang in seen_langs[:-1] or (lang == entry_lang and not chain):
                break
            if lang in home and left_home:
                break
            if siblings and chain and chain[-1].sources and siblings(chain[-1], step):
                break
            left_home = left_home or lang not in home
            seen_langs.append(lang)
        elif name in SINGLE_SOURCE:
            src = args.get("2", "").strip()
            if src:
                step = Step(SINGLE_SOURCE[name], (Term(entry_lang, _split_modifiers(src)[0]),))
                chain.append(step)
            break
        elif name in UNKNOWN:
            if not chain:
                chain.append(Step(UNKNOWN[name]))
            break
        if step is not None:
            chain.append(step)
    return chain


def parse_entry(entry_lang: str, templates: list[tuple[str, dict]], known: set[str],
                home: set[str] = frozenset(), siblings=None) -> Parsed:
    """Pick the richer of the entry's {{ety}}/{{etymon}} chain and its legacy chain."""
    ety: list[Step] = []
    for name, args in templates:
        if name in ("ety", "etymon") and args.get("1", entry_lang) == entry_lang:
            ety = parse_ety(args, known)
            if ety:
                break
    legacy = parse_legacy(entry_lang, templates, known, home, siblings)
    if ety and (not legacy or len(ety) >= len(legacy)):
        return Parsed(ety, "ety")
    if legacy:
        return Parsed(legacy, "legacy")
    return Parsed([], "none")


def affix_analysis(entry_lang: str, templates: list[tuple[str, dict]], known: set[str]) -> Step | None:
    """The entry's own "un- + happy" analysis, wherever it appears in the prose:
    a legacy affix template or an {{ety}} `:af`/`:afeq` group in the entry's
    language. Used when the prose chain dead-ends."""
    for name, args in templates:
        if args.get("1", entry_lang) != entry_lang:
            continue
        if name in AFFIX_TEMPLATES:
            step = _legacy_affix(name, args, known)
            if step is not None and len(step.sources) > 1:
                return step
        if name in ("ety", "etymon"):
            groups: list[tuple[str, list[Term | None]]] = []
            n = 2
            while str(n) in args:
                item = args[str(n)].strip()
                if item.startswith(":"):
                    groups.append((_split_modifiers(item[1:])[0], []))
                elif groups:
                    groups[-1][1].append(_parse_term(item, entry_lang, known))
                n += 1
            for keyword, terms in groups:
                if ETY_KEYWORDS.get(keyword) in ("af", "afeq", "compound"):
                    parts = [t for t in terms if t is not None and not t.is_placeholder]
                    if len(parts) > 1:
                        return Step("af", tuple(parts), choose_base("af", parts))
    return None
