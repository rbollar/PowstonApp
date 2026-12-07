# App Store screenshots: 1.4, iPhone 6.9" (1320 × 2868)

## Status (2026-12-08)

- **Six frames captured**, 1320 × 2868, from Rick's own site (65) running live (not demo mode). They sit in
  `Screenshots/1.4/en-US/APP_IPHONE_69/`, which is **not in git**: `/Screenshots/` is listed in `.git/info/exclude`
  because the frames show real data.
- **Uploaded 2026-12-08** by the Bollar Apps session after Rick's "Yes" there. The six frames are in order in the 1.4 en-US
  iPhone set, all COMPLETE, and build 21 is attached to 1.4. The ten 1.2 peer-to-peer frames are gone from 1.4. The watch
  set and the live 1.2 version are unchanged. Submitting is Rick's.
- **Display type:** App Store Connect's API has no `APP_IPHONE_69`. 1320 × 2868 frames go in `APP_IPHONE_67`, even
  though the local folder is still named `APP_IPHONE_69`.
  1. `01-dashboard.png`: the Dashboard.
  2. `02-ask.png`: Ask, after tapping the starter question "What will my battery do tonight?". No keyboard.
  3. `03-prices.png`: Prices.
  4. `04-battery-roi.png`: Decisions › Profit Intelligence › Battery ROI.
  5. `05-history.png`: History.
  6. `06-decisions.png`: Decisions, with the Decision Reasons Trace summary filled in (it needs build 21, see below).
- Every frame shows the site as **"Powston Home"**. None shows an address, NMI, serial, API key, email, referral code
  or anyone else's site.
- **Build 21** (63b7c52) carries the Decisions fix the `06-decisions` frame shows, so 1.4 should ship with 21 or later.
- The capture test, `PowstonUITests/StoreScreenshotTests.swift`, is kept **untracked** in the working tree. It and the
  site-name override (below) live only in throwaway commits, never on main.

## Rick's decisions

- Site: *"Mine is site 65."* The capture signs in to site 65 with inverter 73009, its live Logger1000.
  With `selected_inverter_id` 0 the app picks `allInverters.first`, which belongs to another user's site, so the seed
  sets it explicitly.
- Site name: *"Edit the images and replace Ocean Vista with something else like Powston Home."* Done in the app instead
  of editing pixels: a throwaway build renames site 65 when launched with `STORE_SITE_NAME`, so the name renders in the
  app's own font and layout.
- Ask frame: *"Redo 2. If Prioritise is the Australian spelling, that's fine."* The answer in that frame comes from the
  model and says "prioritise". It stays as it is.
- Decisions frame: *"Can we get a decisions card with data?"*, then *"yes"* to fixing the trace summary in the app.
  That's bc12735 (below).

## The Decisions fix (bc12735, in build 21)

The Decision Reasons Trace card showed "0 priorities evaluated" for every row. Current controllers send reasons like
`✅ default→auto | ℹ️ P91: auto_soc98%_tgt95%→auto | … | final:auto`. The old parser read only the first `|` part
(`default→auto`), found no `P<n>:` and fell back to the count. `DecisionTraceSummary.summary(_:)` at the end of
`Powston/Views/DecisionsView.swift` now:
- counts the parts containing "blocked";
- takes the first part that isn't blocked and has `P<n>:`;
- names the action after its last `→`, before any `(`.

That reason now reads "0 blocked → P91: auto". `PowstonTests/DecisionTraceSummaryTests.swift` has 5 tests, covering
the current format, the older one, no priority, and nil or empty. Studio check on bc12735: all PASS, 12 tests.

## How the capture works

It runs on the Studio, through a copy of `Scripts/studio_check.sh`. It uses the same lane, simulator lock and
memory/oMLX gates, copied verbatim. Don't loosen them. The script takes `<name> <commit> <keyfile>`.

1. **Throwaway commit.** Build it with a temporary index so main never moves, then pass the commit id directly:
   `git log --all` can't find an unreferenced commit.
   ```
   P=<scratch dir>
   GIT_INDEX_FILE=$P/shots.index git read-tree <base>
   GIT_INDEX_FILE=$P/shots.index git add PowstonUITests/StoreScreenshotTests.swift Powston/Models/Site.swift Powston/Services/PowstonAPI+Sites.swift
   C=$(GIT_INDEX_FILE=$P/shots.index git write-tree | xargs -I{} git commit-tree {} -p <base> -m "throwaway: store screenshots (not on main)")
   ```
   The working-tree edits to `Site.swift` and `PowstonAPI+Sites.swift` are made only for that commit, then reverted.
   - In `Site.swift`, `name` and `displayName` become `var`.
   - In `PowstonAPI+Sites.swift` `fetchSites`, after `withRetailerKeys`:
     ```swift
     var decoded = await withRetailerKeys(listed)
     // THROWAWAY (store screenshots only, never on main): show a generic site name.
     if let storeName = ProcessInfo.processInfo.environment["STORE_SITE_NAME"] {
         for i in decoded.indices where decoded[i].id == 65 {
             decoded[i].name = storeName
             decoded[i].displayName = storeName
         }
     }
     ```
