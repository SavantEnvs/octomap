#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# 1) upstream's CTest suite (unit_tests + test_io/test_iterators/test_scans/... on share/data),
#    built by build.sh into build/test with the project's normal flags.
T="$SRC/build/test"
[ -x "$T/src/testing/unit_tests" ] || { echo "build/test missing — build.sh did not build the suite" >&2; emit_ctrf "cmake-ctest" 0 1; exit 1; }
LOG=$(mktemp)
(cd "$T" && ctest --output-on-failure 2>&1) | tee "$LOG"
total=$(sed -n 's/.*tests passed, \([0-9]*\) tests failed out of \([0-9]*\).*/\2/p' "$LOG" | tail -1)
failed=$(sed -n 's/.*tests passed, \([0-9]*\) tests failed out of \([0-9]*\).*/\1/p' "$LOG" | tail -1)
[ -n "$total" ] || { total=1; failed=1; }
passed=$(( total - failed ))

# 2) known-answer checks on the CLI converters: a no-op binary produces no/wrong output.
W=$(mktemp -d)
check() { if "$@"; then passed=$((passed+1)); echo "PASS: $*"; else failed=$((failed+1)); echo "FAIL: $*"; fi; }
# binvox2bt: 4x4x4 grid, first 32 voxels occupied -> 32 voxels read, a .bt with 32 occupied leaves
printf '#binvox 1\ndim 4 4 4\ntranslate 0 0 0\nscale 1\ndata\n\001\040\000\040' > "$W/cube.binvox"
"$T/binvox2bt" -o "$W/cube.bt" "$W/cube.binvox" > "$W/binvox.log" 2>&1
check grep -q "read 32 voxels, skipped 0" "$W/binvox.log"
check test "$(head -c 28 "$W/cube.bt" 2>/dev/null)" = "# Octomap OcTree binary file"
# convert_octree: .bt -> .ot keeps the tree; bt2vrml/compare round-trip through the .ot reader
"$T/convert_octree" "$SRC/octomap/share/data/geb079.bt" "$W/geb.ot" > "$W/conv.log" 2>&1
check grep -q "^id OcTree$" "$W/geb.ot"
check grep -aq "^size 532566$" "$W/geb.ot"
"$T/convert_octree" "$W/cube.bt" "$W/cube.ot" > /dev/null 2>&1
"$T/compare_octrees" "$W/cube.ot" "$W/cube.ot" > "$W/cmp.log" 2>&1
check grep -q "^Expanded num. leafs: 32$" "$W/cmp.log"
check grep -q "^KLD: 0$" "$W/cmp.log"
rm -rf "$W" "$LOG"
emit_ctrf "cmake-ctest" "$passed" "$failed" 0
