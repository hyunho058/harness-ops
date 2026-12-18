---
name: loop
argument-hint: "[task or goal]"
description: |
  Run a task as a supervised verification loop instead of a one-shot prompt.
  Establishes a loop contract (3 gates: Pass/Fail, Quantitative, Qualitative),
  then iterates Work → Verify → Fix until every gate passes — emitting an
  objective evidence report before declaring done. Stops and escalates to a
  human when an autonomy boundary is crossed (schema change, data-loss
  migration, auth/payment/security, or a change that conflicts with the spec).
  Implements the "Ralph loop" technique — the iterative-refinement pattern that
  agent-orchestrate selects as its Loop pattern.
  Use when: "/loop", "loop", "run until it passes", "iterate until tests pass",
  "supervise this until done", "loop.md", "verification loop", "ralph loop",
  "don't stop until the gates pass", "keep going until criteria met".
allowed-tools:
  - Read
  - Grep
  - Glob
  - Bash
  - Write
  - Edit
  - AskUserQuestion
  - Agent
  - PushNotification
---

# /loop — Supervised Verification Loop

Run a task as a **loop**, not a prompt.

A prompt says "do X" once and trusts the reply. A loop says "do X, then prove it
passes the gates; if it doesn't, fix it and re-verify — repeat until the gates
pass or you hit a boundary that requires a human." You stop being the remote
control issuing "fix this / change that" and become the **supervisor** who
defined what "done" means up front.

The model marks its own homework generously, so this skill never trusts a bare
"done." It forces an **evidence report** — gate results, numbers, and, for every
subjective judgement, a score *plus objective grounds plus a corrective action*.

---

## The Loop Contract (`loop.md`)

Every loop runs against a contract with three gate types. Before any work
starts, this contract must exist and be approved.

| Gate | Question | Rule |
|------|----------|------|
| **1. Pass/Fail** | Does it build / typecheck / lint / test? | **100% required.** Binary. One failure = not done. |
| **2. Quantitative** | Do the numbers clear the thresholds? | Each metric has a stated threshold. Below threshold = not done. |
| **3. Qualitative** | Is the design/flow actually good? | Score **+ objective grounds + corrective action**. A bare high score is rejected. |

### Gate 1 — Pass/Fail (binary, 100%)
Concrete commands whose exit code decides the gate. Typical members:
build succeeds, type check clean, linter clean, test suite green.
If a command does not exist for this project, say so — do not silently skip it.

### Gate 2 — Quantitative (numbers vs thresholds)
Measured values, each with a threshold agreed in the contract. Examples:
test coverage ≥ N%, p95 latency ≤ N ms, error-log rate ≤ N, bundle size ≤ N.
Report the measured number next to its threshold every iteration.

### Gate 3 — Qualitative (judged, with evidence)
Things that need judgement: architecture fit, naming clarity, naturalness of the
user flow, spec alignment. **The model inflates its own scores**, so each
qualitative item MUST be written as:

```
<item>: <score>/10
  grounds: <specific, checkable observation — file/line, a measured fact, a comparison>
  action: <the concrete change that would raise it, or "none — meets bar"
           and why no change is needed>
```

A score with no grounds and no action is invalid and the gate fails.

---

## Autonomy Boundary

Inside the loop the model fixes things on its own. But unbounded autonomy lets it
"improve" its way into wrecking the design or doing something irreversible. So the
loop has a hard fence.

### ✅ Auto-fix (stay in the loop, no asking)
- Lint / formatting / type errors
- Adding missing tests for code already in scope
- Documentation and comment updates
- Local renames / naming clean-ups
- Refactors with no behaviour change that keep all Gate-1 commands green

### 🛑 STOP and call the human (escalate, do not proceed)
- **Database schema changes**
- **Migrations that can lose data** (drops, destructive backfills, irreversible transforms)
- **Auth / permission / access-control policy changes**
- **Payment or security-sensitive changes** (secrets, crypto, billing)
- **Anything that conflicts with the approved spec / PRD / original intent**
- **Editing or deleting a protected test** — an existing file matching `loop.md`'s
  `## Protected tests`. A failing test is fixed in the code, never by weakening the test.
  Adding new tests stays Auto-fix. Detected mechanically — see "Contract Lock".
