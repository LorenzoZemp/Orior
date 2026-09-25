"""Stage 5: hand-written fixes from overrides/*.toml.

Each [[word]] table names an English headword and can replace its definition
and/or its lineage. A lineage lists ancestors nearest first; each step is linked
at the highest priority, and the last step then continues with its own entry's
etymology unless `stop = true`.

    [[word]]
    word = "quarantine"
    lineage = [
      { lang = "it", form = "quarantina", gloss = "about forty (days)" },
      { lang = "la", form = "quadrāgintā", gloss = "forty" },
    ]

Ancestor glosses can be corrected with [[term]] tables: { lang, form, gloss }.
"""

from __future__ import annotations

import tomllib
from dataclasses import dataclass, field
from pathlib import Path

from .paths import OVERRIDES
from .templates import Step, Term

OVERRIDE = 9  # beats every automatic priority in lineage.py


@dataclass
class WordOverride:
    word: str
    etym: int = 1
    definition: str | None = None
    lineage: list[Term] = field(default_factory=list)
    stop: bool = False
    note: str | None = None


@dataclass
class TermOverride:
    lang: str
    form: str
    gloss: str


def load(folder: Path = OVERRIDES) -> tuple[list[WordOverride], list[TermOverride]]:
    words: list[WordOverride] = []
    terms: list[TermOverride] = []
    for path in sorted(folder.glob("*.toml")):
        data = tomllib.loads(path.read_text())
        for w in data.get("word", []):
            words.append(WordOverride(
                word=w["word"], etym=w.get("etym", 1), definition=w.get("definition"),
                lineage=[Term(s["lang"], s["form"], s.get("gloss")) for s in w.get("lineage", [])],
                stop=w.get("stop", False), note=w.get("note"),
            ))
        for t in data.get("term", []):
            terms.append(TermOverride(t["lang"], t["form"], t["gloss"]))
    return words, terms


def apply(builder, words: list[WordOverride], terms: list[TermOverride]) -> list[str]:
    """Apply overrides to a lineage.Builder after its first run. Returns problems."""
    problems: list[str] = []
    graph = builder.graph
    for w in words:
        nid = builder.by_group.get(("en", w.word, w.etym))
        if nid is None:
            problems.append(f"override: no headword {w.word}#{w.etym}")
            continue
        node = graph.nodes[nid]
        if w.definition:
            node.definition = w.definition
        if w.lineage:
            prev = nid
            for term in w.lineage:
                part = builder.node_for_term(term)
                graph.parents.pop(prev, None)
                if not builder.set_parent(prev, Step("der", (term,)), [part], OVERRIDE):
                    problems.append(f"override: {w.word}: could not link {term.lang}:{term.form}")
                    break
                if term.gloss:
                    graph.nodes[part].template_gloss = term.gloss
                prev = part
            if w.stop:
                graph.parents.pop(prev, None)
    for t in terms:
        nid = builder.node_for_term(Term(t.lang, t.form))
        graph.nodes[nid].template_gloss = t.gloss
    # Newly named ancestors still need their own etymologies followed.
    builder.run([])
    return problems
