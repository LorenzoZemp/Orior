# Milestone 14: Settings — design

Approved in chat on 2026-09-30. Builds screen 6 of the flow (see CLAUDE.md → User flow → Settings) plus Sources and credits.

## Goal

A native Settings screen whose every control really changes the app, matching the Settings mockup, plus the Sources and credits page Wiktionary's licence requires.

**Done when:** it builds, unit and UI tests pass, and Settings and Sources have been checked in simulator screenshots in light and dark, including switching Appearance live.

## Decisions

| Question | Decision |
|---|---|
| Group style | Native `Form`, background hidden, over `Backdrop`; each section's rows filled with the `glass` colour as a plain translucent fill (no `glassEffect`, so no glass on content). |
| Haptics toggle scope | Every haptic: lift, Explore dive, Explore save, sense switch in the sheet. |
| Rate / Feedback | Both rows shown now, using placeholder constants in `AppLinks`. Replacing them is added to milestone 15's release checklist. |
| Feedback address | `feedback@example.com` placeholder. |
| iCloud row | Not shown until milestone 16. |
| Clear recent searches | Asks first (`confirmationDialog`), disabled when Recent is empty. |
| Sources background | Opaque `paper` (long reading: "stone reads"), not the backdrop. |

## Structure

- `Route` gains `.settings` and `.sources`; `RootView` maps them to `SettingsView` and `SourcesView`. Pushing pauses the camera through the existing path check.
- Point's gear `GlassCircleButton` is enabled and appends `.settings`.
- New files:
  - `Orior/Screens/Settings/SettingsView.swift`
  - `Orior/Screens/Settings/SourcesView.swift`
  - `Orior/Screens/Settings/AppLinks.swift`: `feedbackAddress`, `appStoreID`, and pure `feedbackURL(appVersion:build:systemVersion:)` / `reviewURL` builders.
  - `Orior/Library/Appearance.swift`: `enum Appearance: String, CaseIterable { system, light, dark }` with `colorScheme: ColorScheme?` and a display name.
  - `Orior/Design/Haptics.swift`: `.hapticFeedback(_:trigger:condition:)`, a wrapper over `sensoryFeedback` that returns `nil` when `SettingsKey.haptics` is off.
- `SettingsKey` gains `appearance` (default `system`).
- `EtymologyStore` gains `sourceDate() -> Date?`, reading `meta.source_dump_date` (nil in the empty store).

## Settings screen

- Title: centred toolbar `Text("Settings")` in `nodeForm`, as in Saved. Native back button.
- Section headers: `.oriorText(.label)` in `inkMuted`.
- Rows: SF Pro body (17pt), `ink`, 52pt minimum height, `hairline` separators, `listRowBackground(Color.glass)`.
- **Reading:** `Toggle`s tinted `verdigris` for Lift words automatically, Haptics, Floating constellation, bound with `@AppStorage` to the existing keys (defaults on).
- **Appearance:** `Picker` with `.pickerStyle(.segmented)`, labels hidden; System / Light / Dark.
- **Library:** "Clear recent searches" button in `rubric` (the screen's only rubric). Confirmation: title "Clear recent searches?", destructive "Clear", then `RecentWord.clearAll(in:)`. Disabled when there are no recents.
- **About:** "Sources and credits" (`NavigationLink(value: Route.sources)`), "Rate Orior" and "Send feedback" (`Link`s with a trailing `chevron.right` in `inkMuted`).
- **Footer:** centred `caption` in `inkMuted`, two lines: "Orior \(version) · Made with Love in Melbourne" (`CFBundleShortVersionString`) and "Camera images never leave your iPhone."

## Applying the settings

- **Appearance:** `RootView` applies `.preferredColorScheme(appearance.colorScheme)` once, covering the stack, the word sheet and Explore. Verify in Simulator that returning to System works, including with the sheet open. Fallback only if that fails: set the window scene's `overrideUserInterfaceStyle`.
- **Haptics:** replace the four `sensoryFeedback` call sites (`PointView` lift, `ExploreView` dive and save, `WordSheet` sense switch) with `.hapticFeedback`. `PointView`'s own `haptics` check moves into the helper.
- **Lift / Floating constellation:** already read by `PointView` and `ExploreView`; no change.

## Links

- Review: `https://apps.apple.com/app/id\(appStoreID)?action=write-review`.
- Feedback: `mailto:\(feedbackAddress)?subject=Orior%20feedback&body=…`, the body ending in a blank line then "Orior 1.0 (1) · iOS 27.0". Built with `URLComponents` so every part is percent-encoded.

## Sources and credits

A `ScrollView` on `paper`, centred title "Sources and credits" in `nodeForm`, sections separated by `hairline`s, each a `label` header plus `body` text (New York) with inline Markdown links tinted `verdigris` (links inside `Text` aren't underlined, so `ink` links would be invisible):

1. **Etymologies and definitions**: from Wiktionary, by its contributors, extracted with wiktextract via Kaikki.org. Orior's word database is adapted from it and shared under CC BY-SA 4.0. Links: Wiktionary, Kaikki.org, CC BY-SA 4.0. "Wiktionary dump of 20 September 2026" from `sourceDate()` (line omitted when nil).
2. **Word frequencies**: wordfreq by Robyn Speer, data under CC BY-SA 4.0. Link to the project.
3. **Software**: GRDB.swift, Copyright © 2015–2025 Gwendal Roué, followed by the full MIT permission notice in `caption` (copied verbatim from GRDB's `LICENSE`, shown with `Text(verbatim:)` so it stays out of the String Catalog).

## Testing

- Unit (Swift Testing):
  - `AppLinksTests`: the feedback URL is a `mailto:` to the address, with subject and body percent-encoded (spaces, "·", newlines) and containing the versions; the review URL contains the ID and `action=write-review`.
  - `EtymologyStoreTests`: `sourceDate()` reads 2026-09-20 from the fixture; the empty store returns nil.
- UI (XCTest):
  - Look up a word, open Settings from Point, Clear recent searches → confirm, open Search: Recent is gone.
  - Settings → Sources and credits shows the Wiktionary credit.
- Not tested: toggle bindings and the appearance mapping (SwiftUI's own behaviour).
- Visual: Settings and Sources in light and dark; Appearance switched live, back to System, with the sheet open.

## CLAUDE.md updates

- App structure: add `Settings/` (SettingsView, SourcesView, AppLinks), `Appearance`, `Haptics`.
- Remove the stale "`FrameSource` is a protocol" line under Camera.
- Milestone 15 row: add "replace `AppLinks` placeholders (feedback address, App Store ID)".
- Status line and project memory: milestone 14 done.
