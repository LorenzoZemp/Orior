# CLAUDE.md

This file guides Claude Code when working in this repository. Product, flow, design and the technical architecture are settled; build milestone by milestone (see **Architecture**).

## Project

**Orior** (Latin, "I rise, I originate", the root of *origin*) is an iPhone etymology app. Point the camera at any printed word and Orior shows where it came from: its lineage back through the languages that shaped it, plus related words that share its root.

- **Platform:** iPhone only, SwiftUI, iOS 27 minimum (Liquid Glass). Use iOS 27 APIs directly; no availability checks unless the deployment target changes.
- **Price:** one-off 99¢ purchase. No subscription, no accounts, no ads.
- **Feel:** modern, scholarly, minimal; refined like a Roman sculpture.
- **Owner:** Lorenzo, building solo and relearning Swift/SwiftUI after years away.

### Hard constraints

- **Maintainable by one person.** Favour clear, conventional, Apple-first solutions over clever ones. Explain *why* in short comments a newer Swift developer can follow.
- **No server.** Everything works offline from a bundled, read-only dataset. The only cloud piece is optional iCloud sync of saved words.
- **Minimal dependencies.** Apple frameworks first. GRDB (SQLite) is the one expected third-party package; anything else must clearly earn its place.
- **Privacy is a feature.** Camera images never leave the device. No analytics that touch camera content. The Settings footer promises "Camera images never leave your iPhone."
- **Portrait only.** The project targets iPhone only, in portrait.
- **Data quality is the biggest risk** (~60% of the project). Wiktionary etymologies are messy; the app must degrade gracefully ("Origin unknown", "Origin uncertain"), never show an error for missing data.

## Sources of truth

| What | Where |
|---|---|
| Design system (tokens, components, brand book) | https://claude.ai/artifact/PjnLg2Y7iRdYmD193eYVbf (read `project/README.md`, `project/Flow.md`, `project/tokens.json`, `project/components/*/README.md`) |
| Screen mockups (clickable, six artboards) | https://claude.ai/artifact/B7PsM8eanQbyMQYJWHqTB4 (`project/Main.dc.html` Point, `Lift`, `Explore`, `Search`, `Saved`, `Settings`) |

Read artifacts with the Artifact tool's `read` action, never WebFetch. The essentials are copied below so code can match them without a round trip; if this file and the artifacts disagree, ask rather than guess.

## User flow (six screens)

Three core moments (**point, lift, explore**) plus search, saved and settings. Each screen has one job.

### 1. Point (camera, launch screen)
- Launches straight into a full-screen live camera. No onboarding, no tab bar.
- Exactly two controls, both 56pt round `GlassButton`s inset `space-6` from the edges: **search** (`magnifyingglass`) bottom-left, **settings** (`gearshape`) bottom-right. Never add a third bottom control.
- While no words are recognised, a faint hint in `caption` style reads "Point at any word." It hides once words are recognised and returns when they leave the frame.
- When several words are highlighted, the mockup shows a small glass pill at the top reading "Tap a word" (`label` style).
- Several words recognised → each **content word** gets a tappable `WordHighlight`; function words ("the", "of", "a") are skipped. Tapping a highlight opens the word sheet.
- Exactly one word recognised and held steady ~0.5s → Orior **lifts** it automatically (if "Lift words automatically" is on). After the sheet is dismissed, that word must not re-trigger until it has left the frame.
- Per-word bounding boxes come from **Vision** on a custom **AVFoundation** camera. `DataScannerViewController` is ruled out (it only gives lines).

### 2. Lift (word sheet) — the signature moment
- The word is drawn in New York exactly over its position in the camera image, then animates up into a Liquid Glass sheet at the **medium detent** (`radius-lg`, concentric with the device). Slow ease-out, no bounce.
- Sheet contents, centred, top to bottom: language and part of speech (`label`, `ink-muted`, e.g. "English · noun") → the word (`headword`) → a 32pt `hairline` rule → one-line definition (`body`, `ink-muted`) → full-width **Explore** capsule in `rubric`.
- A word with no data shows "Origin unknown" in place of the definition and hides Explore. A word with a definition but no ancestors keeps its definition, adds a quiet "Origin unknown" (or "Origin uncertain") in `caption`, and hides Explore.
- **Homonyms** (decided 2026-09-27): dictionary-style superscript numbers (¹ ² ³ ⁴) under the label line, the selected one in `ink`, the rest `inkMuted`; shown only when there are several. Swiping sideways also switches: the headword follows the finger, flies off one side and the next slides in from the other, while the label and definition cross-fade (numbers use the same animation).
- **Close:** a 44pt glass `xmark` button top-left (`role: .close`).
- **Height:** always the medium detent (held with a detent selection binding; `.large` only at accessibility text sizes) when any sense has something to explore, with the word block centred above Explore; otherwise the sheet fits its content (a `.height` detent). The definition slot is as tall as the longest sense, so switching senses never moves the word.
- The Explore capsule's text is `paper` (dark on dark-mode rubric as in the mockup, light on light-mode rubric for contrast).

