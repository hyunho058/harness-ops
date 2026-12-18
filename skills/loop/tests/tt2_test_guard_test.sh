#!/usr/bin/env bash
# TT2 — test-guard.sh: protected tests edited or deleted since the baseline are
# listed; new tests, non-test files, and edits that predate the baseline are not.
# Every repo here is a scratch repo under mktemp.
# Run from the repo root: bash skills/loop/tests/tt2_test_guard_test.sh
set -u

TG="$(pwd)/skills/loop/scripts/test-guard.sh"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
export GIT_CEILING_DIRECTORIES="$SCRATCH"
export GIT_CONFIG_NOSYSTEM=1

FAILS=0
ok()   { echo "ok   - $1"; }
fail() { echo "FAIL - $1: $2"; FAILS=$((FAILS + 1)); }

if [ ! -f "$TG" ]; then echo "FAIL - setup: $TG not found (run from the repo root)"; exit 1; fi

R="$SCRATCH/repo"
commit() {
  git -C "$R" add -A
  git -C "$R" -c user.name=tt2 -c user.email=tt2@example.invalid -c commit.gpgsign=false \
    -c core.hooksPath=/dev/null commit -q -m "$1"
}
git -c init.defaultBranch=main init -q "$R"
mkdir -p "$R/tests" "$R/src" "$R/lib/deep" "$R/specs/f"
echo a > "$R/tests/a_test.sh"
echo b > "$R/tests/b_test.sh"
echo c > "$R/lib/deep/c_test.sh"
echo x > "$R/src/x.sh"
cat > "$R/specs/f/loop.md" <<'EOF'
# loop.md
## Goal
G
## Protected tests
- `tests/**`
- `**/*_test.sh`
## Lessons
EOF
commit init

LOOP="specs/f/loop.md"
SPEC="specs/f"

# check NAME WANT_RC [WANT_STDOUT]
check() {
  local out rc
  out=$(cd "$R" && bash "$TG" check "$LOOP" "$SPEC" 2>/dev/null); rc=$?
  if [ "$rc" != "$2" ]; then fail "$1" "exit $rc, want $2 (stdout: $out)"; return; fi
  if [ "$#" -ge 3 ] && [ "$out" != "$3" ]; then fail "$1" "stdout '$out', want '$3'"; return; fi
  ok "$1"
}
baseline() { (cd "$R" && bash "$TG" baseline "$@") >/dev/null 2>&1; }
restore()  { git -C "$R" checkout -q -- . ; git -C "$R" clean -qfd -e specs/f/test-baseline.md; }

# --- no baseline yet ----------------------------------------------------------
check "check without a baseline exits 2" 2

baseline "$SPEC" || fail "baseline" "exit $?"
grep -q '^head: [0-9a-f]\{40\}$' "$R/$SPEC/test-baseline.md" && grep -q '^snapshot: [0-9a-f]\{40\}$' "$R/$SPEC/test-baseline.md" \
  && ok "baseline file has head and snapshot" || fail "baseline file" "$(cat "$R/$SPEC/test-baseline.md")"
[ -z "$(git -C "$R" stash list)" ] && ok "baseline leaves the stash list empty" || fail "stash list" "not empty"

check "clean tree passes" 0 ""

echo new > "$R/tests/new_test.sh"
check "adding a new test is allowed" 0 ""
restore

echo changed >> "$R/src/x.sh"
check "editing a non-test file is allowed" 0 ""
restore

echo weakened >> "$R/tests/a_test.sh"
check "editing an existing test is caught" 1 "tests/a_test.sh"
restore

rm "$R/tests/b_test.sh"
check "deleting an existing test is caught" 1 "tests/b_test.sh"
restore

echo deeper >> "$R/lib/deep/c_test.sh"
check "a nested match of **/*_test.sh is caught" 1 "lib/deep/c_test.sh"
restore

git -C "$R" mv tests/a_test.sh tests/renamed_test.sh
check "renaming an existing test counts as a deletion" 1 "tests/a_test.sh"
git -C "$R" mv tests/renamed_test.sh tests/a_test.sh

# --- edits made BEFORE the baseline (e.g. a parked feature's work) ------------
echo parked >> "$R/tests/b_test.sh"
baseline --reset "$SPEC"
check "an edit already present at the baseline is not blamed" 0 ""
echo more >> "$R/tests/b_test.sh"
check "a further edit after the baseline is caught" 1 "tests/b_test.sh"
restore

# --- reuse vs re-record -------------------------------------------------------
baseline --reset "$SPEC"
snap1=$(awk '$1 == "snapshot:" { print $2 }' "$R/$SPEC/test-baseline.md")
echo edit >> "$R/tests/a_test.sh"
baseline "$SPEC"
snap2=$(awk '$1 == "snapshot:" { print $2 }' "$R/$SPEC/test-baseline.md")
[ "$snap1" = "$snap2" ] && ok "same HEAD: baseline is reused, so a restart keeps it" \
  || fail "reuse" "snapshot changed from $snap1 to $snap2"
check "the reused baseline still catches the edit" 1 "tests/a_test.sh"
restore

echo y > "$R/src/y.sh"; commit "move HEAD"
baseline "$SPEC"
head_now=$(git -C "$R" rev-parse HEAD)
grep -q "^head: $head_now$" "$R/$SPEC/test-baseline.md" && ok "moved HEAD: baseline is re-recorded" \
  || fail "re-record" "$(cat "$R/$SPEC/test-baseline.md")"

# --- not applicable -----------------------------------------------------------
cp "$R/$LOOP" "$SCRATCH/keep.md"
printf '# loop.md\n## Goal\nG\n' > "$R/$LOOP"
check "no Protected tests section exits 3" 3
printf '# loop.md\n## Protected tests\n- N/A — no tests in this project\n' > "$R/$LOOP"
check "Protected tests: N/A exits 3" 3
cp "$SCRATCH/keep.md" "$R/$LOOP"

mkdir -p "$SCRATCH/plain/s"
cp "$SCRATCH/keep.md" "$SCRATCH/plain/s/loop.md"
(cd "$SCRATCH/plain" && bash "$TG" baseline s) >/dev/null 2>&1; rc=$?
[ "$rc" = 3 ] && ok "outside a git repo, baseline exits 3" || fail "no repo" "exit $rc"

# --- errors -------------------------------------------------------------------
(cd "$R" && bash "$TG" bogus) >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "unknown subcommand exits 2" || fail "usage" "exit $rc"

[ "$FAILS" -eq 0 ] || { echo "$FAILS failure(s)"; exit 1; }
echo "all passed"
