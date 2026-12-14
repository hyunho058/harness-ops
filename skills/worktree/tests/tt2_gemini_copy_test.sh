#!/usr/bin/env bash
# TT2 — acceptance tests for R2 of specs/worktree-path-var/spec.md (decision D3).
# R2.1: scripts/gen-gemini-commands.sh --check passes (generated copies match their source).
# R2.2: the step-3 block embedded in .gemini/commands/harness-ops/worktree.toml reads
#       its fields into exactly `sname spath`.
# Black box: drives the generator through its CLI and reads the generated toml as text.
# Run from the repo root: bash skills/worktree/tests/tt2_gemini_copy_test.sh
set -u

GEN="scripts/gen-gemini-commands.sh"
TOML=".gemini/commands/harness-ops/worktree.toml"
HEADING="### 3. Kill the bound tmux session"
SUCCESS_LINE="all embedded Gemini commands match their SKILL.md"

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

FAILS=0
ok()   { echo "ok   - $1"; }
fail() { echo "FAIL - $1: $2"; FAILS=$((FAILS + 1)); }

# ---------------------------------------------------------------------------
# R2.1 — `--check` exits 0 and prints the success line on stderr.
# ---------------------------------------------------------------------------
bash "$GEN" --check </dev/null >"$SCRATCH/check.out" 2>"$SCRATCH/check.err"
rc=$?
if [ "$rc" -ne 0 ]; then
  fail "R2.1 gen-gemini-commands.sh --check exits 0" \
       "exit $rc (stderr: $(head -c 400 "$SCRATCH/check.err"))"
else
  ok "R2.1 gen-gemini-commands.sh --check exits 0"
fi
if grep -qF "$SUCCESS_LINE" "$SCRATCH/check.err"; then
  ok "R2.1 --check prints the success line on stderr"
else
  fail "R2.1 --check prints the success line on stderr" \
       "stderr lacks '$SUCCESS_LINE' (stderr: $(head -c 400 "$SCRATCH/check.err"))"
fi

# ---------------------------------------------------------------------------
# R2.2 — first ```bash block after the step-3 heading in the toml reads
#        into exactly `sname spath`. Extraction failures exit non-zero, naming
#        what was not found.
# ---------------------------------------------------------------------------
if [ ! -f "$TOML" ]; then
  echo "FAIL - R2.2 extraction: $TOML not found"
  exit 1
fi

if ! grep -q "^$HEADING" "$TOML"; then
  echo "FAIL - R2.2 extraction: no line starting '$HEADING' in $TOML"
  exit 1
fi

# Print the body (fence lines excluded) of the first ```bash block after the heading.
awk -v h="$HEADING" '
  !seen && index($0, h) == 1 { seen = 1; next }
  seen && !inblk && !done && $0 ~ /^```bash[[:space:]]*$/ { inblk = 1; found = 1; next }
  inblk && $0 ~ /^```[[:space:]]*$/ { inblk = 0; done = 1; exit }
  inblk { print }
  END { if (!found) exit 3 }
' "$TOML" >"$SCRATCH/block.sh"
arc=$?
if [ "$arc" -ne 0 ] || [ ! -s "$SCRATCH/block.sh" ]; then
  echo "FAIL - R2.2 extraction: no \`\`\`bash block after '$HEADING' in $TOML"
  exit 1
fi

read_line="$(grep -m1 -E '(^|[^[:alnum:]_])read -r[[:space:]]' "$SCRATCH/block.sh")"
if [ -z "$read_line" ]; then
  echo "FAIL - R2.2 extraction: no 'read -r' line in the step-3 bash block of $TOML"
  exit 1
fi

# Field list: words after `read -r` up to the first `;` (or end of line).
fields="$(printf '%s\n' "$read_line" \
  | sed -e 's/.*read -r[[:space:]]*//' -e 's/;.*//' \
  | tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//')"
if [ "$fields" = "sname spath" ]; then
  ok "R2.2 toml step-3 block reads into exactly 'sname spath'"
else
  fail "R2.2 toml step-3 block reads into exactly 'sname spath'" \
       "read -r field list is '$fields' (line: $read_line)"
fi

if [ "$FAILS" -ne 0 ]; then
  echo "$FAILS check(s) failed"
  exit 1
fi
exit 0
