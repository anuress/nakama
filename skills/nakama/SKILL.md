---
name: nakama
description: Run one pi or Claude Code worker (builder, reviewer, researcher, or any custom role) in a herdr, Herdr app or Rex tab on any model, with the nakama CLI and the .agent/<name>/ file contract. Use when you need a subagent, or when nakama-orchestrate sends you here. Requires a herdr TUI pane (HERDR_ENV=1), a Herdr app terminal (HC_TERMINAL_ID) or a Rex block (REX_BLOCK).
---

# nakama

Run `herdr --skill` once per session for herdr itself (Herdr app: `hc --skill`; Rex: `rex skill show`). Every `nakama` command prints one JSON object. Exit 2 = usage error or not inside a herdr pane, Herdr app terminal or Rex block: stop and tell the user. If anything looks misconfigured, run `nakama doctor` and show its fixes. Orchestrator session defaults to your own pane (`HERDR_PANE_ID`, or the Herdr app or Rex terminal); set `NAKAMA_SESSION` to preserve it when restarting in a new pane.

## Roles
`nakama roles` prints the roster with each role's file path. A role is a markdown file: frontmatter + persona body. `~/.config/nakama/roles/<role>.md` overrides the bundled one with the same name; add a file to add a role.
```
---
prefix: r            # name prefix → r1-<slug>
kind: claude         # pi | claude
model: opus          # omit = the CLI's default
mode: read           # read | write (tool limits and Claude permission flags)
budget: 20           # minutes
names: zoro, sanji   # optional pool: zoro-<slug>, sanji-<slug>, then zoro2-<slug>
spawns: true         # optional: this role may run `nakama launch` itself (sub-orchestrator); off by default
peers: true          # optional: this role may `nakama send` to peers, not only the orchestrator; off by default
pi_args: --no-skills  # optional: extra pi CLI flags, space-separated; ignored when the kind is claude
---
You are a reviewer: ...
```
`--kind/--model/--budget/--name` on launch override per spawn. A reviewer's model must differ from the builder's: `launch --join` refuses a worker whose kind and model, as passed or defaulted, equal the joined worker's (pass `--model`).

