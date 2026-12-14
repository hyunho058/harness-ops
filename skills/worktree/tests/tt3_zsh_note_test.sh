#!/usr/bin/env bash
# TT3 — acceptance tests for R3 (spec specs/worktree-path-var, decision D4).
# Black box: reads skills/worktree/SKILL.md only. Takes the lines after the
# closing fence of the first ```bash block under "### 3. Kill the bound tmux
# session" up to the line starting "- If a session is found", and checks that
# the note there explains the zsh path/PATH tie and keeps its earlier rules.
# Run from the repo root: bash skills/worktree/tests/tt3_zsh_note_test.sh
set -u

SKILL="skills/worktree/SKILL.md"

FAILS=0
ok()   { echo "ok   - $1"; }
fail() { echo "FAIL - $1: $2"; FAILS=$((FAILS + 1)); }

if [ ! -f "$SKILL" ]; then
  echo "FAIL - extraction: $SKILL not found (run from the repo root)"
  exit 1
fi

# Extract the note. awk prints the region, or exits with a code naming the
# first anchor it could not find:
#   2 = step-3 heading, 3 = first ```bash block after it,
#   4 = closing fence of that block, 5 = "- If a session is found" line.
NOTE="$(awk '
  BEGIN { stage = 0 }
  stage == 0 { if (index($0, "### 3. Kill the bound tmux session") == 1) stage = 1; next }
  stage == 1 { if ($0 ~ /^```bash[[:space:]]*$/) stage = 2; next }
  stage == 2 { if ($0 ~ /^```[[:space:]]*$/) stage = 3; next }
  stage == 3 {
    if (index($0, "- If a session is found") == 1) { stage = 4; exit }
    print
    next
  }
  END {
    if (stage == 0) exit 2
    if (stage == 1) exit 3
    if (stage == 2) exit 4
    if (stage == 3) exit 5
  }
' "$SKILL")"
rc=$?
case "$rc" in
  0) ;;
  2) echo "FAIL - extraction: no line starting '### 3. Kill the bound tmux session' in $SKILL"; exit 1 ;;
  3) echo "FAIL - extraction: no \`\`\`bash block after the step-3 heading in $SKILL"; exit 1 ;;
  4) echo "FAIL - extraction: the step-3 \`\`\`bash block has no closing fence in $SKILL"; exit 1 ;;
  5) echo "FAIL - extraction: no line starting '- If a session is found' after the step-3 snippet in $SKILL"; exit 1 ;;
  *) echo "FAIL - extraction: awk exited $rc"; exit 1 ;;
esac

if [ -z "$NOTE" ]; then
  echo "FAIL - extraction: the note between the step-3 snippet and '- If a session is found' is empty"
  exit 1
fi

# expect_contains CASE NEEDLE: the note contains NEEDLE literally.
expect_contains() {
  local name="$1" needle="$2"
  case "$NOTE" in
    *"$needle"*) ok "$name" ;;
    *) fail "$name" "note does not contain $(printf '%q' "$needle")" ;;
  esac
}

# R3.1 — the note names the zsh hazard and the rule.
expect_contains "R3.1 note mentions zsh"        'zsh'
expect_contains "R3.1 note mentions \`path\`"   '`path`'
expect_contains "R3.1 note mentions \`PATH\`"   '`PATH`'
expect_contains "R3.1 note mentions \`sname\`"  '`sname`'
expect_contains "R3.1 note mentions \`spath\`"  '`spath`'

case "$NOTE" in
  *'`$( … )`'* | *'`$(…)`'*) ok "R3.1 note mentions \`\$( … )\`" ;;
  *) fail "R3.1 note mentions \`\$( … )\`" "note contains neither \`\$( … )\` nor \`\$(…)\`" ;;
esac

# R3.1 — the earlier rules are still stated.
expect_contains "R3.1 note still states the dollar-digit rule" 'dollar-digit'
expect_contains "R3.1 note still says the path is read last"   'last'

# R3.1 — the note itself contains no dollar sign followed by a digit.
hits="$(printf '%s\n' "$NOTE" | grep -nE '\$[0-9]' || true)"
if [ -z "$hits" ]; then
  ok "R3.1 note contains no dollar-digit"
else
  fail "R3.1 note contains no dollar-digit" "found: $(printf '%s' "$hits" | head -n 3 | tr '\n' ' ')"
fi

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS check(s) failed"
  exit 1
fi
echo "all checks passed"
