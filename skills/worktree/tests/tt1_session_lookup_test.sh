#!/usr/bin/env bash
# TT1 — acceptance tests for R1 (worktree Remove > step 3 session lookup, spec D1, D2, D5).
# Black box: extracts the step-3 snippet from skills/worktree/SKILL.md and runs it
# against a stub tmux under bash and (when present) zsh -f. Never starts a real tmux.
# Run from the repo root: bash skills/worktree/tests/tt1_session_lookup_test.sh
set -u

SKILL="skills/worktree/SKILL.md"
HEADING='### 3. Kill the bound tmux session'
FIXTURE='/fixture/b'
TAB=$(printf '\t')

FAILS=0
ok()   { echo "ok   - $1"; }
fail() { echo "FAIL - $1: $2"; FAILS=$((FAILS + 1)); }
die()  { echo "FAIL - extraction: $1"; exit 1; }

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
unset SESSION

# ---------------------------------------------------------------------------
# Extraction: first ```bash block after the step-3 heading (D5).
# ---------------------------------------------------------------------------
[ -f "$SKILL" ] || die "$SKILL not found (run from the repo root)"

head_line=$(grep -n "^### 3\. Kill the bound tmux session" "$SKILL" | head -n 1 | cut -d: -f1)
[ -n "$head_line" ] || die "step-3 heading '$HEADING' not found in $SKILL"

# Prints the block body; exit 2 = no opening fence before the next heading,
# exit 3 = opening fence never closed.
extract_block() {
  tail -n "+$((head_line + 1))" "$SKILL" | awk '
    in_b == 0 && /^#{1,3} / { exit 2 }
    in_b == 0 && /^[[:space:]]*```bash[[:space:]]*$/ { in_b = 1; next }
    in_b == 1 && /^[[:space:]]*```[[:space:]]*$/ { closed = 1; exit 0 }
    in_b == 1 { print }
    END { if (in_b == 0) exit 2; if (!closed) exit 3 }
  '
}
BLOCK_FILE="$SCRATCH/block.txt"
extract_block >"$BLOCK_FILE"
rc=$?
[ "$rc" -eq 0 ] || die "first bash block under '$HEADING' not found in $SKILL (awk exit $rc)"
[ -s "$BLOCK_FILE" ] || die "first bash block under '$HEADING' in $SKILL is empty"

BLOCK=$(cat "$BLOCK_FILE"; echo x); BLOCK=${BLOCK%x}

PFX='SESSION=$('
case "$BLOCK" in
  *"$PFX"*) : ;;
  *) die "'SESSION=\$(' prefix not found in the step-3 block of $SKILL" ;;
esac

READ_LINE=$(grep -m 1 'read -r' "$BLOCK_FILE")
[ -n "$READ_LINE" ] || die "'read -r' line not found in the step-3 block of $SKILL"

# Forms derived from a block text: wrapped = block as written; bare = text between
# 'SESSION=$(' and the block's last ')'. '<abs-path>' becomes the fixture path.
subst_abs() { printf '%s' "$1" | sed "s|<abs-path>|$FIXTURE|g"; }
wrapped_of() { subst_abs "$1"; }
bare_of() {
  local rest
  rest="${1#*"$PFX"}"
  case "$rest" in
    *')'*) : ;;
    *) return 1 ;;
  esac
  subst_abs "${rest%')'*}"
}

WRAPPED=$(wrapped_of "$BLOCK")
BARE=$(bare_of "$BLOCK") || die "no ')' after 'SESSION=\$(' in the step-3 block of $SKILL"

# ---------------------------------------------------------------------------
# Stub tmux: two sessions, one on the fixture path. Prepended to PATH.
# ---------------------------------------------------------------------------
BIN="$SCRATCH/bin"
mkdir -p "$BIN"
cat >"$BIN/tmux" <<'EOF_STUB'
#!/bin/sh
printf 'alpha\t/fixture/a\nbeta\t/fixture/b\n'
EOF_STUB
chmod +x "$BIN/tmux"
PATH="$BIN:$PATH"
export PATH

