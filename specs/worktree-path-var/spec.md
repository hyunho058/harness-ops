# Spec: worktree-path-var

## Meta
- **Created**: 2026-12-13
- **Type**: dev
- **Status**: approved
- **Mode**: unattended
- **Approved by**: unattended (request marker)
- **Approved at**: 2026-12-13

## Goal
Fix the worktree skill: step 3 of the remove subcommand in plugins/harness-ops/skills/worktree/SKILL.md reads tmux output with 'while IFS=… read -r name path'. In zsh, path is tied to PATH, so the loop overwrites PATH and later commands fail with command not found. Rename the loop variables, e.g. to sname/spath.

## Non-goals
- Changing what step 3 does (find the tmux session whose path equals the worktree, confirm, then kill it) or any other step of the remove subcommand.
- Rewriting the other subcommands (create, list, attach) beyond the read loop being fixed.
- Changing the zero-dollar-digit rule or the "read the path last" rule the note below the snippet describes.
- Hand-editing the Gemini copy `.gemini/commands/harness-ops/worktree.toml`; it is regenerated.

## Confirmed Goal
Rename the fields of the `read` loop in Remove › step 3 of the worktree skill so that no variable it assigns is one zsh ties to another (`path`↔`PATH`), and the snippet finds the right session in both zsh and bash without changing `PATH`.

Done when:
- The step-3 snippet in `skills/worktree/SKILL.md` (served also as `plugins/harness-ops/skills/worktree/SKILL.md`) reads its fields into `sname` and `spath` and compares `"$spath"`.
- Running the snippet under zsh with a stub `tmux` leaves `PATH` unchanged and prints the matching session name; the same holds under bash.
- (inferred) The embedded copy in `.gemini/commands/harness-ops/worktree.toml` is regenerated with `scripts/gen-gemini-commands.sh worktree`, so `--check` stays green.
- (inferred) The explanatory note below the snippet says why the fields are not named `name`/`path`, so a later edit does not reintroduce the tied name.
- (inferred) A regression test under `skills/worktree/tests/` reproduces the zsh failure against the snippet extracted from SKILL.md and is collected by `make test`.

## Research
- The failing snippet: `SESSION=$(tmux list-sessions -F '#{session_name}<TAB>#{session_path}' … | while IFS='<TAB>' read -r name path; do [ "$path" = "<abs-path>" ] && printf '%s\n' "$name"; done)` (`skills/worktree/SKILL.md:414-418`). `IFS` holds a literal tab, confirmed with `od -c`.
- The note right below it explains the dollar-digit ban (the loader substitutes dollar-digit with invocation arguments, which broke an earlier awk version) and why `read` takes the path **last** (a path with a tab still lands whole) (`skills/worktree/SKILL.md:420-425`). The rename must keep both properties: no dollar-digit, path field last.
- zsh ties lower-case `path` (array) to `PATH`: `zsh -c 'path=x; echo $PATH'` prints `x`. zsh runs the last element of a pipeline (the `while` loop) in the **current** shell. As the skill writes it, the pipeline sits inside `SESSION=$( … )`, a subshell, so the clobbered `PATH` dies with it: under `zsh -f` with a stub `tmux`, the unfixed snippet prints the right session and `tr` still resolves afterwards. Run without the `$( … )` wrapper — as an agent does when it adapts, splits, or debugs the loop — `read … path` empties `PATH` and the next external command fails: `zsh:1: command not found: tr` (reproduced 2026-12-13). Any external command inside the loop body would fail even within the `$( … )`. The user's shell here is zsh (macOS default, `/bin/zsh`), and `capability:run-command` runs commands through it.
- The skill names the tmux path column `session_path` in three other places, all only as tmux format strings, never as shell variables (`skills/worktree/SKILL.md:144`, `:352`, `:355`). No other `read`/`for` loop in the file assigns `path` or another zsh special (`grep -nE '\b(for|read)\b.*\bpath\b'` matches only line 416).
- `plugins/harness-ops` is a symlink to `../` (`ls -la plugins`), so `plugins/harness-ops/skills/worktree/SKILL.md` and `skills/worktree/SKILL.md` are one file; the source of truth is `skills/worktree/SKILL.md` (`README.md:262`).
- `.gemini/commands/harness-ops/worktree.toml:447-449` embeds a copy of the same snippet. AGENT.md forbids hand-editing it: edit the skill, then run `scripts/gen-gemini-commands.sh <skill>`; `--check` reports drift (`AGENT.md:42`, `scripts/gen-gemini-commands.sh:27-35`). `--check` passes on the current tree.
- Tests: `make test` runs `skills/coherence-audit/scripts/run-tests.sh` (section E collects every `skills/*/tests/*_test.sh`, one case per file, run with `bash` from the repo root, stdin closed) and `scripts/test-block-main-push.sh` (`Makefile:13-15`, `skills/coherence-audit/scripts/run-tests.sh:563-596`). `skills/worktree/` has no `tests/` directory yet.
- Test conventions: name `tt{n}_{topic}_test.sh` for spec TT tasks, fixtures under `mktemp -d` removed by a `trap`, repo-relative paths, tools limited to `bash`, `git`, `jq`, `python3` and coreutils (`skills/check-harness/tests/README.md`). The regression needs `zsh` to reproduce; `zsh` is at `/bin/zsh` on macOS, `tmux` at `/opt/homebrew/bin/tmux` here but not guaranteed elsewhere.
- worktree is a converted skill whose required capability is `run-command` (`references/converted-skills.md:33`); `scripts/portability-lint.sh` checks converted skills for runtime tool names and capability ids, which a variable rename does not touch.

