from orior_etym.inflection import candidates


def test_regular_endings_are_undone():
    assert "salary" in candidates("salaries")
    assert "mother" in candidates("mothers")
    assert "run" in candidates("running")
    assert "bake" in candidates("baking")
    assert "stop" in candidates("stopped")
    assert "happy" in candidates("happier")
    assert "big" in candidates("biggest")


def test_irregular_forms_are_left_to_the_table():
    assert "goose" not in candidates("geese")
    assert candidates("go") == []
