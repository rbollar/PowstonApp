# Builds and tests on the Studio (2026-12-06)

Status: `Scripts/studio_check.sh` is proven with one green run and one deliberately red run, and committed with the CLAUDE.md change (Rick, 2026-12-06: "yes"). Not pushed.

Rick (2026-12-06, through the house-runbook session): "Prepare our other development projects to use the studio like deeplog does." The spec is `~/house-runbook/docs/studio-dev-projects.md`. The model is DeepLog's `Scripts/studio_merge_check.sh`.

## What it does

`Scripts/studio_check.sh <name> [<commit>, default HEAD]`, run on the Mac mini:

1. It changes to the repo root, resolves the commit and pushes it to `llm@studio:src/powston-app.git` as `refs/heads/check/<name>`. That bare repo holds no credentials and pushes nothing back.
2. Over `ssh llm@studio bash -s`, it takes a shared build lane and checks the commit out as a detached worktree in `~/checks/powston/lane<N>/src`. It uses `DEVELOPER_DIR=$HOME/Applications/Xcode-27.3.app/Contents/Developer` (27.1 until 2026-12-17).
3. It runs these steps and prints a `key=PASS|FAIL` line for each:

   | Key | What runs |
   |---|---|
   | `ios` | `-scheme Powston`, `generic/platform=iOS Simulator`, unsigned. This app embeds the watch app and the widget. |
   | `watch` | `-scheme "PowstonWatch Watch App"`, `generic/platform=watchOS Simulator`, signed ad hoc so it can be launched. |
   | `tv` | `-target PowstonTV -sdk appletvsimulator`, unsigned. There's no shared PowstonTV scheme, and `-target` can't take `-derivedDataPath`, so `SYMROOT`, `OBJROOT` and `-clonedSourcePackagesDirPath` point under the lane. |
   | `tests` | `xcodebuild test -scheme Powston` (PowstonTests and PowstonUITests) on a fresh iPhone 17 on iOS 27.3, signed ad hoc, under `~/checks/.sim.lock`. |
   | `watch-launch` | Installs the watch app on a fresh Apple Watch Series 11 (46mm) on watchOS 27.3 under the same lock, launches `com.bollar.Powston.watch` and checks it's still running 15 s later. |

4. For each failure it prints the error lines and the last 25 lines of the log. The full logs stay at `~/checks/powston/lane<N>/<key>.log`. It ends with `result=PASS` or `result=FAIL: <keys>` and exits 1 if any step failed, or 2 if the run couldn't start.

Simulators are named `check-powston-<name>-l<N>` (with `-watch` for the watch) and deleted afterward. An EXIT trap removes the worktree, any simulator still alive and every lock the run took.

## Shared rules (don't change them here)

The Studio's memory is shared with family chat (oMLX). The script copies DeepLog's locks and gates verbatim:
- At most 2 build lanes across all projects: `~/checks/.lane1.lock` and `~/checks/.lane2.lock`, taken with `mkdir`.
- One simulator phase at a time: `~/checks/.sim.lock`.
- No new lane or simulator phase starts while `~/checks/.lock` (DeepLog's Mac UI gate) is held.
- The oMLX gate: a run starts only when `model_memory_max >= model_memory_used/0.915 + 20 GiB`. It also waits while free memory is below 15%.
- Nothing starts between 03:45 and 05:15 Brisbane time.
- A lock older than the Studio's boot time is stale and gets removed.

The house-runbook session asked, on 2026-12-06: "Please leave the gate as it is; don't loosen it in your copy."

## The Studio as Powston sees it

- **Xcode 27.3 (27C47), since 2026-12-17.** Installed at Rick's request as `~/Applications/Xcode-27.3.app`, with the iOS 27.3 (24C64), tvOS 27.3 (24K310) and watchOS 27.3 (24S308) runtimes. `Xcode-27.1.app` and the 27.0 and 27.1 runtimes are still there. The two bullets below describe the setup before the move.

- **iOS 27.1 runtime is broken.** It lists no supported device types, so `simctl create … "iPhone 17" …iOS-27-1` fails with SimError 403 "Incompatible device". Tests use iOS 27.0 instead, as DeepLog does. The house-runbook session has been told.
- **watchOS 27.0 runtime (24R362)** was installed on 2026-12-06 at Rick's request, because other projects need it too.
- With Qwen3.6-35B loaded beside GLM, oMLX's used memory is 202.2 GiB, so the gate needs 241 GiB, more than the ceiling ever reaches (about 234). No run can start until Qwen unloads. With GLM alone, used memory is 182.3 GiB and a run needs 219.2 GiB.
- The test log shows `xcrun: error: unable to find utility "simctl"` from xcodebuild's diagnostics collection after tests. It's harmless: the results are unaffected.

## Evidence (2026-12-06)

- **green1** (cc131a7, lane 1): `ios`, `watch`, `tv` and `watch-launch` passed. `tests` failed because of the iOS 27.1 runtime. This was the first time this watch source ran anywhere: it launched and stayed up with no iPhone paired.
- **green2** (cc131a7, lane 2, iOS 27.0): everything passed, with 6 tests and no failures, then `TEST SUCCEEDED`, `result=PASS` and exit 0.
- **red1** (3072e61, a throwaway commit on no branch that adds `#expect(1 + 1 == 3)` to `PowstonTests.example()`): the builds and `watch-launch` passed. `tests` failed with exit 65 and named `PowstonTests.example()` and `PowstonTests.swift:13:9: Expectation failed: 1 + 1 == 3`. The run ended with `result=FAIL: tests` and exit 1. Afterward there were no `check-powston` simulators left and no worktree, and only `.lane1.lock` was held, which belongs to another project.

- **xcode273** (1525625, a commit on no branch that moves the script to Xcode 27.3 and the 27.3 runtimes; lane 2, 2026-12-17): `ios`, `watch`, `tv`, `tests` and `watch-launch` passed, then `result=PASS`. Swift Testing ran 22 tests in 5 suites; XCTest ran 6 UI launch tests.

## How much the tests cover

PowstonTests holds only Xcode's empty `example()` test, and the UI tests are Xcode's launch templates. The watch targets' tests are also templates, and the watch scheme skips them. So `tests` shows the app builds, launches and runs its UI tests' launch, not that its logic is right. Real tests are a separate job.

## Releases

Unchanged. Signing and upload stay on the build box (10.0.0.2) through `Scripts/tf_ship_ios.sh`, as `docs/testflight.md` describes.

## Open items

- A shared PowstonTV scheme would let `tv` use `-scheme` and its own derived data. It's a tracked change, so it's Rick's call.
- The iOS 27.1 runtime on the Studio needs fixing or removing (house-runbook).
- Write real unit tests (decision logic, the Amber price sign, settlement math).
