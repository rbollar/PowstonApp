# Accessibility: Energy Controller for Powston

Started 2026-12-13 under the shared App Store submission checklist
(`~/Developer/Bollar_Apps/asc-submission-checklist.md`, "Accessibility review and claims"). Rick: *"Let's make sure
we review accessibility for all apps and claim what we've earned on ASC with the next submission."* And when it took
effect: *"Noting that each app can be at a different place in the continuum, but we aspire to best practice."*

## Status

- **No review yet, and nothing claimed.** App Store Connect showed no accessibility declarations for Powston on
  2026-12-13. The first review is due before the first submission after 1.4.1.
- VoiceOver and Voice Control have to be checked by a person, Rick, on a real iPhone, Watch and Apple TV. The Studio
  simulators can run the app, but nobody listens there or speaks commands.

## Device types

Labels are set per device type for the whole App Store record, so they cover whatever version is on sale.

| Device type | Applies? | Why |
|---|---|---|
| iPhone | yes | the iOS app, 1.4.1 |
| Watch | yes | the watch app, embedded in the iOS app |
| Apple TV | yes | tvOS 1.0 is on sale under the same record and bundle id. Last built January 2026 (1.0.1 (4)); the source is `PowstonTV`. |
| iPad | n/a | the app target is `TARGETED_DEVICE_FAMILY = 1` (iPhone only), so iPads run it as an iPhone app |
| Mac, Vision | n/a | not offered |

Apple TV has no build in progress. Reviewing it means a tvOS build, or Rick choosing to leave Apple TV unclaimed,
which is always allowed.

## Results

A setting counts only if a person can finish every common task with it.

| Feature | iPhone | Watch | Apple TV |
|---|---|---|---|
| VoiceOver | not checked | not checked | not checked |
| Voice Control | not checked | n/a (no Voice Control on watchOS) | n/a |
| Larger Text | not checked | not checked | not checked |
| Dark Interface | not checked | not checked | not checked |
| Differentiate Without Color Alone | not checked | not checked | not checked |
| Sufficient Contrast | not checked | not checked | not checked |
| Reduced Motion | not checked | not checked | not checked |
| Captions, Audio Descriptions | n/a (no media) | n/a | n/a |

Check against Apple's criteria before marking anything n/a. Voice Control on watchOS and tvOS especially.

### Common tasks (draft, for Rick to confirm)

- **iPhone:**
  - Sign in, or try demo mode, and pick a site.
  - Read the Dashboard: battery, solar, grid, house and prices.
  - Read the Prices forecast.
  - Open History for a day and a week.
  - Read Decisions, and open Profit Intelligence › Battery ROI.
  - Ask a question in Ask.
  - Turn price alerts on and set a threshold.
  - Start and cancel an override.
  - Open the leaderboard.
- **Watch:** see the battery and price; open the complication's app.
- **Apple TV:** see the site's dashboard.

## Early signals from the code (2026-12-13, counted with grep; not a review)

| Target | Swift files | Files with `accessibilityLabel` | `.font(.system(size:))` uses | Reduced Motion handling |
|---|---|---|---|---|
| Powston (iPhone) | 120 | 12 | 103 | none |
| Watch app | 6 | 0 | 12 | none |
| Apple TV | 5 | 0 | 56 | none |

- **Larger Text is the likely gap.** Fixed-size fonts don't scale with the user's text size. Each use needs either a
  text style (`.body`, `.caption`…) or `@ScaledMetric`, or a reason it's fine as it is.
- **VoiceOver:**
  - Most custom charts, gauges and icon-only buttons have no label.
  - Charts made with Swift Charts get some audio graph support for free. Custom-drawn ones don't.
- **Dark Interface:**
  - The app has an appearance setting (`ContentView.swift`, `.preferredColorScheme`).
  - The checklist needs the app to follow the system's dark mode, which "System" in that setting should do. Worth
    confirming it's the default.
- **Differentiate Without Color:** buy, sell and spike states rely on red and green in several places. Check each
  against `accessibilityDifferentiateWithoutColor`.

## Recipe

- Read the current declarations, from the build box (team key):
  `GET /v1/apps/6757072169/accessibilityDeclarations`. Each row has `deviceFamily`, `state` and one `supports…` flag
  per feature.
- To publish: deeplog's `Scripts/asc_accessibility.py` (status, set, publish, discard; a dry run by default) is the
  model. Publish only what Rick approved, with the submission, then read the declarations back.

## Open

- Rick confirms the common tasks above.
- Decide whether Apple TV is reviewed (it needs a tvOS build) or left unclaimed.
- The first review pass, on the build for the next submission after 1.4.1.