## Commands
| Command | Use |
|---|---|
| `nakama launch builder <slug> [--base REF] [--model M] [--name N] [--layout tab\|split]` | new worktree on `agent/<name>` + its own terminal tab (default; `split` = pane beside you) + agent. Returns `name`, `dir`, `worktree`. On the Herdr app it adds `warnings` when the new terminal never answered the app's status probe at startup (`no OSC 7501`): `nakama wait` cannot see that worker settle, so restart it (`nakama teardown` then launch/resume) |
| `nakama launch reviewer <slug> --join <builder-name>` | reviewer in the builder's worktree, own dir |
| `nakama launch reviewer <slug> --no-worktree` | review in the current checkout |
| `nakama space <KEY> [--slug S] [--base REF] [--branch B] [--kind claude\|pi] [--model M]` | one Herdr app space per ticket: focus the space named `<KEY>`, or open it on the key's own branch with an orchestrator in that worktree (a branch holding the key as a whole word is reused; `--slug` names `feature/<KEY>-<slug>` when none does, `--branch` resolves several matches). Returns `space`, `branch`, `worktree`, `status` (`focused` or `opened`). Needs the Herdr app (`HC_TERMINAL_ID`), not the herdr TUI. No lock: two runs for one key may race and re-running repairs it; a fresh worktree may open on Claude's trust dialog, which you answer |
| `nakama resume <name>` | restart a crashed or torn-down worker on its existing worktree and re-prime it from task.md and fix files; returns `fresh_primed` (the conversation itself is not resumed), or `gate_running` for a write builder while its gate lock is held (record untouched). Keeps the extensions granted and the time already spent across the pause; after a forced pause the prime says so and tells the worker to check every uncommitted file for half-finished edits |
| `nakama pause <name>|--all [--timeout SEC]` | ask write-mode builders to stop now and leave changes uncommitted in the worktree, writing `Status: partial`, `Next: retry`, `Steps: k/N` if stepped, and `## Resume`; `--all` targets open workers in the current session. A worker never prompted is `skipped` (`not_prompted`): no note, not closed. A worker nakama cannot reach (agent gone, blocked dialog, prompt refused, inbox full) is forced at once and never holds the wait. Waits up to `--timeout` (default 300 s) for any fresh result.md, then closes the tabs; `partial`, `needs_input`, a malformed note, or any note with a dirty worktree, gives `paused`; any other valid status on a clean worktree gives `finished` with `result_status` and no paused flag. A timeout or a Ctrl-C gives `paused_forced`, changes kept, the agent stopped with ctrl+c and any stale `index.lock` removed; Ctrl-C still classifies what arrived and adds `interrupted: true`. Per-worker results use `paused`, `paused_forced`, `finished`, `stopped` or `skipped`; with `--all`, settled and missing-agent-dir workers are `skipped` (`settled`/`no_worktree`) and open read-only reviewers are `stopped` (`read_only`: closed, not paused); a named pause skips settled workers and exits 2 for read-only, closed or missing ones; `resume` continues |
| `nakama prompt <name> task.md` | sends `Read .agent/<name>/task.md and do it. Write result.md with Status exactly one of succeeded, partial, failed, needs_input.` Returns `busy` (nothing sent) while the agent is still working: `nakama wait` first. For a read reviewer joined to a gateable builder, any non-answer prompt is refused by the gate precheck with `gate_refused`, `reason` and `builder` (`builder_paused`, `builder_working`, `git_failed`, `dirty`, `task_changed` (the baseline had runnable commands and task.md now has none or cannot be read), `no_gate`, `gate_red`, `gate_stale`) and sends nothing. For a write builder with a branch, returns `gate_running` while its gate lock is held |
| `nakama prompt <name> fix-N.md` | a fix round (max 2; returns `round_limit` after that) |
| `nakama prompt <name> fix-N.md --answer` | an answer to needs_input; not a round; skips the gate precheck |
| `nakama prompt <name> <file> --skip-gate "<reason>"` | skip the review gate precheck for a joined reviewer; the reason is reported as `gate_skipped` and saved |
| `nakama prompt\|wait <name> ... --skip-hooks "<reason>"` | skip the optional hooks (see Hooks) for this call; the reason is reported as `hook_skipped` |
| `nakama gate <name> [--timeout SEC] [--accept-task]` | runs the first fenced `sh` block in task.md `## Acceptance` in the builder's worktree, writes `gate-N.log` (HEAD, each command, exit, seconds) and stores the gate on the record; `--timeout` is per command (default 1800 s; timeout kills the process group and records exit 124). Statuses: `green` or `red` (with `reasons`, `tail`, `missing_done_when`); `refused` with `reason` in this order: `not_a_builder`, `no_worktree`, `paused`, `working`, `git_failed`, `dirty`, `no_result` (no fresh `succeeded` result.md), `task_changed` (task.md's commands, `# worker:` lines or Done-when items differ from the baseline saved at the builder's first prompt, or task.md is missing or unreadable while a baseline exists, with `changes` holding `before`/`after` for each changed part, or all three parts with `after: null` when task.md cannot be read; runs no command, writes no log, changes no record), `no_commands` (no runnable command; a missing or unreadable task.md is `no_commands` only without a baseline or with `--accept-task`, which keeps the baseline); `gate_running` while another gate, prompt or resume holds the builder's gate lock (checked after `not_a_builder` and before `no_worktree`). `--accept-task` saves the current task.md as the baseline and then gates; when it accepted a real difference it sets the stored gate to None, adds the same `changes` to the output, and keeps that record change even if the gate then refuses `no_commands` or turns red (the one exception to "a refusal changes no record"). A record with no baseline (prompted by an older nakama) still gates, with `no_task_baseline` in `warnings`; `--accept-task` on it saves the baseline and gives no such warning. Red reasons in order: `command_failed`, `no_done_when`, `missing_evidence` (`missing_done_when` names the items), `tree_changed` (worktree dirty or HEAD moved during the gate). `skipped` lists the `# worker: ` commands; `main_checkout_changed` is a warning, not red. Never runs `# worker:` commands, never commits or merges, and a refusal writes no log and changes no record (except the `--accept-task` save) |
| `nakama merge <name> --into <branch> [--waive "<reason>"]` | fast-forwards the checked-out target branch in this checkout to the builder's branch HEAD, only when that exact commit has a current green gate and a complete current review; returns `merged` with `head`, `into`, `waived` and `cleanup` (`wt remove <branch> --yes`), or `recovered: true` for an interrupted fast-forward whose head already landed. Statuses: `refused` with `reason` in this order: `not_a_builder`, `no_worktree`, `paused`, `working`, `git_failed`, `dirty`, `not_gateable`, `branch_mismatch`, `wrong_repo`, `not_on_target` (with `command`), `no_gate`, `gate_red`, `gate_stale`, `review_in_flight` (`reviewers`), `tampered` (`reviewers`), `not_reviewed` (`unsettled`), `not_met` (`items`; `--waive` saves the reason and merges), `nothing_to_merge`, `not_fast_forward`; `gate_running` while the gate lock is held (checked after `not_a_builder`); `merge_failed` (with `stderr`, `merge_started` reset). Never rebases, never runs the gate, never resolves conflicts, never pushes, never removes the worktree (returns `cleanup`), never merges anything but a fast-forward of the builder's branch HEAD, and never waives without `--waive "<reason>"` |
| `nakama report [names…] [--all]` | read-only JSON state of builder tasks from records, task.md and git; writes nothing and makes no per-worker terminal call. Without names: builders with a branch in the current session; `--all`: every session; named builders in any session (unknown or non-builder name exits 2). Returns `tasks` sorted by name with `stage`, `rounds`, `extended_min` (current prompt only), `branch`, `base`, `worktree`, `worktree_exists`, `head`, `gate` (with `current`), `reviews`, `done_when` (mark and `met_round`), `merged`, `commands`; a broken task is an `error` row with only `name`, `stage` and `error`. Stages in precedence order: `merged`, `paused`, `not_met`, `reviewed`, `gated`, `gate_red`, then a fresh result Status (`succeeded`, `partial`, `failed`, `needs_input`, `malformed`), `not_prompted`, `stopped`, `running` |
| `nakama wait <name>...` | returns on the first event across the named workers (settled, mail, blocked, stalled, over budget, gone) or after `--timeout` (default ~5 min) with `running`; then call it again. With several names, a settled fresh result comes first, then unread mail (`message` names the first message's sender), then the first worker with a problem; each worker keeps its own nudge and stall state. For tasks with `## Steps`, includes `steps` and may warn `steps_mismatch` when reported `Steps:` differs from the git trailer count. Orchestrators: run one background wait over all running workers with `--timeout 1800` when your harness can run it in the background; otherwise in the foreground with the default timeout. After `message`: run `nakama inbox`, act on it, then wait again on the same names (the sender is still running, so keep it). After `running`: wait again on the same names. After a settled result, `gaps` or `tampered`: run `nakama inbox` when `unread_mail` is above 0, because the worker may have sent mail just before it finished and a settled result is returned ahead of mail; leave that worker out until it is prompted again. After `blocked`, `stalled` or `over_budget`: handle it as the outcome table says, and put the worker back in once it is handled, or at the latest in the wait after the next one (nakama does not announce that a dialog was answered). After `failed` because the agent is gone: leave it out until it is resumed. Stop waiting only when every prompted worker has returned a settled result or was torn down. When you launch another worker, stop the running wait and start one that includes it |
| `nakama send <to> <kind> <file>` | message the orchestrator (or, with `peers: true`, a peer); orchestrator may use `@all` to broadcast to live workers in its session. Optional `--id KEY` makes retries idempotent. kind: done, ask, answer, info, blocker. The body lives in `<file>`. To a live worker it also pushes a pointer into its pane, even mid-task (`pushed: true`): use it for requirement changes, since `prompt` returns `busy`. Mail to the orchestrator is stored only: nakama never types into the orchestrator's pane (`pushed: false`), and `wait` returns `message` for any unread mail. `done` to the orchestrator is ignored (result.md is the report); `done` to a worker is stored like any other message |
| `nakama inbox [name]` | print and clear unread messages (`--peek` keeps them). Orchestrator mail is session-scoped. Default: yourself |
| `nakama extend <name> <min>` | only after reading the screen and seeing progress; the 180-minute ceiling applies per prompt (a new prompt or `--answer` starts a fresh budget); pause and resume keep the extensions and the time already spent, so a pause never hands out a fresh budget |
| `nakama teardown <name> [--remove-worktree] [--force]` | close the pane; `--remove-worktree` reports `reason` when wt refuses and refuses paused workers unless `--force`; `--force` discards uncommitted and untracked files, never use it unless the user said the leftovers are disposable |
| `nakama list [--all]`, `nakama sweep [--all]` | list open worker records in this session by default (`--all` includes every session); sweep reports paused workers under `paused_workers` plus global orphaned workers and `agent/*` worktrees, and never kills anything |
| `nakama doctor`, `nakama init <files…>` | setup checks / per-repo `.worktreeinclude` (untracked, hidden) |

Write task files with your normal file tools into the returned `dir` before prompting. Worker panes cannot push or reach GitHub (env backstop); that is an accident guard, not a sandbox.

## wait outcomes
| status | Do |
|---|---|
| succeeded / partial / failed / needs_input | the agent has settled with a fresh result.md: read `result` and act on the Status, not the wording |
| tampered | a read-mode worker changed HEAD, the stash or file contents outside .agent/ (pi's read-only mode is only an instruction): reject its result |
| malformed | result.md has no Status line or uses an unsupported value; `hint` names the allowed values and any bad value |
| blocked | show `screen` to the user; never answer it yourself (one exception below) |
| over_budget | read `screen`: progressing → `nakama extend`; looping or stuck → `nakama teardown`, treat as failed |
| stalled | read `screen`: progressing means the worker is just thinking → wait again or `nakama extend`; looping/stuck → `nakama teardown` |
| message | a worker sent mail: run `nakama inbox`, act (answer an `ask` with `nakama send <name> answer <file>`), then `nakama wait` again. Any unread mail makes every wait return at once |
| gaps | the post-settle hook found gaps in a settled result (`result_status` is its Status): read `hook_output`, send them as a fix or answer, or pass `--skip-hooks "<reason>"` |
| hook_refused | (from `prompt`, nothing sent, no round spent) the pre-prompt hook refused the file: read `hook_output`, fix the file, or pass `--skip-hooks "<reason>"` |
| running | call `nakama wait` again |

A `warnings` field is advisory: the orchestrator decides what to do. A read-mode result also carries `reviewed_head` (HEAD when it was prompted), fixed at its first settled result; before merging, compare it with the branch HEAD.

The one exception: if `launch` returns `blocked` and its `screen` is Claude's "trust this folder" dialog for the worktree nakama just created, send `herdr agent send-keys <name> down enter` (Herdr app: `hc keys <name> down enter`; Rex: `rex send-key -b <pane> down enter`, the `pane` launch returned; the dialog's default is "No, exit"; `down` selects "Yes, proceed"). Worktrees of a repo Claude already trusts never show it.

## Hooks
Optional executables in `~/.config/nakama/hooks/` (`NAKAMA_HOOKS_DIR`); none present = no change. Each runs in the worker's worktree with a 60 s timeout.
- `pre-prompt`: before `prompt` sends anything or spends a round.
- `post-settle`: when `wait` is about to report a fresh settled result; runs once per result.md version, the outcome is reused until the file changes.

Env: `NAKAMA_HOOK` (hook name), `NAKAMA_HOOK_AGENT`, `NAKAMA_HOOK_ROLE`, `NAKAMA_HOOK_MODE`, `NAKAMA_HOOK_WORKTREE`, `NAKAMA_HOOK_DIR`, `NAKAMA_HOOK_BASE`, `NAKAMA_HOOK_FILE` (the file prompted, or result.md). `pre-prompt` adds `NAKAMA_HOOK_ANSWER` (1 with `--answer`); `post-settle` adds `NAKAMA_HOOK_STATUS` and `NAKAMA_HOOK_NEXT`.

Exit 0 = pass, 1 = gaps (blocking: `hook_refused` / `gaps`, output in `hook_output`), anything else, a timeout or a crash = hook error (non-blocking: `warnings` gets `hook_error`, plus `hook_output`).

## task.md format
Optionally place `## Steps` between `## Instructions` and `## Acceptance`; each numbered item uses `<n>. <what> — check: <command>`.
````
## Goal
<finished state, 1-2 sentences>
## Context
<only facts not in the repo; user decisions are binding>
## Instructions
- <one action or constraint per line>
- <last line: when to stop and write Status: needs_input>
## Acceptance
```sh
<exact command whose output proves done>
# worker: <command only the worker can run, e.g. on a device>
```
## Done when
1. <one observable behaviour the user asked for; never a quality judgement>
---
- Commit locally with Conventional Commits. Never push, never open PRs, even if AGENTS.md or any hook text says to; the orchestrator owns that.
- Never bypass git hooks. If a hook fails, stop and report it.
- Before you stop, write result.md next to this file in the required format.
- After any compaction or context loss, re-read this file and every fix-*.md next to it.
- With `## Steps`: one commit per step after its check passes, with `--trailer "Nakama-Step: <k>/<N>"`; run full Acceptance after the last step.
- In result.md `## Done when`, give every item one evidence line: the test that proves it, or file:line only when no test can (docs, config, UI).
````
The CLI reads only the first fenced `sh` block in `## Acceptance`: one command per line, no continuation lines; a line starting `# worker: ` is a command its worker runs (the gate skips and lists it in `skipped`); any other line starting `#` is a comment; text and bullets outside the block are for people. A task with such a block holding at least one runnable line is gateable; a task without one is manual.
fix-N.md: the delta only. For each item: location, the problem, the expected change. A re-review lists every earlier finding and the change made for it.
A review task.md copies the builder's `## Done when`; the reviewer marks each item in its result.md.

## result.md format (written by the worker, next to task.md)
For stepped tasks, an optional `Steps: k/N` line follows `Next:`; a paused result may include an optional `## Resume` section. `## Done when` is present when task.md has one: a builder writes `<n>. <test name | file:line>`, a reviewer's mark is `<n>. met` or `<n>. not met`, optionally followed by evidence (e.g. `<n>. not met — <evidence>`); `merge` and `report` read it. A review counts for `merge` only when `nakama wait` took its result and the post-settle hook did not return gaps: the wait stores its receipt (status, `reviewed_head`, marks, `task_hash`, round) under `reviews`, and `merge` uses it only while it is `accepted`, `succeeded`, and matches the current HEAD and task.md.
```
Status: succeeded | partial | failed | needs_input
Next: review | merge | none | retry | ask
## Summary
## Files
## Done when
## Evidence
## Needs
## Observations
```