# run_form SHELL CASE FORM_TEXT
# Writes, under $SCRATCH/CASE/: stdout, before (PATH), after (PATH), session, tr_exit.
run_form() {
  local sh="$1" name="$2" form="$3" d="$SCRATCH/$2"
  mkdir -p "$d"
  {
    printf "printf '%%s\\\\n' \"\$PATH\" > '%s/before'\n" "$d"
    printf '%s\n' "$form"
    printf "printf '%%s\\\\n' \"\$PATH\" > '%s/after'\n" "$d"
    printf "printf '%%s\\\\n' \"\${SESSION-}\" > '%s/session'\n" "$d"
    printf "echo probe | tr p q > '%s/tr_out' 2> '%s/tr_err'\n" "$d" "$d"
    printf "printf '%%s\\\\n' \"\$?\" > '%s/tr_exit'\n" "$d"
  } >"$d/script.sh"
  case "$sh" in
    zsh)  zsh -f "$d/script.sh" >"$d/stdout" 2>"$d/stderr" </dev/null ;;
    bash) BASH_ENV= bash "$d/script.sh" >"$d/stdout" 2>"$d/stderr" </dev/null ;;
  esac
}

# Problems for one run, one per line; empty output = all checks passed.
#   mode bare:    stdout has beta and not alpha
#   mode wrapped: SESSION is exactly beta
#   always:       PATH unchanged, tr exit 0
check_run() {
  local name="$1" mode="$2" d="$SCRATCH/$1"
  if [ "$mode" = bare ]; then
    grep -q 'beta' "$d/stdout" || echo "stdout lacks 'beta': $(head -c 200 "$d/stdout")"
    grep -q 'alpha' "$d/stdout" && echo "stdout contains 'alpha'"
  else
    [ "$(cat "$d/session")" = "beta" ] || echo "SESSION is '$(cat "$d/session")', want 'beta'"
  fi
  path_problem "$name"
  tr_problem "$name"
}
path_problem() {
  local d="$SCRATCH/$1"
  if [ ! -f "$d/before" ] || [ ! -f "$d/after" ]; then
    echo "PATH not recorded (stderr: $(head -c 200 "$d/stderr"))"
  elif ! cmp -s "$d/before" "$d/after"; then
    echo "PATH changed: '$(cat "$d/before")' -> '$(cat "$d/after")'"
  fi
}
tr_problem() {
  local d="$SCRATCH/$1"
  [ "$(cat "$d/tr_exit" 2>/dev/null)" = "0" ] \
    || echo "tr exit '$(cat "$d/tr_exit" 2>/dev/null)', want 0 ($(head -c 200 "$d/tr_err"))"
}
report() {
  local label="$1" problems="$2"
  if [ -z "$problems" ]; then ok "$label"; else fail "$label" "$(printf '%s' "$problems" | tr '\n' ';')"; fi
}

HAVE_ZSH=0
command -v zsh >/dev/null 2>&1 && HAVE_ZSH=1

# ---------------------------------------------------------------------------
# R1.1: bare pipeline under zsh keeps PATH
# ---------------------------------------------------------------------------
if [ "$HAVE_ZSH" -eq 1 ]; then
  run_form zsh r11 "$BARE"
  report "R1.1 bare pipeline under zsh -f prints beta, keeps PATH, tr runs" "$(check_run r11 bare)"
else
  echo "skip - zsh not found (R1.1 bare pipeline under zsh)"
fi

# ---------------------------------------------------------------------------
# R1.2: bare pipeline under bash keeps PATH
# ---------------------------------------------------------------------------
run_form bash r12 "$BARE"
report "R1.2 bare pipeline under bash prints beta, keeps PATH, tr runs" "$(check_run r12 bare)"

