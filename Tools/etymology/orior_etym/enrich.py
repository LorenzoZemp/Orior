"""Stage 4: derive the fields the app reads directly.

- gloss: a template's contextual gloss ("salt money") beats the entry's first sense;
  English words keep their own definition instead (the app shortens it as needed).
- origin: the oldest *attested* ancestor on the spine, before the word was split
  into parts or reached a reconstruction. The app renders it as the one-line
  origin in lists: salt -> "from Old English sealt", muscle -> "from Latin mūsculus".
- homonym order: among English entries with the same spelling, the one with the
  most current senses comes first (robot the machine before robot the serfdom).
"""

from __future__ import annotations

from collections import defaultdict

from .lineage import N_HEADWORD, N_RECONSTRUCTED, Graph

AFFIX_RELATIONS = {"af", "compound", "prefix", "suffix", "confix", "blend"}


def gloss(node) -> str | None:
    if node.lang == "en" and node.group:
        return None  # English words carry `definition`; see module docstring.
    return node.template_gloss or node.entry_gloss


def origin(graph: Graph, node_id: int) -> int | None:
    """Oldest attested non-English ancestor before an affix split or reconstruction."""
    candidate = None
    cur = node_id
    seen = {cur}
    while (p := graph.parents.get(cur)) is not None:
        if p.relation in AFFIX_RELATIONS:
            break
        nxt = p.base_id
        if nxt in seen:
            break
        seen.add(nxt)
        node = graph.nodes[nxt]
        if node.flags & N_RECONSTRUCTED:
            break
        if node.lang != "en":
            candidate = nxt
        cur = nxt
    return candidate


def homonym_order(graph: Graph) -> dict[int, int]:
    """1-based display order for English headwords sharing a spelling."""
    by_word: dict[str, list] = defaultdict(list)
    for n in graph.nodes:
        if n.flags & N_HEADWORD:
            by_word[n.group[1]].append(n)
    order = {}
    for nodes in by_word.values():
        nodes.sort(key=lambda n: (-n.senses, n.etym))
        for i, n in enumerate(nodes, 1):
            order[n.id] = i
    return order