## L2 Checkpoints

Complexity: Simple (0 signals) — one shell snippet in one Markdown file, its generated copy, and one test. No external resources, subsystems, state machine, async work, multiple actors, or schema. Brownfield weights (Core 30, Scope 20, Error 25, Data 15, Implementation 10). No fenced area is touched: the change renames two shell variables in a session-lookup snippet.

| Dimension | Checkpoint | State | Source |
|-----------|-----------|-------|--------|
| Core | New field names | resolved → D1 | request |
| Core | What the snippet must still do (output, field order, IFS) | resolved → D2 | L1 |
| Core | Success observable (PATH unchanged, right session printed, zsh and bash) | resolved → D2, D5 | request + L1 |
| Scope | Which files change | resolved → D3 | L1 |
| Scope | Other subcommands / other loops | resolved → D3 | L1 |
| Error/Edge | Guard against a later edit reintroducing a tied name | resolved (assumed) → D4 | agent decides |
| Error/Edge | Test host without zsh (or without tmux) | resolved (assumed) → D5 | agent decides |
| Error/Edge | The bug shows only when the loop runs outside `$( … )` — the test must exercise that form and must fail on the old snippet | resolved (assumed) → D5 | L2-reviewer |
| Error/Edge | Path containing a tab, several sessions on one path | resolved → D2 | L1 (existing behavior kept) |
| Data | tmux format string and field order | resolved → D2 | L1 |
| Data | Variables left behind in the caller's shell after the loop | resolved (assumed) → D2 | agent decides |
| Implementation | Test location, name, and how it gets the snippet | resolved (assumed) → D5 | L1 + agent decides |
| Implementation | Gemini copy update | resolved → D3 | L1 |

Scoreboard (round 1, answered from evidence; "resolved (assumed)" counts as resolved per the unattended rule 3): Core 3/3, Scope 2/2, Error 4/4, Data 2/2, Implementation 2/2 — composite 1.00, every dimension ≥ 0.60, unknowns 0.

Unknown/Unknown detection: Tier 1 actors — the agent running the skill (D1–D4), the person confirming the kill (unchanged by this spec), the test runner (D5): all covered. Tier 2 — D1 implies the note text and the Gemini copy both change (D3, D4); D5 implies a way to find the snippet in SKILL.md robustly (D5). Tier 3 — no decision touches a high-interaction domain; skipped.

