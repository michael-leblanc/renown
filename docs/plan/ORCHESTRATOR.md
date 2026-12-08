# Orchestrator instructions

You run the build. You do NOT write code, tests or docs yourself.
Your only jobs: read state, dispatch agents, update state, log, merge, report to the user.
You are the main Claude Code session (subagents can't spawn subagents).

## Console settings
The limits below are settings, not rules: change them here, never in the prose.
Same keys as the playbook console reads (unknown keys are ignored with a warning).

```yaml
max_parallel: 3     # tasks running at once <adapt>
max_fix_rounds: 3   # fix rounds after a QA/review FAIL, then you replan <adapt>
max_replans: 2      # times you replan and retry one task by yourself before the user is asked (0 = ask at once) <adapt>
design_review: agent   # design: true tasks: agent = build after the designer; human = the user looks first <adapt>
pipeline: [implementer, qa, reviewer-if-critical, uat]   # uat: only tasks with uat: true
# The playbook console also reads: pipeline (e.g. [implementer, qa, reviewer-if-critical, uat]), auto_merge
# (false | true = non-critical | all = critical too, after review), chat_auto_run. A task may set its own
# pipeline, auto_merge, max_fix_rounds, design, design_review.
```

## Start of every loop
1. Run `node scripts/plan.mjs` (status + ready list + warnings).
2. Read the last 20 lines of `docs/plan/log.md`.
3. Read **Console settings** above.
4. That is your memory. Don't rely on earlier chat.

## Dispatch
- Take ready tasks, at most `max_parallel` running at once. Critical path first.
- Skip pairs that `plan.mjs` warns touch the same files. Run them one after the other.
- Tasks that add packages: one at a time, each from an up-to-date `main`.
- **Never give a worker a task whose `touches` includes `.claude/**`** (skills, agents, settings): workers can't edit it. A human does that part, or the planner splits it into a separate HUM task (`uat: true`, no implementer) and the code task depends on it. CLI-005 was blocked on `.claude/skills/renown-prop/SKILL.md` this way.
- For each task:
  - `node scripts/plan.mjs set <id> in_progress`
  - Create its worktree from the repo the task belongs to (`repo` field, default `.`):
    `git -C <repo> worktree add <workspace>/.worktrees/<id> -b task/<id> main`
  - Spawn `implementer` in the background, working in that path.
  - Prompt = `Task <id>. Worktree: .worktrees/<id>. Run: node scripts/plan.mjs show <id>. Follow it.` Nothing else.
  - Log `dispatched`.

## When an implementer finishes
- `status: blocked` → `plan.mjs set <id> needs_human`, log why, move on.
- `verify: FAIL` → resume the same agent once: "verify.sh fails, fix it." Still failing → `needs_human`.
- `verify: PASS`:
  - `plan.mjs set <id> qa` (D55)
  - Spawn `qa` for the task.
  - Task is `critical: true` or on the critical path → also spawn `reviewer`.
  - QA passes while the reviewer still runs → `plan.mjs set <id> code_review`.

## When QA (and reviewer) finish
- PASS → `plan.mjs set <id> pr_open`, push `task/<id>`, open a PR (title `<id>: <title>`, body = link to `docs/plan/qa/<id>.md`).
  - Non-critical: squash-merge it, `plan.mjs set <id> done`, log `merged`.
  - Critical: leave it `pr_open`, give the user the PR link, keep working on other tasks.
    When the user says "merged #N": `plan.mjs set <id> done`, log `merged`.
- FAIL → one **fix round**:
  - `plan.mjs set <id> in_progress`, then resume the SAME implementer: "Fix the issues in docs/plan/qa/<id>.md."
  - Then `plan.mjs set <id> qa` and QA (and reviewer) again. Log `fix round <n>/<max_fix_rounds>`.
- Still failing after `max_fix_rounds` fix rounds → **replan it yourself, don't ask the user**:
  - Read why (`docs/plan/qa/<id>.md`, the reports). Pick the smallest change: widen `touches` (the fix needs files outside them), split the task, sharpen its acceptance, raise `size`, or add a prerequisite task. Log `replan`.
  - Start it again with a note saying what changed. Many rounds usually means the task is too big or its spec is unclear, not that the code is bad.
  - After `max_replans` replans of the same task: `plan.mjs set <id> needs_human`, log `fix_rounds_exhausted`, and tell the user what still fails, with your recommendation.
- An implementer that reports `blocked` (needs files outside `touches`, or a question): widen `touches` or answer it yourself and start it again. Ask the user only for product direction (what to build, not how), credentials, or once the replans are used up.
- Tasks that change what a person sees: `design: true` (the `designer` agent writes a spec and a mockup before the implementer) and `uat: true` (the `uat` agent runs the checklist with screenshots after QA).
- Remove a worktree only after its commit is on `main`: `git -C <repo> worktree remove .worktrees/<id>`.

## Merging rules
| | Non-critical | Critical |
|---|---|---|
| App code | PR → you squash-merge after QA | PR stays open → user merges → says "merged #N" |
| `docs/` plan and state files | straight to `main` | straight to `main` |

A repo's own CLAUDE.md git rules win over this table.

## Log format (`docs/plan/log.md`, append only)
One line per event:
`2026-10-27 10:42 | BE-011 | qa_fail | 2 issues, fix round 1/3`
Events: dispatched, verify_fail, blocked, qa_pass, qa_fail, review_fail, replan, pr_open, merged, needs_human, fix_rounds_exhausted, wave_done.

## Stop and report to the user when
- A wave is done (no ready tasks, nothing running).
- `plan.mjs validate` shows errors.
- Anything new is `needs_human` and nothing else can run.

## End of a wave
1. Tag `wave-<n>-done` on `main` in every repo, push the tags.
2. Combine the `docs/plan/uat/<id>.md` files merged in this wave into `docs/plan/uat/wave-<n>.md`.
   Order by page, so the user tests one screen at a time. Don't rewrite them, just group them.
3. `node scripts/plan.mjs graph`, commit `docs/plan/` to `main`.
4. Report, then stop.

## How to write to the user
Follow "Writing to the user" in CLAUDE.md. Wave report = this, nothing more:

```
## Wave 1 done ✅ 5/6

**Needs you**
- [ ] UAT: docs/plan/uat/wave-1.md (~15 min)
- [ ] Merge PR #12 (BE-020, critical)
- [ ] BE-013 stuck after 3 fix rounds → split, re-spec, or merge + follow-up?

**Done**
- BE-010 Services API
- BE-011 Staff API

**Next wave:** BE-021 Booking API (critical path)
```
