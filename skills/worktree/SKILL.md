---
name: worktree
argument-hint: "[create <branch> [agy|claude] | list | attach <name> | remove <path>]"
description: |
  Create, list, attach, and remove git worktrees — each optionally backed by a
  detached tmux session — so you can run separate, independent Claude Code or
  Antigravity CLI (agy) sessions on different branches in parallel without
  touching the work in your current session. Prepares an isolated sibling
  working directory, auto-copies gitignored local config (.env,
  .claude/settings.local.json), spins up a tmux session running the selected agent, and hands you
  the exact attach command.
  Use when: "/worktree", "worktree", "create a worktree", "list worktrees",
  "clean up worktrees", "remove a worktree", "worktree attach", "parallel session",
  "isolated workspace", "separate session", "new workspace", "work on a branch
  separately", "tmux session", "attach session".
  Do NOT trigger for: questions about the Agent `isolation: "worktree"` option
  (that is a temporary in-session agent worktree, a different thing), or general
  git branch questions that do not involve a separate working directory.
allowed-tools:
  - Read
  - Glob
  - Bash
  - AskUserQuestion
---

# /worktree — Isolated Parallel Session Workspaces

> **Runtime contract — read this first.** Before executing any step below, read
> `../../references/runtime-tools.md`. This skill names **capabilities**, not runtime tool
> names, and cites pinned **procedure ids** (`` `capability:<id>` ``) wherever the outcome
> depends on running exactly that procedure. The map turns each one into the concrete call for
> the runtime you are in. Do not substitute your own reasoning for a cited procedure id.
>
> **`capability:run-command` is this skill's entire working surface.** It ships no pinned scripts
> and spawns no subagents: `git`, `cp`, and `tmux` are how every subcommand does its work, and
> every shell snippet below is executed with it (every user prompt, with `capability:ask-user`).
> So when the **runtime** withholds the shell entirely — no such capability, or denied as a class
> the way `agy -p` auto-denies `run_command` — this skill does **not** degrade, it **halts**. A
> *single* command the user declines under per-call approval is a different thing and does not
> halt anything. See `## Halting` at the end, and do not confuse either with the tmux-absent path,
> which is a real graceful degrade.

Manage `git worktree` directories whose purpose is to let the user run a **second,
fully independent agent session** (under **Antigravity CLI `agy`** or **Claude Code**) on another branch — with zero interference
with the files or uncommitted changes in the current session.

A worktree shares the repo's `.git` (commits, branches, objects) but has its **own
working directory**. So two sessions in two worktrees cannot touch each other's files.

When **tmux** is available, this skill also spins up a **detached tmux session** in
the new worktree and launches the target agent with `--dangerously-skip-permissions` inside it — so
the parallel session is already live, never stalls on approval prompts, and the user
only has to `tmux attach`.

---

## Important Constraints (read before acting)

1. **A skill cannot *attach* you to a terminal session, but with tmux it CAN start
   one.** `tmux new-session -d` creates a live, detached session (with
   the target agent already running) from this non-interactive context.
   What still requires the user's own terminal is **attaching** to it — so
   Create ends by printing the exact `tmux attach` command. Without tmux, fall back to
   printing `cd … && $AGENT_CMD` for the user to run in a new terminal — or a bare
   `cd …` whenever `AGENT_CMD` is **unset**, which happens in either of two cases: the
   selected binary is not installed, **or the user asked for a plain shell**. Never claim
   to have *attached* a session.
2. **A branch can be checked out in only one worktree at a time.** Always create a
   **new** branch with `-b` for a fresh workspace, unless the user names an existing
   branch that is not checked out anywhere.
3. **Worktrees and tmux sessions are NOT auto-deleted.** Worktrees persist on disk
   until `git worktree remove`; tmux sessions persist until `tmux kill-session` (or a
   reboot). That is why the `remove` subcommand cleans up both.
4. **Only `.git`-tracked content is checked out.** Gitignored config (`.env`, local
   settings) does not follow automatically — this skill copies a safe allowlist.

