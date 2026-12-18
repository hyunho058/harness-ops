#!/usr/bin/env bash
#
# gate-fingerprint.sh — the approval lock on a loop contract (loop.md)
# =============================================================================
#
# PURPOSE
#   An unattended loop runs against a loop.md a human approved earlier, in a
#   batch (build-order Phase 2) or through specify's unattended run. Nothing
#   used to stop the contract changing after that approval: the agent doing the
#   work can edit loop.md, and a changed contract ran unattended on the strength
#   of the old approval. This script is the lock.
#
#   The approver STAMPS the fingerprint of the approved text into loop.md:
#
#       gate-fingerprint: sha256:<64 hex>
#
#   and every unattended entry VERIFIES it. Both sides MUST obtain the
#   fingerprint by running THIS script — never hand-roll the hash — so producer
#   and verifier cannot disagree about a file nobody edited.
#
# USAGE
#   gate-fingerprint.sh <loop.md>              print  sha256:<hex>
#   gate-fingerprint.sh --canonical <loop.md>  print the exact text that is hashed
#   gate-fingerprint.sh --stamp <loop.md>      write/replace the gate-fingerprint line
#   gate-fingerprint.sh --verify <loop.md>     compare the stamped line to the file
#
# EXIT
#   0  printed / stamped / verify: the stamped line matches
#   1  verify only: the line is missing, or it does not match (reason on stderr)
#   2  error — wrong arguments, unreadable file, no sha256 tool, write failed
#
# WHAT IS HASHED — EVERYTHING A HUMAN APPROVED  (deny by default)
#   The whole file, EXCEPT:
#     - the `## Lessons` section: from its heading to the next `## ` heading or
#       EOF. The loop appends lessons during unattended runs by design, and a
#       lesson can only ADD a check, never remove one.
#     - the marker lines `gate-fingerprint:`, `pre-approved-unattended:` and
#       `pre-approved-unattended-spec:` wherever they appear — they record the
#       approval, they are not what was approved. Excluding the fingerprint
#       line is also what lets --stamp write it without changing the hash.
#   Excluding by blacklist is deliberate: any section added later, the gates,
#   the autonomy boundary and `## Protected tests` are all covered without a
#   change here.
#
# CANONICAL NORMALIZATION
#   1. A trailing `\r` is stripped from every line (CRLF tolerance).
#   2. Trailing spaces/tabs are stripped from every line.
#   3. Blank lines are dropped — re-spacing the file is not a contract change.
#   4. A `## ` heading inside a ``` fence is text, not a section boundary.
#   5. Lines are joined with `\n`; the text ends with exactly one `\n`.
#   6. sha256 of those bytes, lowercase hex, printed as `sha256:<hex>`.
#
# --stamp
#   Replaces the first `gate-fingerprint:` line and drops any others. With none,
#   inserts it right after the first `pre-approved-unattended…:` line, else after
#   the first `# ` title line, else as line 1. Written atomically (temp file in
#   the same directory, then rename).
#
# PORTABILITY
#   bash + POSIX awk; `shasum -a 256` (macOS) or `sha256sum` (Linux).
#
# TESTS
#   bash skills/loop/tests/tt1_gate_fingerprint_test.sh   (also run by `make test`)
#
set -eu

LC_ALL=C
export LC_ALL

PROG="gate-fingerprint.sh"
err() { printf '%s: %s\n' "$PROG" "$*" >&2; }
usage() { err "usage: $PROG [--canonical | --stamp | --verify] <loop.md>"; }

mode=print
case "${1:-}" in
  --canonical) mode=canonical; shift ;;
  --stamp)     mode=stamp;     shift ;;
  --verify)    mode=verify;    shift ;;
  -*)          usage; exit 2 ;;
esac

if [ "$#" -ne 1 ]; then usage; exit 2; fi
file="$1"
if [ ! -e "$file" ]; then err "no such file: $file"; exit 2; fi
if [ -d "$file" ]; then err "is a directory, expected loop.md: $file"; exit 2; fi
if [ ! -r "$file" ]; then err "file not readable: $file"; exit 2; fi

MARKER_RE='^(gate-fingerprint|pre-approved-unattended|pre-approved-unattended-spec):'

canonical() {
  awk -v marker="$MARKER_RE" '
    {
      line = $0
      sub(/\r$/, "", line)
      sub(/[ \t]+$/, "", line)
      if (line ~ /^```/) inFence = !inFence
      if (!inFence && line ~ /^## /) {
        inLessons = (line ~ /^## Lessons([ \t(]|$)/)
      }
      if (inLessons) next
      if (line ~ marker) next
      if (line == "") next
      print line
    }
  ' "$1"
}

fingerprint() {
  text=$(canonical "$1")
  if command -v shasum >/dev/null 2>&1; then
    hex=$(printf '%s\n' "$text" | shasum -a 256 | awk '{print $1}')
  elif command -v sha256sum >/dev/null 2>&1; then
    hex=$(printf '%s\n' "$text" | sha256sum | awk '{print $1}')
  else
    err "no sha256 tool found (need 'shasum' or 'sha256sum')"
    return 2
  fi
  if [ -z "$hex" ]; then err "sha256 computation produced no output"; return 2; fi
  printf 'sha256:%s\n' "$hex"
}

case "$mode" in
  canonical)
    text=$(canonical "$file")
    printf '%s\n' "$text"
    ;;
  print)
    fingerprint "$file"
    ;;
  verify)
    want=$(fingerprint "$file") || exit 2
    have=$(awk '
      { sub(/\r$/, "") }
      /^gate-fingerprint:/ { sub(/^gate-fingerprint:[ \t]*/, ""); sub(/[ \t]+$/, ""); print; exit }
    ' "$file")
    if [ -z "$have" ]; then
      err "no gate-fingerprint line in $file"
      exit 1
    fi
    if [ "$have" != "$want" ]; then
      err "gate-fingerprint mismatch in $file: stamped $have, file is $want"
      exit 1
    fi
    ;;
  stamp)
    fp=$(fingerprint "$file") || exit 2
    dir=$(dirname "$file")
    tmp=$(mktemp "$dir/.loop.md.stamp.XXXXXX") || { err "cannot create a temp file in $dir"; exit 2; }
    trap 'rm -f "$tmp"' EXIT INT TERM
    awk -v fp="gate-fingerprint: $fp" '
      { lines[NR] = $0 }
      END {
        n = NR
        for (i = 1; i <= n; i++) {
          l = lines[i]; sub(/\r$/, "", l)
          if (l ~ /^gate-fingerprint:/) { if (!existing) existing = i }
          else if (!approval && l ~ /^pre-approved-unattended(-spec)?:/) approval = i
          else if (!title && l ~ /^# /) title = i
        }
        if (existing) {
          mode = "replace"; at = existing
        } else {
          mode = "after"
          if (approval)    at = approval
          else if (title)  at = title
          else             at = 0
        }
        if (mode == "after" && at == 0) print fp
        for (i = 1; i <= n; i++) {
          l = lines[i]; sub(/\r$/, "", l)
          if (l ~ /^gate-fingerprint:/) {
            if (i == at) print fp
            continue
          }
          print lines[i]
          if (mode == "after" && i == at) print fp
        }
      }
    ' "$file" > "$tmp" || { err "failed to write $tmp"; exit 2; }
    mv "$tmp" "$file" || { err "failed to replace $file"; exit 2; }
    trap - EXIT INT TERM
    printf '%s\n' "$fp"
    ;;
esac
