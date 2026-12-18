#!/usr/bin/env bash
# TT1 — gate-fingerprint.sh: what changes the fingerprint and what does not.
# The lock is only useful if (a) every edit to an approved part of loop.md is
# caught and (b) the edits the loop is ALLOWED to make (lessons, markers,
# spacing) never trip it — a false mismatch would park every unattended run.
# Run from the repo root: bash skills/loop/tests/tt1_gate_fingerprint_test.sh
set -u

FP="skills/loop/scripts/gate-fingerprint.sh"
SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT

FAILS=0
ok()   { echo "ok   - $1"; }
fail() { echo "FAIL - $1: $2"; FAILS=$((FAILS + 1)); }

if [ ! -f "$FP" ]; then echo "FAIL - setup: $FP not found (run from the repo root)"; exit 1; fi

base() {
  cat > "$1" <<'EOF'
# loop.md — Loop Contract

pre-approved-unattended: yes

## Goal
Ship feature X without breaking Y.

## Gate 1 — Pass/Fail  (100% required, binary)
| Check | Command |
|-------|---------|
| tests | `make test` |

## Protected tests
- `tests/**`

## Lessons  (self-learning)

### L1 — first lesson
- note: original

```
## not a heading — inside a fence
```

### L2 — after the fence
- note: original
EOF
}

# verify_rc FILE: print the --verify exit code
verify_rc() { bash "$FP" --verify "$1" >/dev/null 2>&1; echo $?; }

# expect_verify NAME FILE WANT_RC
expect_verify() {
  local got; got=$(verify_rc "$2")
  if [ "$got" = "$3" ]; then ok "$1"; else fail "$1" "--verify exited $got, want $3"; fi
}

# fresh NAME: a stamped copy of the base contract at $SCRATCH/NAME.md
fresh() {
  base "$SCRATCH/$1.md"
  bash "$FP" --stamp "$SCRATCH/$1.md" >/dev/null || fail "$1" "--stamp failed"
  echo "$SCRATCH/$1.md"
}

# --- stamping ---------------------------------------------------------------
f=$(fresh stamp)
expect_verify "stamped file verifies" "$f" 0
n=$(grep -c '^gate-fingerprint: sha256:[0-9a-f]\{64\}$' "$f")
[ "$n" = 1 ] && ok "exactly one well-formed fingerprint line" || fail "one line" "found $n"
line=$(grep -n '^gate-fingerprint:' "$f" | cut -d: -f1)
appr=$(grep -n '^pre-approved-unattended:' "$f" | cut -d: -f1)
[ "$line" = $((appr + 1)) ] && ok "line inserted right after the approval marker" \
  || fail "placement" "fingerprint on line $line, marker on line $appr"

before=$(cat "$f")
bash "$FP" --stamp "$f" >/dev/null
[ "$before" = "$(cat "$f")" ] && ok "re-stamping an unchanged file is a no-op" \
  || fail "idempotent" "second --stamp changed the file"

printf 'gate-fingerprint: sha256:stale\n' >> "$f"
bash "$FP" --stamp "$f" >/dev/null
n=$(grep -c '^gate-fingerprint:' "$f")
[ "$n" = 1 ] && ok "--stamp collapses duplicate lines to one" || fail "dedupe" "found $n lines"

f="$SCRATCH/notitle.md"
printf '## Goal\nG\n' > "$f"
bash "$FP" --stamp "$f" >/dev/null
head -1 "$f" | grep -q '^gate-fingerprint:' && ok "no marker or title: line goes first" \
  || fail "line 1" "first line is: $(head -1 "$f")"

# --- edits that MUST NOT trip the lock ---------------------------------------
f=$(fresh lessons)
sed -i.bak 's/^- note: original$/- note: rewritten by the loop/' "$f"
printf '\n### L3 — appended\n- note: new\n' >> "$f"
expect_verify "editing and appending lessons keeps the fingerprint" "$f" 0

f=$(fresh fence)
sed -i.bak '/^### L2/,$ s/original/changed after the fence/' "$f"
expect_verify "a '## ' line inside a fence does not end the Lessons section" "$f" 0

f=$(fresh markers)
sed -i.bak 's/^pre-approved-unattended: yes$/pre-approved-unattended-spec: yes/' "$f"
expect_verify "changing the approval marker keeps the fingerprint" "$f" 0

f=$(fresh spacing)
sed -i.bak 's/^## Goal$/## Goal   /' "$f"
printf '\n\n\n' >> "$f"
awk '{ print } /^## Goal/ { print "" }' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
expect_verify "blank lines and trailing whitespace keep the fingerprint" "$f" 0

f=$(fresh crlf)
want=$(bash "$FP" "$f")
sed 's/$/\r/' "$f" > "$SCRATCH/crlf2.md"
got=$(bash "$FP" "$SCRATCH/crlf2.md")
[ "$want" = "$got" ] && ok "CRLF and LF files hash the same" || fail "crlf" "$want vs $got"

# --- edits that MUST trip the lock -------------------------------------------
f=$(fresh gate1)
sed -i.bak 's/`make test`/`true`/' "$f"
expect_verify "weakening a Gate-1 command is caught" "$f" 1

f=$(fresh goal)
sed -i.bak 's/without breaking Y/quickly/' "$f"
expect_verify "editing the Goal is caught" "$f" 1

f=$(fresh protected)
sed -i.bak 's/^- `tests\/\*\*`$/- N\/A/' "$f"
expect_verify "shrinking Protected tests is caught" "$f" 1

f=$(fresh newsection)
printf '\n## Gate 2 — Quantitative\n| coverage | >= 0%% |\n' >> "$f"
# appended after Lessons, so it starts a new hashed section
expect_verify "a section added after Lessons is hashed" "$f" 1

f=$(fresh removed)
grep -v '^gate-fingerprint:' "$f" > "$f.tmp" && mv "$f.tmp" "$f"
expect_verify "a missing fingerprint line fails verify" "$f" 1

# --- errors -------------------------------------------------------------------
bash "$FP" --verify "$SCRATCH/nope.md" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "missing file exits 2" || fail "missing file" "exit $rc"
bash "$FP" >/dev/null 2>&1; rc=$?
[ "$rc" = 2 ] && ok "no arguments exits 2" || fail "no args" "exit $rc"
ls -a "$SCRATCH" | grep -q '^\.loop\.md\.stamp\.' && fail "temp files" "--stamp left a temp file" \
  || ok "--stamp leaves no temp file behind"

[ "$FAILS" -eq 0 ] || { echo "$FAILS failure(s)"; exit 1; }
echo "all passed"
