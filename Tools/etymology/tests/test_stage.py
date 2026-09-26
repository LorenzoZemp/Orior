from orior_etym.stage import F_ALT_OF, _english_flags, _spelling_target


def test_spelling_glosses_name_their_target():
    assert _spelling_target("Commonwealth and Ireland standard spelling of color.") == "color"
    assert _spelling_target("UK standard spelling of program.") == "program"
    assert _spelling_target("Dated spelling of plane (“airplane; aeroplane”).") == "plane"
    assert _spelling_target("Standard spelling of all cats are grey in the dark.") is None
    assert _spelling_target("A hue as perceived by the eye.") is None


def test_regional_spellings_become_alternative_spellings():
    senses = [{"glosses": ["Commonwealth and Ireland standard spelling of color."]}]
    flags, target = _english_flags({"word": "colour", "pos": "noun"}, senses)
    assert flags & F_ALT_OF and target == "color"
