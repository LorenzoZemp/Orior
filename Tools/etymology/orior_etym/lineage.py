"""Stage 3: build the lineage graph shared by every English word.

Every word or ancestor is a *node*. Each node gets at most one *base parent* (the
next step of its spine) plus optional side parts (the "un-" in unhappy). Nodes are
shared, so "salary" and "salad" meet at Latin *sāl*, which is what lets the app
find satellites by walking down from any ancestor.

Where a node's parent comes from, strongest first:
  1. an English entry's own prose chain, for nodes still in English's own line
     (English, Middle English, Old English): English etymologies are the
     best-curated on Wiktionary, and those ancestor pages are often thin (ENGLISH);
  2. a non-English node's own dictionary entry (OWN);
  3. the English prose beyond that line ("… from Latin mūs") (ENGLISH_DEEP);
  4. the later steps of an ancestor's prose chain (IMPLIED).
English words are processed most-frequent first, so common words win when two
descendants disagree about a shared ancestor.

Unresolvable terms stay as leaf nodes built from the template ("Latin salārium")
and the spine simply ends there; {{unk}}/{{unc}} mark a node "Origin uncertain".
Run: uv run python -m orior_etym.lineage
"""

from __future__ import annotations

import re
import sqlite3
import sys
import time
from collections import deque
from dataclasses import dataclass, field

import orjson
from wordfreq import zipf_frequency

from . import languages as languages_mod
from . import overrides
from .paths import GRAPH_DB, STAGE_DB
from .stage import (
    F_ALT_OF,
    F_FORM_OF,
    F_MULTIWORD,
    F_OFFENSIVE,
    F_PERSON_NAME,
    F_PROPER,
)
from .templates import Step, Term, affix_analysis, parse_entry
from .text import fold, one_line, page_form, strip_breves

ENGLISH, OWN, ENGLISH_DEEP, IMPLIED = 4, 3, 2, 1

# Relation codes stored in the app database (`links.relation`).
RELATION_CODES = {
    "inh": 1, "bor": 2, "lbor": 3, "slbor": 4, "obor": 5, "ubor": 6, "der": 7, "uder": 8,
    "calque": 9, "pcal": 10, "sl": 11, "psm": 12, "af": 13, "compound": 14, "prefix": 15,
    "suffix": 16, "confix": 17, "blend": 18, "clip": 19, "bf": 20, "alt": 21,
}

# Node flags (the app's `terms.flags`).
N_OFFENSIVE = 1
N_PROPER = 2
N_RECONSTRUCTED = 4
N_UNCERTAIN = 8        # etymology says unknown/uncertain
N_HEADWORD = 16        # an English lemma the app offers in search and lookup


@dataclass
class Node:
    id: int
    lang: str                      # display language code (may be etymology-only, e.g. xno)
    form: str                      # display form: "salārium", "*sḗh₂l"
    group: tuple | None            # (entry_lang, word, etym) when backed by a dictionary entry
    pos: str | None = None
    entry_gloss: str | None = None
    template_gloss: str | None = None
    definition: str | None = None
    etym: int = 1
    flags: int = 0
    frequency: float = 0.0
    senses: int = 0                # current (not obsolete/rare) senses, to rank homonyms


@dataclass
class Parent:
    priority: int
    relation: str
    parts: list[int]
    base: int

    @property
    def base_id(self) -> int:
        return self.parts[self.base]


@dataclass
class Graph:
    nodes: list[Node] = field(default_factory=list)
    parents: dict[int, Parent] = field(default_factory=dict)

    def spine(self, node_id: int, limit: int = 30) -> list[int]:
        out = [node_id]
        seen = {node_id}
        while (p := self.parents.get(out[-1])) and len(out) < limit:
            if p.base_id in seen:
                break
            out.append(p.base_id)
            seen.add(p.base_id)
        return out