Inversion probe: "Every requirement met, still broken?" — (0) the test passes on the unfixed snippet because the `$( … )` subshell hides the clobbered `PATH` (found by the L2-reviewer, reproduced) → D5 runs the bare pipeline and requires a renamed-back copy to fail; (a) the test extracts a different block than the one an agent reads, so it passes while the skill is still wrong → D5 extracts by the step-3 heading and asserts on the extracted text; (b) zsh absent on the test host makes the zsh case silently vacuous → D5 prints a visible `skip` line, and the bash case plus the static assertions still run; (c) a future rename to another zsh special → D5's static check accepts only the exact fields `sname spath`, so any other name fails, whether or not zsh is on the test host; D4's note explains why.

## Decisions

### D1: Rename the loop fields to `sname` and `spath`
- **Status**: resolved
- **Rationale**: The request names them. They are not special in zsh or bash, and they read as "session name / session path", matching tmux's `session_name` / `session_path`. Rejected: `session_name`/`session_path` as shell names (longer, and easy to confuse with the tmux format tokens on the same line); wrapping the loop in a subshell `( … )` or `emulate -L sh` to keep `path` (more moving parts, and the hazard stays for anyone who copies just the loop); `local path` (only valid inside a function).

### D2: Keep everything else about the snippet as it is
- **Status**: resolved (L1)
- **Rationale**: Same `tmux list-sessions -F` format string with a literal tab, same `IFS` tab, `read -r` with the path field **last**, same `[ … = "<abs-path>" ] && printf '%s\n' …` body, same `SESSION=$( … )` capture, no dollar-digit anywhere (`skills/worktree/SKILL.md:414-425`). Behavior on a path containing a tab or on several sessions sharing one path stays exactly as today. Where the loop runs in the current shell (zsh, when the pipeline is used without the `$( … )` wrapper), `sname`/`spath` stay set after it; that is harmless (neither is special) and is accepted rather than adding an `unset` line. Rejected: switching back to awk (the dollar-digit hazard the note documents).

### D3: Edit the source skill once and regenerate the Gemini copy
- **Status**: resolved (L1)
- **Rationale**: `plugins/harness-ops/skills/worktree/SKILL.md` is the same file as `skills/worktree/SKILL.md` through the `plugins/harness-ops -> ../` symlink, so the edit goes to `skills/worktree/SKILL.md`. `.gemini/commands/harness-ops/worktree.toml` is regenerated with `scripts/gen-gemini-commands.sh worktree`, never hand-edited (`AGENT.md:42`). Nothing outside Remove › step 3 and its note changes. Rejected: also renaming `name`/`path` words in prose elsewhere (none of them are shell variables).

### D4: Extend the note below the snippet with the zsh reason
- **Status**: assumed
- **Rationale**: The note already explains two non-obvious constraints on this exact loop (no dollar-digit, path last). Adding a short paragraph — the fields are `sname`/`spath`, not `name`/`path`, because zsh ties `path` to `PATH`; zsh runs a pipeline's last element in the current shell, so whenever the loop runs outside `$( … )` (adapted, split up, or debugged by hand) assigning `path` empties `PATH` and every later command fails with `command not found` — keeps the next editor or agent from undoing the fix. It also warns against any zsh special parameter as a `read` field, giving examples — `path`, `cdpath`, `fpath`, `manpath`, `fignore`, `status` — and saying the list is not complete (zsh has many more, among them `IFS`, `HOME` and `PATH` themselves). The guard is the rule "use `sname`/`spath`", not the list; D5 enforces it as an allowlist. Rejected: a complete denylist of zsh specials (incomplete by nature — `fignore`, `zsh_eval_context`, `prompt`, `watch`, `histchars` were all missed in a first draft — and it gives false confidence on hosts without zsh, where the static check is the only guard); no note (the bug was introduced exactly by a "cleaner" rename that read like plain shell).

