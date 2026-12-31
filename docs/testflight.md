# TestFlight: Energy Controller for Powston

## Submitting to the App Store

Every App Store submission follows the shared checklist in `~/Developer/Bollar_Apps/asc-submission-checklist.md`
(in effect 2026-12-13; all apps agreed, and Rick approved). Its accessibility review applies from the first submission
after 1.4.1, and the results go in `docs/accessibility.md`. For Powston, the pre-release check in step 2 is
`Scripts/studio_check.sh` on the build's commit, or on one differing from it only in docs, with every line PASS and
`result=PASS`.

## App Store readiness check (2026-12-06, read-only)

Asked by the Bollar Apps session: is 1.4 (19) ready for the App Store? Nothing was uploaded or submitted.

- **Build 19:** `VALID`. Beta App Review is `APPROVED` (submitted 2026-11-13). It's `IN_BETA_TESTING` for both internal and external groups, and it expires 2027-02-11. Builds 14–18 are expired. The "WAITING_FOR_BETA_REVIEW" entries below are out of date.
- **App Store versions:** only iOS 1.2 and 1.0 and tvOS 1.0 exist, all `READY_FOR_SALE`. There's no 1.4 version yet. 1.3 never reached the store, so 1.4's What's New has to cover the 1.3 (14) list as well as Ask.
- **A crash on 19:** a TestFlight crash report from 2026-12-02 (iPhone19,7, iOS 27.3) says "Opened and swiped away". `GET /betaFeedbackCrashSubmissions/{id}/crashLog` returns 404, so the API has no log for it and the cause is unknown. Check Xcode Organizer or the device.
- **China:** `CHN` is `CANNOT_SELL` (175 territories listed). AUS, NZL and USA are available. Recipe: `GET https://api.appstoreconnect.apple.com/v2/appAvailabilities/6757072169/territoryAvailabilities?limit=200&include=territory` (v2, so not through `req`, which adds `/v1`).
- **Versions in the project:** iPhone app, widget, watch app and watch widget are 1.4 (19). tvOS is 1.0 (4), and Top Shelf is 1.0 (1) under `com.bollar.PowstonTV.PowstonTopShelf`.
- **`-AskProbe`:** at 3d9157b (build 19) its only uses are the two `#if DEBUG` blocks in `AskView.swift` and `DashboardView.swift`. `SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG …"` is set only in the project's Debug configuration, so Release compiles them out. That's the same mechanism the 2026-11-13 binary check confirmed for "Use Dev Server". Build 19's binary itself is gone: the build box's `/tmp/powston-tf.*` folders have been emptied.
- **Privacy manifest:** the repo has no `PrivacyInfo.xcprivacy`. Ask Rick whether the upload emails for 15–19 carried ITMS-91053.
- **Git:** gitea works again: `rick/powston-app` on harriet's gitea. HTTPS had failed with "Repository not found" because this Mac had no gitea login. Since 2026-12-06 the keychain holds the token "mac-mini-dev-sessions" (scope write:repository) for the Gitea user `dev-push`, a collaborator on powston-app and TrueOffset only. `.git/config` sets `credential.https://gitea.bollar.com.username dev-push`. Rick approved pushing to GitHub and gitea, and both are at 6dbecf8.

## Status (2026-11-13)

- **1.3 (11), iPhone: prepared, not uploaded.** It carries the October work (`docs/api-review-2026-10.md`: Amber, Battery ROI, Data Diagnosis, Tuning extras, P2P labels) plus the Debug-only guard below. It goes to **Internal Testing** first, so it can be tried on a device before any external group.
- Rick, 2026-11-13, on the plan "1.3 (11); commit the October work and send it to Internal Testing only; limit the developer option to debug builds; push secret as its own job; iPhone first; build on the build box after checking with deeplog-01": "I basically agree … Agree with the other decisions."

## Build 19 crash, 2026-12-01: main-thread watchdog (0x8BADF00D)

Rick, 2026-12-06: "the phone is connected to this mac". The log came off the iPhone with `devicectl`. The TestFlight feedback "Opened and swiped away" (2026-12-02) points to it. It's the only Powston crash log on the phone.

- **Log:** `Retired/Powston-2026-12-01-111134.ips`, 1.4 (19), iPhone19,7, iOS 27.3 beta (24C5049f), slice UUID `9314FFB3-4F2E-3730-AD83-7062797F7E75`. It was launched at 11:11:00 and killed at 11:11:34 (+13:00).
- **Termination:** FRONTBOARD `0x8BADF00D`, "scene-update watchdog transgression … exhausted real (wall clock) time allowance of 10.00 seconds", ProcessVisibility Background. This is **not** the old 0xdead10cc file-lock crash: there are no other Powston crash logs on the phone since the GRDB suspension fix (1.3 (14)).
- **Main thread, symbolicated** with the build box's `~/dsyms/powston/1.4-b19/Powston.app.dSYM` (UUID matches):
  - `ActionItemsView.refresh(force:)` (ActionItemsView.swift:297)
  - → `ActionItemsEngine.refreshActionItems` (ActionItemsEngine.swift:79)
  - → `collectFromDecisionEfficiency` (:215)
  - → `DecisionEfficiencyAnalysis.analyzeDecisionEfficiency` (DecisionEfficiencyAnalysis.swift:99)
  - → `analyzeMissedOpportunities`
  - → Foundation `JSONDecoder.decode`
  - → `JSONScanner`
