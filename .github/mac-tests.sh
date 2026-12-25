#!/bin/bash
# Runs on the owner's Mac mini when a commit is pushed to refs/heads/mac-test/<name>.
# Unit tests plus demo-data screenshots. The results are public; no key is involved here.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
ROOT=$PWD
OUT="${RESULTS_DIR:?}"
mkdir -p "$OUT/shots"
WORK=$(mktemp -d)
trap 'hdiutil detach "$WORK/disk" -force >/dev/null 2>&1; rm -rf "$WORK"' EXIT

# Real data of the versions testers have: their own source code writes a store each (14 = 643deac, 15 = 0357542).
for old in 14:643deac 15:0357542; do
  build=${old%%:*} sha=${old##*:} src="$WORK/src-${old%%:*}"
  mkdir -p "$src/DiegsTests" "$WORK/stores/$build"
  git cat-file -e "$sha^{commit}" 2>/dev/null || git fetch -q --unshallow origin || git fetch -q origin main
  git archive "$sha" Diegs | tar -x -C "$src" || exit 1
  cp project.yml "$src/" && cp .github/old-version/WriteStoreTests.swift "$src/DiegsTests/"
  (cd "$src" && xcodegen generate -q && TEST_RUNNER_OUT_DIR="$WORK/stores/$build" xcodebuild test \
    -project Diegs.xcodeproj -scheme Diegs -destination "id=${SIMULATOR_ID:?}" -derivedDataPath "$WORK/dd-$build" \
    -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO) > "$WORK/old.log" 2>&1 \
    || { grep -E "error:" "$WORK/old.log"; tail -40 "$WORK/old.log" > "$OUT/old-$build-tail.txt"; exit 1; }
  echo "build $build store: $(find "$WORK/stores/$build" -type f | wc -l) files" | tee -a "$OUT/tests.txt"
done

# A tiny disk that a test fills up completely.
mkdir "$WORK/disk"
hdiutil create -quiet -size 12m -fs HFS+ -volname DiegsFull "$WORK/small.dmg" \
  && hdiutil attach -quiet -nobrowse -mountpoint "$WORK/disk" "$WORK/small.dmg" || exit 1

cd "$ROOT"
xcodegen generate || exit 1
TEST_RUNNER_SHOTS_DIR="$OUT/shots" TEST_RUNNER_OLD_STORES="$WORK/stores" TEST_RUNNER_SMALL_DISK="$WORK/disk" \
  xcodebuild test -project Diegs.xcodeproj -scheme Diegs \
  -destination "id=${SIMULATOR_ID:?}" -derivedDataPath "$DERIVED_DATA" -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO > full.log 2>&1
rc=$?
grep -E "error:|NOTE:|Test Case .*(passed|failed|skipped)|Executed|[*][*] TEST" full.log | tee -a "$OUT/tests.txt"
[ $rc = 0 ] || tail -c 100000 full.log > "$OUT/full-tail.txt"
exit $rc