### D5: Guard the fix with tests in `skills/worktree/tests/`
- **Status**: assumed
- **Rationale**: Bash scripts collected by `make test` (section E), one per requirement `R1` and above, as the unattended L4 rule requires (`R0` is goal-level and gets no test file: it is judged by reading the change, and R1.1–R1.3 check its behavior, with `tr` standing in for any later external command such as `tmux kill-session` or `git worktree remove`): `tt1_session_lookup_test.sh` (R1 — extraction, stub, behavior runs, self-check, SKILL.md static checks), `tt2_gemini_copy_test.sh` (R2 — the toml checks), `tt3_zsh_note_test.sh` (R3 — the note). The bullets below describe tt1 unless they say otherwise; tt2 extracts its block the same way and shares the extraction-failure rule.
  - **Extraction**: from `skills/worktree/SKILL.md`, take the **first** fenced ```` ```bash ```` block after the line that starts with `### 3. Kill the bound tmux session` (the heading continues with "(confirm first)"; the step's second block, the indented `tmux kill-session`, is not the one). Replace `<abs-path>` with a fixture path. From that block derive two forms: the **wrapped** form exactly as written (`SESSION=$( … )`), and the **bare** form — the text between `SESSION=$(` and the block's last `)`, i.e. the `tmux … | while … done` pipeline on its own, which is how the loop runs when an agent adapts it.
  - **Stub**: an executable `tmux` script in a `mktemp -d` bin directory, prepended to `PATH`, that prints two tab-separated `name<TAB>path` lines, one matching the fixture path. No real tmux is used.
  - **Behavior runs**: run both forms under `bash` and, when `command -v zsh` finds one, under `zsh -f`. Each run, in that same shell after the snippet, must (a) yield the matching session name — `$SESSION` for the wrapped form, stdout for the bare form; (b) print a `PATH` identical to the one before the snippet; (c) still resolve and run an external command (`tr`). The bare form under zsh is the case that reproduces the reported bug.
  - **Self-check against the old snippet**: the test also runs the bare form under zsh on a copy of the extracted block with `sname`/`spath` replaced by `name`/`path`, and asserts that this copy **fails** check (b) or (c). If it does not fail, the harness cannot see the bug and the test fails. Skipped with the zsh cases when zsh is absent.
  - **Static checks** (an allowlist, not a denylist): the extracted block's `read -r` field list is exactly `sname spath`; the block contains no dollar-digit; (tt2) in `.gemini/commands/harness-ops/worktree.toml`, the first fenced `bash` block after its own step-3 heading (extracted the same way) has the `read -r` field list exactly `sname spath`. The negative check is scoped to that block, not the whole file, so the D4 note may mention the old names.
  - **Extraction failure**: if the step-3 heading, its first `bash` block, the `SESSION=$(` prefix, or the `read -r` line is not found in either file, the test prints which one and exits non-zero. A reworded heading fails loudly; it never passes vacuously.
  - **zsh absent**: print `skip - zsh not found` for the zsh cases and exit 0 when everything else passes. Using `zsh` (and POSIX `grep`/`sed`/`awk` for extraction, which existing repo scripts already rely on) departs deliberately from the tool list in `skills/check-harness/tests/README.md` (`bash`, `git`, `jq`, `python3`, coreutils): the bug exists only in zsh, and the test degrades to bash + static checks where zsh is missing.
  - **Rejected**: requiring real tmux (not guaranteed on test hosts and would create real sessions); failing when zsh is missing (Linux CI may lack it; the static check still guards the name); a hand-copied snippet in the test (would not catch the skill drifting); running only the wrapped form (passes on the unfixed snippet, so it guards nothing); static checks only, with no behavior run (simpler and host-independent, but it never proves the extracted text actually runs and finds the session in zsh, and the self-check is what proves the test can see the bug at all). The cost — `make test` depends on the step-3 heading prefix and the `SESSION=$(` shape — is accepted because an extraction failure fails loudly (above) and points at the edit that caused it.