---

## Agent Runtime Selection (detect or override)

This runs **only for Create** — `list` / `attach` / `remove` never select a runtime, and
therefore never print a launch command (see Attach step 1 and Rule 1).
Determine which agent to run in the target workspace (`agy` or `claude`):

0. **Plain-shell opt-out (check first).** If the user asked for no agent — "just a shell",
   "no agent", "plain shell" — leave `AGENT_CMD` **unset**, skip steps 1–4 entirely, and
   treat every hand-off exactly as the missing-binary case: a bare `cd`. A user who
   declined an agent must never be handed a `--dangerously-skip-permissions` command.
1. **Explicit argument override** — only when the **last whitespace-separated token** is exactly
   `agy` or `claude` **and** at least one token precedes it to serve as the branch name:
   `create feat/x agy` → runtime `agy`, branch `feat/x`.
   - **Whole token, never a substring.** `create fix/claude-md-drift` and `create feat/agy-support`
     are branch names, not runtime selections.
   - **`create agy` is a branch named `agy`.** The verb already consumed the subcommand, so the one
     remaining token is the branch; only a *second* token can select a runtime.
   - **Strip the token before the branch name is read** — otherwise the branch becomes
     `feat/x agy` and the slug `feat-x-agy`.
2. **Auto-detection**: If no runtime token was given:
   - If `$ANTIGRAVITY_AGENT` is set (or `$ANTIGRAVITY_AGENTAPI_EXE` is set), default to `agy`.
   - Otherwise, default to `claude`.
3. **Binary availability check**: Check whether the selected agent is in PATH:
   ```bash
   command -v <agent> >/dev/null 2>&1
   ```
   If the binary is missing, warn the user, leave `AGENT_CMD` **unset**, and fall back to a plain
   shell — skip the pre-warm in step 5, and at hand-off print a plain `cd <path>`, never a launch
   command for a binary that is not there.

   > **`AGENT_CMD` unset is the single switch every hand-off reads.** Step 0 and step 3 are its
   > only two causes, and they are indistinguishable downstream by design: no pre-warm in step 5,
   > a bare `cd` in step 6, and the session reported as a plain shell.
4. **Agent startup command** — resolves to one literal string, `AGENT_CMD`, which step 5
   substitutes into its snippet:
   - `agy`: `agy --dangerously-skip-permissions`
   - `claude`: `claude --dangerously-skip-permissions`
   - (Safer alternative: for `agy` use `--mode accept-edits`; for `claude` use `--permission-mode acceptEdits`).

---

## tmux Availability (check once, up front)

Detect tmux before doing tmux-specific work — via `capability:run-command`, which is also the
first place a denied shell will surface:
```bash
command -v tmux >/dev/null 2>&1 && echo "tmux: yes" || echo "tmux: no"
```
- **Present** → use the tmux flow (auto-start a detached session running the selected agent).
- **Absent** → degrade gracefully: do the plain worktree flow and print the manual launch
  command built from `AGENT_CMD` (Agent Runtime Selection step 4), or a bare `cd` when
  `AGENT_CMD` is unset — see step 6, which is the one place that hand-off is spelled out.
  Mention tmux is not installed and that `brew install tmux` unlocks auto-started parallel
  sessions. Do not error out.

This probe is also the **first** shell call of any run, which makes it the one place a
runtime-level shell denial surfaces before anything has been created. A refusal **here**
halts (see `## Halting`); a refusal at any later call does not.

**tmux session name** is derived from the workspace and must be tmux-safe (no `.`/`:`):
```bash
SESSION=$(printf '%s' "<REPO>-<slug>" | tr ' .:/' '----')
```
Correlate sessions to worktrees by their **path** (robust against name munging):
```bash
tmux list-sessions -F '#{session_name}	#{session_path}	#{session_attached}' 2>/dev/null
```

---

## Argument Parsing

Inspect the invocation argument and route to a subcommand:

