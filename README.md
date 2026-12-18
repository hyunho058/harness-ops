# harness-ops

A Claude Code plugin for **Harness Engineering**.

The art of designing environments where AI agents work well — 13 skills covering the full harness lifecycle: diagnose, plan, build, test, and maintain — now including a **resumable, unattended multi-feature build pipeline** (`loop` → `build-order` → `autopilot`) and **coherent multi-spec authoring** (`decompose` + `coherence-audit`).

## Skills

| Skill | Description | Command |
|-------|-------------|---------|
| **check-harness** | Diagnose harness maturity via 6-axis / 26-item checklist + 2×3 matrix (Static/Behavioral/Growth × User/Project). Runs 4 parallel subagents; deterministic collection (inventory, session metrics, project signals) lives in tested scripts under `skills/check-harness/scripts/`. | `/harness-ops:check-harness` |
| **scaffold** | Interview-driven greenfield scaffolding — code structure, test infra, run + smoke scripts, guard rails, and CLAUDE.md with domain context | `/harness-ops:scaffold` |
| **specify** | Turn a goal into a structured implementation plan: L0 Goal → L1 Context → L2 Decisions → L3 Requirements → L4 Tasks (spec.md). **Additive `mode: batch`** path (driven by `decompose`) skips only the human approval prompts — L1–L4 derivation and the per-spec L2-reviewer still run. A fresh-context **Spec Review** checks the finished spec before Execute. **Opt-in `mode: unattended`** runs specify → review → agent-orchestrate → loop with no prompts, on its own worktree branch (see [Unattended single task](#unattended-single-task)). | `/harness-ops:specify "goal"` |
| **decompose** | One project goal → **N coherent, sibling-aware** `specs/<feature>/spec.md`. Proposes a *partition* (disjoint declared-surface globs + `depends_on` + shared decisions made once), concentrates judgment at **one** human gate (Approve/Revise/Abort), drives `specify` in `mode: batch` per feature, then runs `coherence-audit` on its own output (maker≠checker). Reuses specify — never reimplements it. | `/harness-ops:decompose "goal"` |
| **coherence-audit** | Independently check a **set** of specs for cross-spec incoherence: **overlap** (deterministic, `depends_on`-gated glob set-intersection), **contradiction** (a *separate* judge subagent over shared-surface `## Decisions`), **redundancy** (advisory). Reads spec files only (maker≠checker); emits `coherence-report.md` + one `BLOCK \| WARN \| OK` verdict. **Flag-only** — never rewrites a spec. Runs standalone, in build-order's Plan, and at decompose-end. | `/harness-ops:coherence-audit [specs]` |
| **requirements-interview** | Socratic requirements interview — clarifies ambiguous goals through structured questioning | `/harness-ops:requirements-interview "topic"` |
| **qa** | Systematically QA test any app — auto-selects browser / computer / CLI mode, produces before/after health score and fix report | `/harness-ops:qa [target]` |
| **context-audit** | Audit all context documents Claude loads (CLAUDE.md, MEMORY.md, skills, agents, plugins) for outdated claims, contradictions, and risky wording | `/harness-ops:context-audit` |
| **agent-orchestrate** | Analyze a task and execute the optimal orchestration pattern (sequential / parallel / team / ralph-loop) | `/harness-ops:agent-orchestrate "task"` |
| **loop** | Run a task as a supervised verification loop — establishes a 3-gate contract (Pass/Fail · Quantitative · Qualitative), iterates Work→Verify→Fix until gates pass, emits an evidence report, and escalates at autonomy boundaries (schema / migration / auth / payment / spec conflict). **Resumable across compaction**: run-state persists to `progress.md`, so the anti-spin counter and progress survive a compact and a long/unattended run picks up where it left off. **Compounds across runs**: self-learning `## Lessons` (reloaded each run, recorded on failure), maker≠checker Gate 3 (a separate subagent scores the qualitative gate), and an opt-in scheduled heartbeat | `/harness-ops:loop "task"` |
| **build-order** | Orchestrate **many** feature specs through `loop` as one resumable build — generates a topological `build_order.md` ledger, drives each ready feature via `/loop` (verify-first, so already-built features pass without rework), advances on green and **parks-and-continues** independent features on escalation. The durable ledger survives context compaction. Now calls **`coherence-audit`** at the end of Plan, so a cross-spec **BLOCK** surfaces at the existing batch-approval and can't slip into an unattended run. **Commit-on-green** (opt-out): each green feature is committed individually on a non-`main` run-branch (push optional) — never merges, never touches `main`; the merge stays with the human. | `/harness-ops:build-order [specs glob\|resume]` |
| **autopilot** | Run a `build-order` **unattended** (overnight) — a safety-governor + scheduler (ScheduleWakeup primary + durable cron backstop) that ticks build-order with **six hard limits** (wall-clock · max-tick · consecutive-park · per-tick-timeout · crash-loop · kill-switch) and halts safely. **Never drives a live session** (no tmux / `/compact` injection); resumable across session death. | `/harness-ops:autopilot [start\|status\|stop]` |
| **worktree** | Create / list / **attach** / remove isolated git worktrees so you can run independent parallel sessions on separate branches without interference. **Dual-runtime**: the agent launched *inside* the new worktree is **`agy` (Antigravity CLI) or `claude`**, selected by an optional whole-word last token (`create feat/x agy`), auto-detected from `$ANTIGRAVITY_AGENT` when none is given, and omitted entirely for a plain shell. With tmux it starts a **detached session** with that agent already running and hands back the `tmux attach` command; copies local config only after verifying git actually ignores it. | `/harness-ops:worktree [create <branch> [agy\|claude]\|list\|attach <name>\|remove <path>]` |
| **generate-team** | Design and build an agent team architecture — delegates to the `harness-factory` plugin (must be installed separately) | `/harness-ops:generate-team [description]` |

## Subagents

Four specialized subagents used internally by `check-harness`:

| Agent | Role |
|-------|------|
| `skill-portfolio-analyzer` | Evaluates installed skills coverage and gaps |
| `session-pattern-analyzer` | Analyzes execution patterns from session history |
| `context-quality-reviewer` | Reviews CLAUDE.md and context document quality |
| `project-automation-auditor` | Audits hooks, automations, and workflow integrations |

## Installation

```bash
# 1. Add the harness marketplace (one-time, run from repo root)
claude plugin marketplace add .

# 2. Install the plugin globally
claude plugin install harness-ops@harness-ops-marketplace
```

## Quick Start

```bash
# Diagnose your current project's harness
/harness-ops:check-harness

# Scaffold a new project with AI-optimized structure
/harness-ops:scaffold

# Clarify unclear requirements through structured interview
/harness-ops:requirements-interview "I'm not sure what to build"

# Turn a goal into a full implementation plan
/harness-ops:specify "implement user authentication"

# Run one task start to finish with no prompts, in its own background worktree
claude --bg -w csv-export --permission-mode auto "/harness-ops:specify add CSV export to the report page mode: unattended"

# Decompose ONE goal into N coherent, sibling-aware specs (then feed to build-order)
/harness-ops:decompose "multi-tenant billing: auth, metering, invoicing"

# Independently audit an existing spec set for overlap / contradiction before a build
/harness-ops:coherence-audit specs/

# QA test a running app
/harness-ops:qa http://localhost:3000

# Check if your context docs are stale or contradictory
/harness-ops:context-audit

# Orchestrate many specs into one resumable build (drive each via /loop)
/harness-ops:build-order specs/*/spec.md

# Run that build-order unattended overnight, with safety limits + a kill-switch
/harness-ops:autopilot start ./build_order.md
```

## The Loop: compounding verification

`loop` (and the Ralph-Loop pattern in `agent-orchestrate`) goes beyond a one-shot "fix until green." Three additions make the loop improve over time while keeping the existing 3-gate contract, autonomy fence, and evidence report intact:

- **Self-learning lessons** — when a run escalates or a gate fails, the cause is recorded (with your approval) into a `## Lessons` section of that run's `loop.md`. On the next run of the *same* contract, Phase 0 reloads those lessons and folds them back into the gates — so a past mistake becomes a permanent check. Hardened to a deterministic check (Gate-1 command / Gate-3 item) where possible, else carried as context. Lessons are scoped to their `loop.md` (no cross-contract propagation by design).
- **maker ≠ checker** — the deterministic gates (build / test / metrics) still run inline, but the qualitative Gate 3 is scored by a *separate* checker subagent that never sees the author's reasoning, so a run can't inflate its own score. Falls back to a clearly-flagged `unverified` when no subagent tool is available.
- **Opt-in automation (heartbeat)** — schedule an approved contract to re-run unattended:

  ```
  /loop <interval> /harness-ops:loop <task|spec path> mode: unattended
  ```

  The `mode: unattended` marker is what flips the loop into headless behavior — without it, a self-paced re-run still behaves interactively (you approve lessons, you get asked at the fence). In unattended mode:

  - **Escalation surfacing + fallback** — at the autonomy fence (or when an iteration makes no `fail→pass` progress), the tick stops and notifies you via `PushNotification`. If `PushNotification` isn't available in the environment, the escalation reason is appended to `<specDir>/loop-escalation.md` for you to find next session. Either way the tick stops there — it **never pushes through the fence and never auto-merges** (the merge stays with you, and `block-main-push` is not bypassed).
  - **Unattended lessons** — with no human present to approve, candidate lessons are auto-appended to `## Lessons` tagged `source: auto-unattended` (rather than `human-approved`), so the loop still compounds while running headless. The tag lets you review or prune them in a later interactive session, keeping you the curation owner.

All three are additive and opt-in: a `loop.md` with no `## Lessons` and an invocation with no `mode: unattended` marker behaves exactly as before. The one always-on change is that Gate 3 is now checker-scored when a subagent tool is available.

## The night-loop stack: `loop` → `build-order` → `autopilot`

Three layers compose into a pipeline that can build a multi-feature project **unattended overnight** — throw approved specs at it, sleep, and review in the morning. Each layer keeps its state on disk so the whole run survives the context compactions (and even a session death) a multi-hour run hits.

```
③ autopilot   — schedules ticks + enforces six safety limits (judgment = 0; never drives a live session)
   │ ticks: /build-order resume
②  build-order — many specs → drive each ready feature via /loop; green→done (+commit on run-branch), escalate→park + continue independents
   │ per feature: /loop (verify-first)
①   loop       — one feature to "done" through the 3 gates; resumable across compaction
```

- **① `loop`** is resumable — `progress.md` keeps the run-state (iteration, anti-spin counter, gate results) so a compact can't make it thrash or restart.
- **② `build-order`** is the layer above: it plans a topological `build_order.md`, batch-approves every feature's gate contract up front, then drives each ready feature through `loop`. A feature that escalates is **parked** (sticky until a human un-parks it) while independent features keep going. The gates are the only "done" signal — already-built features verify-green with no rework. By default it also **commits each green feature** on a non-`main` run-branch (push optional) — never merging, never touching `main`, so the morning review is one branch of clean per-feature commits.
- **③ `autopilot`** keeps `build-order` ticking on a schedule (a `ScheduleWakeup` primary cadence + a durable `CronCreate` backstop that resurrects a hung/dead tick), enforcing six hard limits and a kill-switch file. It is a *governor*: judgment = 0, it never decides the work and — by using a **scheduled fresh-tick model rather than driving a live session** — it never injects keystrokes or `/compact` into a running session.

The three layers nest: `autopilot.md` (which tick) ⊃ `build_order.md` (which feature) ⊃ `loop.md` + `progress.md` (where inside that feature). Everything is opt-in and additive — use `loop` alone for one feature, add `build-order` for many, add `autopilot` to run them unattended.

## Spec-set coherence: `decompose` + `coherence-audit`

The night-loop stack *builds* a set of specs; these two skills make sure the set is **coherent before the build starts**. When you author many sibling specs for a `build-order` / `autopilot` run, each `/specify` is blind to its siblings — so two specs can silently **overlap** (own the same files) or **contradict** (opposite decisions on a shared surface). Two skills close that gap, both by construction and by independent check:

- **`decompose` (the maker)** — one project goal → **N** coherent `specs/<feature>/spec.md`. It proposes a *partition* (split the goal into features that each own a **disjoint** declared-surface of path globs, wired with `depends_on` edges + shared decisions made **once** for the set), concentrates all human judgment at **one** partition gate (Approve / Revise / Abort), then drives `specify` in `mode: batch` to elaborate each spec. As its final step it runs `coherence-audit` on its own output (maker ≠ checker). It **reuses** specify — `decompose : specify ∷ build-order : loop` — and never auto-resolves a conflict (it flags it to you).
- **`coherence-audit` (the independent checker)** — reads spec **files only** (never the decomposer's reasoning) and flags three things: **overlap** (deterministic glob set-intersection, **gated by `depends_on`** so legitimate ordered extension isn't flagged — only *unordered* sharing is), **contradiction** (a **separate judge subagent** classifies shared-surface `## Decisions` as incompatible vs complementary), and **redundancy** (advisory). It emits a `coherence-report.md` and one machine-readable verdict — **`BLOCK | WARN | OK`** — that a caller branches on. It is **flag-only**: it never rewrites a spec ("never push through the fence").

The two share one data contract — the **declared surface** (`## Declared Surface`: owned path globs + `depends_on`) that `decompose` *emits* and `coherence-audit` *consumes* — which is what makes overlap detection deterministic. The checker runs at **three points**: standalone on any spec set, at **decompose-end** (so even the front-door path is independently checked), and inside **build-order's Plan** (so a cross-spec `BLOCK` surfaces at the existing batch-approval and a known collision can't slip into an unattended run). Severity is tiered for unattended safety: a contradiction or an **unordered overlap BLOCKS** (it never degrades to an unread WARN), while redundancy / undeclared surfaces only WARN.

Everything is additive and opt-in: for this flow `specify` gains only the `mode: batch` path (a bare `/specify` is unaffected by it), `build-order` gains only a single `coherence-audit` call (its gating logic is untouched), and `loop` / `autopilot` are unchanged.

```
[goal]  /decompose  →  partition (1 human gate)  →  specify mode:batch × N  →  coherence-audit
                                                                                     │ BLOCK│WARN│OK
[existing specs]  /coherence-audit  ───────────────────────────────────────────────┘
                                                                                     ↓
                                                  /build-order  (re-audits at Plan)  →  night-loop stack
```

## Unattended single task

One request, no prompts: `specify` writes the spec, a fresh-context reviewer checks it, `specify` fixes what the reviewer finds, and `agent-orchestrate` builds it and verifies it through `loop`.

```bash
claude --bg -w <name> --permission-mode auto "/harness-ops:specify <goal> mode: unattended"
```

- **Your marker is the only approval.** `mode: unattended` in your own request replaces every prompt in the chain: the seven approvals (goal mirror, L2, L3, Execute, pattern, plan, loop contract), the L2 interview questions, and loop's lesson curation and escalation questions. `specify` writes `- **Mode**: unattended` into the spec's Meta, and `- **Approved by**: unattended (request marker)` only after its review passes; `agent-orchestrate` and `loop` read both lines from the spec file before acting on the marker.
- **Decisions are made and recorded.** Where your request doesn't settle a design choice, `specify` picks one and marks it `Status: assumed`, with the rejected alternatives.
- **The fence still holds.** Schema changes, migrations that can lose data, auth / permission, payment, and security work are never decided or built unattended. Those tasks and their dependents are parked; independent tasks keep running.
- **Own branch only.** The run refuses to start on the default branch or a detached `HEAD`. `-w` gives it a worktree; `--permission-mode auto` approves routine tool calls.
- **You get a report.** `unattended-report.md` in the spec folder (`specs/<goal-name>/`, named from the goal, not the `-w` name) lists what ran, what was assumed, what was parked, and both verdicts, and a push notification points at it. A fully green run is committed on its branch (never pushed or merged); anything else is left uncommitted for you to review.

The run stops before building anything if the goal is too vague to give a checkable done criterion, if the spec still fails review after two re-reviews, or if nothing is left to run once fenced tasks and everything depending on them are set aside.

## Usage with Gemini CLI

The repo ships `.gemini/commands/harness-ops/*.toml` files — Gemini CLI reads the `harness-ops/` subdirectory name as the namespace prefix, registering skills as `/harness-ops:skill-name`.

> **Note:** the Gemini `.toml` files **embed a copy** of each skill's `SKILL.md`, so they must be regenerated when a skill changes. Use `scripts/gen-gemini-commands.sh` — it rebuilds the embed from the source `SKILL.md` and injects the **path anchor** a raw copy cannot carry: a skill addresses `../../references/…` relative to its own directory, but a Gemini command is loaded from `~/.gemini/commands/harness-ops/` with the cwd set to *your* project, where that path does not exist. Run `scripts/gen-gemini-commands.sh --check` to list any toml that has drifted from its source.
>
> The newest work is **Claude Code first**: `build-order`, `autopilot`, `decompose`, and `coherence-audit` have no `.toml` yet, and the seven tomls that predate the generator (`agent-orchestrate`, `check-harness`, `loop`, `qa`, `requirements-interview`, `scaffold`, `specify`) still carry hand-maintained bodies — `--check` reports them as stale, and `loop` / `specify` in particular do not include the latest additions (resumability / pre-approval / `mode: batch`). Gemini CLI therefore exposes the original 9 skills; regenerate a toml to bring a skill's current body to Gemini.

### Quick Start

```
/harness-ops:check-harness
/harness-ops:specify "implement user authentication"
/harness-ops:qa http://localhost:3000
/harness-ops:scaffold
/harness-ops:requirements-interview "topic"
/harness-ops:context-audit
/harness-ops:agent-orchestrate "task"
/harness-ops:loop "task"
/harness-ops:worktree create feature/new-task
```

### Installation (global — available in any project)

```bash
# Symlink the harness-ops commands into the Gemini global commands directory
ln -s /path/to/harness-ops/.gemini/commands/harness-ops ~/.gemini/commands/harness-ops
```

After linking, open any Gemini CLI session and type `/harness-ops` to see all 9 skills.

### How it works

| | Claude Code | Gemini CLI |
|---|---|---|
| **Install** | `claude plugin install harness-ops` | Symlink `.gemini/commands/harness-ops/` |
| **Invoke** | `/harness-ops:check-harness` | `/harness-ops:check-harness` |
| **Command definitions** | `skills/*/SKILL.md` (exposed directly) | `.gemini/commands/harness-ops/*.toml` |
| **Skill logic** | `skills/{name}/SKILL.md` | same file (embedded in toml) |

---

## Testing

One command runs the whole suite, from the repo root:

```bash
make test
```

It runs `skills/coherence-audit/scripts/run-tests.sh` — the shared-script cases plus every collected `skills/*/tests/*_test.sh` file (one case per file, so a failing test file fails the run; check-harness's script tests live in `skills/check-harness/tests/`) — and then `scripts/test-block-main-push.sh`, the block-main-push hook's behaviour table. It exits 0 only when both pass. The tests build their fixtures under `mktemp -d` and never read your real `~/.claude`.

---

## Project Structure

```
Makefile                # `make test` — the whole test suite
.claude-plugin/
  marketplace.json      # Marketplace manifest (source: ./plugins/harness-ops)
  plugin.json           # Plugin manifest
commands/               # Bridges to the harness-factory plugin only
  generate-team.md
  team-design.md
  team-build.md
skills/                 # Skill implementations
  check-harness/SKILL.md
  check-harness/scripts/  # Tested Python collectors (inventory, session metrics, project signals, …)
  check-harness/tests/    # Their acceptance tests (collected by `make test`)
  scaffold/SKILL.md
  specify/SKILL.md
  decompose/SKILL.md
  coherence-audit/SKILL.md
  requirements-interview/SKILL.md
  qa/SKILL.md
  context-audit/SKILL.md
  agent-orchestrate/SKILL.md
  loop/SKILL.md
  build-order/SKILL.md
  autopilot/SKILL.md
  worktree/SKILL.md
agents/                 # Subagent definitions
  skill-portfolio-analyzer.md
  session-pattern-analyzer.md
  context-quality-reviewer.md
  project-automation-auditor.md
hooks/
  hooks.json            # Hook registration
plugins/
  harness-ops -> ../    # Symlink for marketplace path resolution
.claude/
  settings.json
.gemini/
  commands/harness-ops/ # Gemini CLI skill definitions (one .toml per skill)
```

## How It Works

Each skill is exposed directly as a namespaced slash command:

```
/harness-ops:qa  →  skills/qa/SKILL.md
```

`commands/` holds only the three bridges to the separate harness-factory plugin, which have no local skill to expose.

`skills/` files are the single source of truth for all skill logic. Edits to the source repo take effect immediately via the `plugins/harness-ops -> ../` symlink — no reinstall needed for local development. For the globally-installed plugin cache, run `claude plugin update harness-ops` to sync changes.

