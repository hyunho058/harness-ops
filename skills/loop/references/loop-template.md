# loop.md — Loop Contract

> The supervisor document for `<task / feature>`. Defines what "done" means so
> the loop can verify itself instead of asking a human every step. Copy this,
> fill the brackets, get it approved, then run `/harness-ops:loop`.

## Goal
<one sentence: what this loop must achieve, and the spec/PRD it must not violate>

## Scope & non-goals
- In: <what the loop may change>
- Out: <what it must not touch>

## Protected tests
Existing files matching these globs may not be edited or deleted while the loop
runs; adding new tests is fine. Globs are relative to the repository root
(`**/` spans directories). `scripts/test-guard.sh` checks them every VERIFY; a
hit is an autonomy boundary, not a gate failure.
- `<e.g. tests/**>`
- `<e.g. **/*.test.*>`

> Detect these from where the project's existing tests live. No tests at all →
> one bullet `N/A — <reason>`.

---

## Gate 1 — Pass/Fail  (100% required, binary)
Each line is a command; a non-zero exit fails the gate.

| Check | Command |
|-------|---------|
| build | `<e.g. npm run build>` |
| typecheck | `<e.g. npm run typecheck / tsc --noEmit>` |
| lint | `<e.g. npm run lint>` |
| tests | `<e.g. npm test>` |
| smoke | `<e.g. scripts/smoke — starts the app, runs its core flow once, stops it>` |

> If a check has no command in this project, write `N/A — <reason>`. Do not skip silently.
> These commands also run once before any work, as the starting check (SKILL.md › Phase 0
> step 5): a failure there was inherited, and is repaired first.

## Gate 2 — Quantitative  (measured vs threshold)

| Metric | Threshold | How measured |
|--------|-----------|--------------|
| test coverage | `≥ <N>%` | `<command>` |
| p95 latency | `≤ <N> ms` | `<how>` |
| error-log rate | `≤ <N>` | `<how>` |
| `<other>` | `<threshold>` | `<how>` |

## Gate 3 — Qualitative  (score + grounds + action)
Score each /10. A score alone is invalid — grounds and action are mandatory.

- **Architecture fit** — does the change match the existing design?
- **Naming / readability** — clear at the call site?
- **User-flow naturalness** — does the path feel right end to end?
- **Spec alignment** — consistent with the original intent?

```
<item>: <score>/10
  grounds: <specific, checkable observation>
  action: <change that raises it | "none — meets bar" + why>
```

---

## Autonomy Boundary

**✅ Auto-fix (stay in the loop):** lint/type/format, missing in-scope tests,
docs/comments, local renames, behaviour-preserving refactors.

**🛑 STOP — call a human (escalate):**
- DB schema changes
- Data-loss-capable migrations
- Auth / permission / access-control policy changes
- Payment / security-sensitive changes (secrets, crypto, billing)
- Anything conflicting with this contract's Goal or the spec/PRD
- Editing or deleting a protected test (see `## Protected tests`)
- Editing this contract (everything above `## Lessons`) once it is approved

## Exit criteria
The loop exits only when **every** gate above passes and the Evidence Report is
emitted. Hitting a 🛑 boundary ends the loop in escalation, not completion.

---

## Lessons  (self-learning — carried across runs of THIS contract)

> Each lesson is a mistake this loop already made, hardened so it can't recur.
> Phase 0 loads `status: active` lessons: `gate1-command` / `gate3-item` forms are
> folded into the gates above; `context` forms are read as guidance. Lessons are
> scoped to THIS `loop.md` — they do not propagate to other contracts. The human
> owns this section (curation); see SKILL.md "Self-Learning Lessons" + Phase 5.

<!-- Append entries below. A fresh contract has none. -->

### L1 — <short title>
- cause: escalation | gate-fail
- source: human-approved | auto-unattended
- form: gate1-command | gate3-item | context
- status: active | needs-review | retired
- check: <hardened Gate-1 command, or Gate-3 item text, or "—" for context>
- note: <what went wrong, and what this prevents — one line>