| Argument starts with | Subcommand |
|----------------------|------------|
| `list`, `ls` | **List** |
| `attach`, `at` | **Attach** (rest = session/branch name) |
| `remove`, `rm`, `delete` | **Remove** |
| `create` (whole first token) | **Create** — rest = branch name, plus an optional **trailing** `agy` / `claude` runtime token (see Agent Runtime Selection) |
| anything else that reads as a branch name — **ASCII, no whitespace** | **Create** (the whole argument is the branch name; this form takes no runtime token) |
| anything else — **non-ASCII, or containing whitespace** | **Ask first** via `capability:ask-user`; do **NOT** create. See the guard below. |
| empty | Ask the user which action (create / list / attach / remove) via `capability:ask-user` |

> **Guard — never auto-create from an implausible branch name.** `Create` is the
> catch-all, so *any* unrecognized argument would otherwise become a new branch plus a
> worktree directory and a tmux session — a side effect that is tedious to undo and easy
> to trigger by a simple typo (`/worktree lst`) or by a non-English subcommand alias.
> The guard covers the **catch-all** row only: an explicit `create` verb is unambiguous intent, so
> `create <branch> agy` proceeds without asking even though it contains whitespace.
> When a catch-all argument is non-ASCII or contains whitespace, treat it as **probably not a branch name**:
> ask the user via `capability:ask-user` whether they meant a subcommand or genuinely want a branch
> by that name, and proceed only on their answer. A non-ASCII branch name is perfectly legal in git,
> so this is a confirmation, **not** a rejection.

---

## Subcommand: Create

### 1. Gather inputs
```bash
ROOT=$(git rev-parse --show-toplevel)
REPO=$(basename "$ROOT")
PARENT=$(dirname "$ROOT")     # where the worktree goes — NOT the current directory
```
- **Agent runtime**: resolve `AGENT_CMD` per the Agent Runtime Selection section above, and strip
  the runtime token from the argument **first**, so it cannot leak into the branch name.
- **Branch name**: the argument with that token removed. If absent, ask the user for a branch
  name via `capability:ask-user` (do not invent one silently).
- **Slug**: sanitize the branch name for a filesystem path — replace `/` and spaces
  with `-` (e.g. `feature/foo bar` → `feature-foo-bar`).
- **Target path**: sibling of the **repo**, so always `"$PARENT/<REPO>-<slug>"` — never the
  literal `../<REPO>-<slug>`. A relative path is resolved against the **current directory**, not
  `$ROOT`, so a session started anywhere below the repo root (`<repo>/src`, say) would plant the
  worktree *inside* the checkout as an untracked directory. Use `$PARENT` at every site that
  names the target: the existence check, both `git worktree add` forms, and the hand-off.

### 2. Safety checks (stop with a clear message if any fail)
- Target path must not already exist — check `"$PARENT/<REPO>-<slug>"`, the same absolute path
  step 3 creates. Checking a relative `../…` here would test a different directory than the one
  `git worktree add` goes on to create.
- If the branch already exists, verify it is **not** checked out in another worktree
  (`git worktree list`). If it is, stop and explain.

### 3. Create the worktree
Both forms run with `capability:run-command`, and this is the step that first changes state on
disk — from here on, a halt must report what already exists (see `## Halting`).
`ROOT`/`REPO`/`PARENT` do not survive from step 1 — each call is its own shell — so recompute
them in the same snippet that uses them.
- New branch (default):
  ```bash
  PARENT=$(dirname "$(git rev-parse --show-toplevel)")
  git worktree add "$PARENT/<REPO>-<slug>" -b "<branch>"
  ```
- Existing, non-checked-out branch (omit `-b`):
  ```bash
  PARENT=$(dirname "$(git rev-parse --show-toplevel)")
  git worktree add "$PARENT/<REPO>-<slug>" "<branch>"
  ```

