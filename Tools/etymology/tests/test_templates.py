"""Template parsing: the shapes below are copied from real wiktextract output."""

from orior_etym.templates import Term, choose_base, parse_entry, parse_ety, parse_legacy

KNOWN = {"en", "enm", "ang", "xno", "fro", "la", "la-lat", "grc", "fr", "itc-pro", "ine-pro",
         "gem-pro", "gmw-pro", "es", "it", "cs"}


def forms(chain):
    return [(s.relation, s.base_term.lang, s.base_term.term) if s.sources else (s.relation,) for s in chain]


def test_legacy_chain_follows_prose_order():
    templates = [
        ("inh", {"1": "en", "2": "enm", "3": "salarie"}),
        ("der", {"1": "en", "2": "xno", "3": "salarie"}),
        ("der", {"1": "en", "2": "la", "3": "salārium", "t": "salt money"}),
        ("root", {"1": "en", "2": "ine-pro", "3": "*seh₂l-"}),
    ]
    chain = parse_legacy("en", templates, KNOWN)
    assert forms(chain) == [("inh", "enm", "salarie"), ("der", "xno", "salarie"), ("der", "la", "salārium")]
    assert chain[-1].base_term.gloss == "salt money"


def test_legacy_chain_stops_when_prose_returns_to_an_earlier_language():
    templates = [
        ("inh", {"1": "en", "2": "enm", "3": "nyce"}),
        ("bor", {"1": "en", "2": "fro", "3": "nice"}),
        ("inh", {"1": "en", "2": "la", "3": "nescius"}),
        ("der", {"1": "en", "2": "enm", "3": "something else"}),
    ]
    assert len(parse_legacy("en", templates, KNOWN)) == 3


def test_legacy_suffix_marks_first_part_as_base_and_adds_hyphen():
    step = parse_legacy("en", [("suffix", {"1": "en", "2": "happy", "3": "ness"})], KNOWN)[0]
    assert [p.term for p in step.sources] == ["happy", "-ness"]
    assert step.base_term.term == "happy"


def test_legacy_prefix_base_is_last_part():
    step = parse_legacy("en", [("prefix", {"1": "en", "2": "un", "3": "happy"})], KNOWN)[0]
    assert [p.term for p in step.sources] == ["un-", "happy"]
    assert step.base_term.term == "happy"


def test_compound_base_is_the_head():
    step = parse_legacy("en", [("compound", {"1": "en", "2": "break", "3": "fast"})], KNOWN)[0]
    assert step.base_term.term == "fast"


def test_affix_part_glosses_and_languages():
    step = parse_legacy("en", [("af", {"1": "en", "2": "sal", "lang1": "la", "t1": "salt", "3": "-ary"})], KNOWN)[0]
    assert step.sources[0] == Term("la", "sal", "salt")
    assert step.base_term.term == "sal"


def test_ety_inherited_with_sense_id():
    chain = parse_ety({"1": "en", "id": "evening", "2": ":inh", "3": "enm:even<id:evening>"}, KNOWN)
    assert forms(chain) == [("inh", "enm", "even")]
    assert chain[0].base_term.sense_id == "evening"


def test_ety_affix_parts_default_to_entry_language():
    chain = parse_ety({"1": "en", "2": ":af", "3": "un-<id:negative>", "4": "fathomed", "text": "+"}, KNOWN)
    assert [p.term for p in chain[0].sources] == ["un-", "fathomed"]
    assert chain[0].base_term == Term("en", "fathomed")


def test_ety_nested_inline_chain():
    chain = parse_ety({"1": "en", "2": ":der", "3": "xno:pincil<ety:der<la:pēnicillum>>", "4": "fro:pincel<alt:pincil>"}, KNOWN)
    assert forms(chain) == [("der", "xno", "pincil"), ("der", "la", "pēnicillum")]


def test_ety_gloss_and_keyword_modifiers():
    chain = parse_ety({"1": "la", "2": ":from<text:contracted from>", "3": "grātia<alt:grātiīs>"}, KNOWN)
    assert forms(chain) == [("der", "la", "grātia")]
    chain = parse_ety({"1": "en", "2": ":bor", "3": "la:ad absurdum<t:to absurdity>"}, KNOWN)
    assert chain[0].base_term.gloss == "to absurdity"


def test_ety_skips_influence_and_uses_first_real_group():
    chain = parse_ety({"1": "la", "2": ":bor", "3": "grc:Α", "4": ":influence", "5": "ett:𐌀"}, KNOWN)
    assert forms(chain) == [("bor", "grc", "Α")]


def test_ety_reconstructions_keep_their_star():
    chain = parse_ety({"1": "la", "2": ":inh", "3": "itc-pro:*sāls"}, KNOWN)
    assert chain[0].base_term == Term("itc-pro", "*sāls")


def test_unknown_origin_is_a_terminal_step():
    parsed = parse_entry("en", [("unk", {"1": "en"})], KNOWN)
    assert parsed.chain[0].is_terminal


def test_entry_prefers_longer_chain():
    templates = [
        ("ety", {"1": "en", "2": ":inh", "3": "enm:salarie"}),
        ("inh", {"1": "en", "2": "enm", "3": "salarie"}),
        ("der", {"1": "en", "2": "xno", "3": "salarie"}),
    ]
    parsed = parse_entry("en", templates, KNOWN)
    assert parsed.source == "legacy" and len(parsed.chain) == 2