## Constraints
- No dollar-digit sequence anywhere in `skills/worktree/SKILL.md`, including the new note and the test's expectations written into the skill (`skills/worktree/SKILL.md:420-423`).
- The path field stays the **last** `read` field.
- `.gemini/commands/harness-ops/worktree.toml` changes only through `scripts/gen-gemini-commands.sh`; `scripts/gen-gemini-commands.sh --check` passes afterwards.
- The tests use only `bash`, coreutils, POSIX `grep`/`sed`/`awk`, an optional `zsh`, and the repo scripts they invoke (`scripts/gen-gemini-commands.sh`); they never start or kill a real tmux session and never touch the user's `HOME`.
- `make test` stays green.

## Known Gaps
- L2-reviewer, third and last review (NEEDS_FIX): (1) D5 did not say what happens when extraction finds nothing; (2) D5's whole-file negative check on the toml would clash with a D4 note that quotes the old names; (3) D5 did not reject "static checks only". All three were addressed in D5 afterwards, but the L2 retry limit (2) was reached, so the edit was not re-reviewed at L2. The L4 Spec Review covers it.

## Requirements

### R0: Remove › step 3 finds the bound tmux session without changing `PATH`, in zsh and bash — D1, D2, D3, D4, D5

#### R0.1: An agent running step 3 in zsh keeps a working shell
- **Behavior**: The step-3 lookup in zsh, wrapped or adapted, leaves later commands runnable.
- **Given**: A zsh shell, the worktree skill's Remove subcommand at step 3, a tmux session whose path is the worktree's absolute path
- **When**: The agent runs the step-3 snippet as written, or its `tmux … | while … done` pipeline on its own
- **Then**: The session name is found, `PATH` is unchanged, and the following `tmux kill-session` (after confirmation) and `git worktree remove` resolve. Goal-level: judged by reading the change; R1.1–R1.3 test it, with `tr` standing in for those later external commands

### R1: The step-3 lookup reads into `sname`/`spath` and leaves `PATH` intact — D1, D2, D5

#### R1.1: Bare pipeline under zsh keeps `PATH`
- **Behavior**: zsh running the bare step-3 pipeline prints the matching session and keeps `PATH`.
- **Given**: A stub `tmux` first on `PATH` that prints `alpha<TAB>/fixture/a` and `beta<TAB>/fixture/b`; `<abs-path>` replaced by `/fixture/b`
- **When**: `zsh -f` runs the pipeline between `SESSION=$(` and the block's last `)` of the first `bash` block under `### 3. Kill the bound tmux session` in `skills/worktree/SKILL.md`, then prints `$PATH` and runs `tr`
- **Then**: stdout contains `beta` and not `alpha`; the printed `PATH` equals the `PATH` before the pipeline; `tr` runs with exit 0

#### R1.2: Bare pipeline under bash keeps `PATH`
- **Behavior**: bash running the bare step-3 pipeline prints the matching session and keeps `PATH`.
- **Given**: The same stub and substitution as R1.1
- **When**: `bash` runs the same bare pipeline, then prints `$PATH` and runs `tr`
- **Then**: stdout contains `beta` and not `alpha`; `PATH` is unchanged; `tr` exits 0

#### R1.3: Wrapped snippet sets `SESSION` in both shells
- **Behavior**: The snippet as written sets `SESSION` to the matching session name.
- **Given**: The same stub and substitution as R1.1
- **When**: `bash`, and `zsh -f` when present, run the whole first `bash` block of step 3 (`SESSION=$( … )`), then print `$SESSION` and `$PATH` and run `tr`
- **Then**: `$SESSION` is exactly `beta`; `PATH` is unchanged; `tr` exits 0

