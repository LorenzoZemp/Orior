"""Regular English inflections: "salaries" -> "salary", "running" -> "run".

`candidates()` guesses possible base forms by stripping common endings. The app
tries each one and keeps the first that is a real headword, so over-guessing is
harmless. The same rules live in Swift (Orior/Etymology/Inflection.swift); keep
them in step.

Irregular forms the rules can't reach ("geese" -> "goose", "children" -> "child")
come from Wiktionary's form-of entries and ship in the database's `inflections`
table.
"""


def candidates(word: str) -> list[str]:
    """Possible base forms of a folded word, most likely first."""
    w = word
    out: list[str] = []

    def add(stem: str) -> None:
        if len(stem) >= 2 and stem not in out:
            out.append(stem)

    def doubled(stem: str) -> bool:
        return len(stem) >= 3 and stem[-1] == stem[-2]

    if w.endswith("ies"):
        add(w[:-3] + "y")
    if w.endswith("es"):
        add(w[:-2])
    if w.endswith("s") and not w.endswith("ss"):
        add(w[:-1])
    if w.endswith("ied"):
        add(w[:-3] + "y")
    if w.endswith("ed"):
        add(w[:-2])
        add(w[:-1])
        if doubled(w[:-2]):
            add(w[:-3])
    if w.endswith("ing"):
        add(w[:-3])
        add(w[:-3] + "e")
        if doubled(w[:-3]):
            add(w[:-4])
    if w.endswith("ier"):
        add(w[:-3] + "y")
    if w.endswith("iest"):
        add(w[:-4] + "y")
    if w.endswith("er"):
        add(w[:-2])
        add(w[:-1])
        if doubled(w[:-2]):
            add(w[:-3])
    if w.endswith("est"):
        add(w[:-3])
        add(w[:-2])
        if doubled(w[:-3]):
            add(w[:-4])
    return out