def test_choose_base_ignores_interfixes():
    parts = [Term("en", "logo-"), Term("en", "-o-"), Term("en", "graph")]
    assert choose_base("af", parts) == 2


def test_reconstructed_suffix_is_not_the_base():
    chain = parse_ety({"1": "sla-pro", "2": ":af", "3": "sla-pro:*orbiti<id:to work>", "4": "sla-pro:*-ota"}, KNOWN | {"sla-pro"})
    assert chain[0].base_term.term == "*orbiti"


def test_pie_root_beats_suffix_when_all_parts_are_bound():
    parts = [Term("ine-pro", "*sek-"), Term("ine-pro", "*-éyti")]
    assert choose_base("af", parts) == 0


def test_nominalisation_keyword_continues_the_chain():
    chain = parse_ety({"1": "la", "2": ":nom", "3": "salārius<t:of or relating to salt>"}, KNOWN)
    assert forms(chain) == [("der", "la", "salārius")]


def test_afeq_is_only_a_fallback():
    chain = parse_ety({"1": "en", "2": ":afeq", "3": "un-", "4": "do", "5": ":inh", "6": "enm:undon"}, KNOWN)
    assert forms(chain) == [("inh", "enm", "undon")]
    chain = parse_ety({"1": "en", "2": ":afeq", "3": "un-", "4": "do"}, KNOWN)
    assert chain[0].base_term.term == "do"


def test_legacy_prose_that_returns_home_is_listing_alternatives():
    templates = [
        ("der", {"1": "en", "2": "la-med", "3": "quarentena"}),
        ("inh", {"1": "en", "2": "enm", "3": "quarentine"}),
    ]
    chain = parse_legacy("en", templates, KNOWN, home={"enm", "ang"})
    assert forms(chain) == [("der", "la-med", "quarentena")]


def test_legacy_affix_after_a_chain_must_match_the_reached_language():
    templates = [
        ("inh", {"1": "gem-pro", "2": "ine-pro", "3": "*h₃ekʷ-"}),
        ("suffix", {"1": "gem-pro", "2": "*aug", "3": "*-ô"}),
    ]
    assert forms(parse_legacy("gem-pro", templates, KNOWN)) == [("inh", "ine-pro", "*h₃ekʷ-")]


def test_unlinked_display_form_still_names_the_step():
    chain = parse_legacy("en", [("der", {"1": "en", "2": "la-vul", "3": "", "4": "*salāta"}),
                                ("der", {"1": "en", "2": "la", "3": "saliō"})], KNOWN | {"la-vul"})
    assert forms(chain) == [("der", "la-vul", "*salāta"), ("der", "la", "saliō")]


def test_placeholder_steps_are_kept_for_the_lineage_stage():
    chain = parse_legacy("en", [("inh", {"1": "en", "2": "enm", "3": "-"}),
                                ("inh", {"1": "en", "2": "ang", "3": "heofon"})], KNOWN)
    assert [s.base_term.term for s in chain] == ["-", "heofon"]
    chain = parse_ety({"1": "en", "2": ":inh", "3": "enm:-<ety:inh<ang:andlang>>"}, KNOWN)
    assert forms(chain) == [("inh", "enm", "-"), ("inh", "ang", "andlang")]


def test_prose_can_mark_consecutive_templates_as_siblings():
    templates = [("der", {"1": "en", "2": "ang", "3": "lang"}), ("der", {"1": "en", "2": "non", "3": "dalr"})]
    chain = parse_legacy("en", templates, KNOWN | {"non"}, siblings=lambda a, b: True)
    assert forms(chain) == [("der", "ang", "lang")]


def test_affix_analysis_is_found_after_a_chain():
    from orior_etym.templates import affix_analysis
    templates = [("inh", {"1": "en", "2": "enm", "3": "unhappy"}), ("prefix", {"1": "en", "2": "un", "3": "happy"})]
    step = affix_analysis("en", templates, KNOWN)
    assert step.base_term.term == "happy"
    step = affix_analysis("en", [("ety", {"1": "en", "2": ":inh", "3": "enm:x", "4": ":afeq", "5": "un-", "6": "do"})], KNOWN)
    assert step.base_term.term == "do"
    assert affix_analysis("en", [("inh", {"1": "en", "2": "enm", "3": "hap"})], KNOWN) is None


def test_a_one_part_affix_template_is_ignored():
    # {{af|la|con-}}: the base was a dropped mention, so there's nothing to follow.
    assert parse_legacy("la", [("af", {"1": "la", "2": "con-"})], KNOWN) == []
    assert parse_ety({"1": "la", "2": ":af", "3": "con-"}, KNOWN) == []


def test_an_incomplete_affix_template_does_not_end_the_chain():
    templates = [("af", {"1": "en", "2": "-ure"}),
                 ("inh", {"1": "en", "2": "enm", "3": "plaisir"}),
                 ("der", {"1": "en", "2": "fro", "3": "plesir"})]
    assert forms(parse_legacy("en", templates, KNOWN)) == [("inh", "enm", "plaisir"), ("der", "fro", "plesir")]


def test_link_anchors_are_dropped_from_terms():
    step = parse_ety({"1": "en", "2": ":af", "3": "new#Noun", "4": "-s"}, KNOWN)[0]
    assert [p.term for p in step.sources] == ["new", "-s"]