#### R1.4: Snippet text keeps its shape with the new field names
- **Behavior**: Only the `read` field names and their use changed in the step-3 block.
- **Given**: `skills/worktree/SKILL.md` after the change
- **When**: The first `bash` block under `### 3. Kill the bound tmux session` is read
- **Then**: its `read -r` field list is exactly `sname spath` (path field last); it compares `"$spath"` with `"<abs-path>"` and prints `"$sname"`; the `tmux list-sessions -F` format string and the `IFS` value each still contain a literal tab; and `skills/worktree/SKILL.md` contains no dollar sign followed by a digit

### R2: The Gemini copy carries the fixed snippet — D3

#### R2.1: Generated copies match their source
- **Behavior**: The drift check passes after the regeneration.
- **Given**: `skills/worktree/SKILL.md` after the change, and `.gemini/commands/harness-ops/worktree.toml` regenerated from it
- **When**: `scripts/gen-gemini-commands.sh --check` runs from the repo root
- **Then**: it exits 0 and prints `all embedded Gemini commands match their SKILL.md` on **stderr** (`note()` at `scripts/gen-gemini-commands.sh:50`)

#### R2.2: The toml's step-3 block reads into `sname`/`spath`
- **Behavior**: The embedded step-3 block uses the new field names.
- **Given**: `.gemini/commands/harness-ops/worktree.toml` after regeneration
- **When**: The first `bash` block after its `### 3. Kill the bound tmux session` heading is read
- **Then**: its `read -r` field list is exactly `sname spath`

### R3: The note below the snippet says why the fields are not `name`/`path` — D4

#### R3.1: The note names the zsh hazard and the rule
- **Behavior**: The note under the step-3 snippet explains the zsh `path`/`PATH` tie.
- **Given**: `skills/worktree/SKILL.md` after the change
- **When**: The block-quoted note between the step-3 snippet's closing fence and the next list item (`- If a session is found`) is read
- **Then**: the note contains `zsh`, `` `path` ``, `` `PATH` ``, `` `sname` ``, `` `spath` `` and `` `$( … )` `` (or `` `$(…)` ``); it still states the dollar-digit rule and that the path is read **last**; and it contains no dollar sign followed by a digit

## Tasks

### TT1: acceptance tests for R1's GWTs [tests]
- **Fulfills**: R1 (tests)
- **Depends on**: (none)  ← parallel with TT2, TT3
- **Creates**: `skills/worktree/tests/tt1_session_lookup_test.sh` (new file only)
- **Body**: Implement D5's tt1 harness: extract the first `bash` block after the line starting `### 3. Kill the bound tmux session` from `skills/worktree/SKILL.md`; build the wrapped and bare forms; write the stub `tmux` into a `mktemp -d` bin directory (removed by a `trap`) and prepend it to `PATH`; assert R1.1, R1.2, R1.3 (zsh cases only when `command -v zsh` finds one, else print `skip - zsh not found`) and R1.4. Self-check: run the bare form under `zsh -f` on a copy with `sname`/`spath` replaced by `name`/`path` and require it to fail the `PATH`-unchanged or `tr` check; if it passes, the test fails. Extraction failure exits non-zero naming what was not found. Print `ok   - …` / `FAIL - …` lines and exit non-zero on any FAIL, as `skills/check-harness/tests/tt5_project_root_test.sh` does. Run from the repo root with `bash`; uses only the tools the Constraints allow. Before T1 runs it is expected to fail (R1.1 under zsh, R1.4).

### TT2: acceptance tests for R2's GWTs [tests]
- **Fulfills**: R2 (tests)
- **Depends on**: (none)  ← parallel with TT1, TT3
- **Creates**: `skills/worktree/tests/tt2_gemini_copy_test.sh` (new file only)
- **Body**: Assert R2.1 by running `bash scripts/gen-gemini-commands.sh --check 2>&1` from the repo root (exit 0 and the success line, which the script writes to stderr). Assert R2.2 by extracting the first `bash` block after the `### 3. Kill the bound tmux session` heading inside `.gemini/commands/harness-ops/worktree.toml` and checking that its `read -r` field list is exactly `sname spath`; a missing heading, block or `read -r` line exits non-zero naming it. Same output style and tools as TT1. Before T1 runs R2.2 is expected to fail.