class Builder:
    def __init__(self, stage: sqlite3.Connection, langs: dict[str, dict]):
        self.db = stage
        self.langs = langs
        self.known = set(langs)
        self.graph = Graph()
        self.by_group: dict[tuple, int] = {}
        self.by_leaf: dict[tuple, int] = {}
        self.resolve_cache: dict[tuple, tuple | None] = {}
        self.processed: set[int] = set()
        self.queue: deque[int] = deque()
        self.en_home = {"en"} | set(langs.get("en", {}).get("ancestors", ()))

    # ---------------------------------------------------------------- lookup

    def entry_lang(self, code: str) -> str:
        return self.langs.get(code, {}).get("parent", code)

    def is_reconstructed_lang(self, code: str) -> bool:
        return bool(self.langs.get(code, {}).get("reconstructed"))

    def resolve(self, term: Term, hint: str | None = None) -> tuple | None:
        """Find the dictionary entry group (lang, word, etym) a template term links to.

        `hint` is the English headword whose prose named this term. When a page has
        several etymologies (Middle English "muscle": mussel / muscle), the one whose
        gloss mentions the headword wins.
        """
        key = (term.lang, term.term, term.sense_id, hint)
        if key in self.resolve_cache:
            return self.resolve_cache[key]
        lang = self.entry_lang(term.lang)
        bare = term.term.lstrip("*")
        want_recon = term.term.startswith("*") or self.is_reconstructed_lang(lang)
        rows = self.db.execute(
            "SELECT word, etym, recon, ety_id, templates IS NOT NULL, flags, gloss FROM entries WHERE lang=? AND fold=?",
            (lang, fold(bare)),
        ).fetchall()
        best = None
        if rows:
            target = page_form(bare)
            def score(r):
                word, etym, recon, ety_id, has_t, flags, gloss = r
                return (
                    bool(term.sense_id) and ety_id == term.sense_id,
                    # "quarentena" must not land on the place name "Quarentena".
                    word[:1].isupper() == bare[:1].isupper(),
                    word == bare or word == target,
                    word.casefold() == target.casefold(),
                    bool(hint) and re.search(rf"\b{re.escape(hint)}\b", fold(gloss or "")) is not None,
                    bool(recon) == want_recon,
                    not flags & (F_FORM_OF | F_PERSON_NAME),
                    bool(has_t),
                    -etym,
                )
            top = max(rows, key=score)
            s = score(top)
            # Accept a looser (fold-only) match only when it's unambiguous.
            if s[1] and (s[2] or s[3] or len({(r[0], r[1]) for r in rows}) == 1):
                best = (lang, top[0], top[1])
        self.resolve_cache[key] = best
        return best

    def prose(self, group: tuple) -> str | None:
        row = self.db.execute(
            "SELECT etext FROM entries WHERE lang=? AND word=? AND etym=? AND etext IS NOT NULL LIMIT 1", group
        ).fetchone()
        return row[0] if row else None

    def group_rows(self, group: tuple) -> list[tuple]:
        return self.db.execute(
            "SELECT n_senses, pos, canonical, recon, gloss, flags, alt_target, templates FROM entries "
            "WHERE lang=? AND word=? AND etym=? ORDER BY id",
            group,
        ).fetchall()

    # ---------------------------------------------------------------- nodes

    def _new(self, node: Node) -> int:
        self.graph.nodes.append(node)
        self.queue.append(node.id)
        return node.id

    def node_for_group(self, group: tuple, display_lang: str | None = None) -> int:
        if (nid := self.by_group.get(group)) is not None:
            return nid
        lang, word, etym = group
        rows = self.group_rows(group)
        pos = canonical = gloss = None
        recon = 0
        flags = 0
        senses = 0
        for r_senses, r_pos, r_canon, r_recon, r_gloss, r_flags, _, _ in rows:
            senses += r_senses
            pos = pos or r_pos
            canonical = canonical or r_canon
            gloss = gloss or r_gloss
            recon = recon or r_recon
            flags |= r_flags & F_OFFENSIVE
            if r_flags & F_PROPER and pos == r_pos:
                flags |= N_PROPER
        # wiktextract's "canonical" form is sometimes a whole head line
        # ("compaignon oblique singular or …"); trust it only if it's the same word.
        if canonical and fold(canonical) != fold(word):
            canonical = None
        form = canonical or word
        if lang == "grc":
            form = strip_breves(form)
        if recon or self.is_reconstructed_lang(lang):
            form = "*" + form.lstrip("*")
            flags |= N_RECONSTRUCTED
        node = Node(len(self.graph.nodes), display_lang or lang, form, group, pos,
                    one_line(gloss), etym=etym, flags=flags, senses=senses)
        if lang == "en":
            node.definition = one_line(gloss, limit=120)
        self.by_group[group] = node.id
        return self._new(node)

    def node_for_term(self, term: Term, hint: str | None = None) -> int:
        group = self.resolve(term, hint)
        if group is not None:
            nid = self.node_for_group(group, display_lang=term.lang)
        else:
            key = (term.lang, fold(term.term), term.term.startswith("*"))
            nid = self.by_leaf.get(key)
            if nid is None:
                flags = N_RECONSTRUCTED if term.term.startswith("*") or self.is_reconstructed_lang(term.lang) else 0
                form = term.term
                if flags & N_RECONSTRUCTED and not form.startswith("*"):
                    form = "*" + form
                nid = self._new(Node(len(self.graph.nodes), term.lang, form, None, etym=0, flags=flags))
                self.by_leaf[key] = nid
        node = self.graph.nodes[nid]
        # English words keep their own definition; other languages prefer the
        # contextual gloss a template gives ("salt money").
        if term.gloss and not node.template_gloss and not (node.group and node.group[0] == "en"):
            node.template_gloss = one_line(term.gloss)
        # Templates often carry the macron form when the entry has no canonical form.
        if node.group and node.form.lstrip("*") == node.group[1] and term.term.lstrip("*") != node.group[1] \
                and page_form(term.term) == node.group[1]:
            form = term.term.lstrip("*")
            if node.group[0] == "grc":
                form = strip_breves(form)
            node.form = ("*" if node.flags & N_RECONSTRUCTED else "") + form
        return nid

    # ---------------------------------------------------------------- parents

    def _creates_cycle(self, child: int, parent: int) -> bool:
        cur, steps = parent, 0
        while cur is not None and steps < 60:
            if cur == child:
                return True
            p = self.graph.parents.get(cur)
            cur = p.base_id if p else None
            steps += 1
        return False

    def set_parent(self, child: int, step: Step, parts: list[int], priority: int) -> bool:
        existing = self.graph.parents.get(child)
        if existing and existing.priority >= priority:
            return False
        base_id = parts[step.base]
        if base_id == child or self._creates_cycle(child, base_id):
            return False
        # A proto-language form can't *inherit* from an attested word, and only a
        # trusted source may say it was borrowed from one (Proto-West Germanic
        # *skōlu from Latin schola). Vulgar Latin isn't a proto-language, so
        # *salsa from Latin salsus is fine.
        nodes = self.graph.nodes
        child_proto = self.is_reconstructed_lang(nodes[child].lang)
        if child_proto and not nodes[base_id].flags & N_RECONSTRUCTED \
                and (step.relation == "inh" or priority < OWN):
            return False
        # Root-to-root links inside one proto-language (*sek- -> *sem-) are only
        # believable when the root's own entry says so.
        if priority < OWN and child_proto and nodes[child].lang == nodes[base_id].lang:
            return False
        # Side parts pointing back at the child would loop too; drop them.
        clean = [p for p in parts if p != child]
        base = clean.index(base_id)
        self.graph.parents[child] = Parent(priority, step.relation, clean, base)
        return True

    def recover_form(self, term: Term, prose: str | None) -> Term | None:
        """Find the form a placeholder step names in the etymology prose
        ("From Anglo-Norman several, …"), accepted only if that language really
        has an entry for it."""
        name = self.langs.get(term.lang, {}).get("name")
        if not prose or not name:
            return None
        for m in re.finditer(rf"(?<![\w-]){re.escape(name)} (\*?[^\s,.;:()“”\"]+)", prose):
            candidate = Term(term.lang, m.group(1), term.gloss)
            if self.resolve(candidate) is not None:
                return candidate
        return None

    def apply_chain(self, start: int, chain: list[Step], priority: int, prose: str | None = None) -> None:
        english = priority == ENGLISH
        hint = fold(self.graph.nodes[start].group[1]) if english else None
        prev, pri = start, priority
        for step in chain:
            if step.is_terminal:
                if prev not in self.graph.parents:
                    self.graph.nodes[prev].flags |= N_UNCERTAIN
                break
            if step.base_term.is_placeholder:
                recovered = self.recover_form(step.base_term, prose)
                if recovered is None:
                    continue  # "from Middle English" with no usable form: skip the step
                step = Step(step.relation, (recovered,))
            parts = [self.node_for_term(t, hint) for t in step.sources]
            if not self.set_parent(prev, step, parts, pri):
                # That form already has a stronger parent; stop following this prose.
                break
            prev = parts[step.base]
            if english:
                pri = ENGLISH if self.graph.nodes[prev].lang in self.en_home else ENGLISH_DEEP
            else:
                pri = IMPLIED

    def sibling_check(self, prose: str | None):
        """Build a test for parse_legacy: are two consecutive templates parts,
        alternatives or variant spellings rather than a chain?

        In the prose, a chain step is introduced by a lineage word ("from Anglo-Norman
        salarie", "borrowed from", "<"). Two steps joined by "+", "and", "or",
        "compare", "influenced by" (Old English rōse, "influenced by" Old French
        rose) or, within one language, just a comma ("happy, happyn") are siblings.
        """
        if not prose:
            return None

        def mention(step: Step, start: int = 0, same_language: bool = False) -> tuple[int, int] | None:
            t = step.base_term
            name = self.langs.get(t.lang, {}).get("name")
            if not name or t.is_placeholder:
                return None
            i = prose.find(f"{name} {t.term}", start)
            if i != -1:
                return i, i + len(name) + 1 + len(t.term)
            # A second spelling in the same language usually drops the language
            # name: "Middle English happy, happyn".
            if same_language:
                m = re.compile(rf"(?<!\w){re.escape(t.term)}(?!\w)").search(prose, start)
                if m:
                    return m.start(), m.end()
            return None

        def siblings(a: Step, b: Step) -> bool:
            ma = mention(a)
            same = a.base_term.lang == b.base_term.lang
            mb = mention(b, ma[1], same) if ma else None
            if not ma or not mb:
                return False
            between = prose[ma[1]:mb[0]]
            if re.search(r"\+|\band\b|\bor\b|\bcompare\b|\bcognate|influenc", between, re.IGNORECASE):
                return True
            # Within one language, a bare comma lists spellings ("happy, happyn");
            # across languages it's still a chain ("Middle English waken, Old
            # English wacan").
            return same and re.search(r"\bfrom\b|\bvia\b|\bof\b|borrow|deriv|inherit|ultimately|<|\bthrough\b",
                                      between, re.IGNORECASE) is None

        return siblings

    @staticmethod
    def without_tree(prose: str | None) -> str | None:
        """wiktextract prefixes the prose with Wiktionary's "Etymology tree", one
        short ancestor per line ("Proto-West Germanic *smanþī"). Searching it would
        find forms out of prose order, so start at the first real sentence line."""
        if not prose or not prose.startswith(("Etymology tree", "PIE word")):
            return prose
        lines = prose.split("\n")
        for i, line in enumerate(lines):
            if len(line.split()) >= 6:
                return "\n".join(lines[i:])
        return None

    def own_chain(self, node: Node, prose: str | None = None) -> list[Step]:
        lang, word, _etym = node.group
        rows = self.group_rows(node.group)
        for *_, flags, alt_target, templates in rows:
            if templates:
                home = set(self.langs.get(lang, {}).get("ancestors", ()))
                parsed = parse_entry(lang, [tuple(t) for t in orjson.loads(templates)], self.known, home,
                                     self.sibling_check(prose))
                if parsed.chain:
                    return parsed.chain
        # Alternative spellings ("judgement") lean on the main entry's lineage.
        for *_, flags, alt_target, templates in rows:
            if alt_target and flags & (F_ALT_OF | F_FORM_OF) and alt_target != word:
                return [Step("alt", (Term(lang, alt_target),))]
        return []

    DEAD_END_LANGS = frozenset({"en", "en-ear", "enm", "ang"})

    def relink_dead_ends(self, seeds: list[tuple]) -> int:
        """English words whose spine stops inside English's own line ("unhappy" →
        Middle English "unhappy", a page with no etymology) follow their entry's
        affix analysis instead ("equivalent to un- + happy"), which leads on
        through "happy". Returns how many words were relinked."""
        relinked = 0
        for group in seeds:
            nid = self.by_group[group]
            spine = self.graph.spine(nid)
            last = self.graph.nodes[spine[-1]]
            if last.lang not in self.DEAD_END_LANGS or last.flags & N_UNCERTAIN:
                continue
            current = self.graph.parents.get(nid)
            if current is not None and current.priority > ENGLISH:
                continue  # a hand override
            analysis = self.affix_analysis(self.graph.nodes[nid])
            if analysis is None:
                continue
            parts = [self.node_for_term(t) for t in analysis.sources]
            if parts[analysis.base] in spine:
                continue
            self.graph.parents.pop(nid, None)
            if self.set_parent(nid, analysis, parts, ENGLISH):
                relinked += 1
            elif current is not None:
                self.graph.parents[nid] = current
        self.run([])
        return relinked

    def affix_analysis(self, node: Node) -> Step | None:
        lang = node.group[0]
        for *_, templates in self.group_rows(node.group):
            if templates:
                step = affix_analysis(lang, [tuple(t) for t in orjson.loads(templates)], self.known)
                if step is not None:
                    return step
        return None

    def run(self, seeds: list[tuple]) -> Graph:
        for group in seeds:
            self.node_for_group(group)
        start = time.time()
        while self.queue:
            nid = self.queue.popleft()
            if nid in self.processed:
                continue
            self.processed.add(nid)
            node = self.graph.nodes[nid]
            if node.group:
                english = node.group[0] == "en"
                prose = self.without_tree(self.prose(node.group)) if english else None
                self.apply_chain(nid, self.own_chain(node, prose), ENGLISH if english else OWN, prose)
            if len(self.processed) % 100_000 == 0:
                print(f"  {len(self.processed):,} processed, {len(self.graph.nodes):,} nodes, "
                      f"{time.time()-start:.0f}s", file=sys.stderr, flush=True)
        return self.graph


