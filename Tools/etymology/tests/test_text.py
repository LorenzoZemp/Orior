from orior_etym.text import fold, one_line, page_form, strip_breves


def test_fold_strips_accents_but_keeps_laryngeal_subscripts():
    assert fold("Salārium") == "salarium"
    assert fold("*sḗh₂l") == "seh₂l"


def test_page_form_drops_only_macrons_and_breves():
    assert page_form("salārium") == "salarium"
    assert page_form("réalité") == "réalité"


def test_one_line_trims_asides_and_long_glosses():
    assert one_line("Salt.") == "Salt"
    assert one_line("(chemistry, obsolete) Salt.") == "Salt"
    long = "Any element of group 17, i.e. fluorine, chlorine, bromine, iodine, astatine and tennessine. They form salts."
    assert one_line(long).startswith("Any element of group 17, i.e. fluorine")
    assert len(one_line("word " * 40)) <= 81


def test_greek_breves_are_removed_for_display():
    assert strip_breves("ᾰ̓́στρον") == "ἄστρον"
