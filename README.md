# Orior

**Point your iPhone at any printed word and trace its history back to its oldest root.**

**Orior** (Latin, *"I rise, I originate"* — the root of *origin*) is an offline-first iPhone etymology app built with SwiftUI, Liquid Glass, AVFoundation, Vision, and a bundled Wiktionary lineage graph.

`iOS 27.0+` · `Swift 6` · `Offline-first` · `526,240 English headwords`

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/point-dark.png">
        <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/point-light.png">
        <img alt="Point — live camera word highlights" src="docs/screenshots/point-light.png" width="200">
      </picture>
      <br><sub><b>Point</b> — Live word highlights</sub>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/lift-dark.png">
        <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/lift-light.png">
        <img alt="Lift — Liquid Glass word sheet" src="docs/screenshots/lift-light.png" width="200">
      </picture>
      <br><sub><b>Lift</b> — Word sheet & senses</sub>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/explore-dark.png">
        <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/explore-light.png">
        <img alt="Explore — interactive etymology constellation" src="docs/screenshots/explore-light.png" width="200">
      </picture>
      <br><sub><b>Explore</b> — Root constellation</sub>
    </td>
    <td align="center">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/search-dark.png">
        <source media="(prefers-color-scheme: light)" srcset="docs/screenshots/search-light.png">
        <img alt="Search — offline prefix search and recent history" src="docs/screenshots/search-light.png" width="200">
      </picture>
      <br><sub><b>Search</b> — Lookup & recent history</sub>
    </td>
  </tr>
</table>

---

## How It Works

Orior is built around three core moments — **Point**, **Lift**, and **Explore** — alongside **Search**, **Saved**, and **Settings**:

- **Point:** Launches straight into a full-screen AVFoundation camera preview. Vision (`RecognizeTextRequest`) and `NaturalLanguage` (`NLTagger`) detect printed content words—skipping function words like *"the"*, *"of"*, and *"a"*—and track four-corner `WordHighlight` outlines across camera motion and tilted pages. Tap any highlighted word, or hold steady on a single word for half a second to lift it automatically.
- **Lift:** Zooms the word out of its highlight into a Liquid Glass sheet showing its language, part of speech, and a concise definition. Words with multiple senses (*homonyms*) show dictionary-style superscripts (`¹ ² ³ ⁴`) that you can tap or swipe sideways to switch between. Entries without recorded ancestry degrade gracefully to *"Origin unknown"* or *"Origin uncertain"*.
- **Explore:** Opens an interactive constellation over a blurred, frozen backdrop frame. The spine reads top to bottom from the modern word back through attested ancestors and reconstructed proto-roots (for example, *salary* → *salārium* → *sāl* → *\*sḗh₂l*), while related English words sharing an ancestor (*sauce*, *salad*, *salsa*, *saline*, *saucer*, *salami*) drift alongside as cognate satellites. Tap any node to inspect its full meaning, or touch and hold to re-centre the constellation on that ancestor and navigate back through history.
- **Search & Saved:** Offline prefix search ranked by exact match and word frequency, automatic **Recent** history (deduplicated by spelling, capped at 50), and swipe-to-save bookmarks stored locally with SwiftData.
- **Private & Offline by Design:** All 526,240 English headwords, 724k terms, 929k lineage links, and 1,380 languages ship in a read-only bundled SQLite database queried via GRDB.swift in under 3 ms. Camera frames never leave your iPhone; there is no server, no account system, no analytics, and no ads.

---

## Architecture & Tech Stack