- **Editing the approved contract** — anything in `loop.md` outside `## Lessons`. The bar is
  the human's; the loop only reads it. Detected mechanically — see "Contract Lock".
- Deleting or overwriting work you did not create, when what you find contradicts the task

When a boundary is hit: stop the loop, write what you found, why it crossed the
fence, and the options — then ask via AskUserQuestion. Never push through it.
Under the `mode: unattended` marker nobody is there to answer: notify instead, as
described in Automation › *On escalation*.

---

## Self-Learning Lessons (`## Lessons` in `loop.md`)

A loop should not repeat a mistake it already made. Every escalation or gate
failure is a candidate **lesson** that gets written into the contract's
`## Lessons` section and replayed on the next run — so each past failure becomes a
permanent check the loop can't trip over again.

**Record shape** (skeleton in `references/loop-template.md`):

```
### <id> — <short title>
- cause: escalation | gate-fail
- source: human-approved | auto-unattended
- form: gate1-command | gate3-item | context
- status: active | needs-review | retired
- check: <hardened Gate-1 command | Gate-3 item text | "—" for context>
- note: <what went wrong, what this prevents — one line>
```

**Harden once, at record time.** When a lesson is recorded (Phase 5), decide its
`form` ONCE and store it. Prefer a deterministic check over a memo (the model
ignores memos): turn the lesson into a runnable **Gate-1 command** when possible,
else a **Gate-3 item**, and fall back to **context** only when neither fits. A
hardened Gate-1 command must be real and runnable — never a placeholder. Phase 0
then just *loads* the stored form; it never re-hardens on later runs.

**Scope.** Lessons live in THIS `loop.md` and apply only to this contract. They do
not propagate to other contracts/features — a deliberate trade-off (global
propagation is out of scope).

**Lifecycle.**
- `active` → loaded as a live gate / guidance by Phase 0.
- `needs-review` → a hardened check that now fails for an *environmental* reason
  (missing tool/file, not a real regression). Mark it `needs-review` and surface
  it — never auto-delete, and don't let it wedge the gate. Only a human moves it
  back to `active` (after fixing) or to `retired`.
- `retired` → kept for history, not loaded.
Promoting a `context` lesson to a hardened form is a **human edit only** — no
auto-promotion.

**De-dup.** The key is the normalised `cause` + `check`. A candidate whose key
already exists is not added again — this keeps `## Lessons` from bloating with
noise. Curation owner = the human (see Phase 5).

---

## Run State (`progress.md`) — resumable across compaction

A long or unattended loop is **compacted** (its context cleared) many times before it finishes.
The contract (`loop.md`) survives that — but the loop's *position* does not, and one piece of that
position is load-bearing: the **anti-spin counter**. If a compact resets it, the loop forgets it
was making no progress and thrashes forever (see the Anti-spin rule). So a multi-iteration loop
persists its run-state to a sibling `progress.md` and reloads it on resume.

`progress.md` is **transient**: it exists only while a multi-iteration run is in flight and is
deleted on a clean exit. It is safe to `.gitignore`, and the loop never commits it.

**Location.** `<specDir>/progress.md` — beside `loop.md` and `loop-escalation.md`.

**Shape** (Markdown; read leniently *above* a required-field floor):

```
## Run State
- feature: <task/feature id this contract is for>
- phase: WORK | VERIFY | DECIDE
- iteration: <n>
- gates: g1 <pass/fail> | g2 <measured vs threshold> | g3 <score>
- next: <the next increment that was about to run>
- anti_spin: last_progress_iter=<n>, stuck=<k>
- checkpoint: <git SHA of the last green loop-back>   # optional
- why: <one line of rationale a compact would otherwise drop>
- contract_ref: <fingerprint of loop.md — Goal line + Gate-1 command set>
```

**Required-field floor.** `iteration`, `anti_spin`, and `contract_ref` MUST be present and
parseable for a resume to proceed. Every other field is read leniently. If any floor field is
missing or unparseable, the file is stale — discard it (see Phase 0 Resume).

**`anti_spin` is the load-bearing field.** It is the one piece of state that cannot be
re-derived after a compact; preserving it is the whole reason this file exists.

