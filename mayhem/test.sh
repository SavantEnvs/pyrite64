#!/usr/bin/env bash
#
# mayhem/test.sh — run upstream's doctest unit suite (pyrite64_tests: the C++ script parser and scene
# layers), built by mayhem/build.sh with normal flags, and report its counts as CTRF.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${SRC:=/mayhem}"
cd "$SRC"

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

RUNNER="$SRC/mayhem/build/pyrite64_tests"
if [ ! -x "$RUNNER" ]; then
  echo "test runner $RUNNER missing — mayhem/build.sh should have built it" >&2
  emit_ctrf doctest 0 1
  exit 1
fi

log=$(mktemp)
"$RUNNER" --no-colors=true 2>&1 | tee "$log"
rc=${PIPESTATUS[0]}
# doctest's summary: "[doctest] test cases: 30 | 30 passed | 0 failed | 0 skipped"
line=$(grep -E '^\[doctest\] test cases:' "$log" | tail -1)
rm -f "$log"
if [ -z "$line" ]; then
  echo "no doctest summary in the runner's output" >&2
  emit_ctrf doctest 0 1
  exit 1
fi
passed=$(sed -E 's/.*\| *([0-9]+) passed.*/\1/' <<<"$line")
failed=$(sed -E 's/.*\| *([0-9]+) failed.*/\1/' <<<"$line")
skipped=$(sed -nE 's/.*\| *([0-9]+) skipped.*/\1/p' <<<"$line"); skipped=${skipped:-0}
if [ "$rc" -ne 0 ] && [ "$failed" -eq 0 ]; then failed=1; fi
if [ "$passed" -eq 0 ]; then echo "doctest ran no passing test cases" >&2; failed=$((failed + 1)); fi
emit_ctrf doctest "$passed" "$failed" "$skipped"