_CLEAN_WORD = re.compile(r"[A-Za-z][a-z]*(?:'[a-z]+)?")


def word_frequency(word: str, lowercase_words: set[str]) -> float:
    """wordfreq's Zipf value, but only for plain words. wordfreq splits "to-do" and
    "they/them" into common tokens and ignores case, which would rank "to-" and
    "Good" (a surname) among the most common English words."""
    if not _CLEAN_WORD.fullmatch(word):
        return 0.0
    if not word.islower() and word.lower() in lowercase_words:
        return 0.0
    return zipf_frequency(word, "en")


def english_seeds(stage: sqlite3.Connection) -> list[tuple[tuple, float]]:
    """English lemma groups the app offers: single words with an etymology (or an
    alternative-spelling target), excluding personal names and pure inflections."""
    groups: dict[tuple, int] = {}
    for word, etym, flags, has_ety, alt in stage.execute(
        "SELECT word, etym, flags, templates IS NOT NULL OR length(etext) > 0, alt_target FROM entries WHERE lang='en' ORDER BY id"
    ):
        g = ("en", word, etym)
        keep = not flags & (F_MULTIWORD | F_PERSON_NAME) and (
            (has_ety and not flags & F_FORM_OF) or (flags & F_ALT_OF and alt)
        )
        if keep:
            groups.setdefault(g, 0)
    lower = {g[1] for g in groups if g[1].islower()}
    seeds = [(g, word_frequency(g[1], lower)) for g in groups]
    seeds.sort(key=lambda s: -s[1])
    return seeds