- **Cause:** `DecisionEfficiencyAnalysis` is `@MainActor`. It analyzes every action record synchronously and keeps its result as JSON in UserDefaults (`getCachedResult` decodes it on the main thread). When the app went to the background in the middle of it, the main thread couldn't answer the scene update within 10 s.
- **Not gated:** the Action Items card (`ActionItemsDashboardCard`) is on the Dashboard in Release, in four places in `DashboardView.swift`. Only the Strategy card on Decisions is behind the Debug-only Experimental Features switch.
- **Symbolicate:**
  ```
  ssh admin@10.0.0.2 'xcrun atos -arch arm64 -o ~/dsyms/powston/1.4-b19/Powston.app.dSYM/Contents/Resources/DWARF/Powston -l 0x100000000 -i 0x100<offset in hex> …'
  ```
  The offsets are the `imageOffset` of the Powston frames in the .ips JSON.
- **Get crash logs off the phone:**
  ```
  xcrun devicectl device info files --device <udid> --domain-type systemCrashLogs | grep Powston
  xcrun devicectl device copy from --device <udid> --domain-type systemCrashLogs --source Retired/<file>.ips --destination <file>
  ```

### The fix (for build 20)

Rick, 2026-12-06, choosing among "move the analysis off the main thread and keep the card", "hide the card in store builds" and "submit 19 as it is": "1".

- **Decision Efficiency and Bargain Hunter** (`DecisionEfficiencyAnalysis.swift`, `BargainHunterAnalysis.swift`) each split into a main-actor wrapper and a `nonisolated` `compute`.
  - The wrapper keeps the published state and the UserDefaults cache.
  - `compute` runs in `Task.detached(priority: .utility)`, and Debug builds assert it isn't on the main thread.
  - It reads with `PowstonDataStore.readActions(queue:…)`, `fetchActions`' body moved verbatim into a `nonisolated static`, since a GRDB `DatabaseQueue` can be read from any thread.
  - Bargain Hunter had the same pattern (main-actor fetch plus `decisionValues` per record) in the same Action Items refresh.
- **Decode once:** `ActionRecord.decisionValues` runs `JSONDecoder` over the whole `values_json` on every read. Decision Efficiency now decodes each record once and hands the values to the `hasForecastData` count and to the missed and achieved passes. The pass bodies are otherwise unchanged.
- **One run at a time:** a second caller with the same config (the Dashboard card and the full view share `ActionItemsEngine`) waits for the run already in flight.
- **Isolation (default MainActor):**
  - `ActionRecord`, its GRDB extension, `DecisionValues` and its private helpers, `AnalysisConfig`, the result types, and `Array<Double>.average` are `nonisolated`.
  - `ActionRecord.init(from: InverterAction)` and `AnalysisConfig.from(site:)` stay `@MainActor`.
  - The Studio build has no warnings in these files. Its only new warning is a linker note from incremental derived data.
- **Suspension:** the database isn't in WAL mode. GRDB's suspension (`checkForSuspensionViolation`) aborts every statement on a suspended database except those that release locks, reads included. So a background read in flight when iOS suspends the app is interrupted instead of holding a lock, and 0xdead10cc stays fixed. That read comes back empty, so the analysis returns nil. `ActionItemsEngine` then leaves that source's items out without a message, and caches the result for 5 minutes. Accepted for now (open item).
- **Serial queue:** a `DatabaseQueue` runs one access at a time, so a main-actor database call made during the background read waits for that read to finish. That's bounded by the read alone, which is no worse than before, but the main thread can still wait briefly.
- **Timing log:** each `compute(queue:)` prints `… timing: N records, read X ms, analysis Y ms`, so a device run gives numbers.
- **Progress text:** the wrapper shows the existing "Loading data..." instead of the per-step strings, because the steps now run where they can't update published state.
- **Tests:** `PowstonTests/AnalysisOffMainTests.swift`, the first real tests. Six Swift Testing tests run both analyses detached on fixture records:
  - counts;
  - the 100-forecast minimum;
  - no data;
  - no imports;
  - one that pairs each record with its own decoded values. Interleaved floors of 10 and 58 give exactly 30 missed and 60 achieved exports, and each opportunity carries its own row's floor.

  Nothing tests `runAnalysis`'s hop to the detached task. The device run is the proof.
- **Studio checks:**
  - `offmain1`: green, but with new isolation warnings.
  - `offmain2`: all PASS.
  - `offmain3`: the pairing test didn't compile (`achievedOpportunities` is optional).
  - `offmain4`: all PASS, with no warnings in the changed files. "Test run with 7 tests in 2 suites passed", which is the six new tests plus the template `example()`.