# ---------------------------------------------------------------------------
# R1.3: wrapped snippet sets SESSION in both shells
# ---------------------------------------------------------------------------
run_form bash r13b "$WRAPPED"
report "R1.3 wrapped snippet under bash sets SESSION=beta, keeps PATH, tr runs" "$(check_run r13b wrapped)"
if [ "$HAVE_ZSH" -eq 1 ]; then
  run_form zsh r13z "$WRAPPED"
  report "R1.3 wrapped snippet under zsh -f sets SESSION=beta, keeps PATH, tr runs" "$(check_run r13z wrapped)"
else
  echo "skip - zsh not found (R1.3 wrapped snippet under zsh)"
fi

# ---------------------------------------------------------------------------
# Self-check (D5): the harness must see the bug on a copy renamed back to name/path.
# ---------------------------------------------------------------------------
if [ "$HAVE_ZSH" -eq 1 ]; then
  OLD_BLOCK=$(printf '%s' "$BLOCK" | sed 's/sname/name/g; s/spath/path/g')
  OLD_BARE=$(bare_of "$OLD_BLOCK")
  run_form zsh selfcheck "$OLD_BARE"
  if [ -n "$(path_problem selfcheck)$(tr_problem selfcheck)" ]; then
    ok "self-check: name/path copy of the bare pipeline fails under zsh -f"
  else
    fail "self-check: name/path copy of the bare pipeline fails under zsh -f" \
         "the renamed-back copy kept PATH and ran tr, so this harness cannot see the bug"
  fi
else
  echo "skip - zsh not found (self-check against the name/path copy)"
fi

# ---------------------------------------------------------------------------
# R1.4: snippet text keeps its shape with the new field names
# ---------------------------------------------------------------------------
FIELDS=$(printf '%s\n' "$READ_LINE" | sed 's/.*read -r[[:space:]]*//; s/[[:space:]]*;.*//' | tr -s ' \t' '  ')
FIELDS=${FIELDS% }
if [ "$FIELDS" = "sname spath" ]; then
  ok "R1.4 read -r field list is exactly 'sname spath'"
else
  fail "R1.4 read -r field list is exactly 'sname spath'" "got '$FIELDS'"
fi

if grep -Eq '"\$spath"[[:space:]]*=[[:space:]]*"<abs-path>"' "$BLOCK_FILE"; then
  ok "R1.4 block compares \"\$spath\" with \"<abs-path>\""
else
  fail "R1.4 block compares \"\$spath\" with \"<abs-path>\"" "no '\"\$spath\" = \"<abs-path>\"' in the block"
fi

if grep -Eq 'printf.*"\$sname"' "$BLOCK_FILE"; then
  ok "R1.4 block prints \"\$sname\""
else
  fail "R1.4 block prints \"\$sname\"" "no printf of \"\$sname\" in the block"
fi

FMT_LINE=$(grep -m 1 'tmux list-sessions -F' "$BLOCK_FILE")
FMT=$(printf '%s\n' "$FMT_LINE" | sed -n "s/.*list-sessions -F[[:space:]]*'\([^']*\)'.*/\1/p")
case "$FMT" in
  *"$TAB"*) ok "R1.4 tmux list-sessions -F format string contains a literal tab" ;;
  *) fail "R1.4 tmux list-sessions -F format string contains a literal tab" "format string: '$FMT'" ;;
esac

IFS_VAL=$(printf '%s\n' "$READ_LINE" | sed -n "s/.*IFS='\([^']*\)'.*/\1/p")
case "$IFS_VAL" in
  *"$TAB"*) ok "R1.4 IFS value contains a literal tab" ;;
  *) fail "R1.4 IFS value contains a literal tab" "IFS value: '$IFS_VAL'" ;;
esac

if grep -nE '\$[0-9]' "$SKILL" >"$SCRATCH/dollar_digit"; then
  fail "R1.4 $SKILL contains no dollar-digit" "$(head -n 3 "$SCRATCH/dollar_digit" | tr '\n' ';')"
else
  ok "R1.4 $SKILL contains no dollar-digit"
fi

[ "$FAILS" -eq 0 ] || exit 1
exit 0
