# AGENTS.md

This guide outlines the product design, technical architecture, data pipeline, and build conventions for **Orior** for AI coding agents and human contributors.

## Project

**Orior** (Latin, *"I rise, I originate"*, the root of *origin*) is an offline-first iPhone etymology app. Point the camera at any printed word and Orior shows where it came from: its lineage back through the languages that shaped it, plus related English words that share its root.

- **Platform:** iPhone only, SwiftUI, iOS 27.0 minimum (Liquid Glass). Use iOS 27 APIs directly; do not add availability checks unless the deployment target changes.
- **Feel:** Modern, scholarly, minimal — refined like a Roman sculpture.
- **No server, no accounts, no ads:** Everything runs locally from a bundled, read-only SQLite database.

### Hard constraints

- **Clear, Apple-first code:** Favour conventional, straightforward Apple-framework solutions over clever abstractions. Write brief comments explaining *why* non-obvious decisions exist.
- **Offline-first:** Everything works offline from the bundled `Etymology.sqlite` dataset. The only optional cloud piece planned is iCloud (CloudKit) sync of saved words.
- **Minimal dependencies:** Use Apple frameworks first. [GRDB.swift](https://github.com/groue/GRDB.swift) is the only third-party Swift package; avoid adding dependencies unless clearly justified.
- **Privacy is a feature:** Camera images never leave the device. Never add analytics or telemetry that touch camera content. The Settings footer commits: *"Camera images never leave your iPhone."*
- **Portrait only:** The project targets iPhone only (`TARGETED_DEVICE_FAMILY = 1`), in portrait orientation.
- **Graceful data degradation:** Wiktionary etymologies are heterogeneous and sometimes incomplete. Degrade gracefully (`"Origin unknown"`, `"Origin uncertain"`) and never surface an error state for missing etymology data.
- **Consult Apple docs:** For iOS 27, SwiftUI, Liquid Glass, Vision, or AVFoundation API details, consult Apple's official documentation rather than relying on memory.

## User flow (six screens)

Three core moments (**Point**, **Lift**, **Explore**) plus **Search**, **Saved**, and **Settings**. Each screen has one job.

### 1. Point (camera, launch screen)
- Launches straight into a full-screen live camera preview. No onboarding, no tab bar.
- Exactly two controls, both 56pt round `GlassCircleButton`s inset `space-6` from the edges: **Search** (`magnifyingglass`) bottom-left, **Settings** (`gearshape`) bottom-right. Never add a third bottom control.
- Top glass pill hint: shows `"Point at any word."` when no words are recognised, and transitions to `"Tap a word"` once words are highlighted.
- When several content words are recognised, each gets a tappable `WordHighlight`; function words (`"the"`, `"of"`, `"a"`, etc.) are skipped. Tapping a highlight opens the word sheet.
- When a single confirmed content word is held steady for ~0.5 s, Orior **lifts** it automatically (when `"Lift words automatically"` is enabled). After dismissing the sheet, that word stays suppressed until it leaves the frame.
- Per-word bounding boxes come from **Vision** on a custom **AVFoundation** camera (`DataScannerViewController` is ruled out because it only provides line-level geometry).

### 2. Lift (word sheet) — the signature moment
- The lifted word zooms out of its `WordHighlight` into a Liquid Glass sheet at the **medium detent** (`radius-lg`, concentric with the device). Motion uses smooth ease-out with no bounce.
- Sheet contents, centred, top to bottom: language and part of speech (`label`, `inkMuted`, e.g., `"ENGLISH · NOUN"`) → headword (`headword`) → 32pt `hairline` rule → one-line definition (`body`, `inkMuted`) → full-width **Explore** capsule in `rubric`.
- A word with no data shows `"Origin unknown"` in place of the definition and hides **Explore**. A word with a definition but no ancestors keeps its definition, adds `"Origin unknown"` (or `"Origin uncertain"`) in `caption`, and hides **Explore**.
- **Homonyms:** Dictionary-style superscript numbers (`¹ ² ³ ⁴`) appear below the label line only when multiple senses exist (selected in `ink`, others in `inkMuted`). Swiping sideways also switches senses: the headword tracks the finger, flies off one edge, and the next slides in from the opposite edge while label and definition cross-fade.
- **Close:** 44pt glass `xmark` button top-left (`role: .close`).
- **Height:** Held at `.medium` (`.large` at accessibility Dynamic Type sizes) via a detent selection binding when any sense has ancestors, keeping the word block centred above **Explore**; otherwise shrinks to fit content (`.height`). The meaning slot reserves the height of the longest sense so switching senses never shifts the headword.
- The **Explore** capsule label uses `paper` text for contrast against `rubric` in both light and dark modes.

### 3. Explore (constellation)
- **Spine first:** The path from the current word back to its oldest root reads top to bottom (e.g., *salary* → *salarie* → *salārium* → *sāl* → *\*sḗh₂l*). Spine nodes are joined by a 1pt line in `ink` at 28% opacity.
- **Satellites:** Related English words sharing an ancestor (*sauce*, *salad*, *salsa*, *saline*, *saucer*, *salami*) drift beside the spine, attached to their parent with a gentle S-curve in `verdigris` at 45% opacity.
- **Glows:** Nodes glow instead of using borders: current word `glow-rubric`, oldest root `glow-gilt` (form in `gilt`), satellites `glow-verdigris` (form in `verdigris`), other spine nodes `glow-ink`.
- **Background:** A frozen, pre-blurred camera frame (`Backdrop`) under the constellation, falling back to `paper`. Never run a live camera feed behind Explore.
- **Sizing:** Spine cards fit their words (104–176pt wide, measured from form, language, and gloss); satellites are 88×56pt in columns beside the spine, stacked 24pt apart. Every spine step is shown, scrolling vertically when taller than the viewport.
- **Satellite label:** `"via"` + branch language (shortened, e.g., `"via Proto-Germanic"`, `"via Ancient Greek"`), omitted when the branch came directly from the ancestor's own language or English.
- Node language uses the `label` font sizing/tracking without uppercasing so long names like `"Proto-Indo-European"` fit cleanly.
- Drift stops when Reduce Motion is active or `"Floating constellation"` is turned off.
- **Navigation:** Opens as a full-screen cover zooming from **Explore** on the word sheet (or from a row in **Saved**); closing returns to the caller.
- **Interaction:**
  - Tap a node to open it in place (280pt card: form, language, full meaning, `"Touch and hold to explore"`), dimming the rest; tap anywhere to close.
  - Touch and hold a node to re-centre into its own constellation (pushing onto Explore's internal history stack with a haptic).
  - Drag anywhere to pan 1:1; on release it springs back smoothly, clamping vertical scroll within bounds for tall spines.
- **Top bar:** Custom `GlassEffectContainer` with 44pt glass buttons. On the first layer, back (`chevron.left`) sits top-left and save (`bookmark` / `bookmark.fill`) sits top-right. When deeper in history, `xmark` appears top-left to exit Explore while `chevron.left` glides top-right into a single glass capsule paired with save to step back up one layer. Accessibility labels: `"Save word"` / `"Unsave word"`.

### 4. Search
- Frozen, blurred `Backdrop`. Back (`chevron.left`) top-left; `bookmark` top-right pushes **Saved**.
- Glass `SearchBar` (`"Search any word"`), followed by matching results or the **Recent** list with a quiet `Clear` action.
- Rows (`WordRow`): headword over a one-line origin (`"from Latin, wages"`). Saved words show a trailing `bookmark.fill` in `inkMuted`.
- Trailing swipe action (left swipe only) reveals a `verdigris` **Save** / **Unsave** button.

### 5. Saved
- Centred New York title `"Saved"` with native back button. Same `WordRow` style with a trailing `chevron.right`; tapping opens Explore full screen zooming from the row. Trailing swipe reveals **Unsave**. Empty state reads `"Words you save appear here."`

### 6. Settings
- Same `Backdrop`; native back button and centred New York title `"Settings"`.
- Native `Form` with rows tinted `Color.glass`:
  - **Reading:** Lift words automatically (default on), Haptics (default on), Floating constellation (default on).
  - **Appearance:** System / Light / Dark segmented `Picker`.
  - **Library:** Clear recent searches (confirmation dialog, the single `rubric` element on the screen, muted and disabled when Recent is empty).
  - **About:** Sources and credits (Wiktionary/Kaikki.org attribution required by CC BY-SA 4.0, wordfreq + underlying corpora, GRDB.swift MIT notice), Rate Orior, Send feedback.
- **Footer** (`caption`, `inkMuted`, centred): `"Orior <version> · Made with Love in Melbourne"` and `"Camera images never leave your iPhone."`

## Design system

### Principles
1. **Refined like a Roman sculpture:** Restraint, precision, proportion. When unsure, remove something.
2. **The word is the hero:** New York (`.serif`) for everything you read; SF Pro for everything you operate.
3. **Glass floats, stone reads:** Liquid Glass only for hovering chrome (controls, navigation, sheets). Long reading (e.g., Sources and credits) sits on opaque `paper` / `paperRaised`. No glass on glass.
4. **Colour is pigment, used sparingly:** `rubric` appears at most once per screen.
5. **Chiselled edges, not shadows:** Hairlines separate content. The only exception is the constellation, where nodes glow; glows never appear elsewhere.
6. **Motion has weight:** Smooth, weighted ease-outs with no bounce. The constellation drifts gently; it never wobbles.

### Colour tokens

Defined as asset-catalog colour sets in `Orior/Assets.xcassets/` with light/dark appearances, referenced via Xcode's generated symbols (`Color.paper`, `.rubric`, etc.) rather than raw hex in views.

| Token | Light | Dark | Use |
|---|---|---|---|
| `paper` | `#F4EFE6` | `#141110` | Background (travertine / Pompeian fresco black); never pure white/black |
| `paperRaised` | `#FBF8F2` | `#1E1A18` | Opaque surfaces for long reading |
| `glass` | `rgba(250,246,238,0.62)` | `rgba(36,31,28,0.58)` | Floating chrome tint / Settings row fill; prefer system Liquid Glass (`glassEffect`) for floating controls |
| `ink` | `#231B17` | `#EFE8DB` | Primary text |
| `inkMuted` | `#6E6258` | `#A89C8E` | Secondary text |
| `hairline` | `rgba(35,27,23,0.12)` | `rgba(239,232,219,0.14)` | Dividers, thin edges |
| `rubric` | `#8E2A22` | `#D0685A` | Primary accent (Pompeian red): Explore button, highlights, current node, Clear. **Never** use for a trailing swipe action (reads as Delete) |
| `rubricSoft` | `#EFD9CF` | `#3A1C18` | Pressed highlight fill (pair with `ink`, never `rubric`) |
| `verdigris` | `#3F6B6E` | `#86B9B8` | Secondary accent: satellites, Save swipe, toggles |
| `gilt` | `#A98325` | `#D6B456` | Oldest root accent only; decorative, never body text |

`WordHighlight` always uses the **light** rubric colours regardless of system appearance because it renders over real printed paper.

### Glows (constellation only)
- `glow-rubric`: `0 0 6px rgba(208,104,90,0.45), 0 0 26px rgba(208,104,90,0.35)`
- `glow-gilt`: `0 0 6px rgba(214,180,86,0.45), 0 0 26px rgba(214,180,86,0.35)`
- `glow-verdigris`: `0 0 16px rgba(134,185,184,0.22)`
- `glow-ink`: `0 0 18px rgba(239,232,219,0.07)`

Implemented in `Orior/Design/Glow.swift` using two stacked offset-free `.shadow(color:radius:)` modifiers (SwiftUI blur radius ≈ half CSS blur). `shadow-glass` (`0 8px 32px rgba(27,24,20,0.12)`) belongs to floating camera chrome only.

### Typography

System fonts only; no font files ship. Implemented via `.oriorText(_:)` in `Orior/Design/Typography.swift` using scaled system text styles so Dynamic Type works throughout.

| Style | Font | Default size / line height | Weight |
|---|---|---|---|
| `headword` | New York | 40 / 44 | Semibold |
| `title` | New York | 28 / 34 | Semibold |
| `nodeForm` | New York | 20 / 26 | Semibold |
| `body` | New York | 17 / 24 | Regular |
| `label` | SF Pro | 13 / 18 | Semibold, uppercase, tracking 0.06em |
| `caption` | SF Pro | 12 / 16 | Regular |

- **Uppercase is for `label` only:** Interface section headers and the sheet's language/POS line are uppercase with tracking. Words, headwords, forms, glosses, rows, and buttons preserve dictionary casing.
- Old-language forms (*salārium*, *sāl*, *\*sḗh₂l*) use **italic** New York; modern English forms are upright.
- Typed search input uses New York 17pt; placeholder and icon use `inkMuted`.
- Satellite forms use New York 17pt semibold.

### Spacing, radii, and components

- **Spacing (`Space`):** `s2` (8), `s4` (16), `s6` (24), `s10` (40).
- **Radii (`Radius`):** `sm` (10), `md` (20), `lg` (34, concentric sheet corners), capsule (buttons, search bar).
- **Control sizes (`ControlSize`):** `cameraButton` (56), `navButton` (44), `searchBar` (52).
- **SF Symbols in use:** `magnifyingglass`, `gearshape`, `chevron.left`, `chevron.right`, `bookmark`, `bookmark.fill`, `bookmark.slash`, `xmark`.
- Prefer native SwiftUI controls wherever close to spec; dropping a bespoke flourish is preferable to breaking native behaviour.

### Voice & copy
Curious, precise, brief — a knowledgeable friend, never a lecturer. Definitions and glosses fit on one line. State uncertainty plainly (`"Origin uncertain"`, `"Origin unknown"`). Use sentence case for all copy; only `label` styling is uppercase.

## Technical foundations & product rules

- **Text recognition:** Custom AVFoundation camera + Vision (`RecognizeTextRequest` at `.accurate`) for per-word bounding boxes (`DataScannerViewController` only yields lines).
- **Word handling:** `NaturalLanguage` (`NLTagger`) filters content words (nouns, verbs, adjectives, adverbs) over full recognised lines. Because iOS's built-in lemmatiser often returns nothing for isolated words, `WordLookup` deterministically checks the written form, Wiktionary's irregular `inflections` table (`"geese"` → `"goose"`), and `Inflection` suffix rules (applied up to twice, e.g., `"settings"` → `"set"`).
- **Coverage:** Every single-word English Wiktionary headword with an etymology (~526k headwords across senses), including place names and mythological/historical names; personal given names and surnames are excluded where identifiable.
- **Affixed & compound words:** The spine follows the base word (*unhappy* → *happy* → …); affixes/side parts sit alongside the current word.
- **Satellites:** English words only, limit 6, closest shared ancestor first, then `wordfreq` frequency. Offensive/vulgar/derogatory terms can be looked up directly (and appear on exact search matches) but never appear as satellites or prefix suggestions.
- **Origin line:** Names the oldest *attested* ancestor, skipping proto-reconstructions (`salary` → `"from Latin, wages"`).
- **Search & Recent:** Case- and diacritic-insensitive prefix match (`etymologyFold`), exact match first, then common frequency order (`terms_common` index). Every viewed sense is recorded in Recent, newest first, de-duplicated by spelling, capped at 50.
- **Localisation:** English UI only for v1; copy lives in `Orior/Resources/Localizable.xcstrings`.
- **Licensing separation:** Wiktionary text is CC BY-SA 4.0 (and GFDL), and `wordfreq` data is CC BY-SA 4.0. `Orior/Resources/Etymology.sqlite` is therefore distributed under CC BY-SA 4.0 with attribution in `Tools/etymology/LICENSE-DATA.md` and Settings → Sources and credits. Keep the dataset pipeline and output cleanly separated from the app source code.
- **Swift 6:** Swift 6 language mode with `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; camera, Vision, and `EtymologyStore` code opt out explicitly via `nonisolated`.

## Architecture

### Data pipeline (`Tools/etymology/`, Python 3.13 via `uv`)

- **Source:** Kaikki's raw all-languages wiktextract dump (`https://kaikki.org/dictionary/raw-wiktextract-data.jsonl.gz`, ~2.9 GB compressed). Never use the deprecated English-only JSONL; ancestor pages (Latin, Old French, Old English, `Reconstruction:` proto-languages) reside in the all-languages dump with their own `etymology_templates`.
- **Language metadata:** Wiktionary language modules parsed into the committed `Tools/etymology/data/languages.json`. Etymology-only codes (e.g., `xno`, `la-lat`, `la-med`) map to a parent full language (`xno` → `fro`).
- **Frequency:** `wordfreq` Zipf scores for plain alphabetic English forms (capitalised duplicates of lowercase words receive 0).
- **Dependencies:** `orjson`, `wordfreq`, `pytest`; TOML overrides via stdlib `tomllib`. `raw/` and `work/` are gitignored.
- **Run:** `cd Tools/etymology && uv run python -m orior_etym [--skip-fetch]` (then `uv run pytest`). Review `Tools/etymology/reports/report.md` after each rebuild.
- **Pipeline stages (`orior_etym/`):**
  1. `fetch`: Downloads the raw dump and Wiktionary language modules; records sha256 and dump date in `data/source.json`.
  2. `languages`: Parses Lua modules into `data/languages.json`.
  3. `stage`: Parallel streaming pass into `work/stage.sqlite`, indexed by `(lang, folded form)`.
  4. `templates`: Pure parser converting legacy `inh`/`bor`/`der`/affix templates and newer `ety`/`etymon` syntax into typed steps (`cog`/`ncog`/`doublet`/`etyl` ignored; `-` terms recovered from prose when an entry exists).
  5. `lineage`: Walks words back into one shared graph (at most one `is_base` parent per node; cycle-free; proto-language inheritance guard rails; prose list guard rails; affix fallback for dead ends inside English's own line; homonym disambiguation by `id=` sense ID, capitalisation, and ancestor glosses).
  6. `overrides`: Applies `overrides/core.toml` fixes inside the lineage walk at top priority.
  7. `enrich`: Shortens glosses/definitions, computes `origin_term_id`, orders homonyms.
  8. `build`: Writes `Orior/Resources/Etymology.sqlite`, runs `VACUUM`, prints size.
  9. `report`: Generates `reports/report.md` with coverage metrics, golden words, suspected breaks, and 200 sample lineages.
- **Git LFS:** `Orior/Resources/Etymology.sqlite` (~113.5 MB, schema v2, dump `2026-09-20`: 526,240 headwords, 724k terms, 929k links, 1,380 languages) is tracked via Git LFS (`.gitattributes`), so a clean clone builds without running Python once `git lfs pull` has fetched it.
- **Reading coverage** (weighted across the 50,000 most common English words, content words only): 66.8% reach 5+ steps, 18.4% 3–4 steps, 12.2% 1–2 steps, 1.6% no ancestor, 1.0% not found; 96.3% reach a non-English ancestor, 77.1% reach a reconstructed root, and 74.4% have at least one satellite.
- **Test fixture:** `uv run python -m orior_etym.build --reuse-graph --fixture` regenerates `OriorTests/Fixtures/EtymologyFixture.sqlite` (~1.1 MB) for `FIXTURE_WORDS` in `build.py`. Rebuild it whenever the schema or lineage rules change.

### Database schema (read-only; accessed via GRDB)

```sql
languages(code TEXT PRIMARY KEY, name TEXT NOT NULL, reconstructed INTEGER NOT NULL)
terms(id INTEGER PRIMARY KEY, key TEXT NOT NULL,   -- key = "lang:word:etym" (e.g. "la:salarium:1"), stable across rebuilds
      form TEXT NOT NULL, fold TEXT NOT NULL,        -- form = display ("salārium", "*sḗh₂l"); fold = lowercased, diacritic-free
      lang TEXT NOT NULL, pos TEXT,                  -- pos for English only
      gloss TEXT, definition TEXT,                   -- gloss: non-English one-liner; definition: English one-liner
      etym INTEGER NOT NULL DEFAULT 1, homonym INTEGER NOT NULL DEFAULT 1,
      frequency REAL NOT NULL DEFAULT 0,             -- wordfreq Zipf, English only
      flags INTEGER NOT NULL DEFAULT 0,              -- 1 offensive, 2 proper noun, 4 reconstructed, 8 origin uncertain, 16 headword
      origin_term_id INTEGER)                        -- oldest attested ancestor before affix split or reconstruction
links(child_id, parent_id, relation, is_base, ord, PRIMARY KEY(child_id, parent_id)) WITHOUT ROWID
inflections(fold TEXT PRIMARY KEY, lemma TEXT NOT NULL) WITHOUT ROWID
-- indexes: links_parent on links(parent_id), terms_fold on terms(lang, fold),
--   and partial terms_common on terms(frequency DESC, fold) for fast short-prefix search.
-- meta(key, value): schema_version, source_dump_date, source_sha256, build_date, relations, licence
```

- **Spine:** Recursive CTE walking `links` where `is_base = 1`.
- **Satellites:** Computed at runtime in `EtymologyStore.constellation(for:)` (mirrored by `satellites()` in `report.py`) so re-centring works on any ancestor node.
- **Stability across rebuilds:** User data (`RecentWord`, `SavedWord`) stores `term.key`, never row `id`, since row IDs change on rebuilds.

### App structure (`Orior/`, file-system synchronized groups)

- `App/`: `OriorApp` (creates `ModelContainer`, supports `-OriorUITestMode` in-memory container), `RootView` (`NavigationStack`, `.sheet(item:)`, global appearance), `AppModel` (`@Observable`), `Route` (`.search`, `.saved`, `.settings`, `.sources`).
- `Design/`: Asset-catalog colour sets + `Typography`, `Metrics`, `Glow`, `Haptics`, `DesignSpecimenView` (previews only).
- `Etymology/`: `nonisolated` value types and `Sendable` `EtymologyStore` (sub-millisecond synchronous GRDB queries; `.bundled` falls back to `.empty()` if the SQLite file is missing), `Term`, `Constellation`, `OriginFormatter`, `WordLookup`, `Fold`, `Inflection`.
- `Camera/`: `CameraSession` (actor on its own serial queue, with `FrameReceiver`), `CameraPreview` (with `PreviewMapper`), `CameraAccess`, `CameraMotion`, `FrozenFrame`, `TextRecognizer`, `ContentWordFilter`, `PreviewMapping`, `WordTracker` (pure, unit-tested), `WordReader` (`Mutex` + per-consumer `AsyncStream`), `WordVocabulary`.
- `Library/`: `RecentWord`, `SavedWord`, `LibraryContainer`, `SettingsKey`, `Appearance`.
- `Screens/`: `Point/` (includes `#if DEBUG` `StillFrame`), `Lift/`, `Explore/`, `Search/`, `Saved/`, `Settings/`, `Shared/`.
- `Resources/`: `Etymology.sqlite`, `Localizable.xcstrings`.

### Key implementation notes

- **Camera → Vision → NaturalLanguage:** `AVCaptureVideoDataOutput` disables deferred start (`isDeferredStartEnabled = false`) and discards late frames. `RecognizeTextRequest` runs at `.accurate` (`minimumTextHeightFraction = 1/80`). `WordTracker` confirms words after 2 sightings, tolerates brief 0.9 s misses, compensates for translational camera motion between readings, tracks four-corner `WordQuad` geometry into preview coordinates (`PreviewMapper`), auto-lifts a sole steady word (`IoU ≥ 0.6` for `≥ 0.5 s`), and suppresses re-lifting until absent for `0.4 s`.
- **Explore constellation:** `ConstellationLayout` (pure, unit-tested) places the spine top-to-bottom and alternates satellites on left/right columns with collision avoidance. One `TimelineView` drives both seeded sine drift and 0.7 s ease-out cubic re-centring interpolation (`ConstellationScene`), updating both `Canvas` edges and SwiftUI node frames in lockstep. Open node cards anchor to each node's outer edge so drift never shifts an open card.
- **SwiftData stores:** Recents and Saved live in separate `ModelConfiguration`s inside `LibraryContainer`. Attributes carry defaults and `SavedWord.unique(_:)` deduplicates by `key` to stay compatible with optional future CloudKit sync.

## Project setup, build & test

- **Xcode project:** `Orior.xcodeproj`, targets `Orior`, `OriorTests`, `OriorUITests` (`com.lorenzozemp.Orior`).
- **Groups:** File-system synchronized — new files under `Orior/`, `OriorTests/`, or `OriorUITests/` are picked up automatically.
- **Swift:** Swift 6 language mode, `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
- **Git LFS:** Ensure `git lfs pull` has been run so `Orior/Resources/Etymology.sqlite` (~113.5 MB) is materialized rather than a pointer file.

### Build & test commands

If `xcode-select` points to Command Line Tools, set `DEVELOPER_DIR` to Xcode. Check available iOS 27 simulators first (`xcrun simctl list devices available`), and run tests on one simulator at a time to keep resource usage low:

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

# Build
xcodebuild -project Orior.xcodeproj -scheme Orior \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build

# Run unit and UI tests
xcodebuild test -project Orior.xcodeproj -scheme Orior \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -collect-test-diagnostics never -parallel-testing-enabled NO
```

- Always pass `-collect-test-diagnostics never` and `-parallel-testing-enabled NO`.
- Unit tests use **Swift Testing** (`@Test`, `#expect`) against `OriorTests/Fixtures/EtymologyFixture.sqlite`; UI flows use **XCTest** in `OriorUITests/`.
- **Simulator debug launch arguments:** Debug builds render `StillFrame.page()` through the real Vision pipeline in Simulator. Supported launch arguments include `-OriorUITestMode` (in-memory SwiftData), `-OriorStillText <text>`, `-OriorStillAngle <degrees>`, `-OriorCameraAccess denied`, `-appearance <system|light|dark>`, and `-floatingConstellation <YES|NO>`.
- **Verification:** Always verify changes by building, running relevant unit/UI tests, and inspecting UI output in both light and dark appearances (camera-dependent behaviour requires testing on a physical iPhone).

## Open polish items

- Replace release placeholders in `Orior/Screens/Settings/AppLinks.swift` (`feedbackAddress` and `appStoreID`), and guard against shipping placeholders in release builds.
- Build `EtymologyStore.sourceDate()` using `Calendar(identifier: .gregorian)` so non-Gregorian system calendars render the correct dump year in `SourcesView`.
- Hide decorative trailing `chevron.right` images in `SettingsView.linkRow` from VoiceOver (`.accessibilityHidden(true)`), and align link chevron styling with the design spec.
- Audit principal toolbar titles (`"Saved"`, `"Sources and credits"`) at accessibility Dynamic Type sizes (AX5) to prevent truncation.
- Strengthen `AppLinksTests.reviewLinkOpensTheWriteReviewPage` to validate URL structure rather than reconstructing the same literal format string.
- Complete physical iPhone checks for tilted highlight tracking, auto-lift feel, constellation GPU/shadow performance (Instruments), battery impact, word sheet detent stability, live Appearance switching back to System, and Haptics toggle behaviour.
- Enable optional iCloud (CloudKit) sync for `SavedWord` behind a Settings toggle (off by default) using container `iCloud.com.lorenzozemp.Orior`.