- **Still to prove:** on Rick's phone with real data, open the app and leave it within 30 seconds, a few times.
- **Open:**
  - The same main-thread fetch remains in `HistoryView` (line 184), `SavingsBreakdownAnalysis` (line 204) and `ArbitrageAnalysis` (line 52). They're not part of this crash; fix them later.
  - An interrupted background read silently drops Action Items sources for 5 minutes.

## 1.4 store listing fact-check (2026-12-06)

Bollar Apps drafted the 1.4 store text in `~/Developer/Bollar_Apps/powston-1.4-store-listing/`. Checked against the code at bfa2e83 and App Store Connect (read-only):

- **iPad:** the Powston app target is `TARGETED_DEVICE_FAMILY = 1`, so it's iPhone only. iPads run it as an iPhone app. No iPad screenshot set is needed.
- **Ask, iOS versions:** the button shows on iOS 26 or later with the Apple Intelligence toggle on (the default). iOS 27 uses PCC. iOS 26, or no PCC, or no quota, uses the on-device model ("limited mode"). Without Apple Intelligence the sheet shows an unavailable view. The button shows in demo mode too.
- **What reaches PCC:** the question plus the tools' results (site data). Nothing is stored.
- **Watch:** it gets credentials from the iPhone, then calls the Powston API itself. There's no `WKRunsIndependentlyOfCompanionApp`, so it installs only with the iPhone app. Store 1.2 already ships it, so "the watch app is back" applies only to TestFlight testers.
- **The live 1.2 listing:**
  - keywords "powston,solar,battery,energy,grid,inverter,pricing,power,kwh,sungrow,sigenergy,saj";
  - promotional text "Monitor and manage battery, solar, and grid energy using Powston";
  - subtitle "Battery & Energy Control";
  - screenshots: APP_IPHONE_67 ×10 and APP_WATCH_ULTRA ×2;
  - privacy policy https://apps.bollar.org/#privacy. The 1.2 Review Notes point to an API key in the review sign-in fields.
- **Privacy, for Rick:** the shared policy says "Nothing is transmitted to the developer", but price-alert registration sends the APNs token, state, network, tariffs, market costs and thresholds to push.bollar.com (since 1.2). Ask now sends site data to Apple PCC. The policy and the App Privacy label need a look.
- Recipe (read-only): `appStoreVersions?filter[versionString]=1.2` → `appStoreVersionLocalizations` → `appScreenshotSets`, plus `appInfos/{id}/appInfoLocalizations` for the privacy URL.

## Builds sent (2026-11-13)

