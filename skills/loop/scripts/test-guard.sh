#!/usr/bin/env bash
#
# test-guard.sh — catch a loop editing or deleting the tests it is judged by
# =============================================================================
#
# PURPOSE
#   Gate 1 is "the test suite is green". The cheapest way to turn it green is to
#   weaken or delete a test, and nothing used to notice. This script records the
#   state of the working tree when a loop starts, then lists every PROTECTED
#   test file that has since been edited or deleted. The loop treats a non-empty
#   list as an autonomy boundary (skills/loop/SKILL.md › Autonomy Boundary).
#
#   Adding NEW test files is never flagged — that is normal loop work. Only a
#   file that existed at the baseline and has been modified or removed counts.
#
# USAGE
#   test-guard.sh baseline <specDir>           record the baseline (reuse if still valid)
#   test-guard.sh baseline --reset <specDir>   record a fresh baseline unconditionally
#   test-guard.sh check <loop.md> <specDir>    list protected tests edited/deleted since
#
#   baseline writes <specDir>/test-baseline.md:
#       head: <sha of HEAD when recorded>
#       snapshot: <commit holding the working tree when recorded>
#   The snapshot is `git stash create` — a commit object of the tracked working
#   tree that changes nothing in the tree, the index, or the stash list — or
#   HEAD itself when the tree is clean. It therefore includes uncommitted edits
#   that were already there when the loop started (another feature's parked
#   work, say), so those are never blamed on this loop.
#   Without --reset an existing file is reused when its `head:` still equals
#   HEAD, so a loop that restarts after a crash or compaction keeps its original
#   baseline. A moved HEAD (someone committed since) means the file is from an
#   earlier run: it is recorded afresh.
#
#   check reads the globs listed under `## Protected tests` in loop.md (one per
#   bullet, backticks optional; globs are relative to the repository root and
#   use git's `:(glob)` pathspec rules, where `**/` spans directories), and
#   prints one path per line for each protected file that is modified or
#   deleted relative to the snapshot (renames count as a deletion).
#
# EXIT
#   0  baseline recorded / check: nothing protected was touched
#   1  check: protected tests were touched (paths on stdout)
#   2  error — bad arguments, unreadable file, git failed, no baseline file
#   3  not applicable — not inside a git work tree, HEAD has no commit yet, or
#      loop.md has no `## Protected tests` section or lists `N/A`. The loop runs
#      on and reports the guard as `unguarded`; contracts written before this
#      section existed keep working unchanged.
#
# TESTS
#   bash skills/loop/tests/tt2_test_guard_test.sh   (also run by `make test`)
#
set -eu

LC_ALL=C
export LC_ALL

PROG="test-guard.sh"
err() { printf '%s: %s\n' "$PROG" "$*" >&2; }
usage() {
  err "usage: $PROG baseline [--reset] <specDir>"
  err "       $PROG check <loop.md> <specDir>"
}

# in_repo: exit 3 unless we are in a git work tree with a commit at HEAD.
in_repo() {
  if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    err "not inside a git work tree"
    exit 3
  fi
  if ! git rev-parse --verify --quiet HEAD >/dev/null; then
    err "HEAD has no commit yet"
    exit 3
  fi
}

field() {  # field <name> <file>
  awk -v k="$1:" '{ sub(/\r$/, "") } $1 == k { print $2; exit }' "$2"
}

cmd="${1:-}"
[ "$#" -gt 0 ] && shift

case "$cmd" in
  baseline)
    reset=0
    if [ "${1:-}" = "--reset" ]; then reset=1; shift; fi
    if [ "$#" -ne 1 ]; then usage; exit 2; fi
    spec_dir="$1"
    if [ ! -d "$spec_dir" ]; then err "no such directory: $spec_dir"; exit 2; fi
    in_repo
    file="$spec_dir/test-baseline.md"
    head=$(git rev-parse HEAD)
    if [ "$reset" -eq 0 ] && [ -f "$file" ] && [ "$(field head "$file")" = "$head" ] \
       && [ -n "$(field snapshot "$file")" ]; then
      exit 0
    fi
    snap=$(git stash create) || { err "git stash create failed"; exit 2; }
    [ -n "$snap" ] || snap="$head"
    tmp=$(mktemp "$spec_dir/.test-baseline.XXXXXX") || { err "cannot create a temp file in $spec_dir"; exit 2; }
    printf 'head: %s\nsnapshot: %s\n' "$head" "$snap" > "$tmp"
    mv "$tmp" "$file" || { rm -f "$tmp"; err "failed to write $file"; exit 2; }
    ;;

  check)
    if [ "$#" -ne 2 ]; then usage; exit 2; fi
    loop_md="$1"; spec_dir="$2"
    if [ ! -f "$loop_md" ] || [ ! -r "$loop_md" ]; then err "cannot read: $loop_md"; exit 2; fi

    # Globs under `## Protected tests`, one per bullet; fences are skipped.
    globs=$(awk '
      { sub(/\r$/, "") }
      /^```/ { fence = !fence; next }
      fence { next }
      /^## / { inSec = ($0 ~ /^## Protected tests([ \t(]|$)/); if (inSec) seen = 1; next }
      inSec && /^[ \t]*[-*][ \t]+/ {
        g = $0
        sub(/^[ \t]*[-*][ \t]+/, "", g)
        gsub(/`/, "", g)
        sub(/[ \t]+$/, "", g)
        if (g != "") print g
      }
      END { if (!seen) exit 3 }
    ' "$loop_md") || {
      rc=$?
      if [ "$rc" -eq 3 ]; then err "no '## Protected tests' section in $loop_md"; exit 3; fi
      err "failed to parse $loop_md"; exit 2
    }
    case "$globs" in
      ""|N/A*|"n/a"*|none*) err "no protected tests listed in $loop_md"; exit 3 ;;
    esac

    in_repo
    file="$spec_dir/test-baseline.md"
    if [ ! -f "$file" ]; then err "no baseline: $file (run '$PROG baseline $spec_dir' first)"; exit 2; fi
    snap=$(field snapshot "$file")
    if [ -z "$snap" ] || ! git rev-parse --verify --quiet "$snap^{commit}" >/dev/null; then
      err "baseline snapshot missing or not a commit in $file"
      exit 2
    fi

    top=$(git rev-parse --show-toplevel)
    set --
    while IFS= read -r g; do
      [ -n "$g" ] && set -- "$@" ":(glob)$g"
    done <<EOF
$globs
EOF
    touched=$(cd "$top" && git diff --name-only --no-renames --diff-filter=DM "$snap" -- "$@") || {
      err "git diff failed"; exit 2
    }
    if [ -n "$touched" ]; then
      printf '%s\n' "$touched"
      exit 1
    fi
    ;;

  *)
    usage
    exit 2
    ;;
esac