**`contract_ref`** is a normalised fingerprint of the contract this run-state belongs to — the
`loop.md` Goal line plus its Gate-1 command set. Phase 0 recomputes it from the current `loop.md`
and resumes only on a match; a mismatch means the run-state is from a different/changed contract
and is discarded. (It detects *contract* drift, not hand-edits to the source between turns —
which is why resume re-runs VERIFY rather than trusting the flushed `gates`.)

**`checkpoint`** is best-effort: record the git SHA on a green loop-back when the repo is a git
repo; omit the field otherwise. Resume never depends on it. On a *preserved escalation* file
`checkpoint`/`next` are breadcrumbs for the human — not "replay and continue" instructions; the
human re-enters via Phase 0, which re-runs VERIFY and re-approves.

---

## Contract Lock — the approved bar cannot move

The maker has write access to `loop.md` and to the test suite. "Never lower the bar" as prose did
not stop either from changing, and an unattended run had no human to notice. Two scripts make both
changes detectable. Run them; never reason about a hash or a diff in prose instead.
`<loop-scripts>` below is `${CLAUDE_PLUGIN_ROOT}/skills/loop/scripts`.

### Gate fingerprint — `gate-fingerprint.sh`
An approver stamps the fingerprint of the approved contract into `loop.md`:

```
gate-fingerprint: sha256:<64 hex>
```

It covers every line of `loop.md` except the `## Lessons` section and the marker lines
(`gate-fingerprint:`, `pre-approved-unattended:`, `pre-approved-unattended-spec:`). Lessons are
excluded because the loop appends them by design, and a lesson only ever adds a check. Blank lines
and trailing whitespace are ignored. The script's header is the exact rule.

- **Stamp:** `<loop-scripts>/gate-fingerprint.sh --stamp <specDir>/loop.md`. Writers: the batch
  approver (`build-order` Phase 2), this skill when it writes a contract on the unattended-spec
  path (Phase 0 step 3), and this skill after an interactive approval of a file that already
  carries the line.
- **Verify:** `<loop-scripts>/gate-fingerprint.sh --verify <specDir>/loop.md` — exit 0 matches;
  exit 1 means the line is missing or the contract changed since it was stamped.
- **When:** at every unattended entry (Phase 0 step 3) and, whenever the line is present, at the
  start of every VERIFY.
- **Missing line on an unattended entry fails closed.** Deleting the line must not unlock the
  contract. A contract approved before this lock existed is migrated by a human who has reviewed
  it running `--stamp` on it.

### Test guard — `test-guard.sh`
`loop.md`'s `## Protected tests` lists globs (relative to the repository root) for the existing
tests the loop must not edit or delete. That section is inside the fingerprint, so the maker cannot
shrink it either.