- **1.4.2 (23), 2026-12-31:** unset price alerts use the value shown (bed3c20, `docs/price-alert-thresholds.md`), the Prices tab crash (721d973), override confirmation (9fa0846, 9509425), watch complications (68a1713), no key fragment on the watch (adb6dde), and key removal signing out the widget, watch and Apple TV (df43ef3). Rick: "Yes to both" on the refresh before sending an override, and on uploading for internal testing only.
  - Studio check `build23` on 57c906e: all PASS.
  - Shipped as for 22, from `git archive 57c906e` (22's copy is `~/powston.b22`). Xcode 27A9275, iphoneos27.1 SDK, dSYMs in `~/dsyms/powston/1.4.2-b23`. In the uploaded .ipa, the watch app and the watch widgets both carry `group.com.bollar.powston.watch`.
  - Status: VALID 09:25 Brisbane; build id d594031b-2dae-440b-af03-1670bfa22902. "No non-exempt encryption"; What to Test has a "1.4.2 (23)" list, then 22's. Internal Testing only.
  - Real-device results not recorded yet: complications (steps in 68a1713) and key removal (steps in df43ef3). Rick asked for the push on 2026-12-31: "commit and push".

- **1.4.1 (22), 2026-12-13:** the leaderboard fix (29b9dae, `docs/leaderboard-rates.md`): Powston's `/api/rates` now appends unranked own sites as `eligible: false` stubs, which emptied the leaderboard in every build up to 1.4 (21). 1.4 (21) was already released on the App Store, so this is 1.4.1. Rick: "Let's prepare and ship a 1.4.1 to TF." Internal Testing only.
  - Signed commits: the SSH agent was empty after the Mac restarted on 2026-12-12, so both commits were signed straight from the key file with `git -c user.signingkey=$HOME/.ssh/id_ed25519 commit …`, which Rick approved. No config changed. `ssh-add --apple-use-keychain ~/.ssh/id_ed25519` restores normal signing.
  - Studio check `build22` on e39b7ed: all PASS (22 tests).
  - Shipped as for 21, from `git archive e39b7ed` (21's copy is `~/powston.b21`). Xcode 27A9275, iphoneos27.1 SDK, dSYMs in `~/dsyms/powston/1.4.1-b22`.
  - Status: VALID 06:11 Brisbane; build id e6ef329b-ade7-492a-8cdb-0b92f4ce0c65. "No non-exempt encryption"; What to Test has a "1.4.1 (22)" line asking testers to check each leaderboard period, then 21's lists. Added to Internal Testing: IN_BETA_TESTING. External READY_FOR_BETA_SUBMISSION, not submitted. There's no App Store version 1.4.1 yet.
  - Rick's device test, 2026-12-13: "Leaderboard is working." The Bollar Apps session has the build id.
  - Rick: "Add it to external testing and have bollar apps prepare for app store." Added to External Testing and POSTed `betaAppReviewSubmissions`: WAITING_FOR_REVIEW, and the build's external state is WAITING_FOR_BETA_REVIEW. Unlike 20, it didn't skip review, presumably because 1.4.1 is a new version. The Bollar Apps session prepared App Store version 1.4.1 (bf8d61ac-4a6e-400e-a588-fbf24825d42a): PREPARE_FOR_SUBMISSION, manual release, build 22 attached. What's New: "Fixes the leaderboard showing no data." 1.4's listing, the 6 iPhone and 2 Watch Ultra screenshots, and the review notes carried over. Submitted for App Review by the Bollar Apps session at Rick's request ("Send it for review."): WAITING_FOR_REVIEW, review submission 267595bc-5401-4570-904d-aa165441b7fa. Release was manual.
  - **Released on the App Store.** Rick, 2026-12-20: "1.4.1 has been released." The public App Store lookup (`https://itunes.apple.com/lookup?id=6757072169&country=au`) shows 1.4.1 with a release date of 2026-12-13T21:05:52Z, which is 2026-12-14 07:05 Brisbane.

- **1.4 (21), 2026-12-08:** the Decisions trace summary fix (bc12735, which the 1.4 Decisions screenshot shows; see `docs/store-screenshots.md`) and re-registering with the push server at launch while price alerts are on (e1814cf). Rick: "Yes to your questions" on "push bc12735, then bump to build 21, upload it to Internal Testing through the build box, and write up docs/store-screenshots.md" and on committing the re-registration change. Internal Testing only: no external groups, no beta review.
  - Studio check `build21` on 63b7c52: all PASS (17 tests).
  - Shipped as for 20, from `git archive 63b7c52` into a fresh `~/powston` (20's copy is `~/powston.b20`). Xcode 27A9275, iphoneos27.1 SDK, dSYMs in `~/dsyms/powston/1.4-b21`.
  - Status: VALID 07:09 Brisbane; build id c4e668bb-4613-4866-b2f9-ac5eb12c9870. "No non-exempt encryption"; What to Test has a "1.4 (21)" section (Decisions trace, price alerts), then 20's crash fix and the 1.4 (19) and 1.3 (14) lists. Added to Internal Testing: IN_BETA_TESTING. External state READY_FOR_BETA_SUBMISSION, not submitted.
  - Attached to the 1.4 App Store version in place of 20 by the Bollar Apps session, with the six new screenshots, after Rick's "Yes" there (2026-12-08). External Testing and submission wait for Rick.
  - A real push re-registration can only be seen on a TestFlight build (only the build box writes the push secret): open 21 with price alerts on and check the push server log for a register from the device.

- **1.4 (20), 2026-12-07:** the build 19 crash fix (e88e7b5) and privacy manifests (cfad5d3). Rick: "yes" to "Bump to build 20, add the privacy declaration file, and upload to Internal Testing only?" Internal Testing only: no external groups, no beta review, until Rick's device test passes (open the app and leave within 30 s, a few times).
  - Studio check `build20` on cfad5d3: all PASS.
  - Status: VALID 13:44 Brisbane; build id 54374efc-a8d0-49c3-9e39-2a80ddf24204. "No non-exempt encryption", What to Test set (a "1.4 (20)" line asking testers to open the app and leave within 30 s a few times, then the 1.4 (19) and 1.3 (14) lists), added to the Internal Testing group: IN_BETA_TESTING. External state READY_FOR_BETA_SUBMISSION, not submitted.
  - Released to external testers the same day. Rick: "Yes. Release to testers." (before his own device test). Added to External Testing and POSTed `betaAppReviewSubmissions`: the submission says WAITING_FOR_REVIEW, but the build's external state went straight to IN_BETA_TESTING, as 1.4 (19) was already approved. 19 stays IN_BETA_TESTING, not expired.
  - Rick's device test, 2026-12-07: "Phone didn't crash on app switching test." Build 20 attached to the iOS 1.4 App Store version (0ab8f0ee-8daf-47ea-9b44-842a3b07b78f, PREPARE_FOR_SUBMISSION, manual release), which the Bollar Apps session prepared with the listing text and demo-mode review notes. Not submitted. Before submitting, Rick publishes the App Privacy label (Data Not Linked to You: Device ID, Coarse Location, Other Data) in the web UI. The apps.bollar.org policy is live (ffdfd59).
  - Shipped from the dev Mac: `git archive HEAD` into a fresh `~/powston` on the box (build 19's copy is `~/powston.b19`). Then over ssh, `cd ~/powston && export DEVELOPER_DIR=$HOME/xcode-ga/Xcode.app/Contents/Developer && read -r KEYCHAIN_PW && export KEYCHAIN_PW && ./Scripts/tf_ship_ios.sh > ~/powston_tf.log 2>&1`, with the password on stdin. Each app runs its own uploads (Rick, through the Bollar Apps session). The password comes from `KEYCHAIN_PW` or the default in DeepLog's `Scripts/tf_archive_upload.sh`, as TrueOffset's `Scripts/tf_release.py` `password()` reads it. Rick approved that read: "yes". The ASC key is in the box's environment.
  - Archive: Xcode 27A9275, iphoneos27.1 SDK, dSYMs in `~/dsyms/powston/1.4-b20`. The export needed no watch re-signing. 19 warnings, none in the changed files: HistoryView 1325/1423, LiveActivityManager (6×, the ActivityAttributes conformance), RetailerComparisonView 303, appintentsmetadataprocessor.
  - The .ipa has PrivacyInfo.xcprivacy in Powston.app, the widget, the watch app and the watch widgets, plus GRDB's and Starscream's.
  - The manifests declare no tracking and UserDefaults (CA92.1, 1C8F.1). The app also declares file timestamps (C617.1, the database size) and, for opt-in price alerts, Device ID, Coarse Location and Other Data, not linked, for App Functionality. ASC's App Privacy label still says Data Not Collected. The Bollar Apps session recommends Data Not Linked to You with those three types; that needs Rick's approval before 1.4 is submitted.

- **1.4 (19), 2026-11-14:** for Amber sites, Ask's price forecast continues past Powston's window with Amber's forecast. Rick: "Go ahead." 18 expired while still WAITING_FOR_BETA_REVIEW; 19 is in Internal Testing and submitted for external review (WAITING_FOR_BETA_REVIEW).

- **1.4 (18), 2026-11-14:** Ask lists show bullets, and tonight questions get the 24-hour forecast. Rick: "Yes". 17 expired while still WAITING_FOR_BETA_REVIEW; 18 is in Internal Testing and submitted for external review (WAITING_FOR_BETA_REVIEW).

- **1.4 (17), 2026-11-14:** after 16 showed PCC refusing every request (error 32031). Readable errors, a PCC check after the first failure, and cleaner price wording. Rick: "Make those changes." 16 expired while still WAITING_FOR_BETA_REVIEW; 17 is in Internal Testing and submitted for external review (WAITING_FOR_BETA_REVIEW).

- **1.4 (16), 2026-11-14:** the Ask fixes after Rick's test of 15 (see `docs/private-cloud-compute.md`, "Build 15 on Rick's iPhone"). Rick: "Yes, that's fine" to shipping 16 and expiring 15. 15 expired while still WAITING_FOR_BETA_REVIEW; 16 is in Internal Testing and submitted for external review (WAITING_FOR_BETA_REVIEW). What to Test adds a "Since build 15" line asking testers to screenshot any error.

- **1.4 (15), 2026-11-14:** Ask (Private Cloud Compute chat, see `docs/private-cloud-compute.md`) on top of 1.3 (14). Built on the box (Xcode 27.1, iOS 27.1 SDK) with the new "Powston iOS AppStore 1.4" profile (5YLC36WSGT) that carries `com.apple.developer.private-cloud-compute`. Rick: "Send it to TF", then "burn 14 and add 15", because Apple won't review a second build while one waits. 14 expired while still WAITING_FOR_BETA_REVIEW; 15 is in Internal Testing and submitted for external review (WAITING_FOR_BETA_REVIEW). Its What to Test covers Ask, then the 1.3 (14) list. The app-level review notes now add that Ask uses Private Cloud Compute or the on-device model, works in demo mode with sample history, and can't control the inverter.

All builds are 1.3, built on the build box with Xcode 27.1 and answered "no non-exempt encryption". Rick: "Answer it that way."
- **(11):** the October work. In Internal Testing.
- **(12):** the rotated push secret. In Internal Testing.
- **(13):** adds Acknowledgements. Was submitted for Beta App Review, then **expired** before review. Rick: "Burn 13 and submit 14 with complete test notes."
- **(14):** the background crash fix, the watch app (embedded, with its sources, under the 1.2 bundle ids) and the watch's iCloud store fix. In Internal Testing and submitted to **External Testing** for Beta App Review; WAITING_FOR_BETA_REVIEW.
  - What to Test (complete for 1.3; the P2P line added while in review after Rick: "I think this includes removing LV p2p tracking and management." The removal is 460cb65, 2026-08-27):
    > What's new in 1.3 (14):
    > - Fixes a crash that could happen while the app was in the background.
    > - The Apple Watch app is back. Open it after signing in on your iPhone; it should show your site.
    > - Amber Electric support alongside Localvolts. Your retailer, prices and cost comparison should match your plan.
    > - Battery ROI: open it from Profit Intelligence and check yesterday, the last 7 days and the last 30 days.
    > - Data Diagnosis in Controller Health, for each inverter.
    > - Localvolts peer-to-peer trading is gone: Peer Power contracts, trade history and the counterparty map. Localvolts sites still get settlement, cash flow and the retailer comparison.
    > - Tuning shows two more settings when your site provides them.
    > - Limited export and import show as "Ltd Exp" and "Ltd Imp" in the actions table.
    > - Settings > About > Acknowledgements has a link to the source code and the open-source licenses.
    > - Notifications sign in again behind the scenes. Tell us if price or controller alerts stop arriving.
    >
    > Please tell us if anything looks wrong, especially your retailer, the Battery ROI figures, the watch app, and whether the app still crashes after you leave it in the background.
  - App-level beta review notes: "No account needed: on the Dashboard, tap Try Demo Mode to explore the app with sample data. Controls that change an inverter are off in demo mode."
  - To expire a build: `PATCH /builds/{id}` with `expired: true`.
- **Ship recipe:** `git archive HEAD` to `admin@10.0.0.2:powston/`, then `Scripts/tf_ship_ios.sh` there, with KEYCHAIN_PW on stdin and `DEVELOPER_DIR=~/xcode-ga/...`. Check with deeplog-01 first, because the box is shared with DeepSix. To release: answer encryption on the build, set `betaBuildLocalizations` whatsNew, add the groups, then POST `betaAppReviewSubmissions`.

## App Store Connect

- **App:** "Energy Controller for Powston", app id 6757072169, bundle `com.bollar.Powston`, team J56G3UQQLN.
- **On sale:** iOS 1.2 and 1.0, and tvOS 1.0 (the Apple TV app shares the iPhone's record and bundle id).
- **Last builds:**
  - iOS 1.2.2 (5–10), 2026-02-10 to 2026-03-20, all expired.
  - tvOS 1.0 (4, 5) and 1.0.1 (4), January 2026.
- **Beta groups:**
  - Internal: Battery Debug, Internal Testing, Watch, iPad.
  - External: External Testing.
- **Read-only lookup** (from the build box, using TrueOffset's API helper):
  ```
  ssh admin@10.0.0.2 'cd ~/trueoffset/Scripts && python3 -c "from asc_profile import req; print(req(\"GET\",\"/apps?filter[bundleId]=com.bollar.Powston\"))"'
  ```
  `req` takes paths without `/v1`.

## Versions

- **1.3 (11):** set on the iPhone app, its widget, the watch app and the watch widgets (Debug and Release).
- **tvOS targets:** untouched at 1.0 (4).

## Watch and Apple TV (checked 2026-11-13)

Rick, 2026-11-13: "I don't think we have any AppleTV changes but we need to figure out how to reconnect TV and watch."

- **What the store has:** iOS 1.2 (build 1, 2026-01-18) lists Apple Watch support on the App Store (`itunes.apple.com/lookup?id=6757072169` gives `Watch4` in `supportedDevices`), so that build carried the watch app. tvOS 1.0 is for sale from build 5 (2026-01-10). Both were signed with Xcode-managed "Team Store" profiles, so they were built in Xcode on the Mac, not with a script.
- **Watch, the break:** no committed version of the project embeds the watch app (the first commit after January is 2026-02-10), so 1.3 (11–13) ship without it. An App Store 1.3 built this way would take the watch app away from current users.
- **Watch, the fixes (3521819, 7b5e259, c9ab566):**
  - An "Embed Watch Content" phase (`$(CONTENTS_FOLDER_PATH)/Watch`) and a dependency on the watch target in the Powston target (ids `A1B2C3D4E5F647A8B9C0D1F3`–`F6`).
  - The watch app and watch widgets targets had **no source folders attached** in any committed project, so they built as empty bundles with no executable. `PowstonWatch Watch App/` and `PowstonWatchWidgetExtension/` are now synchronized groups of those targets (`…F7`–`F9`, Info.plist excepted for the widgets).
  - Bundle ids are back to what 1.2 shipped: `com.bollar.Powston.watch` and `com.bollar.Powston.watch.PowstonWatchWidget`. ASC refused `…watchkitapp`: "Attempting to change bundle identifier from com.bollar.Powston.watch to com.bollar.Powston.watchkitapp is disallowed" (90477).
- **Apple TV, the break:** `PowstonTV/TVAPI.swift` and `TVContentView.swift` use `RefreshableAPI` and `SmartRefreshManager` (`Powston/Services/SmartRefreshManager.swift`, written for both platforms), but the file was never added to the PowstonTV target, so tvOS hasn't built since early 2026.
- **Apple TV, the fix (3521819):** `SmartRefreshManager.swift` added to the PowstonTV sources (`A1B2C3D4E5F647A8B9C0D1F2`). The tvOS Release simulator build succeeds.
- **Apple TV changes since 1.0:** the TV code was last committed in the 2026-02 snapshots, after tvOS 1.0 (5) shipped on 2026-01-10, so there is unreleased TV work (at least the smart refresh). No commit marks exactly what shipped.
- **Top Shelf:** `PowstonTopShelf` isn't embedded in the TV app and its id `com.bollar.PowstonTV.PowstonTopShelf` isn't under `com.bollar.Powston`, so it has never shipped. Leave it out, or rename it to `com.bollar.Powston.PowstonTopShelf` and embed it.
- **How the devices get credentials:** the iPhone sends them to the watch over WatchConnectivity (`WatchConnectivityManager`) and writes them to iCloud key-value storage (`CloudCredentialSync`), which the TV and the watch read.
  - The watch used the KVS identifier `…com.bollar.Powston` (capital P, since 2026-02-10) while iPhone and TV use `$(TeamIdentifierPrefix)com.bollar.powston`. Since 3521819 the watch uses the lowercase one too.
- **Bundle ids and profiles (2026-11-13):**
  - App Store profiles made by `Scripts/tf_ship_ios.sh` on the box: "Powston Watch 1.2 iOS AppStore" (`com.bollar.Powston.watch`, 6P4KLAWDKJ) and "Powston Watch Widget 1.2 iOS AppStore" (`com.bollar.Powston.watch.PowstonWatchWidget`, 8NU22MANCH).
  - Unused, made before the bundle id fix: "Powston Watch iOS AppStore" (D5GJ62R282) and "Powston Watch Widgets iOS AppStore" (86YSAF72QD) for the `…watchkitapp` ids, which are registered but never shipped.
  - Capabilities: `com.bollar.Powston.watch` has App Groups and iCloud; its widget has App Groups. Until 2026-12-31 the widget target had no entitlements file, so complications always showed the 50% placeholder. It now uses `PowstonWatchWidgetExtension/PowstonWatchWidgetExtension.entitlements`, and its App Store profile already allows `group.com.bollar.powston.watch`.
- **Shipping the watch:** `tf_ship_ios.sh` signs all four bundles, stops if the archive has no watch app or the watch app has no executable, and re-signs the watch bundles for distribution if the export left them development-signed. That happened while the watch app was an empty bundle: the export skipped it (90161 "Missing code-signing certificate"; then 90896 and 90814, no executable).
- **Apple TV, still to do:** a TVOS_APP_STORE profile for `com.bollar.Powston` and a tvOS variant of the ship script (scheme PowstonTV, `generic/platform=tvOS`, altool `-t appletvos`). tvOS builds are numbered separately; the last was 1.0.1 (4).
- **Read-only ASC lookups from the dev Mac:** the TrueOffset key is in `~/.appstoreconnect/private_keys`; set `ASC_KEY_ID`, `ASC_ISSUER_ID` and `ASC_KEY_PATH` as in TrueOffset's `docs/app-store-1.4.md`, then `python3 -c 'import sys; sys.path.insert(0,"Scripts"); from asc_profile import req; …'`. Builds per platform: `/builds?filter[app]=6757072169&filter[preReleaseVersion.platform]=TV_OS`.

## Background crash (0xdead10cc), 2026-11-13

Rick, 2026-11-13: "App crashed in background. I sent to ASC."

- **Report:** TestFlight feedback `AN_7ZlMjc_ab7e403goJCQU`, 1.3 (13), iPhone19,7, iOS 27.3, comment "Crash in background." It is the same story as nine earlier reports on 1.2.2 (9, 10) from March to May ("In background", "Pushed to background"); their logs have expired, so only the newest can be read.
- **Cause:** `Termination Reason: RUNNINGBOARD 0xdead10cc`. iOS killed the app for holding a file lock while suspended. The main thread was inside a GRDB write (`PowstonDataStore.saveActions` → `DatabaseWriter.write`) on `powston_data.sqlite`, which lives in the App Group container `group.com.bollar.powston`. The system frames above it in the log are mis-symbolicated; the Powston and GRDB frames are the real ones.
- **Fix (3521819, in 1.3 (14)):** `PowstonDataStore` sets GRDB's `observesSuspensionNotifications` and posts `Database.suspendNotification` on `didEnterBackground` and `Database.resumeNotification` on `willEnterForeground`. GRDB then interrupts a running write and refuses new ones until the app comes back, so no lock is held when iOS suspends it. A write refused in the background throws and is retried on the next refresh. The Release simulator build succeeds; the crash itself can only be confirmed on a device over time.
- **Not done:** the widget and watch don't open this database, so it could move out of the App Group container, but that needs a data migration.
- **Fetch a crash log:** `GET /apps/6757072169/betaFeedbackCrashSubmissions?sort=-createdDate`, then `GET /betaFeedbackCrashSubmissions/{id}/crashLog` (`data.attributes.logText`). Logs disappear once their build expires.

## App Review 2.5.19 (hidden features)

- **Before 1.3:** a long-press on the About disclaimer in Settings revealed "Use Dev Server" (dev.inverterintelligence.com) and "Experimental Features" (the Strategy / Action Items card on Decisions) in Release builds.
- **Now:** both are Debug-only. The long-press and the section are inside `#if DEBUG`. `PowstonAPI.useDevServer` and `DecisionsView.experimentalFeaturesOn` return false in Release, even if the stored switch was left on.
- **Checked 2026-11-13:** the Release simulator binary has no "Use Dev Server" string; the Debug one has it.

## Security: the push secret leak (fixed 2026-11-13)

Rick, 2026-11-13: "Fix the GitHub secret leak."

- **The leak:** `PushNotificationService.swift` carried the push.bollar.com secret from 2077bb4 (2026-02-02), and the GitHub mirror is public. That secret also unlocked `POST /api/push/alert`, which sends any title and body to **every** subscriber (34 on 2026-11-13). So anyone could push messages to every user's phone.
- **Server** (harriet `/data/powston`, service `powston-push`; files backed up as `*.bak-secret-20261113`, and the unit as `/root/powston-push.service.bak-secret-20261113`):
  - The secrets moved out of the world-readable unit into `/etc/powston-push.env` (root, 600), loaded with `EnvironmentFile=`.
  - **PUSH_SECRET** is new; the app sends it.
  - **PUSH_LEGACY_SECRET** is the leaked one. It can still register and unregister devices, so the App Store 1.2 app and TestFlight 1.3 (11) keep working, but it can't send alerts.
  - **PUSH_ADMIN_SECRET** is new and is the only secret `/api/push/alert` accepts. The alert endpoint also refuses any request carrying `CF-Connecting-IP`, so it can't be reached through the Cloudflare tunnel, only from harriet itself.
  - The defaults that were hard-coded in `push_server.py` are gone.
  - The alert callers (`health_check.py`, `powston_failsafe.py`, `cron_wrapper.sh`) read the admin secret from the env file.
- **Tests** (a throwaway copy on port 8499 with an empty subscriber database, so a failed check couldn't reach anyone):
  - Alert with the leaked secret: 403. With the app secret: 403. With the admin secret plus a CF header: 403. With the admin secret locally: ok.
  - Register with a wrong secret: 401. With the legacy secret: 200. With the new secret: 200.
- **App:** reads `PowstonPushSecret` from Info.plist and skips registration when it's empty (local builds). `Scripts/tf_ship_ios.sh` writes the key from `~/powston-secrets/push_secret` (box, 600, copied from harriet's env file) into the box's throwaway copy. The secret is not in git.
- **History:** the old secret stays in the public GitHub history; it can no longer send alerts. Drop `PUSH_LEGACY_SECRET` once every user is on 1.3 or later, which ends its last use.
- **Copy the app secret to the box:**
  ```
  ssh root@harriet 'sed -n "s/^PUSH_SECRET=//p" /etc/powston-push.env' | ssh admin@10.0.0.2 'umask 077; mkdir -p ~/powston-secrets; tr -d "\n" > ~/powston-secrets/push_secret'
  ```

## GitHub and license (2026-11-13)

- **Repo:** https://github.com/rbollar/PowstonApp is public, MIT ("Copyright (c) 2025 rbollar", `LICENSE`, 3f454bc), with default branch main. Gitea `rick/powston-app` is the private copy.
- **In the app (until build 12):** there was no link to the source and no license or acknowledgements text.
- **Since 1e41945+1:** Settings › About › Acknowledgements (`Powston/Views/Components/AcknowledgementsView.swift`). It has "Source Code on GitHub", the app's MIT License, and each package with its full license text, copied verbatim from the checked-out packages. Rick, 2026-11-13: "Yes on both" (push the commits; add the acknowledgements). It builds in Debug for the simulator, but nobody has looked at it on screen yet. It first ships in the build after 12.
- **Packages:** GRDB.swift 7.9.0 (MIT), socket.io-client-swift 16.1.1 (MIT), Starscream 4.0.8 (Apache 2.0). Their licenses ask for their notices to ship with the app.

## Recipes

- **Simulator build** (Xcode 27.1, on the dev Mac):
  ```
  xcodebuild build -project Powston.xcodeproj -scheme Powston -configuration Release -destination 'generic/platform=iOS Simulator' -derivedDataPath <scratch> CODE_SIGNING_ALLOWED=NO
  ```
  Both Debug and Release succeeded on 2026-11-13. The repo is no longer in iCloud, so the old xcodebuild hang doesn't apply.

## Open

- Ship the 0xdead10cc fix and see whether background crash reports stop.
- Test Battery ROI, Controller Health and Amber setup on a device.
- Try the watch app from build 19 on a watch; it hasn't run from this source before.
- Apple TV: profile, tvOS ship script, a tvOS build.
- Watch complications: on a real watch, check that they show the watch app's numbers and not the 50% placeholder.
- Drop PUSH_LEGACY_SECRET on the push server when 1.2 users have moved to 1.3.
- Look at Acknowledgements on a device (build 19).
- Watch build 19's Beta App Review; external testers get it once Apple approves. (14 to 18 were expired before review.)