| Layer | Technology |
|---|---|
| **Platform & UI** | iOS 27.0+ (iPhone portrait), Swift 6 (`MainActor` default isolation), SwiftUI + Liquid Glass |
| **Camera & OCR** | AVFoundation (`AVCaptureSession`), Vision (`RecognizeTextRequest` + `TrackTranslationalImageRegistrationRequest`), `NaturalLanguage` (`NLTagger`) |
| **Etymology Store** | Bundled read-only SQLite queried synchronously via [GRDB.swift](https://github.com/groue/GRDB.swift) |
| **User Library** | SwiftData (`RecentWord` and `SavedWord` in separate local stores) |
| **Data Pipeline** | Python 3.13 (`uv`, `orjson`, `wordfreq`, `pytest`) building from Wiktionary via [Kaikki.org](https://kaikki.org) |

```text
Orior/
├── Orior/
│   ├── App/           # OriorApp, RootView, AppModel, Route
│   ├── Camera/        # AVFoundation session, Vision text recognition, motion & word tracking
│   ├── Design/        # Asset-catalog colour tokens, New York/SF Pro typography, glows, haptics
│   ├── Etymology/     # GRDB EtymologyStore, WordLookup, Fold, Inflection, Constellation models
│   ├── Library/       # SwiftData models (RecentWord, SavedWord), SettingsKey, Appearance
│   ├── Resources/     # Etymology.sqlite (Git LFS) & Localizable.xcstrings
│   └── Screens/       # Point, Lift, Explore, Search, Saved, Settings, Shared components
├── OriorTests/        # Swift Testing unit & performance suites + EtymologyFixture.sqlite
├── OriorUITests/      # XCTest end-to-end UI flows
└── Tools/etymology/   # Python pipeline that builds Etymology.sqlite from Wiktionary dumps
```

---

## Getting Started

### Prerequisites

- macOS with **Xcode 27+** and the **iOS 27.0+** SDK
- **Git LFS** (`brew install git-lfs`)

### 1. Clone and pull the database

`Orior/Resources/Etymology.sqlite` (~113.5 MB) is tracked with Git LFS so the app builds without running the Python pipeline:

```bash
git clone https://github.com/LorenzoZemp/Orior.git
cd Orior
git lfs pull
```

### 2. Build and run in Xcode

1. Open `Orior.xcodeproj` in Xcode. Swift Package Manager will resolve `GRDB.swift` automatically.
2. Select the **Orior** scheme and run on a physical iPhone or an iOS Simulator.

> [!NOTE]
> Because the iOS Simulator has no live camera, `DEBUG` builds render a sample printed page (`StillFrame.page()`) and feed it through the same Vision recognition pipeline.

Useful launch arguments for Simulator debugging and testing:

| Argument | Purpose |
|---|---|
| `-OriorUITestMode` | Uses an empty, in-memory SwiftData library |
| `-OriorStillText <text>` | Overrides the printed text shown in Simulator (pass a single word to test auto-lift) |
| `-OriorStillAngle <degrees>` | Rotates the still page to test tilted word highlights |
| `-OriorCameraAccess denied` | Forces the camera-permission denied state |
| `-appearance <system\|light\|dark>` | Sets the initial appearance (`System`, `Light`, `Dark`) |
| `-floatingConstellation <YES\|NO>` | Enables or disables constellation node drift |

### 3. Build and test from the command line

Check available devices with `xcrun simctl list devices available`, and set `DEVELOPER_DIR` if `xcode-select` points to Command Line Tools:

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

---

## Etymology Data Pipeline

The read-only database (`Orior/Resources/Etymology.sqlite`) and test fixture (`OriorTests/Fixtures/EtymologyFixture.sqlite`) are built by the Python pipeline in [`Tools/etymology/`](Tools/etymology/README.md) from Kaikki.org's raw all-languages wiktextract dump and `wordfreq` frequency scores.

- **Current dataset (dump `2026-09-20`, schema v2):** 526,240 English headwords, 724,357 terms, 929,339 lineage links, 1,380 languages (~113.5 MB).
- **Reading coverage** across the 50,000 most common English content words (see [`Tools/etymology/reports/report.md`](Tools/etymology/reports/report.md)):
  - **96.3%** of lifts reach a non-English ancestor
  - **77.1%** reach a reconstructed proto-root
  - **74.4%** display at least one cognate satellite

To rebuild the database from scratch:

```bash
cd Tools/etymology
uv sync
uv run python -m orior_etym
uv run pytest
```

See [`Tools/etymology/README.md`](Tools/etymology/README.md) for pipeline stages, lineage guard rails, override rules, and fixture generation.

---

## Data Sources, Attribution & License

- **Etymologies and definitions:** Adapted from [Wiktionary](https://en.wiktionary.org) (written by Wiktionary contributors), extracted with [wiktextract](https://github.com/tatuylonen/wiktextract) via [Kaikki.org](https://kaikki.org). Shared under **CC BY-SA 4.0**.
- **Word frequencies:** From [wordfreq](https://github.com/rspeer/wordfreq) by Robyn Speer (data licensed under **CC BY-SA 4.0**), drawing on the freely available [SUBTLEX](http://crr.ugent.be/programs-data/subtitle-frequencies) word lists by Marc Brysbaert et al., [OpenSubtitles](https://www.opensubtitles.org), [Google Books Ngrams](https://books.google.com/ngrams), Wikipedia, ParaCrawl, and the Leeds Internet Corpus.
- **SQLite access:** Powered by [GRDB.swift](https://github.com/groue/GRDB.swift) by Gwendal Roué (MIT License).

`Orior/Resources/Etymology.sqlite` is distributed under the **Creative Commons Attribution-ShareAlike 4.0 International License (CC BY-SA 4.0)** — see [`Tools/etymology/LICENSE-DATA.md`](Tools/etymology/LICENSE-DATA.md) for full details.

The Orior app and pipeline source code are licensed under the **MIT License** — see [`LICENSE`](LICENSE).