### 4. Auto-copy untracked local config
Copy each of these from `$ROOT` into the new worktree **if it exists**, preserving
the relative path. This is a fixed allowlist — never copy `node_modules`, build
output, or arbitrary ignored files.
```
.env
.env.local
.env.development
.env.production
.claude/settings.local.json
```
**Copy only what git actually ignores.** Membership in the list is a *permission*, not a
*guarantee* — verify every candidate before copying it. `ROOT` does not survive from step 1 (each
call is its own shell), so recompute it in the same snippet that uses it — the same way steps 3
and 5 recompute `PARENT`:
```bash
ROOT=$(git rev-parse --show-toplevel)    # recompute — step 1's value is gone
git -C "$ROOT" check-ignore -q <file>    # exit 0 = ignored, safe to copy
```
> **Why the recompute is load-bearing here and not merely tidy.** An unset `ROOT` expands to the
> empty string, and `git -C ""` is a documented no-op: the check silently runs against the tool
> call's *current directory* instead of the repo. Invoked from inside the checkout it happens to
> agree; invoked from anywhere else it fails with `fatal: not a git repository` (exit 128), which
> the `exit 0 = ignored` test in that snippet reads as **not ignored** — so every `.env` and
> `.claude/settings.local.json` is skipped and the new worktree starts with no local config, the
> one outcome this step exists to prevent. Both behaviours verified.

Skip anything that fails the check and say which entries were skipped. A file that git does **not**
ignore arrives in the worktree as an untracked file, and the session this skill is about to start
runs with `--dangerously-skip-permissions` — so a single `git add -A` in it would commit that file.
That is the path by which a settings file holding an API key gets published, and it is why the
check matters more than the list.

For each entry that exists **and** passes the check, create the parent dir in the target and copy
it. Report which files were copied (and that they are gitignored, so they will never be committed
and will disappear when the worktree is removed).

> **No Gemini/agy entry belongs in this list.** agy keeps its configuration machine-global —
> `~/.gemini/config/` and `~/.gemini/antigravity-cli/settings.json` — so a new worktree inherits it
> already, and there is no project-local `.gemini/config.json` or `.gemini/settings.json` for agy to
> read. `../../references/converted-skills.md` records the same global-only rule for skill discovery.

### 5. Start a tmux session (if tmux is available)
Resolve the absolute target path and a tmux-safe `SESSION` name, guard against a name
collision, then start a **detached** session and launch the resolved agent in it.

`AGENT_CMD` **must be assigned inside this same snippet.** Each command invocation is its own
shell, so a value resolved in an earlier step does not survive into this one — substitute the
literal string from Agent Runtime Selection step 4. An unset `AGENT_CMD` makes `send-keys` press a
bare Enter, leaving a plain shell in a session this skill then reports as running an agent.
```bash
AGENT_CMD='<agent> --dangerously-skip-permissions'   # literal, from Agent Runtime Selection

PARENT=$(dirname "$(git rev-parse --show-toplevel)")
TARGET=$(cd "$PARENT/<REPO>-<slug>" && pwd)
SESSION=$(printf '%s' "<REPO>-<slug>" | tr ' .:/' '----')

# Suffix until the name is actually free — a single suffix is not enough, because the
# suffixed name can be taken too. Re-check every candidate; bail rather than loop forever.
#
# `=` prefix = EXACT match, and it is load-bearing. A bare `-t "$SESSION"` uses tmux target
# resolution, which falls back to prefix/fnmatch matching: with only `repo-feat-2` alive,
# `has-session -t repo-feat` succeeds, so the free base name is reported taken and the user
# is handed `repo-feat-2`. Enough such false positives and the loop bails on a repo whose
# every candidate name is actually free.
BASE="$SESSION"; n=2
while tmux has-session -t "=$SESSION" 2>/dev/null; do
  # Bound first, THEN suffix — incrementing before the check retires $BASE-20 untried.
  if [ "$n" -gt 20 ]; then
    echo "too many sessions named $BASE-*; stopping" >&2; exit 1
  fi
  SESSION="$BASE-$n"; n=$((n + 1))
done

# The `||` is a safety guard, not style: if new-session fails, $SESSION is somebody
# else's live session, and the send-keys below would type this command into it.
tmux new-session -d -s "$SESSION" -c "$TARGET" \
  || { echo "could not create session $SESSION; sending no keys" >&2; exit 1; }
tmux send-keys -t "$SESSION" "$AGENT_CMD" C-m    # pre-warm — only ever into the session just created
```
The session is now **live** with the selected agent running. It launches with
**`--dangerously-skip-permissions`** so the parallel session never stalls on the
"trust this directory?" prompt or repeated file/tool-approval prompts — file
create/edit/write and bash run without confirmation. The trade-off is that the session bypasses
**all** permission guards, so only use it in worktrees of repos you trust.
- To make it safer instead, swap the flag for `--permission-mode acceptEdits` (Claude)
  or `--mode accept-edits` (agy).