- **Baseline:** `<loop-scripts>/test-guard.sh baseline <specDir>` writes
  `<specDir>/test-baseline.md` — `HEAD` plus a `git stash create` snapshot of the working tree,
  which changes nothing in the tree, index or stash list. Uncommitted edits already present at the
  start (another feature's parked work) are part of the baseline and never blamed on this loop. An
  existing file is reused while `HEAD` is unchanged, so a restart after a crash or compaction keeps
  the original baseline.
- **Check:** `<loop-scripts>/test-guard.sh check <specDir>/loop.md <specDir>` prints each protected
  file modified or deleted since the baseline. Exit 0 = clean, 1 = touched (an autonomy boundary),
  2 = error (escalate), 3 = not applicable — not a git repo, no `## Protected tests` section, or the
  section says `N/A`. On 3 the loop runs on and reports the guard as `unguarded`.
- **Lifecycle:** like `progress.md` — deleted on a clean EXIT, kept on ESCALATE, never committed,
  safe to `.gitignore`.

---

## Phase 0 — Establish the Contract

0. **Resume check (before anything).** Look for `<specDir>/progress.md` (see "Run State"). If it
   exists, validate it: it must parse, carry the floor fields (`iteration`, `anti_spin`,
   `contract_ref`), and its `contract_ref` must equal the fingerprint recomputed from the current
   `loop.md`.
   - **Valid** → **RESUME**: restore `feature`, `phase`, `iteration`, and the `anti_spin` counter,
     and continue the loop mid-run instead of starting over — but **re-run VERIFY** rather than
     trusting the flushed `gates` (the working tree may have changed between turns). The contract
     is the existing `loop.md`; skip the fresh derivation in step 1 and the starting check in
     step 5 (the tree now holds this loop's own work, which is not inherited).
   - **Stale / mismatched / corrupt** (missing floor field, unparseable, or `contract_ref`
     mismatch) → delete `progress.md` and fall through to a fresh start. Never resume on partial
     state — re-deriving is safer than resuming wrong (same spirit as the Stale-lesson rule).
   - **Absent** → normal fresh start (steps 1-5).

1. **Find or build `loop.md`.** Look for an existing `loop.md` (repo root, the
   spec/feature dir, or a path the user named). If one exists, read it and use
   its gates. If not, derive a draft from the task + project:
   - Detect Gate-1 commands from the project (e.g. `package.json` scripts,
     `Makefile`, `pyproject.toml`, CI config). With no configured test command, use
     the default command of an installed runner whose existing tests show it in use
     (`test_*.py` → `pytest`, `*_test.go` → `go test ./...`), and note in the
     contract that it was inferred. Use `references/loop-template.md` as the skeleton.
   - If the project has a smoke check — an executable `scripts/smoke`, or the smoke command its
     CLAUDE.md `## Commands` block names (the layout `scaffold` generates) — add it as a Gate-1
     `smoke` row. It is the one command that runs the app end to end.
   - Fill `## Protected tests` with globs for where the project's existing tests live (e.g.
     `tests/**`, `**/*.test.*`, `**/*_test.go`). With no tests at all, write `N/A — <reason>`.
   - Propose Gate-2 thresholds and Gate-3 items relevant to the task.
2. **Load prior lessons (self-learning).** If `loop.md` has a `## Lessons`
   section, fold every `status: active` lesson into the contract by its `form`:
   - `gate1-command` → add its `check` as a Gate-1 command.
   - `gate3-item` → add its `check` as a Gate-3 qualitative item.
   - `context` → carry its `note` as guidance the work must honour (no gate).
   `needs-review` and `retired` lessons are shown but NOT activated. Do not
   re-harden — load the stored `form` as-is. Pull lessons only from THIS
   `loop.md`, never from other contracts.
3. **Get approval** — *unless the contract is pre-approved for unattended.*
   **Pre-approval bypass (opt-in, additive):** if the invocation carries the
   `mode: unattended` marker AND the existing `loop.md` carries the line
   `pre-approved-unattended: yes` (written by a batch approver such as the
   `build-order` skill, where a human approved every feature's contract up front)
   AND `gate-fingerprint.sh --verify` exits 0 on it (see "Contract Lock"),
   then a human already owns this bar — **skip the AskUserQuestion** and proceed to
   run the gates. The bypass skips only the *approval prompt*: every gate, the
   maker ≠ checker rule, the autonomy fence, and lesson loading still run unchanged.
   **A failed verify under `mode: unattended` is an escalation, not a fall-through:**
   the contract is no longer the one the human approved, and nobody is there to approve
   the new one. Escalate as in Automation › *On escalation*, naming the contract change,
   and run no gate. The same holds when the fingerprint line is missing.
   **Unattended-spec bypass (opt-in, additive):** if the invocation carries
   `mode: unattended` AND the spec file being verified, read by you (a claim in the
   args is not evidence), has both `- **Mode**: unattended` and
   `- **Approved by**: unattended (request marker)` in its `## Meta` (compare the words; ignore bold
   and bullet markup) — written only by specify's unattended run, where
   the person's own `mode: unattended` request is the up-front approval and the second
   line follows a passing Spec Review (see `skills/specify/SKILL.md` ›
   `## Unattended Mode`) — derive the contract as in step 1, write it to `loop.md` with
   the line `pre-approved-unattended-spec: yes`, stamp it with
   `gate-fingerprint.sh --stamp`, and skip the AskUserQuestion. If the
   args name parked work, copy that list into `loop.md` as `## Out of Scope (parked)`:
   no gate covers it, the Gate-3 checker (which reads `loop.md`) scores nothing in it,
   and the work loop never implements it. The same things still run as under the
   pre-approval bypass. The line is deliberately *not* `pre-approved-unattended: yes`:
   that line means a human approved the contract, and this one does not. On a re-run
   it grants nothing by itself — the spec's `## Meta` check above runs again, and the
   existing contract is reused only when it still passes **and** `gate-fingerprint.sh
   --verify` exits 0 on it. A failed verify escalates exactly as under the pre-approval
   bypass: the contract was derived from the spec, and a later edit to it was not.
   If the spec changed hands
   (for example `Approved by: user` after an interactive edit), the Meta check fails
   and the run falls through to the interactive path below.
   In every other case (interactive, no marker, or neither line): present the
   drafted contract (including any active lessons now folded in) and confirm via
   AskUserQuestion before running the loop. The user owns the bar;
   you don't get to lower it later. On this interactive path, write the approved
   contract to `loop.md` — and when you (re)write it, **preserve the existing
   `## Lessons` section verbatim**; never overwrite or drop it. If the file already
   carried a `gate-fingerprint:` line, re-stamp it after the write: the human has just
   approved exactly this text.
   **On the two bypass paths, do not rewrite an existing contract.** It stays exactly as
   approved; the lessons folded in by step 2 apply in memory only, never written into
   the gate tables. (The unattended-spec path writes the contract once, when it first
   derives it.)

4. **Record the test baseline** — fresh start and resume alike, before any WORK:
   `test-guard.sh baseline <specDir>` (see "Contract Lock"). It reuses a baseline left by
   a crashed or compacted run of this same loop and records a new one otherwise. Exit 3
   (not a git repo) → the run is `unguarded`; carry that into the Evidence Report.
   Exit 2 → escalate before any work: the guard cannot see what the loop changes.

5. **Starting check — find out what was already broken.** Fresh start only, before the first
   WORK. A loop that starts on a broken tree builds on the breakage, and once it has edited
   anything it can no longer tell its own failures from ones it inherited. So it records the
   state it found:
   - **A record already exists** (`<specDir>/start-check.md`) → this feature has started before
     (a crash before the first `progress.md` flush, or a re-run after an escalation). Keep the
     record and skip the check: the tree may already hold this loop's own edits, and they must
     not be counted as inherited. To force a new check, delete the file.
   - **Otherwise** run every Gate-1 command once on the tree as found, and write the record
     atomically (temp file, then rename):
     ```
     ## Start check
     - at: <ISO-8601 time>
     - head: <git SHA, or "none" outside git>
     - result: green | red
     - <check>: pass | fail — <first failing line> | absent — <why>
     ```
     `absent` is a command with nothing to run yet, and its output says so: no tests collected,
     a script the task itself creates. It is not inherited breakage, and it still has to pass at
     EXIT like any Gate-1 command. A lesson-derived command that cannot run follows the
     Stale-lesson rule. Any `fail` makes the result `red`.
   - **Green** → go to WORK.
   - **Red** → the loop inherited breakage. State it (the commands, and that they failed before
     this loop changed anything), then **repair it first**: until every command that failed here
     passes, each WORK increment repairs those failures and starts no part of the task. The
     repair stays inside the same fence. It may touch only what this contract's
     `## Scope & non-goals` lets it, and the spec's `## Declared Surface` when the spec has
     one. A repair that needs anything outside that is a boundary hit — interactive: show the
     failures and ask whether to repair outside scope or stop; unattended: escalate, naming
     the failing commands and the record. When the task itself is to make those commands pass
     ("fix the failing tests"), the repair is the task and nothing extra applies.
   - **Lifecycle:** like `test-baseline.md` — deleted on a clean EXIT, kept on ESCALATE, never
     committed, safe to `.gitignore`.

If the task is trivial and the user just wants it run, you may present a minimal
contract (Gate 1 only) and proceed on approval — but always state the gates.

---

## Phase 1 → 3 — The Loop

Repeat until **exit** (all gates pass) or **escalate** (boundary hit):

```
Phase 1  WORK
  Do the next increment of the task — or, while a command that failed the
  starting check still fails, the next repair of it (Phase 0 step 5).
  Stay strictly inside the Auto-fix list. The moment the work requires
  something on the STOP list → jump to ESCALATE.

Phase 2  VERIFY  (run the gates, top to bottom)
  Lock:   gate-fingerprint.sh --verify  (if loop.md carries the line)
          test-guard.sh check            — either one tripping is a boundary
                                           hit, decided in Phase 3   (see "Contract Lock")
  Gate 1: run each Pass/Fail command, record exit status.       (maker runs)
          If this is iteration 1, the starting check ran in this same
          invocation, and WORK changed nothing (verify-first on a feature
          already built), reuse those results instead of re-running.
  Gate 2: measure each metric, record value vs threshold.       (maker runs)
  Gate 3: a SEPARATE checker subagent scores each item           (maker ≠ checker)
          with grounds + action — see "Gate 3 — maker ≠ checker".

Phase 3  DECIDE
  IF boundary hit (incl. Lock) → ESCALATE (keep progress.md; stop, ask the human)
  ELIF every gate passes      → delete progress.md, test-baseline.md and
                                start-check.md → EXIT
                                → emit Evidence Report (done)
  ELIF the fix is Auto-fix    → FLUSH progress.md → apply it, loop back to Phase 1
  ELSE (can't fix within bounds, or no progress two iterations running)
                              → ESCALATE with the blocker (keep progress.md)
```

**A Lock trip is a boundary, and it is checked first** — a green run that weakened a test or
its own contract is not green. Interactive: show what tripped (the touched test paths, or the
fingerprint mismatch) and ask: keep the change, revert it, or stop. If the human keeps a test
change, run `test-guard.sh baseline --reset <specDir>` so it is not flagged again. If the human
keeps a contract change, re-stamp with `gate-fingerprint.sh --stamp`. Unattended: escalate. The
feature parks and the change waits for a human.

**Anti-spin rule:** if an iteration makes no gate go from fail→pass, do not loop
again blindly — report the stuck gate and escalate. Loops fix; they don't thrash.

**Stale-lesson rule:** if a Gate-1 command that came from a `## Lessons` entry
fails because it *can't run* (missing tool/file) rather than on substance, treat
it as environmentally stale — mark that lesson `needs-review`, surface it, and do
not let it wedge the gate. Never auto-delete a lesson.

**Run-state flush (resumability).** The flush that makes a loop resumable fires at exactly one
place: the **loop-back branch of Phase 3** — the instant the loop decides "Auto-fix → loop back
to Phase 1," it writes `<specDir>/progress.md` (see "Run State"), then continues. It does **not**
fire on the EXIT branch and **not** on iteration-1 entry, so the first write is the iteration-1→2
transition and any run that reaches EXIT or ESCALATE on iteration 1 writes nothing — a single-pass
run leaves no `progress.md`. Write it **atomically** (temp file, then rename) so a compact/crash
mid-write can never leave a torn file. Record the anti-spin counter (`last_progress_iter`,
`stuck`) in that flush — it is the state that must survive the next compact.

**Run-state lifecycle.** Delete `progress.md`, `test-baseline.md` and `start-check.md` on a clean
EXIT (all gates passed). **Keep** `test-baseline.md` and `start-check.md` on ESCALATE, and keep
`progress.md` on
ESCALATE so a human can resume after resolving; an escalation before any loop-back creates none
(the escalation already surfaces via AskUserQuestion / PushNotification / `loop-escalation.md`).

---

## Gate 3 — maker ≠ checker

Gate 1 and Gate 2 are deterministic (a compiler / test / metric gives the same
answer no matter who runs them), so the maker runs them itself. **Gate 3 is a
judgement, and the model inflates scores on its own work** — so the maker must not
be the one who scores it. A separate **checker subagent** evaluates Gate 3.

**How (when the `Agent` tool is available):**
1. Spawn a checker via `Agent`. Give it ONLY: the diff under review, the `loop.md`
   contract, the spec/PRD file if `loop.md`'s Goal references one, and the list of
   changed file paths. Do **not** hand it the maker's reasoning — the separation is
   the whole point.
2. The checker returns each Gate-3 item as `score/10 + grounds + action` (the same
   format the contract requires; a bare score is invalid).
3. **Split scoring.** Some Gate-3 items (e.g. deep "architecture fit") need
   whole-codebase knowledge the checker wasn't given. Score only the items the
   checker *can* ground from the diff/spec as **checker-scored**; mark the rest
   `self-graded` (the maker scores them, openly flagged). Inflation is blocked on
   the checker-scored items, and the self-graded ones are at least honest about
   being unverified.

**Fallback (no `Agent` tool in this environment):** the maker self-grades every
Gate-3 item and the whole gate is labelled `unverified` in the Evidence Report.
Never silently pass an unverified Gate 3.

Gate 1 and Gate 2 stay maker-run, unchanged.

---

## Phase 4 — Evidence Report

A loop never ends with "done." It ends with proof. Emit:

```markdown
## Loop Report — <task>

**Verdict:** ✅ all gates passed  |  🛑 escalated: <reason>
**Iterations:** <n>

### Starting check   (from start-check.md, recorded <at>)
- green | red: <checks that failed before this loop changed anything> → repaired | escalated
- absent at start: <checks with nothing to run yet, if any>

### Gate 1 — Pass/Fail
- build: ✅ / ❌   (command)
- typecheck: ✅ / ❌
- lint: ✅ / ❌
- tests: ✅ / ❌  (<passed>/<total>)

### Gate 2 — Quantitative
| metric | measured | threshold | ok? |
|--------|----------|-----------|-----|
| ...    | ...      | ...       | ✅/❌ |

### Gate 3 — Qualitative   (checker-scored via separate subagent; `unverified` if no Agent tool)
- <item>: <score>/10 [checker-scored | self-graded] — grounds: <...> — action: <... | none>

### Contract lock
- fingerprint: verified | not stamped (interactive contract) | MISMATCH — escalated
- test guard: clean | kept by human: <paths> | TOUCHED: <paths> — escalated | unguarded (<reason>)

### Boundary log
- <any STOP-list item encountered and how it was handled>
```

If escalating, the report ends at the boundary with the question for the human —
do not fabricate passing gates to close the loop.

---

## Phase 5 — Compound (record lessons)

A loop that forgets its failures repeats them. After Phase 4, whenever this run
**escalated** or hit a **gate failure** along the way, turn the cause into one or
more candidate lessons and fold them back into the contract so the next run can't
trip the same way.

1. **Draft candidates.** For each escalation / gate-fail, draft a lesson record
   (shape in "Self-Learning Lessons"). Decide `form` now — harden to a Gate-1
   command if possible, else a Gate-3 item, else context. Drop any candidate
   whose normalised `cause`+`check` already exists in `## Lessons` (de-dup).
2. **Curate by mode:**
   - **Interactive (default):** present the candidates and let the human choose
     which to keep. Append only the approved ones, tagged `source: human-approved`.
     The human owns `## Lessons` — never auto-write in this mode.
   - **Unattended:** ONLY when the invocation carries an explicit `mode: unattended`
     marker (set by the `/loop` automation wrapper — see Automation — or by
     agent-orchestrate's Unattended Mode handoff; either source qualifies). With no human
     to approve, append the candidates automatically, tagged `source: auto-unattended`,
     so the lesson still compounds; the tag lets a human review/prune them later.
   - **No marker = no auto-append.** A self-paced re-run in an interactive session
     *without* the marker stays on the Interactive path — it never auto-writes.
3. **Write.** Append the kept lessons to the `## Lessons` section of `loop.md`
   (preserving everything already there). Each new lesson starts at `status: active`.

Recording a lesson is the only thing that makes the loop *compound*. Skipping it
on a real failure means the loop pays for that mistake again next run.

---

## Automation (optional heartbeat)

The loop is normally driven turn-by-turn by a human. For a contract whose
`loop.md` is already approved, you can also run it on a **schedule** — a heartbeat
that re-runs Work → Verify → Fix unattended until the gates pass or it escalates.

**Entry point (one way):** schedule the loop with the built-in interval command:

```
/loop <interval> /harness-ops:loop <task or spec path> mode: unattended
```

`/loop <interval>` is the recurring runner; `mode: unattended` is the marker that
Phase 5 keys on — and that **Phase 0's pre-approval bypass** keys on: when an approved
`loop.md` carries `pre-approved-unattended: yes` and a `gate-fingerprint:` that still
verifies, the contract `AskUserQuestion` is
skipped (e.g. under the `build-order` orchestrator, which batch-approves every feature's
contract up front). Nothing new is built — automation is just this command plus the
rules below. (No always-on daemon; stop it the way you'd stop any `/loop`.)

**On escalation, surface — don't push through.** When an unattended tick hits a
🛑 STOP boundary, makes no fail→pass progress, or otherwise escalates: stop the
tick, **always** append the escalation reason to `<specDir>/loop-escalation.md`, and
also notify a human via **`PushNotification`** when the environment has it. The file
is not only a fallback: it is the signal a caller such as `build-order` reads to tell
an escalation from a green exit. An escalation before the first loop-back (the
starting check, an entry fingerprint failure) leaves no `progress.md`, so without
the file that run would look green. Either way the tick ends there — it does not
push through the fence.

**Resumable across compaction.** An unattended heartbeat is compacted repeatedly, so each tick
persists its run-state to `progress.md` (see "Run State") and the next tick resumes from it via
Phase 0 — the **anti-spin counter and iteration survive the compact** instead of resetting. This
is what lets a multi-hour unattended loop converge instead of thrashing by forgetting it was stuck.

**Hard limits (unchanged by automation):**
- The autonomy fence still holds — STOP-list items escalate, never auto-proceed.
- The Contract Lock holds — a contract that no longer matches its fingerprint, or a touched
  protected test, escalates; an unattended tick never re-approves or re-stamps anything.
- **No auto-merge.** Automation never merges and never bypasses `block-main-push`
  or any other gate. The merge stays with the human.
- Unattended lesson recording follows Phase 5's `auto-unattended` path (auto-append
  + tag) so a human can review/prune later.

---

## Rules

1. **Contract before work** — no loop without approved gates. Never lower the bar mid-loop.
2. **No bare "done"** — every exit carries an evidence report with numbers and grounds.
3. **Qualitative needs grounds + action** — a lone score fails the gate.
4. **The fence is hard** — STOP-list items escalate to a human, always. No exceptions to "just this once."
5. **Loops fix, not thrash** — no fail→pass progress means escalate, not re-run.
6. **`loop.md` is the source of truth** — persist the approved contract so the loop is resumable and auditable.
7. **Maker ≠ checker on Gate 3** — the maker never scores its own Gate 3; a separate checker subagent does, or it's flagged `unverified`. Gate 1·2 stay maker-run.
8. **New capabilities are opt-in and additive** — Lessons activate only when `## Lessons` exists; auto-recording only under the `mode: unattended` marker; automation only via `/loop`; the test guard only when `## Protected tests` exists. The invocation interface (args) is unchanged, so existing callers — including agent-orchestrate's Ralph Loop pattern and its Phase 3.5 verification gate — keep working unmodified. A bare contract with no marker behaves as before with two always-on changes: Gate 3 is checker-scored when the `Agent` tool is available, and every fresh start runs the starting check (Rule 11). The deliberate exception is Rule 10: an unattended bypass now also requires a verified `gate-fingerprint:`.
9. **Run-state is resumable and transient** — a multi-iteration loop persists run-state to `<specDir>/progress.md` and resumes from it across compaction, so the **anti-spin counter survives** and an unattended loop can't thrash by forgetting it was stuck. It is opt-in by nature (a run that never loops back writes nothing), transient (deleted on clean EXIT, never auto-committed, safe to `.gitignore`), and changes no gate, no maker ≠ checker rule, and no Lessons behaviour — the invocation interface (args) is unchanged, so existing callers keep working unmodified.
10. **The approved bar is locked** — the maker never edits `loop.md` outside `## Lessons` and never edits or deletes a protected test. `gate-fingerprint.sh` and `test-guard.sh` check this mechanically at every VERIFY, and a trip is an autonomy boundary. An unattended bypass requires a `gate-fingerprint:` that verifies; a missing or mismatched line escalates instead of running. Only a human, or an approver acting on a human's approval, stamps a fingerprint.
11. **Know what was broken before you started** — a fresh start runs Gate 1 once on the tree as found and records it in `start-check.md` before any WORK. Inherited failures are repaired first, inside the contract's scope; a repair that needs more is a boundary. The record is what lets an escalation say "this was already broken", and it is kept, not re-taken, until a clean EXIT.
