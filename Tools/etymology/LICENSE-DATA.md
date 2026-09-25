# Data licence

`Orior/Resources/Etymology.sqlite` is an adaptation of content from
[Wiktionary](https://en.wiktionary.org), extracted by
[wiktextract](https://github.com/tatuylonen/wiktextract) and published by
[Kaikki.org](https://kaikki.org). Wiktionary text is available under the
[Creative Commons Attribution-ShareAlike 4.0 licence](https://creativecommons.org/licenses/by-sa/4.0/)
(and the GNU Free Documentation Licence).

The database is therefore distributed under **CC BY-SA 4.0**. Changes made: entries
were filtered to single English words and their ancestors, etymologies were
restructured into lineage links, and definitions and glosses were shortened to one line.

Word frequencies come from [wordfreq](https://github.com/rspeer/wordfreq)
by Robyn Speer, whose data is also CC BY-SA 4.0.

The source dump's date and checksum are in `data/source.json` and in the database's
`meta` table. The app shows this attribution under Settings → Sources and credits.

The pipeline code and the Orior app code are not covered by this licence.