- When `AGENT_CMD` is unset — the binary was missing, or the user asked for a plain shell —
  drop the `AGENT_CMD` and `send-keys` lines **together**, and report the session as a plain shell.
  The workspace is still fully built; only the pre-warm is skipped.

### 6. Hand off
**With tmux** — the session is already running; print the attach command:
```bash
tmux attach -t <SESSION>
```
If the user is already inside tmux (`$TMUX` is set), give the in-tmux form instead:
```bash
tmux switch-client -t <SESSION>     # or press Ctrl-b s and pick it
```
**Without tmux** — print the manual launch command for a new terminal. Step 5 was skipped, so
`TARGET` does not exist yet; resolve it the same way step 5 does, because the user runs this from
a cwd this skill does not control and a `../…` path would be wrong there:
```bash
TARGET=$(cd "$(dirname "$(git rev-parse --show-toplevel)")/<REPO>-<slug>" && pwd)
```
Then print, substituting the resolved absolute path:
```bash
cd <TARGET> && <AGENT_CMD>
```
**If `AGENT_CMD` is unset**, print the bare `cd` instead — with tmux, the session is a plain
shell; without it, there is nothing to launch:
```bash
cd <TARGET>
```
Both causes land here, and the wording differs:
- **Binary missing** (Agent Runtime Selection step 3) — say which agent was unavailable and how
  to install it, rather than handing over a command that will only fail.
- **User asked for a plain shell** (step 0) — say nothing about installing anything. They
  declined the agent; do not print, suggest, or append `--dangerously-skip-permissions`.

Either way, remind them: this new session is fully isolated; the current session's
branch and uncommitted changes are untouched.

---

## Subcommand: List

```bash
git worktree list
```
If tmux is available, also pull live sessions and correlate by path:
```bash
tmux list-sessions -F '#{session_name}	#{session_path}	#{session_attached}' 2>/dev/null
```
Present a combined, readable table: **path · branch · HEAD · tmux session · live?**
- Match each worktree path to a `session_path` to fill the tmux columns.
- `live?` = whether a session exists (and `attached` if someone is in it).
- Mark which entry is the **current** worktree (`$ROOT`).

If tmux is not installed, just show the plain `git worktree list` table and note that
tmux session columns are unavailable.

---

## Subcommand: Attach

The skill cannot take over the terminal, so it resolves the right session and prints
the command for the user to run.

### 1. Resolve the session
- From the argument (a session name, or a branch/slug to be matched).
- List candidate sessions that belong to **this repo's** worktrees by correlating
  `tmux list-sessions` paths with `git worktree list` paths.
- If the argument is missing or ambiguous, show the candidates and ask which one via
  `capability:ask-user`.
- If tmux is not installed, or there is no session for that worktree, say so and offer to
  **Create** one — Create is the only subcommand that selects a runtime. Otherwise print the
  **bare** `cd <path>`:
  ```bash
  cd <path>
  ```
  **Attach never prints a launch command.** It resolves no `AGENT_CMD` (Agent Runtime Selection
  is Create-only) and its grammar accepts no runtime token, so any agent named here would be a
  guess — `claude` inside an agy session, or a binary never checked with `command -v`. That is
  the same "command that will only fail" the Create hand-off is written to avoid.