2. **Push and send the key.** Push the commit to `llm@studio:src/powston-app.git` as `check/<name>`. Send the Powston
   API key only on stdin into a 0600 file:
   `ssh llm@studio 'umask 077 && cat > ~/checks/powston/.shotkey' < keyfile`.
   The key never goes on a command line, in a log or in the xcresult.
3. **On the Studio** (Xcode 27.1), after taking a lane:
   ```
   SIGN=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER= DEVELOPMENT_TEAM=)
   xcodebuild build-for-testing -project Powston.xcodeproj -scheme Powston -destination 'generic/platform=iOS Simulator' -derivedDataPath $D/dd-shots "${SIGN[@]}"
   # take the simulator lock, then:
   SIM=$(xcrun simctl create check-powston-<name> "iPhone 17 Pro Max" com.apple.CoreSimulator.SimRuntime.iOS-27-0)
   xcrun simctl boot $SIM; xcrun simctl bootstatus $SIM -b
   xcrun simctl ui $SIM appearance light
   xcrun simctl status_bar $SIM override --time 9:41 --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel 100
   xcrun simctl install $SIM $D/dd-shots/Build/Products/Debug-iphonesimulator/Powston.app
   # sign in: a 0600 plist from the key file, imported, then deleted
   /usr/bin/python3 -I -c 'import plistlib,sys,os; k=open(os.path.expanduser("~/checks/powston/.shotkey")).read().strip(); plistlib.dump({"api_key":k,"demo_mode_enabled":False,"selected_site_id":65,"selected_inverter_id":73009}, open(sys.argv[1],"wb"))' $D/seed.plist
   xcrun simctl spawn $SIM defaults import com.bollar.Powston $D/seed.plist; rm -f $D/seed.plist
   TEST_RUNNER_STORE_SHOTS=1 xcodebuild test-without-building -project Powston.xcodeproj -scheme Powston -destination id=$SIM -derivedDataPath $D/dd-shots -only-testing:PowstonUITests/StoreScreenshotTests -resultBundlePath $D/shots.xcresult "${SIGN[@]}"
   xcrun xcresulttool export attachments --path $D/shots.xcresult --output-path $D/shots-out
   grep -rlaF -f ~/checks/powston/.shotkey $D/shots.log $D/shots.xcresult $D/shots-out   # must find nothing; else delete the results
   ```
   Afterward, delete the simulator, the key file, the xcresult and the worktree, then tar `shots-out` to
   `~/checks/powston/shots-<name>.tar`.
4. **Fetch the results.** `ssh llm@studio 'cat ~/checks/powston/shots-<name>.tar && rm -f ~/checks/powston/shots-<name>.tar' | tar -x`.
   Rename the PNGs by the attachment names in `manifest.json`. Each frame also has a `-tree` attachment holding the
   element tree, for fixing navigation.

**The test** (`StoreScreenshotTests`) skips unless the runner has `STORE_SHOTS=1`, so it never affects the normal test
run.
- It is read-only: it never taps an override, tuning control or alert toggle. It only answers system permission
  alerts.
- It launches with `STORE_SITE_NAME = "Powston Home"`, waits 25 s, then:
  1. Dashboard.
  2. Ask: tap the starter chip, wait 90 s, shoot, close.
  3. Prices.
  4. Decisions › Profit Intelligence › Battery ROI, after 45 s.
  5. History, after 40 s.
  6. Decisions, after 15 s and a pull down.
- It also tries Controller Health and Price Alerts; neither is used (below).

## Tried and rejected

- **Ask, typing a question:**
  - `app.buttons["Send"]` matched the keyboard's Send key.
  - Matching the identifier `arrow.up.circle.fill` sent the question, but the keyboard still covered the frame.
  - The starter chip asks without focusing the text field, so no keyboard shows.
- **Controller Health (Data Diagnosis):** the row sits inside the selected site's disclosure row in Settings, and the
  test couldn't expand it.
  - Tried a coordinate tap, then a tap on the cell's `collapsed` chevron image; neither opened it.
  - Dropped after three tries.
- **Savings Breakdown:** after Run Analysis it shows Powston Value as −$30.86 in red. That's a poor store frame.
- **Settings root:** shows the referral code and another user's site.
- **Price Alerts:** only an off toggle until notifications are granted. Turning alerts on would change the account, so
  it was left out.
- **Editing pixels to rename the site:** the in-app override renders the name properly instead.
- **Looking up the throwaway commit with `git log --all`:** this found main instead (run `shots7` captured nothing).
  Pass the commit id.

## Open items

- Apple Watch Ultra frames weren't captured.
- Controller Health could be reached in a future pass through a launch argument that opens it directly (throwaway
  only).