### TT3: acceptance tests for R3's GWTs [tests]
- **Fulfills**: R3 (tests)
- **Depends on**: (none)  ← parallel with TT1, TT2
- **Creates**: `skills/worktree/tests/tt3_zsh_note_test.sh` (new file only)
- **Body**: In `skills/worktree/SKILL.md`, take the lines after the closing fence of step 3's first `bash` block up to the line starting `- If a session is found`; assert R3.1: they contain `zsh`, `` `path` ``, `` `PATH` ``, `` `sname` ``, `` `spath` ``, and `` `$( … )` `` or `` `$(…)` ``; they still mention dollar-digit (the phrase `dollar-digit`) and that the path is read **last** (the phrase `last`); and they contain no dollar sign followed by a digit. Missing anchors exit non-zero. Same output style and tools as TT1. Before T1 runs it is expected to fail.

### T1: Rename the step-3 `read` fields, extend the note, regenerate the Gemini copy [vertical]
- **Fulfills**: R0, R1, R2, R3
- **Depends on**: TT1, TT2, TT3
- **Files**: `skills/worktree/SKILL.md` (Remove › step 3 only), `.gemini/commands/harness-ops/worktree.toml` (generated)
- **Body**:
  1. In `skills/worktree/SKILL.md`, step 3's first `bash` block becomes (the two `IFS`/format separators stay literal tabs, written here as `<TAB>`):
     ```
     SESSION=$(tmux list-sessions -F '#{session_name}<TAB>#{session_path}' 2>/dev/null \
               | while IFS='<TAB>' read -r sname spath; do
                   [ "$spath" = "<abs-path>" ] && printf '%s\n' "$sname"
                 done)
     ```
     Change only `name`→`sname` and `path`→`spath` in those three lines; whitespace, the tabs and everything else stay byte-identical.
  2. Change the existing note's last sentence so it names the fields: "The `read` loop names its fields (`sname`, `spath`) instead, and reads the path **last** so a path containing a tab still lands whole." Then append this paragraph to the same block quote:
     > The fields are `sname` and `spath`, never `name` and `path`: zsh ties `path` to `PATH` and runs a pipeline's last element — this `while` loop — in the current shell. Inside `$( … )` the damage stays in the subshell, but run the loop on its own (adapted, split up, or debugged by hand) and `read` empties `PATH`, so every later command fails with `command not found`. Don't name a field after any zsh special parameter — `path`, `cdpath`, `fpath`, `manpath`, `fignore`, `status`, and many more; this list is not complete.
  3. Run `bash scripts/gen-gemini-commands.sh worktree`, then `bash scripts/gen-gemini-commands.sh --check`.
  4. Run `make test`; TT1–TT3 and every existing case must pass. Confirm `grep -nE '\$[0-9]' skills/worktree/SKILL.md` prints nothing.

## External Dependencies

### Pre-work
(none)

### Post-work
- The person reviews the commits on branch `fix/worktree-path-var` and pushes / opens the PR (unattended runs never push).
- For the globally installed plugin cache, `claude plugin update harness-ops` after merge (`README.md:262`).

## Spec Review
- **Verdict**: PASS
- **Reviews**: 3
- **Fixed**:
  - [Consistency] D5 / R0.1 — D5 said "one test per requirement" though R0 is goal-level and gets none; D5 and R0.1 now say R0 is judged by reading the change and tested through R1.1–R1.3, with `tr` standing in for later external commands.
  - [Readiness] R2.1 / TT2 — the `--check` success line goes to stderr; R2.1 says so and TT2 captures it with `2>&1`.
  - [Consistency] Constraints / D5 — the tool list now allows POSIX `grep`/`sed`/`awk` and the repo scripts the tests invoke, matching what TT1–TT3 need.
- **Open**: (none)
