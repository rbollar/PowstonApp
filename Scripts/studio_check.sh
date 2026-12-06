#!/bin/bash
# SHARED CONTRACT (2026-12-06, ~/house-runbook/docs/studio-dev-projects.md): this script takes the
# same locks as DeepLog's Scripts/studio_merge_check.sh and TrueOffset's studio_check.sh
# (~/checks/.lane1.lock, .lane2.lock, .sim.lock, .lock) and the same oMLX ceiling gate, free-memory
# wait and 03:45-05:15 Brisbane quiet window. The Studio's memory is shared with family chat (oMLX),
# so don't add locks or loosen a rule here; report changes against that doc.
#
# Builds and tests the Powston app on the Studio. Releases are separate (signing and upload stay on
# the build box, docs/testflight.md).
# Usage, on the Mac mini: Scripts/studio_check.sh <name> [<commit>, default HEAD]
# Pushes the commit to llm@studio:src/powston-app.git as refs/heads/check/<name>, then there, in a
# detached worktree under ~/checks/powston/lane<N>/:
#   ios=    Powston (embeds the watch app and the widget), iOS Simulator
#   watch=  PowstonWatch Watch App, watchOS Simulator
#   tv=     PowstonTV (-target: there's no shared PowstonTV scheme), tvOS Simulator
#   tests=  the Powston scheme's tests (PowstonTests and PowstonUITests) on a fresh iPhone 17,
#           iOS 27.0, under ~/checks/.sim.lock (the Studio's iOS 27.1 runtime lists no device types)
#   watch-launch=  the watch app installed and launched on a fresh Apple Watch Series 11, watchOS
#           27.0 (same lock), and still running 15 s later
# Prints key=PASS|FAIL lines and the tail of each failing log. Exits 1 if anything fails, 2 if the
# run couldn't start.
set -u
# Wrapped in { …; exit; } so bash reads the whole file before running it.
{
NAME=${1:-}; [[ "$NAME" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { echo "usage: $0 <name [a-z0-9-]> [<commit>]"; exit 2; }
cd "$(dirname "$0")/.." || exit 2
REF=$(git rev-parse --verify "${2:-HEAD}^{commit}") || exit 2
git push -q -f llm@studio:src/powston-app.git "$REF:refs/heads/check/$NAME" || exit 2
ssh llm@studio bash -s "$NAME" <<'REMOTE'
NAME=$1
LANES=2
MIN_FREE=15
CEILING_MARGIN_GIB=20
REPO=~/src/powston-app.git
export DEVELOPER_DIR=$HOME/Applications/Xcode-27.1.app/Contents/Developer
mkdir -p ~/checks/powston
# A reboot kills a run but leaves its locks: a lock older than the boot is stale.
BOOT=$(sysctl -n kern.boottime | sed -E 's/^\{ sec = ([0-9]+),.*/\1/')
for L in ~/checks/.lock ~/checks/.lane*.lock; do
  [ -d "$L" ] && [ "$(stat -f %m "$L")" -lt "$BOOT" ] && rmdir "$L"
done
# --- copied from DeepLog's studio_merge_check.sh (shared contract); keep in step ---
quiet_window() { local t; t=$(TZ=Australia/Brisbane date +%H%M); t=$((10#$t)); [ $t -ge 345 ] && [ $t -lt 515 ]; }
free_pct() { memory_pressure -Q 2>/dev/null | sed -nE 's/.*free percentage: ([0-9]+)%.*/\1/p'; }
omlx_ceiling() {
  /usr/bin/python3 -I -c 'import json,os,sys,urllib.request
try:
    k=json.load(open(os.path.expanduser("~/.omlx/settings.json")))["auth"]["api_key"]
    r=urllib.request.Request("http://127.0.0.1:8000/api/status",headers={"Authorization":"Bearer "+k})
    s=json.load(urllib.request.urlopen(r,timeout=5)); g=2**30
    mx=s["model_memory_max"]/g; used=s["model_memory_used"]/g
    print("%.1f %.1f %.1f" % (mx, used, used/0.915+float(sys.argv[1])))
except Exception:
    pass' "$CEILING_MARGIN_GIB" 2>/dev/null
}
memory_line() {
  local c f; c=$(omlx_ceiling); f=$(free_pct)
  if [ -n "$c" ]; then set -- $c; echo "oMLX ceiling ${1} GiB (used ${2}, start needs ${3}), free ${f:-?}%"
  else echo "oMLX unreachable, free ${f:-?}%"; fi
}
wait_capacity() {
  local said=""
  while :; do
    local f c low=""; f=$(free_pct); f=${f:-100}; c=$(omlx_ceiling)
    if [ -n "$c" ]; then set -- $c; awk -v m="$1" -v n="$3" 'BEGIN{exit !(m<n)}' && low="oMLX ceiling ${1} GiB < ${3} needed (used ${2})"; fi
    if quiet_window; then [ -z "$said" ] && echo "waiting: 03:45-05:15 Brisbane critter-scan window"; said=1
    elif [ -n "$low" ]; then [ -z "$said" ] && echo "waiting: $low, free ${f}%"; said=1
    elif [ "$f" -lt "$MIN_FREE" ]; then [ -z "$said" ] && echo "waiting: free memory ${f}% < ${MIN_FREE}%"; said=1
    else echo "capacity: $(memory_line)"; return 0; fi
    sleep 60
  done
}
SIM_HELD=""
sim_lock() {
  [ -d ~/checks/.sim.lock ] && [ "$(stat -f %m ~/checks/.sim.lock)" -lt "$BOOT" ] && rmdir ~/checks/.sim.lock
  local said=""
  while :; do
    # Like a lane, a simulator phase doesn't start while a Mac UI gate holds ~/checks/.lock.
    if [ ! -d ~/checks/.lock ]; then
      wait_capacity
      mkdir ~/checks/.sim.lock 2>/dev/null && { SIM_HELD=1; return 0; }
    fi
    [ -z "$said" ] && echo "waiting: simulator lock"; said=1
    sleep 30
  done
}
sim_unlock() { [ -n "$SIM_HELD" ] && rmdir ~/checks/.sim.lock 2>/dev/null; SIM_HELD=""; }
# --- end of the shared copy ---

# 1. Take a free lane (shared with every project: at most 2 in total).
LANE=""; SAID=""
while [ -z "$LANE" ]; do
  # A Mac UI gate holding ~/checks/.lock is waiting for the load to fall: start no new lane.
  if [ -d ~/checks/.lock ]; then [ -z "$SAID" ] && echo "waiting: ~/checks/.lock (UI gate)"; SAID=1; sleep 30; continue; fi
  wait_capacity
  for i in $(seq 1 $LANES); do
    if mkdir ~/checks/.lane$i.lock 2>/dev/null; then LANE=$i; break; fi
  done
  [ -z "$LANE" ] && { [ -z "$SAID" ] && echo "waiting: both lanes busy"; SAID=1; sleep 30; }
done
D=~/checks/powston/lane$LANE
SIM=""
cleanup() {
  [ -n "$SIM" ] && { xcrun simctl shutdown "$SIM" >/dev/null 2>&1; xcrun simctl delete "$SIM" >/dev/null 2>&1; }
  git -C "$REPO" worktree remove --force "$D/src" 2>/dev/null
  sim_unlock
  rmdir ~/checks/.lane$LANE.lock 2>/dev/null
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
echo "lane=$LANE"
git -C "$REPO" worktree remove --force "$D/src" 2>/dev/null; git -C "$REPO" worktree prune
mkdir -p "$D"; git -C "$REPO" worktree add -q --detach "$D/src" "check/$NAME" || exit 2
cd "$D/src" || exit 2; git log --oneline -1

FAILED=""
# result <key> <exit code> <log>: prints key=PASS|FAIL; on FAIL the errors and the log's tail.
result() {
  if [ "$2" -eq 0 ]; then echo "$1=PASS"; return; fi
  echo "$1=FAIL (exit $2, log $3)"; FAILED="$FAILED $1"
  grep -E "error:|\*\* .* FAILED \*\*|✘|Failing tests:" "$3" | grep -v "^warning" | sort -u | head -15 | sed 's/^/  | /'
  echo "  --- tail ---"; tail -25 "$3" | sed 's/^/  | /'
}

# 2. Builds (no simulator needed). Code signing is off: these only prove the code compiles and links.
X=(xcodebuild -project Powston.xcodeproj -quiet CODE_SIGNING_ALLOWED=NO)
"${X[@]}" build -scheme Powston -destination 'generic/platform=iOS Simulator' -derivedDataPath "$D/dd-ios" > "$D/ios.log" 2>&1
result ios $? "$D/ios.log"
# The watch app is signed ad hoc ("-"), because watch-launch below installs and runs it.
xcodebuild -project Powston.xcodeproj -quiet build -scheme "PowstonWatch Watch App" -destination 'generic/platform=watchOS Simulator' -derivedDataPath "$D/dd-watch" \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER= DEVELOPMENT_TEAM= > "$D/watch.log" 2>&1
WATCH_RC=$?; result watch $WATCH_RC "$D/watch.log"
# -target builds can't take -derivedDataPath, so the products and packages go under the lane too.
"${X[@]}" build -target PowstonTV -sdk appletvsimulator -configuration Debug SYMROOT="$D/tv-build/Build/Products" OBJROOT="$D/tv-build/Build/Intermediates.noindex" -clonedSourcePackagesDirPath "$D/tv-build/SourcePackages" > "$D/tv.log" 2>&1
result tv $? "$D/tv.log"

# 3. Tests: unit and UI tests on a fresh simulator, one simulator phase at a time across projects.
sim_lock; echo "sim-lock taken"
SIM=$(xcrun simctl create "check-powston-$NAME-l$LANE" "iPhone 17" com.apple.CoreSimulator.SimRuntime.iOS-27-0) || SIM=""
if [ -n "$SIM" ]; then
  xcrun simctl boot "$SIM"; xcrun simctl bootstatus "$SIM" -b >/dev/null 2>&1
  # The simulator signs locally ("-"); the UI test runner has to be signed to launch.
  xcodebuild test -project Powston.xcodeproj -scheme Powston -destination "id=$SIM" -derivedDataPath "$D/dd-test" \
    -parallel-testing-enabled NO CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual PROVISIONING_PROFILE_SPECIFIER= DEVELOPMENT_TEAM= \
    > "$D/tests.log" 2>&1
  RC=$?
  grep -E "Executed [0-9]+ tests?|Test run with|\*\* TEST (SUCCEEDED|FAILED) \*\*" "$D/tests.log" | tail -3 | sed 's/^/  /'
  result tests $RC "$D/tests.log"
  xcrun simctl shutdown "$SIM" >/dev/null 2>&1; xcrun simctl delete "$SIM" >/dev/null 2>&1; SIM=""
else
  echo "tests=FAIL (couldn't create the simulator)"; FAILED="$FAILED tests"
fi

# 4. watch-launch: the watch target's own tests are empty templates (skipped in its scheme), so
# instead install the watch app on a fresh watch simulator, launch it, and check it's still
# running after 15 s. No iPhone is paired, so it should sit at its sign-in screen.
WAPP="$D/dd-watch/Build/Products/Debug-watchsimulator/PowstonWatch Watch App.app"
WID=com.bollar.Powston.watch
if [ "$WATCH_RC" -ne 0 ]; then
  echo "watch-launch=FAIL (the watch build failed)"; FAILED="$FAILED watch-launch"
elif SIM=$(xcrun simctl create "check-powston-$NAME-l$LANE-watch" "Apple Watch Series 11 (46mm)" com.apple.CoreSimulator.SimRuntime.watchOS-27-0); then
  {
    xcrun simctl boot "$SIM" && xcrun simctl bootstatus "$SIM" -b \
      && xcrun simctl install "$SIM" "$WAPP" && xcrun simctl launch "$SIM" "$WID" \
      && sleep 15 && xcrun simctl spawn "$SIM" launchctl list | grep "UIKitApplication:$WID"
  } > "$D/watch-launch.log" 2>&1
  RC=$?
  # On failure, keep any crash the simulator logged for the app.
  [ $RC -ne 0 ] && xcrun simctl spawn "$SIM" log show --last 2m --style compact \
    --predicate "process CONTAINS \"PowstonWatch\" AND (messageType == error OR messageType == fault)" 2>/dev/null | tail -20 >> "$D/watch-launch.log"
  result watch-launch $RC "$D/watch-launch.log"
  xcrun simctl shutdown "$SIM" >/dev/null 2>&1; xcrun simctl delete "$SIM" >/dev/null 2>&1; SIM=""
else
  echo "watch-launch=FAIL (couldn't create the watch simulator)"; FAILED="$FAILED watch-launch"
fi
sim_unlock

echo "end: $(memory_line)"
if [ -n "$FAILED" ]; then echo "result=FAIL:$FAILED"; exit 1; fi
echo "result=PASS"; exit 0
REMOTE
exit $?
}