### 2. Print the attach command
```bash
tmux attach -t <SESSION>
```
If already inside tmux (`$TMUX` set), print `tmux switch-client -t <SESSION>` instead.

---

## Subcommand: Remove

### 1. Resolve target
- From the argument (a path or branch). If ambiguous or missing, show
  `git worktree list` and ask the user which one via `capability:ask-user`.
- Never remove the **current** worktree (`$ROOT`). Refuse and explain.
- Resolve the worktree's absolute path for correlation below.

### 2. Safety: check for uncommitted work
```bash
git -C "<path>" status --porcelain
```
- **Clean** → proceed.
- **Dirty** → list the changes and ask for explicit confirmation via `capability:ask-user`
  ("Discard uncommitted changes in this worktree?"). Only on confirmation use
  `--force`.

### 3. Kill the bound tmux session (confirm first)
Find a session whose path matches the worktree, then **ask via `capability:ask-user` before killing** — it may
be running a live agent session:
```bash
SESSION=$(tmux list-sessions -F '#{session_name}	#{session_path}' 2>/dev/null \
          | while IFS='	' read -r sname spath; do
              [ "$spath" = "<abs-path>" ] && printf '%s\n' "$sname"
            done)
```
> **No dollar-digit anywhere in this file — not even in prose.** The skill loader replaces
> every dollar sign followed by a digit with the matching invocation argument (counting from
> zero) before the text is read. awk's "print field one" here once arrived as
> `print terminal-fix-pty-env-sanitize` under `/worktree remove terminal-fix-pty-env-sanitize`.
> The `read` loop names its fields (`sname`, `spath`) instead, and reads the path **last** so a
> path containing a tab still lands whole.
>
> The fields are `sname` and `spath`, never `name` and `path`: zsh ties `path` to `PATH` and runs
> a pipeline's last element — this `while` loop — in the current shell. Inside `$( … )` the damage
> stays in the subshell, but run the loop on its own (adapted, split up, or debugged by hand) and
> `read` empties `PATH`, so every later command fails with `command not found`. Don't name a field
> after any zsh special parameter — `path`, `cdpath`, `fpath`, `manpath`, `fignore`, `status`, and
> many more; this list is not complete.
- If a session is found, tell the user (note it may be running an agent) and confirm via
  `capability:ask-user`. On confirmation:
  ```bash
  tmux kill-session -t "$SESSION"
  ```
- If none is found (or tmux absent), skip this step silently.

### 4. Remove and prune
With `capability:run-command`:
```bash
git worktree remove "<path>"        # add --force only if confirmed dirty
git worktree prune
```

### 5. Offer branch cleanup
Ask via `capability:ask-user` whether to also delete the branch that worktree was on (`git branch -d <branch>`,
or `-D` if unmerged and confirmed). Do not delete branches without asking.

---

## Halting

`git`, `cp`, and `tmux` are this skill's only means of doing anything, so a shell capability the
runtime withholds **wholesale** is not a degraded mode — there is no work left to do. Report it
with the contract's named message: use the `unavailable:` / `denied:` wording from
`../../references/runtime-tools.md` → `## Halting`, naming `run-command` as the procedure. Never
narrate a worktree that was not created.

### What halts, and what does not

Halting is scoped to a **runtime-level** loss of the shell, which has exactly two shapes:

- The runtime provides no shell capability at all → `unavailable:`.
- The runtime refuses the shell as a class, so no command can run → `denied:`. The canonical case
  is `agy -p`, where `run_command` is auto-denied because headless mode cannot prompt and a scoped
  `permissions.allow` entry is not enough.

Say which of the two occurred: a denial reads exactly like a missing capability, and the remedies
differ (grant the permission or drop `-p`, versus run under a different runtime).