def build(stage_path=STAGE_DB) -> tuple[Graph, set[int]]:
    stage = sqlite3.connect(stage_path)
    langs = languages_mod.load()
    seeds = english_seeds(stage)
    print(f"english seeds: {len(seeds):,}", file=sys.stderr)
    builder = Builder(stage, langs)
    graph = builder.run([g for g, _ in seeds])
    relinked = builder.relink_dead_ends([g for g, _ in seeds])
    print(f"relinked {relinked:,} dead-end words to their affix analysis", file=sys.stderr)
    words, terms = overrides.load()
    for problem in overrides.apply(builder, words, terms):
        print(problem, file=sys.stderr)
    print(f"overrides: {len(words)} words, {len(terms)} terms", file=sys.stderr)
    freq = dict(seeds)
    headwords = set()
    for g, f in freq.items():
        nid = builder.by_group[g]
        graph.nodes[nid].flags |= N_HEADWORD
        headwords.add(nid)
    lower = {g[1] for g in freq if g[1].islower()}
    for node in graph.nodes:
        if node.lang == "en":
            node.frequency = freq[node.group] if node.group in freq else word_frequency(node.form, lower)
    return graph, headwords


def save(graph: Graph, path=GRAPH_DB) -> None:
    """Persist the graph so enrich/build/report can run without re-walking."""
    import os
    if os.path.exists(path):
        os.remove(path)
    db = sqlite3.connect(path)
    db.executescript("""
        CREATE TABLE nodes(id INTEGER PRIMARY KEY, lang TEXT, form TEXT, entry_lang TEXT, word TEXT,
          etym INTEGER, pos TEXT, entry_gloss TEXT, template_gloss TEXT, definition TEXT,
          flags INTEGER, frequency REAL, senses INTEGER);
        CREATE TABLE parents(child INTEGER PRIMARY KEY, priority INTEGER, relation TEXT, base INTEGER, parts TEXT);
    """)
    db.executemany("INSERT INTO nodes VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)", (
        (n.id, n.lang, n.form, n.group[0] if n.group else None, n.group[1] if n.group else None,
         n.etym, n.pos, n.entry_gloss, n.template_gloss, n.definition, n.flags, n.frequency, n.senses)
        for n in graph.nodes))
    db.executemany("INSERT INTO parents VALUES (?,?,?,?,?)", (
        (c, p.priority, p.relation, p.base, orjson.dumps(p.parts).decode())
        for c, p in graph.parents.items()))
    db.commit()
    db.close()


def load(path=GRAPH_DB) -> Graph:
    db = sqlite3.connect(path)
    g = Graph()
    for row in db.execute("SELECT * FROM nodes ORDER BY id"):
        nid, lang, form, elang, word, etym, pos, eg, tg, dfn, flags, freq, senses = row
        g.nodes.append(Node(nid, lang, form, (elang, word, etym) if elang else None, pos, eg, tg, dfn,
                            etym, flags, freq or 0.0, senses or 0))
    for child, pri, rel, base, parts in db.execute("SELECT * FROM parents"):
        g.parents[child] = Parent(pri, rel, orjson.loads(parts), base)
    return g


def main() -> None:
    start = time.time()
    graph, headwords = build()
    save(graph)
    print(f"graph: {len(graph.nodes):,} nodes, {len(graph.parents):,} with parents, "
          f"{len(headwords):,} headwords in {time.time()-start:.0f}s -> {GRAPH_DB}")


if __name__ == "__main__":
    main()
