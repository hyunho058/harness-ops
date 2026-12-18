# loop.md — Loop Contract

pre-approved-unattended-spec: yes
gate-fingerprint: sha256:661c60c42d542313ae3e6d1aeff7a7e27d0336e342cdf35e3db10d801c909ff7

## Goal
Verify the worktree skill's Remove › step 3 fix against `specs/worktree-path-var/spec.md` (R0–R3): the `read` loop uses `sname`/`spath`, `PATH` survives in zsh and bash, the note explains the zsh hazard, and the Gemini copy is regenerated.

## Scope & non-goals
- In: `skills/worktree/SKILL.md` (Remove › step 3 and its note), `.gemini/commands/harness-ops/worktree.toml` (generated only).
- Out: every other part of the worktree skill; the test files listed in `specs/worktree-path-var/gwt-tests.md` (never modified).

## Out of Scope (parked)
(none)

---

## Gate 1 — Pass/Fail  (100% required, binary)

| Check | Command |
|-------|---------|
| build | N/A — Markdown skills and shell scripts, nothing to build |
| typecheck | N/A — no typed language |
| lint (syntax) | `bash -n skills/worktree/tests/tt1_session_lookup_test.sh && bash -n skills/worktree/tests/tt2_gemini_copy_test.sh && bash -n skills/worktree/tests/tt3_zsh_note_test.sh` |
| lint (portability) | `bash scripts/portability-lint.sh` |
| generated copy | `bash scripts/gen-gemini-commands.sh --check` |
| tests | `make test` |

## Gate 2 — Quantitative  (measured vs threshold)

| Metric | Threshold | How measured |
|--------|-----------|--------------|
| dollar-digit occurrences in `skills/worktree/SKILL.md` | `= 0` | `grep -cE '\$[0-9]' skills/worktree/SKILL.md` |
| `read -r name path` occurrences in SKILL.md + toml | `= 0` | `grep -c 'read -r name path' skills/worktree/SKILL.md .gemini/commands/harness-ops/worktree.toml` |
| diff hunks in `skills/worktree/SKILL.md` outside Remove › step 3 | `= 0` | each `git diff -U0` hunk's new-line range lies strictly between the `### 3. Kill the bound tmux session` and `### 4. Remove and prune` headings (corrected at iteration 1 VERIFY: the first wording, `= 1` hunk, could not tell two step-3 edits from an out-of-scope one) |

## Gate 3 — Qualitative  (score + grounds + action; threshold ≥ 8/10 each)

- **Spec alignment** — the diff does what T1 specifies and nothing beyond (D1–D4, Constraints).
- **Note clarity** — would the next editor understand why `path` is forbidden and what to use instead?
- **Snippet integrity** — tabs, field order (path last), and behaviour of the lookup unchanged apart from the rename.

---

## Autonomy Boundary

**✅ Auto-fix:** docs/comments, local renames, behaviour-preserving edits inside the in-scope region; regenerate the toml only via `scripts/gen-gemini-commands.sh`.

**🛑 STOP:** DB schema, data-loss migrations, auth/permission, payment/security, anything that conflicts with the spec, modifying a file listed in `gwt-tests.md`.

## Lessons

### L1 — A hunk count does not express "only this section changed"
- cause: gate-fail
- source: auto-unattended
- form: context
- status: active
- check: —
- note: Gate 2 first asked for `= 1` diff hunk to mean "step 3 only"; with `-U0`, two edits inside step 3 made 2 hunks and failed a correct change. State scope metrics as line ranges between headings, not hunk counts.