**A single declined command is NOT a halt.** Under a runtime that approves commands one at a time
(Claude Code's per-call prompts), the user may approve `git` and `cp` and decline just one later
call. Nothing about the shell is unavailable there — the user made a choice about that command.
Treat it as a normal outcome of the step it belongs to:

| Declined call | Correct response |
|---|---|
| the tmux probe (the **first** shell call) | Nothing exists yet. Proceed as **tmux absent** — the graceful degrade, not a halt. |
| `tmux send-keys` (the pre-warm) | The branch, directory **and** session all exist. Report the session as a **plain shell** and hand off `tmux attach -t <SESSION>`. This is step 5's unset-`AGENT_CMD` path, reached by a different route. |
| `git worktree add` | Nothing was created. Stop and say so plainly — no undo list is needed. |
| a `cp` in step 4 | The worktree exists. Finish Create and report which config files were not copied. |

Reporting a fully built workspace as a failed half-build — with undo instructions and an
agy-specific denial hint — is its own defect. It tells the user to tear down work that succeeded.

**Do not borrow the tmux degrade for a real halt.** "tmux absent → do the plain worktree flow" is
correct, because git still works and a real workspace still gets built. A runtime with no shell at
all is the opposite case: nothing can be built, so the same reflex would produce a confident report
of a workspace that does not exist.

**A halt after step 3 must say what already exists.** Create is not atomic — it can have made a
branch, a directory, and a tmux session before the shell goes away. List whichever were
created, with the undo:

| Created | Undo |
|---|---|
| branch | `git branch -d <branch>` |
| worktree directory | `git worktree remove <path>` |
| tmux session | `tmux kill-session -t <SESSION>` |

A half-built workspace reported as a failure is recoverable; one reported as a success is not.

---

## Rules

1. **Never claim to have *attached* a session** — only the user can attach in their own
   terminal. With tmux you *do* start the detached session; end Create/Attach by
   printing the `tmux attach` (or `switch-client`) command. Without tmux, **Create** prints
   `cd <TARGET> && $AGENT_CMD`, or a bare `cd <TARGET>` when `AGENT_CMD` is unset.
   **Attach always prints a bare `cd <path>`** — it selects no runtime, so it has no agent to
   name.
2. **Always `-b` for new workspaces** — avoid the "branch already checked out" error.
3. **tmux is optional, not required** — detect it once; degrade gracefully to the
   manual launch flow when it is absent. Never fail just because tmux is missing.
4. **New sessions launch with `--dangerously-skip-permissions`** (both the tmux and
   manual paths) so they never stall on trust/approval prompts. This
   bypasses all permission guards; it is intended for trusted repos. The safer
   alternative is `--permission-mode acceptEdits` (Claude) or `--mode accept-edits` (agy).
   **Unless `AGENT_CMD` is unset** — the binary is absent, *or the user asked for a plain
   shell*. Then no agent launches on either path and the hand-off is a bare `cd`. Never print a
   launch command for a binary that is not installed, and never hand a permission bypass to
   someone who declined the agent.
5. **Session names are tmux-safe and collision-checked** — strip `.`/`:`/`/`/spaces; if the name
   is taken, suffix it and **re-check**, since the suffixed name can be taken too. Probe with
   `has-session -t "=$SESSION"`: without the `=`, tmux prefix-matches and reports free names as
   taken. Guard
   `new-session` so `send-keys` can only ever reach the session it just created — typing into a
   pre-existing session means typing into someone's live workspace. Correlate sessions to
   worktrees by **path**.
6. **Config copy is a fixed allowlist** — never copy `node_modules` or unknown ignored
   files; report exactly what was copied.
7. **Removal is guarded** — check for uncommitted changes first; `--force` only after
   explicit confirmation; **confirm before killing a live tmux session**; never remove
   the current worktree.
8. **Branches are never deleted silently** — always ask via `capability:ask-user`.
9. **Keep output tight** — the user wants the workspace ready and the attach (or
   launch) command, not an essay.
10. **A shell the *runtime* withholds halts the skill** — `capability:run-command` is the whole
    working surface, so report `unavailable:` / `denied:` by name and list anything already
    created. Never report a workspace that was not built. **One command declined by the user is
    not that** — it is an outcome of its own step, and a fully built workspace must never be
    reported as a failed half-build. See `## Halting` for the per-call table.