### 3. Explore (constellation)
- **Spine first:** the path from the word back to its oldest root reads top to bottom (e.g. salary → *salarie* → *salārium* → *sāl* → *\*seh₂l-*). Spine nodes are joined by a 1pt line in `ink` at 28%.
- **Satellites:** related words sharing the root (salad, sauce, salt, halogen) drift beside the spine, attached to their parent with a gentle curve in `verdigris` at 45%.
- Nodes glow instead of having borders: current word `glow-rubric`, oldest root `glow-gilt` (form set in `gilt`), satellites `glow-verdigris` (form in `verdigris`), other spine nodes `glow-ink`. Any edge is a 1pt line at ~30% of the glow colour.
- Background: a **frozen, blurred camera frame** under glass. Never a live feed (battery).
- **Spine cards fit their words** (104–176pt wide, measured from form, language and caption); satellites are 88×56 in fixed columns at the screen edges, stacked 24pt apart. Every spine step is shown (salary has 9), scrolling when taller than the screen.
- **Satellite line:** "via" + the language where the branch left the spine, shortened ("via Germanic", "via Greek", "via Vulgar Latin"); omitted when that's just the ancestor's own language or English.
- The node's language uses the `label` face without uppercase, so "Proto-Indo-European" fits.
- Keep visible words few. The drift stops with Reduce Motion on or the "Floating constellation" setting off.
- **Opens full screen over the word sheet**, zooming out of the Explore button; leaving Explore reveals the sheet again.
- **Interaction** (decided 2026-09-27): tap a node to open it in place (280pt card: form, language, full meaning, "Touch and hold to explore"), dimming the rest; tap anywhere to close it. **Touch and hold** a node to dive into its own constellation (a layer deeper, with a haptic). Drag anywhere to move the constellation 1:1 in any direction; on release it springs back (tall spines keep their vertical scroll, within bounds, with a flick's momentum). No edge swipe-back (accepted).
- Top bar (44pt glass buttons): on the first layer, back (`chevron.left`) top-left leaves Explore. Once deeper, an `xmark` top-left leaves Explore and the back arrow glides top right into **one glass capsule** with save (the circle around save grows into the capsule) to climb one layer. **Save word** sits top right, a `bookmark` that toggles to `bookmark.fill` when the current word is saved (and back again to unsave). Accessibility label "Save word" / "Unsave word".

### 4. Search
- Same frozen, blurred backdrop. Back (`chevron.left`) top-left; `bookmark` top-right opens Saved (44pt glass buttons).
- Glass `SearchBar` ("Search any word"), then a **Recent** list with a quiet Clear option.
- Rows: word + one-line origin ("from Latin, a little mouse"). Saved words show a small `bookmark.fill` in `ink-muted`.
- Swipe **left only** reveals a `verdigris` **Save** action.

### 5. Saved
- Centred New York title "Saved" with a back button. Same row style with `chevron.right`; each row opens that word's Explore view. Swipe left reveals **Unsave**.

### 6. Settings
- Same backdrop; back button and centred New York title.
- **Reading:** Lift words automatically (default on), Haptics, Floating constellation.
- **Appearance:** System / Light / Dark (segmented).
- **Library:** Sync saved words with iCloud (arrives with milestone 16), Clear recent searches (the one `rubric` element on the screen).
- **About:** Sources and credits (required by Wiktionary's licence), Rate Orior, Send feedback.
- **Footer** (`caption`, `inkMuted`, centred), two lines: "Orior 1.0 · Made with Love in Melbourne" (version from the bundle) and "Camera images never leave your iPhone."

## Design system

### Principles
1. **Refined like a Roman sculpture:** restraint, precision, proportion. When unsure, remove something.
2. **The word is the hero:** New York for everything you read; SF Pro for everything you operate.
3. **Glass floats, stone reads:** Liquid Glass only for things that hover (controls, navigation, sheets). Long reading sits on opaque `paper` / `paper-raised`. No glass on glass.
4. **Colour is pigment, used sparingly:** `rubric` at most once per screen.
5. **Chiselled edges, not shadows:** hairlines separate content. The only exception is the constellation, where nodes glow. Glows never appear anywhere else.
6. **Motion has weight:** slow, smooth ease-outs, **no bounce**. The constellation drifts; it never wobbles.

### Colour tokens

Define these as asset-catalog colour sets with light/dark appearances and refer to them by role, never by raw hex in views.

| Token | Light | Dark | Use |
|---|---|---|---|
| `paper` | #F4EFE6 | #141110 | Background (travertine / Pompeian fresco black). Never pure white/black. |
| `paperRaised` | #FBF8F2 | #1E1A18 | Opaque cards for long reading |
| `glass` | rgba(250,246,238,0.62) | rgba(36,31,28,0.58) | Floating chrome tint; on iOS prefer system Liquid Glass (`glassEffect`, `.glass` button style) over a hand-made fill |
| `ink` | #231B17 | #EFE8DB | Primary text |
| `inkMuted` | #6E6258 | #A89C8E | Secondary text |
| `hairline` | rgba(35,27,23,0.12) | rgba(239,232,219,0.14) | Dividers, glass edges, lineage lines |
| `rubric` | #8E2A22 | #D0685A | Primary accent (Pompeian red): Explore, pressed highlight, current node, Clear. **Never** a left-swipe action (reads as Delete). |
| `rubricSoft` | #EFD9CF | #3A1C18 | Fill behind a pressed word highlight; put `ink` on it, never `rubric` |
| `verdigris` | #3F6B6E | #86B9B8 | Secondary accent: satellites, Save swipe, toggles |
| `gilt` | #A98325 | #D6B456 | Oldest root only; decorative, never body text (fails 4.5:1 in light) |

`WordHighlight` always uses the **light** rubric values, whatever the app theme, because it sits on real printed paper.

Held in reserve (not tokens yet): terracotta, aubergine, olive.

### Glows (constellation only)
- `glow-rubric`: 0 0 6px rgba(208,104,90,0.45), 0 0 26px rgba(208,104,90,0.35)
- `glow-gilt`: 0 0 6px rgba(214,180,86,0.45), 0 0 26px rgba(214,180,86,0.35)
- `glow-verdigris`: 0 0 16px rgba(134,185,184,0.22)
- `glow-ink`: 0 0 18px rgba(239,232,219,0.07)

In SwiftUI a glow is a coloured `.shadow(color:radius:)` with no offset, stacked twice (tight core, wide bloom). CSS blur ≈ 2× SwiftUI shadow radius, so tune by eye in the simulator. `shadow-glass` (0 8px 32px rgba(27,24,20,0.12)) belongs to floating glass only, never reading content.

### Type

System fonts only; no font files ship. New York = `.system(..., design: .serif)`; SF Pro = default design. Support Dynamic Type: map each style to a text style and scale from these Large defaults.

| Style | Font | Size / line height | Weight |
|---|---|---|---|
| headword | New York | 40 / 44 | Semibold |
| title | New York | 28 / 34 | Semibold |
| node-form | New York | 20 / 26 | Semibold |
| body | New York | 17 / 24 | Regular |
| label | SF Pro | 13 / 18 | Semibold, uppercase, tracking 0.06em |
| caption | SF Pro | 12 / 16 | Regular |

- **Uppercase is for `label` only:** small interface labels (the sheet's language line "ENGLISH · NOUN", the "RECENT" header, Settings section headers) are uppercase with 0.06em tracking, as in the mockups. Words themselves (headwords, forms, glosses, row text, buttons) are never uppercased; they keep their dictionary casing.
- Old-language forms (*salārium*, *sāl*, *\*seh₂l-*) are **italic** New York; modern English forms are upright.
- Typed search text is New York 17pt (the thing you type is a word); the placeholder and icon are `inkMuted`.
- Satellite forms use New York 17 semibold.

### Spacing and radii
- Spacing: `space-2` 8, `space-4` 16 (screen margins, card padding), `space-6` 24 (tree node gap, sheet padding), `space-10` 40 (above headword, between major sections).
- Radii: `radius-sm` 10 (chips), `radius-md` 20 (cards, nodes, settings groups), `radius-lg` 34 (sheets, concentric), capsule (buttons, search bar).

### Components

| Component | Spec |
|---|---|
| **GlassButton** | Round, SF Symbol only, regular weight, `ink`. 56pt on camera (with `shadow-glass`), 44pt in nav bars (no shadow). Always an accessibility label. `.buttonStyle(.glass)` + `.buttonBorderShape(.circle)`. |
| **WordHighlight** | Resting: rubric 8% fill + 35% rubric ring, small corners. Pressed: `rubricSoft` fill + solid 1.5pt `rubric` ring. Content words only (nouns, verbs, adjectives, adverbs via `NLTagger`). |
| **WordSheet** | See Lift. `.sheet` + `.presentationDetents([.medium])` (Liquid Glass by default). |
| **ConstellationNode** | Spine 160×80, `radius-md`: form (`node-form`), language (`label`), short gloss (`caption`). Satellite 88×56: form + gloss. Variants: current / spine / root / satellite (glows above). |
| **SearchBar** | 52pt glass capsule, full width minus `space-4`. `magnifyingglass` + "Search any word". |
| **ListRow** | Word (`node-form`, `ink`) over a one-line origin (13pt `inkMuted`); `hairline` separators, no cards. Trailing `bookmark.fill` (Recent, if saved) or `chevron.right` (Saved). `.swipeActions(edge: .trailing)` with a `verdigris` Save/Unsave; never red. |
| **Toggle** | Standard switch, `.tint(verdigris)`. |
| **SegmentedControl** | `Picker` with `.pickerStyle(.segmented)`; one-word labels. |
| **SettingsGroup** | Standard `Form` sections; 52pt rows. Toggle rows, action rows (clearing action in `rubric`), link rows with `chevron.right`. |

Prefer the native control whenever it gets close to the spec; dropping a bespoke detail beats breaking the native feel.

### SF Symbols in use
`magnifyingglass`, `gearshape`, `chevron.left`, `chevron.right`, `bookmark`, `bookmark.fill`. Regular weight, sized to adjacent text.

### Voice
Curious, precise, brief — a knowledgeable friend, never a lecturer. Definitions and glosses are one line ("salt money", not a paragraph). State uncertainty plainly: "Origin uncertain" is a good answer. Sentence case for all copy; only `label` styling is uppercase.

## Technical foundations

- **Text recognition:** custom AVFoundation camera + Vision for per-word bounding boxes (`DataScannerViewController` only gives lines).
- **Word handling:** `NaturalLanguage` (`NLTagger`) separates content words from function words. Lemmas come from the data instead: iOS's lemmatiser returns nothing for a lone word (and often nothing in Simulator), so `WordLookup` undoes regular endings with shared suffix rules and irregular forms ("geese") with Wiktionary's form-of entries.
- **Etymology data:** English-only for v1, from Wiktionary via Kaikki.org, preprocessed by Python into a read-only SQLite database bundled in the app.
- **SQLite access:** GRDB (SwiftData is a poor fit for a large read-only bundled store). **User data:** SwiftData + CloudKit.
- **Swift 6** language mode with MainActor default isolation; the camera/Vision path opts out explicitly.

## Product decisions (planning, 2026-09-25)

Challenge any of these if a real problem turns up.

- **Coverage:** every English Wiktionary word with an etymology (~441k lemmas), single words only. Place names and mythological/historical names are kept; personal given names and surnames are dropped.
- **Homonyms** (bank/bank): show the first etymology; a small control in the word sheet switches to the others, shown only when there are several.
- **Affixed and compound words** (unhappy, breakfast): the spine follows the base word (unhappy → happy → …); the other parts are small side nodes beside the current word.
- **Satellites:** English words only, at most 6, closest relatives first, then by word frequency.
- **Offensive words** (tagged offensive/vulgar/derogatory) can be looked up but never appear as satellites or suggestions.
- **Origin line** in rows names the oldest *attested* ancestor, skipping reconstructions: salary → "from Latin, a soldier's allowance".
- **Search:** as-you-type prefix match on English headwords; case- and accent-insensitive; exact word first, then most common.
- **Recent:** every word looked up (typed, lifted or tapped), newest first, de-duplicated, capped at 50.
- **Explore:** opens full screen from the sheet (the sheet dismisses, Explore is pushed). Tapping a node re-centres the constellation in place, and back walks that history first.
- **No frozen frame** (camera denied or not yet captured): backdrops fall back to plain `paper`.
- **Camera denied:** a calm prompt on `paper` ("Orior needs the camera to read words.") with an Open Settings button; the search and settings buttons stay in the corners.
- **Send feedback:** a `mailto:` link to an address in `AppLinks` (placeholder until release) with app and iOS versions filled in. **Rate Orior** opens the App Store write-review URL (placeholder app ID until release).
- **Localisation:** English UI only for v1, all copy in a String Catalog.
- **Size budget:** originally ~60 MB. With multi-word entries trimmed, the full database is ~111 MB installed (~45 MB compressed download). On 2026-09-25 Lorenzo chose **no further cuts**: every single-word headword ships (525k).
- **Licensing:** Wiktionary text is CC BY-SA 4.0 (and GFDL). The built database is an adaptation, so it ships under CC BY-SA 4.0 with attribution in Sources and credits; app code is unaffected. Keep the pipeline and its output separable from the app.

## Architecture

The full approved plan, with rationale, lives at `~/.claude/plans/we-need-to-plan-dreamy-pie.md`. This section is the working summary; keep it current as things are built.

### Data pipeline (`Tools/etymology/`, Python 3.13 via `uv`)

- **Source:** Kaikki's raw wiktextract dump of all languages, `https://kaikki.org/dictionary/raw-wiktextract-data.jsonl.gz` (2.9 GB compressed). The English-only JSONL is deprecated, so never use it. Ancestor entries (Latin, Old French, Old English, and the `Reconstruction:` pages for Proto-Germanic, PIE, …) live in the same dump and carry their own `etymology_templates`.
- **Language names:** Wiktionary `Module:languages/code_to_canonical_name`, `Module:etymology_languages/data` and `Module:languages/data/*` (for each language's ancestry), parsed into the committed file `data/languages.json`. Etymology-only codes such as `xno`, `la-lat` and `la-med` never appear as an entry's `lang_code`; they map to a parent full language (xno → fro).
- **Frequency:** the `wordfreq` package (data CC BY-SA 4.0), only for plain alphabetic forms; capitalised duplicates of lowercase words get 0.
- **Dependencies:** `orjson`, `wordfreq`, `pytest`. Overrides are TOML, read with stdlib `tomllib`. `raw/` and `work/` are gitignored.
- **Run:** `cd Tools/etymology && uv run python -m orior_etym [--skip-fetch]` (≈90 s after the download), then `uv run pytest`. See `Tools/etymology/README.md`.
- **Stages** (modules in `orior_etym/`):
  1. `fetch`: download the dump and language data; record the sha256 and dump date in `data/source.json`.
  2. `stage`: one parallel streaming pass into `work/stage.sqlite` (≈40 s), indexed on (lang, folded form).
  3. `templates`: pure parser from etymology templates to a typed chain of steps.
  4. `lineage`: one shared graph; every node gets at most one base parent (see below).
  5. `overrides`: apply `overrides/*.toml` inside the walk, at top priority.
  6. `enrich`: glosses, origin term, homonym order.
  7. `build`: write `Orior/Resources/Etymology.sqlite`, VACUUM, print its size.
  8. `report`: write `reports/report.md` with coverage stats, golden words, suspected breaks and 200 sample lineages. We review it together after each rebuild.
- **Template handling:**
  - `inh`/`bor`/`der`/`lbor`/`slbor`/`obor`/`ubor`/`uder`/`calque`/`pcal`/`sl`/`psm` and their `+` variants: argument 2 is the source language, 3 the term, and 5, `t=` or `gloss=` the gloss.
  - The newer `ety`/`etymon` syntax: keywords (`:inh`, `:bor`, `:af`, `:from`, `:deverbal`, `:nom`, `:clip`, …; `:afeq` only as a fallback), then `lang:term<t:…><id:…>`, including nested `<ety:der<…>>` chains. Bare terms use the entry's language.
  - A term of `-` ("from Middle English", form only in the prose) is recovered from the prose when that word has an entry in that language; otherwise the step is skipped.
  - `af`/`prefix`/`suffix`/`compound`/`confix`/`blend`: the parts are recorded with one marked as the base (suffix → first part, prefix → last part, compound → the head; with only bound parts, the last root/prefix rather than a suffix, so `*sek-` beats `*-éyti`).
  - `cog`, `ncog`, `doublet` and `etyl` are ignored.
- **Chain walking:** wiktextract drops `{{m}}`/`{{l}}` mentions, so salary's own templates stop at *salārium*; every node's own entry is walked in turn (no depth limit needed; cycles are refused). Latin and Old English page titles drop macrons (`salārium` → `salarium`); reconstructions are stored by bare title (`saltą`) and flagged. Homonym pages are chosen by `id=` sense ids, matching capitalisation, then the English headword appearing in the ancestor's gloss.
- **Parent priority** (strongest first): an English entry's prose for nodes still in English's own line (en/enm/ang/gmw-pro) → a non-English node's own entry → English prose beyond that line → other prose. English words are walked most-frequent first.
- **Guard rails:** a proto-language form never *inherits* from an attested word (borrowing into Proto-West Germanic is fine); implied root-to-root links inside one proto-language are refused; prose that returns to English's line, or joins two templates with "+", "and" or "or" (or, within one language, just a comma: "Middle English happy, happyn"), is a list rather than a chain; "influenced by" names an influence, not a parent (rose). An affix template left with one bound part (`{{af|la|con-}}`, its base a dropped mention) is ignored rather than followed. The "Etymology tree" block wiktextract prepends is stripped before reading the prose.
- **Dead ends:** an English word whose spine stops inside English's own line (unhappy → Middle English *unhappy*, a page with no etymology) follows its entry's affix analysis instead ("equivalent to un- + happy"), so it continues through *happy* → *hap* → Old Norse *happ*. About 4,100 words. An unresolved step ends the spine where it is; `{{unk}}`/`{{unc}}` flag "Origin uncertain". Never a guess.
- The built `.sqlite` is committed through **Git LFS** (`.gitattributes`), so a clean clone builds without Python.
- **Current build (dump 2026-09-20, schema v2):** 526,240 headwords, 724k terms, 929k links, 1,380 languages, 113.5 MB. Regional spellings described only in the gloss ("Commonwealth standard spelling of color") count as alternative spellings, so colour → color.
- **Reading coverage** (the report's measure of what lifts actually show: the 50,000 most-read English words, looked up as the app does, content words only, weighted by frequency): 66.8% of lifts show 5+ steps, 18.4% 3–4, 12.2% 1–2; 1.6% no ancestor, 1.0% not found (mostly personal names). 96.3% reach a non-English ancestor, 77.1% a reconstructed root, 74.4% show at least one satellite. (The ~1% drop from the previous build is ~5k words whose only "ancestor" was a lone suffix such as "-ate" or "-ed"; they now honestly read "Origin unknown".) In Simulator every app query takes under 3 ms.
- **Test fixture:** `uv run python -m orior_etym.build --reuse-graph --fixture` writes `OriorTests/Fixtures/EtymologyFixture.sqlite` (0.8 MB): the spines, relatives and homonyms of `FIXTURE_WORDS` in `build.py`. Rebuild it whenever the schema or lineage rules change.

### Database schema (read-only; GRDB in the app)

```sql
languages(code TEXT PRIMARY KEY, name TEXT NOT NULL, reconstructed INTEGER NOT NULL)
terms(id INTEGER PRIMARY KEY, key TEXT NOT NULL,   -- key = "lang:word:etym" (page title, e.g. "la:salarium:1"), stable across rebuilds
      form TEXT NOT NULL, fold TEXT NOT NULL,        -- form = display ("salārium", "*sḗh₂l"); fold = lowercased, diacritic-free
      lang TEXT NOT NULL, pos TEXT,                  -- pos for English only
      gloss TEXT, definition TEXT,                   -- gloss: non-English one-liner; definition: English one-liner
      etym INTEGER NOT NULL DEFAULT 1, homonym INTEGER NOT NULL DEFAULT 1,  -- homonym = display order (most current senses first)
      frequency REAL NOT NULL DEFAULT 0,             -- wordfreq Zipf, English only
      flags INTEGER NOT NULL DEFAULT 0,              -- 1 offensive, 2 proper noun, 4 reconstructed, 8 origin uncertain, 16 headword
      origin_term_id INTEGER)                        -- oldest attested ancestor before an affix split or reconstruction
links(child_id, parent_id, relation, is_base, ord, PRIMARY KEY(child_id, parent_id)) WITHOUT ROWID
inflections(fold TEXT PRIMARY KEY, lemma TEXT NOT NULL) WITHOUT ROWID  -- irregular English forms: "geese" → "goose"
-- indexes: links(parent_id), terms(lang, fold), and terms_common(frequency DESC, fold) over common English headwords
--   (partial: lang='en' AND flags & 16 AND homonym = 1 AND frequency > 0) for short-prefix search.
-- No key index: saved words are found by fold + key (SQLite skip-scans terms(lang, fold)).
-- meta(key, value): schema_version, source_dump_date, source_sha256, build_date, relations (code map), licence
```

- **Spine:** a recursive CTE up the parents where `is_base = 1`.
- **Satellites:** walk *down* from the spine ancestors through base links only, stopping at the first English word reached and never stepping back into the word's own spine; Middle/Old English ancestors aren't starting points (what branches there is the word's own compounds: godmother, seawater). Skip the word's own homonyms, non-main senses (`homonym > 1`: "cellar" the salt-cellar), offensive words, proper nouns, hyphenated forms/affixes and unknown-frequency words. Closest shared ancestor first, then frequency; limit 6; each satellite carries the spine ancestor it hangs from. Computed at runtime so re-centring works on any node. Swift: `EtymologyStore.constellation(for:)`; the pipeline's `satellites()` in `report.py` mirrors it.
- **Search:** the exact word typed always leads (however rare); then common words via `terms_common` (`INDEXED BY`, walked in frequency order, so "s" is instant), topped up with rare words from the `terms(lang, fold)` range; one row per spelling; exact match first; offensive words only on an exact match.
- User data refers to words by `key`, never by row `id`, because ids change on every rebuild.

### App structure (`Orior/`, synchronized groups)

- `App/`: `OriorApp` (creates the `ModelContainer`; `-OriorUITestMode` makes it in-memory), `RootView` (stack + word sheet), `AppModel` (`@Observable`: navigation path, sheet item, frozen frame, `isExploring` so the camera pauses under Explore), `Route` (`.search`, `.saved`; Explore is a cover, not a route).
- `Design/`: colour tokens are asset colour sets, used through Xcode's generated symbols (`Color.paper`, `.rubric`; no hand-written Palette file). `Typography` (`.oriorText(.headword)`: system text styles scaled with `Font.scaled(by:)` so Dynamic Type still works, plus `.lineHeight(.multiple(…))`), `Metrics` (`Space`, `Radius`, `ControlSize`), `Glow` (`.glow(.rubric)`: two stacked offset-free shadows), `Haptics` (`.hapticFeedback`: `sensoryFeedback` that stays silent when the Haptics setting is off; every haptic uses it), `DesignSpecimenView` (token check, previews only).
- `Etymology/` (built in milestone 5, all `nonisolated` value types plus a `Sendable` store):
  - `EtymologyStore`: GRDB read-only `DatabaseQueue` over the bundled file; synchronous sub-millisecond queries (`search`, `headwords(folded:)`, `homonyms`, `term(key:)`, `spine`, `parts`, `constellation`, `originLine`). `.bundled` falls back to an empty in-memory store, so missing data reads "Origin unknown". Injected as `@Environment(\.etymologyStore)` (default `.bundled`).
  - `Term` + `TermFlags`, `Constellation` + `Satellite`, `OriginLine` + `OriginFormatter` ("from Latin, a muscle", "from awe + -some", "Origin uncertain").
  - `WordLookup`: written form → headwords. Candidates: as written → irregular table ("did" → do) → `Inflection` suffix rules, applied twice ("settings" → set). A lowercase or exactly-as-written headword beats a capitalised one (did ≠ the acronym DID; "Paris" stays Paris); a base form with ancestors beats an exact match without any ("asked" → ask), if the base has 3+ letters. Mirrors `lookup()` in `report.py`.
  - `Fold` (`String.etymologyFold`, byte-for-byte the pipeline's `fold`, including case folding), `Inflection` (mirrors `inflection.py`).
- `Camera/`: `CameraSession`, `CameraPreview`, `CameraAccess` (milestone 10); `TextRecognizer`, `ContentWordFilter`, `PreviewMapping` (milestone 11); `WordTracker`, `WordReader`, `CameraMotion`, `FrozenFrame` (milestone 12).
  - `CameraSession` is an actor owning the `AVCaptureSession`, running on its own serial queue (custom executor), so `startRunning()` never blocks the main thread. The preview layer gets the session through `nonisolated(unsafe) let captureSession`. 1080p, continuous autofocus restricted to near, portrait buffers (`videoRotationAngle = 90`), `isDeferredStartEnabled = false`.
  - `FrameReceiver` (the video output's delegate) feeds the `WordReader`: camera motion ~15×/s (`CameraMotion`: Vision's stateful `TrackTranslationalImageRegistrationRequest`), full text reading ~3×/s, and a pre-blurred 480px `FrozenFrame` twice a second. At most one frame in flight per kind; sample buffers are never stored, and a pixel buffer is only lent (`sending`) to one Vision call.
  - `WordTracker` (pure, unit-tested) locks on: readings are matched to tracked words by fold + nearness so each keeps a stable id; a word shows after 2 sightings (misreads don't flash), survives misses for 0.9 s, and moves with the camera between readings. Readings are corrected for motion that happened while Vision was busy. Lift and suppression rules live here too (see Track below).
  - `WordReader`: the tracker behind a `Mutex`, plus auto-lift, a pending lift repeated until reading pauses, and **a fresh `AsyncStream` per `updates()` call**. Point's listening `.task` is cancelled whenever another screen covers it, which permanently ended the old single stream (the "recognition stops after Search" bug).
  - `TextRecognizer`: `RecognizeTextRequest` at `.accurate`, en-US, language correction, `minimumTextHeightFraction` 1/80 (the default 1/32 drops ordinary print); each content word's box from `boundingBox(for:)`, flipped to a top-left origin. `ContentWordFilter`: `NLTagger` lexical class over the whole line (nouns, verbs, adjectives, adverbs), minus helper verbs (is, were, had, …), letters only, 2+ characters; when the tagger returns no class (its model can be missing, as in Simulator) a function-word list decides; one tagger per frame.
  - Words are four-corner outlines (`WordQuad`, from the corners of Vision's `boundingBox(for:)`), tracked and blended corner by corner, so a tilted word keeps a snug, tilted highlight (`ScreenWord`: centre, size, angle; drawn with `rotationEffect`).
  - Mapping to the screen: each camera corner goes through the preview layer (`PreviewMapper`: portrait (x, y) is sensor (y, 1 − x), then `layerPointConverted(fromCaptureDevicePoint:)`). Plain aspect-fill arithmetic (`PreviewMapping`, still used for the debug still page) put boxes above their words on device, because the preview doesn't frame the image exactly like the output buffers.
  - `WordVocabulary`: only words Orior can say something about (a definition or an origin) get highlights or lift; misreads ("tresure") stay unmarked. Each spelling is looked up once, off the main thread.
  - No `FrameSource` protocol: in Simulator (and the recognizer test) a rendered `StillFrame.page()` is read by the same `TextRecognizer` and fed to the `WordReader` every 0.3 s like camera readings. DEBUG `-OriorStillText salary` prints a single word, which is how auto-lift is UI-tested; `-OriorStillAngle 30` turns the page to check tilted highlights.
  - `CameraAccess`: `.undetermined` (asked on first appear) / `.granted` / `.denied` / `.unavailable` (Simulator). DEBUG: `-OriorCameraAccess denied` forces the denied prompt for screenshots.
  - `CameraPreview` is a `UIViewRepresentable` hosting `AVCaptureVideoPreviewLayer`, because SwiftUI has no camera view.
- `Library/`: `RecentWord` (`@Model`; `record` keeps one entry per spelling, newest first, capped at 50, trimmed in memory because `fetchOffset` ignores unsaved inserts; `clearAll` deletes row by row, because `delete(model:)` skipped rows the context already held), `SavedWord` (`@Model`; `toggle` removes every copy, `unique` drops duplicates on read, ready for sync), `LibraryContainer.make(inMemory:)` (the one place the container is built; unit tests use it too, because SwiftData crashes when one process holds differently shaped models of the same classes), `Settings` (`SettingsKey` for `@AppStorage`; any key can be set from the scheme's launch arguments, e.g. `-floatingConstellation NO`), `Appearance` (System / Light / Dark, applied once in `RootView` with `preferredColorScheme`; returning to System works live).
- `Screens/`:
  - `Point/`: `PointView` (camera or still page, highlights, hint, denied prompt), `WordHighlights` + `WordHighlightStyle` (one button per recognised word at its mapped rect; eased between readings; hidden but kept under the sheet so the zoom can return to its word), DEBUG `StillFrame`.
  - `Lift/`: `WordSheet`.
  - `Search/`: `SearchView` (Recent via `@Query`, results as you type; the field focuses 0.45 s after appearing, since raising the keyboard during the push made it stutter), `SearchBar`.
  - `Explore/`: `ExploreView` (history, top bar, pan, open node, `ConstellationStage`), `ConstellationLayout` (pure), `ConstellationScene` (pure: one frame of glide/dissolve + drift), `Drift`, `ConstellationNodeView`, `NodeWidth` (measures spine cards with UIFont versions of the node fonts, because the layout needs widths before views exist).
  - `Shared/`: `Backdrop` (shows the pre-blurred frozen frame; no live `.blur`, which re-rendered every frame of a push), `WordRow`, `CapsuleButtonStyle`, `GlassCircleButton` (exact 44/56pt glass circle; `.buttonStyle(.glass)` sizes to the symbol and ignores an outer frame).
  - `Saved/`: `SavedView` (newest first; rows open Explore full screen, zooming from the row; swipe left to Unsave; "Words you save appear here." when empty).
  - `Settings/`: `SettingsView` (native `Form`, groups filled with the `glass` colour over `Backdrop`; toggles bound to `SettingsKey`; Clear recent searches asks first and is disabled when empty), `SourcesView` (credits on `paper`: Wiktionary/Kaikki with the dump date from `EtymologyStore.sourceDate()`, wordfreq, GRDB's MIT notice), `AppLinks` (feedback `mailto:` and App Store review URLs; placeholder address and app ID until release).
- `Resources/`: `Etymology.sqlite`, `Localizable.xcstrings`.

### State and navigation

- `OriorApp` creates `AppModel`, `EtymologyStore` and the `ModelContainer` once and injects them (the store via an `@Entry` environment value with a stable default).
- **Navigation:** `NavigationStack(path:)` rooted at `PointView`, with `Route` = `.search`, `.saved`, `.settings`, `.sources`. Explore is a `fullScreenCover` from whatever opens it (the word sheet, zooming from Explore; Saved, zooming from the row), so it isn't a route and closing it returns there. Pushed screens use native toolbar items, which get Liquid Glass automatically. Point hides the bar and places two `GlassCircleButton`s in the corners.
- **Word sheet:** `.sheet(item:)` at the root with the default glass background (no `presentationBackground`); the sheet sets its own detent. Explore opens as a cover over it. Every sense viewed is recorded in Recent.
- **SwiftData:** both stores are local only for now (2026-09-27: no paid developer account yet, so no CloudKit). When there is one: add the iCloud (CloudKit, container `iCloud.com.lorenzozemp.Orior`) and Push capabilities plus the `remote-notification` background mode, and give the saved store `cloudKitDatabase: .automatic` behind the Settings toggle (milestone 16). **Sync will be off by default** (decided 2026-09-27); the toggle applies on the next launch and its footer says so. Recents use a local-only configuration. CloudKit can't enforce `.unique`, so every attribute has a default and duplicates are removed on read by `key`.
- **Camera lifecycle:** the capture session runs only while Point is visible (nothing pushed, Explore not open, scene active); `PointView` drives it with `.task(id:)`. Reading (`WordReader.setActive`) also pauses while the sheet is up; restarting forgets old words but keeps suppression. Whenever the session stops, `FrameReceiver`'s latest frame becomes `AppModel.frozenFrame` for the blurred backdrops. In Simulator (no camera) debug builds show `StillFrame.page()`, read by Vision, and use it as the frozen frame. Camera prompt text: "Orior reads the words you point at to show where they came from. Images never leave your iPhone."
- **Point hint:** a small glass pill at the top: "Point at any word." over the camera; "Tap a word" once words are highlighted.

### Camera → Vision → NaturalLanguage

1. **Capture:** `AVCaptureVideoDataOutput` on a serial queue with `alwaysDiscardsLateVideoFrames`, and `isDeferredStartEnabled = false` (iOS 26+ defaults it to true, which delays frames). The delegate is `nonisolated` and throttled to about 6–8 fps.
2. **Recognise:** `RecognizeTextRequest.perform(on:orientation:)` at `.accurate`, which gives word-level boxes (`.fast` gives character boxes). Per-word `NormalizedRect`s come from `boundingBox(for: range)`. Only Sendable values cross to the main actor, and sample buffers are never retained.
3. **Filter:** `ContentWordFilter` keeps nouns, verbs, adjectives and adverbs (`NLTagger` lexical class over the whole recognised line, for context). Lemmas come from `WordLookup`, not NLTagger. Each `NLTagger` is used on one thread only, because taggers aren't thread-safe.
4. **Track:** `WordTracker` (built in milestone 12). No confirmed words → "Point at any word."; words → highlights and the "Tap a word" pill; **lift** when exactly one confirmed word is in view, held steady (IoU ≥ 0.6 with where the hold began, so camera motion resets it) for ≥ 0.5 s, with "Lift words automatically" on (`SettingsKey.liftAutomatically`, default on). A lifted word (tapped or automatic) stays suppressed until no tracked word with its spelling has existed for 0.4 s. A light haptic plays on lift (`SettingsKey.haptics`, default on).
5. **Map:** Vision's origin is lower-left. Apply `verticallyFlipped()`, rotate each portrait corner into sensor space, then `layerPointConverted(fromCaptureDevicePoint:)`, which handles the preview's crop.

### Lift animation

The sheet zooms out of the tapped (or auto-lifted) word's highlight: `.navigationTransition(.zoom(sourceID:in:))` with a `matchedTransitionSource` on each highlight. A New York text overlay that rose from the word was tried in milestones 6b–13 and removed on 2026-09-28: Lorenzo found the zoom alone "enough".

### Explore constellation

- **Layout:** a pure, unit-tested `ConstellationLayout`. The spine is centred top to bottom with a 24 pt gap; satellites alternate sides per ancestor (left a little above, right a little below, so branches curve), pushed down to clear each other; affix parts sit beside the word. It goes in a vertical `ScrollView`, centred when shorter than the screen.
- **Nodes and lines:** nodes are `Button`s with VoiceOver labels (language, form, gloss) and the `Glow` modifier. Lines are drawn in one `Canvas` behind the nodes.
- **Drift:** `TimelineView(.animation)` applies a small seeded sine offset. It's off with Reduce Motion or the Floating constellation setting off.
- **Re-centre:** one `TimelineView` drives both drift and re-centre (0.7 s ease-out cubic): `ConstellationScene` interpolates node frames between the old and new layouts by term key, fades newcomers in and leavers out, and the `Canvas` lines follow the same frames. (`withAnimation` can't move `Canvas` lines, so nodes would have glided while lines jumped.) Reduce Motion cross-fades instead of gliding. The timeline pauses when nothing moves.
- **History:** a stack in `ExploreView`; back walks it, then leaves. The top bar is a custom `GlassEffectContainer` (not toolbar items) so the back icon can glide between corners (`matchedGeometryEffect`) and the glass morphs (`glassEffectID` "leading"/"trailing"). The trailing pair is one `HStack` with a single `.glassEffect(in: .capsule)`; `glassEffectUnion` combined with the matched geometry drew a single stray circle.
- **Pan:** a `DragGesture` offsets the whole stage (`rest` + `drag`); release animates back with `.smooth`, clamping only the vertical rest to the content's bounds.
- **Open node:** each node sits in a resting-size slot and the open card overlays it, anchored to the slot's outer edge (side nodes grow inward, spine nodes evenly), so drift never makes it jump; it holds still while open.
- **Performance:** if the shadows are too costly on device, apply `drawingGroup()` to the node layer.

### Milestones (check in after each)

**Status:** milestones 0–4 done on 2026-09-25 (app setup; full etymology database built, tested and bundled); milestone 5 done on 2026-09-26 (Swift data layer, fixture tests, all queries < 3 ms in Simulator); milestones 6, 6b (Simulator part) and 7–8 built on 2026-09-27 (Search + Recent + word sheet, lift spike, Explore with drift/re-centre/history; layout, scene and Recent unit tests; search → sheet → Explore UI tests); milestones 9–10 built the same day (Saved + bookmarks, stored locally — iCloud sync deferred until a paid developer account; camera preview, permission states, frozen frame). Milestone 11 built the same day (Vision highlights, tap to sheet). Milestones 12–13 built on 2026-09-28 with fixes from device testing: locked-on tracking (no flashing), reading resumes after Search, smoother push to Search, auto-lift with suppression, highlights that tilt with the words; the lift overlay was removed in favour of the zoom alone. Milestone 14 built on 2026-09-30 (Settings, Sources and credits, appearance, one Haptics switch for every haptic; also fixed Clear recent searches, which never emptied Recent). Pending on device: tilted tracking, auto-lift feel, constellation performance, battery. Next: 15.

| # | Milestone |
|---|---|
| 0 | Project setup: Swift 6, GRDB, folders, colour sets, Typography/Metrics/Glow |
| 1 | Pipeline: fetch, languages, stage pass |
| 2 | Template parser, lineage walker, form folding + golden tests (salary, muscle, window, nice, disaster, quarantine, clue, robot, companion) |
| 3 | Enrich, build DB, report; measure size and review together |
| 4 | Overrides, trim to budget, commit DB |
| 5 | App data layer: store, lookup, spine/satellite queries (<20 ms) with fixture-DB tests |
| 6 | Search + Recent + word sheet (homonym switch, "Origin unknown") |
| 6b | Lift-animation spike |
| 7 | Explore static: layout, glows, lines, accessibility |
| 8 | Explore motion: drift, re-centre, history, Reduce Motion |
| 9 | Saved, bookmark, local SwiftData |
| 10 | Camera preview, permission states, still-image source, frozen frame |
| 11 | Vision word highlights, tap to sheet |
| 12 | WordTracker auto-lift and suppression |
| 13 | Real lift animation from camera coordinates |
| 14 | Settings, Sources, Rate, Feedback, Appearance, Haptics |
| 15 | Polish: Dynamic Type, VoiceOver, Instruments, icon, App Store prep; replace the `AppLinks` placeholders (feedback address, App Store ID) |
| 16 | iCloud sync of saved words (CloudKit), once there is a paid developer account; adds the Settings toggle row |

#### Milestone 15 polish list

Issues found so far, to work through in milestone 15 (found in the milestone 14 review on 2026-09-30 unless noted).

- **Release placeholders:** `AppLinks.feedbackAddress` (`feedback@example.com`) and `AppLinks.appStoreID` (`0000000000`) must be replaced. Add a guard so they can't ship, e.g. a test or `#if !DEBUG` assertion that fails while either is still a placeholder.
- **Wrong year for non-Gregorian calendars:** `EtymologyStore.sourceDate()` builds the date with `Calendar.current`, so a Buddhist-calendar user sees "2026 BE" (really 1483) on Sources and credits; Japanese gives a wrong era year. Use `Calendar(identifier: .gregorian)` with `timeZone = .current`, and read the test's components with a Gregorian calendar too.
- **VoiceOver reads the chevrons:** the `chevron.right` inside the Rate Orior and Send feedback `Link` rows (`SettingsView.linkRow`) is read aloud ("Forward"). Add `.accessibilityHidden(true)`. Part of the VoiceOver pass.
- **Stale comment:** `SettingsKey.haptics` still says "A light tap when a word lifts"; it now silences every haptic (see `.hapticFeedback`).
- **Low-value test:** `AppLinksTests.reviewLinkOpensTheWriteReviewPage` rebuilds the same string as the code. Check the parts instead (host `apps.apple.com`, path ends `id<appStoreID>`, `action=write-review`) or remove it.
- **Chevron colour vs spec:** link rows use `.tertiary` to match the native `NavigationLink` chevron above them; the spec says `inkMuted`. Decide and align the spec or the code.
- **Fixture date:** `EtymologyStoreTests.sourceDateIsTheDumpDay` hard-codes 2026-09-20; update it whenever the fixture is rebuilt from a newer dump.
- **Performance timing:** `EtymologyPerformanceTests.constellationFitsTheBudget` failed once (mother: 36 ms vs the 20 ms budget) while three simulators ran at once, then passed three times. Confirm with Instruments on device.
- **Centred titles at the largest text sizes:** the principal toolbar titles in `nodeForm` ("Sources and credits", "Saved") can truncate at AX5. Part of the Dynamic Type pass.
- **Device checks still pending** (from milestones 11–14): tilted tracking, auto-lift feel, constellation performance, battery, the word sheet opening at full height, Appearance switching back to System, and the Haptics toggle on a real iPhone.

## Project setup

- `Orior.xcodeproj`, targets `Orior`, `OriorTests`, `OriorUITests`. Bundle ID `com.lorenzozemp.Orior`.
- Groups are **file-system synchronized**, so new files on disk in `Orior/`, `OriorTests/`, `OriorUITests/` are picked up automatically.
- Build settings: iOS 27.0 deployment target, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, approachable concurrency on, string catalogs preferred. The target is Swift 6 language mode (switched in milestone 0).
- `TARGETED_DEVICE_FAMILY = 1` (iPhone only) and portrait-only orientation.
- GRDB is the only third-party package.

## Tooling

- Prefer the `xcode` MCP server for building, testing, previews and project edits, and `mcp__xcode__DocumentationSearch` for API questions. Apple's docs win over memory, especially for iOS 27 / Liquid Glass APIs.
- The `swiftui-expert` skill is useful for SwiftUI review and structure; when it conflicts with Apple docs, follow Apple.

## Build & test

`xcode-select` points at Command Line Tools, so every `xcodebuild` / `simctl` call needs `DEVELOPER_DIR`:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

xcodebuild -project Orior.xcodeproj -scheme Orior \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build

xcodebuild test -project Orior.xcodeproj -scheme Orior \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -collect-test-diagnostics never -parallel-testing-enabled NO
```

- Always pass `-collect-test-diagnostics never` (the default stalls for minutes on failure).
- Always pass `-parallel-testing-enabled NO` and use one simulator at a time: parallel clones plus a manual simulator overheat Lorenzo's laptop. Shut down the manual simulator before a test run.
- Unit tests use **Swift Testing** (`@Test`, `#expect`); UI flows use XCTest in `OriorUITests`.
- Keep tests that protect real behaviour: lineage queries, fold parity with the pipeline, inflections and lookup, the steady-hold / re-trigger logic, the data pipeline. Remove tests that don't.
- The camera doesn't work in Simulator. Anything camera-driven needs a device test on Lorenzo's iPhone, plus a way to feed a still image through the Vision pipeline for simulator and tests.
- Nothing is done until it builds, relevant tests pass, and UI is checked with simulator screenshots in both light and dark.

## Deferred decisions

- **Explore button contrast in light mode:** resolved 2026-09-27 by setting the capsule text in `paper` (see Lift).
- **Word sheet at full height (device only):** Lorenzo saw the sheet open at the large detent occasionally on device; not reproducible in Simulator. Guarded with a held detent selection (2026-09-27); confirm on device.
- Design-system READMEs mention iOS 26; the target is iOS 27, so use iOS 27 APIs.
