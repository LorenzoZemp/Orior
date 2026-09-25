"""Golden lineages, checked against the built app database.

Each expectation lists forms that must appear on the word's spine, in order
(other forms may sit between them). Skipped when the database hasn't been built.
"""

import sqlite3

import pytest

from orior_etym.paths import APP_DB
from orior_etym.report import SPINE_SQL, satellites

GOLDEN = {
    "salary": ["salary", "salārium", "sāl", "*sāls", "*sḗh₂l"],
    "muscle": ["muscle", "mūsculus", "mūs", "*múHs"],
    "window": ["window", "vindauga", "auga", "*augô", "*h₃ekʷ-"],
    "nice": ["nice", "nescius", "nesciō", "sciō"],
    "disaster": ["disaster", "disastro", "astrum", "ἄστρον", "*h₂stḗr"],
    "quarantine": ["quarantine", "quarantena", "quadrāgintā"],
    "clue": ["clue", "clēowen", "*kliuwīną"],
    "robot": ["robot", "robota", "*orbòta"],
    "companion": ["companion", "compaignon", "compāniō", "pānis"],
}


@pytest.fixture(scope="module")
def db():
    if not APP_DB.exists():
        pytest.skip("app database not built")
    conn = sqlite3.connect(APP_DB)
    yield conn
    conn.close()


def first_headword(db, word: str) -> int:
    row = db.execute(
        "SELECT id FROM terms WHERE lang='en' AND form=? AND flags & 16 ORDER BY homonym LIMIT 1", (word,)
    ).fetchone()
    assert row, f"{word} is not a headword"
    return row[0]


@pytest.mark.parametrize("word", GOLDEN)
def test_golden_spine(db, word):
    forms = [r[1] for r in db.execute(SPINE_SQL, (first_headword(db, word),))]
    it = iter(forms)
    missing = [f for f in GOLDEN[word] if f not in it]
    assert not missing, f"{word}: {' → '.join(forms)} lacks {missing}"


def test_salt_words_share_a_constellation(db):
    sats = satellites(db, first_headword(db, "salary"))
    assert {"sauce", "salad"} <= set(sats)


def test_homonyms_lead_with_the_common_sense(db):
    row = db.execute("SELECT definition FROM terms WHERE lang='en' AND form='robot' AND homonym=1").fetchone()
    assert "mechanical" in row[0] or "machine" in row[0]


def test_origin_line_names_oldest_attested_ancestor(db):
    row = db.execute("""SELECT o.form, o.lang FROM terms t JOIN terms o ON o.id = t.origin_term_id
                        WHERE t.lang='en' AND t.form='muscle' AND t.homonym=1""").fetchone()
    assert row == ("mūsculus", "la")
