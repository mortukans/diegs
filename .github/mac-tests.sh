#!/bin/bash
# Runs on the owner's Mac mini when a commit is pushed to refs/heads/mac-test/<name>.
# Unit tests plus demo-data screenshots. The results are public; no key is involved here.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
OUT="${RESULTS_DIR:?}"
mkdir -p "$OUT/shots"
xcodegen generate || exit 1
TEST_RUNNER_SHOTS_DIR="$OUT/shots" xcodebuild test -project Diegs.xcodeproj -scheme Diegs \
  -destination "id=${SIMULATOR_ID:?}" -derivedDataPath "$DERIVED_DATA" -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO > full.log 2>&1
rc=$?
grep -E "error:|Test Case .*(passed|failed)|Executed|[*][*] TEST" full.log | tee "$OUT/tests.txt"
[ $rc = 0 ] || tail -c 100000 full.log > "$OUT/full-tail.txt"
exit $rc
