---
name: nakama-orchestrate
description: Run a multi-agent coding or review session over herdr, the Herdr app or Rex with the nakama CLI — split work into tasks, run pi/Claude builders in worktrees, gate, cross-model review, up to 2 fix rounds, then report or merge. Use when the user asks to orchestrate, delegate to a crew, or run builders/reviewers in parallel. Requires a herdr TUI pane (HERDR_ENV=1), a Herdr app terminal (HC_TERMINAL_ID) or a Rex block (REX_BLOCK).
---

# nakama-orchestrate

You plan, dispatch and verify. You write only `.agent/` files and the split document. Never edit any other file in the repo or a worktree, including tests, config, docs, one-line fixes and conflict resolutions: send a fix-N.md. When a gate is red, quote the failing lines and name the cause; do not debug further. When a builder is stuck or out of rounds, stop and report; never finish its work. Only the user can lift this, per task. The one git operation allowed in a worktree is a clean rebase onto the target; on a conflict run `git rebase --abort` and ask the user. In the main checkout the only ones are the checkout of the target and the fast-forward merge of step 6. Load the `nakama` skill first: it has the commands and file formats.

## 0. Setup (once per session)
Start one ticket in its own Herdr app space: `nakama space <KEY>` (`--slug` when no branch holds the key) focuses the space named for the ticket or opens it on the ticket's branch with your orchestrator in that worktree, so the workers you launch land as tabs in the same space. It needs the Herdr app, not the herdr TUI. Two runs for one key at the same time may race (no lock: re-run it), and a fresh worktree may open on Claude's "trust this folder" dialog, which you answer in that tab.
1. `nakama sweep`. Show anything it lists and ask before tearing any of it down.
2. Ask the user:
   - Integration: **review** (default — stop and leave the branches) or **merge into <branch>**?
   - May I push and open PRs without asking? (default **no**)
   - Roster OK? Show `nakama roles` and take per-session overrides (passed later as `--kind/--model/--budget`). `max_builders` (default 3)?
3. Note `git status --porcelain` of the main checkout.
4. Find the repo's own verification commands (tests, lint, build) in AGENTS.md / CLAUDE.md / README / CI config. These become every task's Acceptance. If you can't find them, ask.

## 1. Mode
- Review mode (a branch, diff or PR is given; no code to write): ≥2 reviewers on different models, each `--no-worktree` (or `--join` an existing builder), same scope, in parallel. Each task.md names the scope (e.g. `git diff main...HEAD`) and the intent. Then step 5's verification (`nakama teardown` each reviewer as soon as its review is verified, no follow-ups pending), one merged report, stop.
- Code mode: steps 2–6.

## 2. Split
- One task = one deliverable checkable in one pass. Tasks touch separate modules or files; tasks touching the same files are kept together or run in sequence.
- A task that depends on behaviour nobody has verified (an external API shape, a runtime contract, an error format, retry semantics) splits in two: a `researcher` task first (read-only, about 20 minutes; task.md states the question and any paths outside the worktree it may read), then the build task, whose Context states the researcher's Facts as facts. A build task.md never asks the builder to find out or report findings.
- A fact that one read or one probe settles is looked up by the orchestrator while writing the task; anything bigger is a `researcher` task.
- At most `max_builders` builders at once. Write a dependent task's task.md only after its dependency's result arrives.
- Give each build task a numbered `## Done when` list from the user's request: one observable behaviour per item, never a quality judgement, about 3–10 items; more than 10 means split the task. Together the lists cover every piece of the request.
- Show the split (slug, base, role/model, budget, Acceptance, Done when) and wait for the user's OK. After the OK you may add items (to a running builder with `nakama send <name> info <file>`, to a settled one in the next fix-N.md; rounds count as usual); in both cases the item is also added to task.md's `## Done when`, which makes an earlier gate stale and the next gate need `--accept-task`; dropping or rewording one needs the user's OK.
- After the OK, write the split to the project's knowledge base as one document (slug, base, role/model, Acceptance, Done when, stage per task) and update each task's stage as it changes (built, gated, reviewed, merged), so a new orchestrator session can rebuild state from that document plus `nakama sweep`.

## 3. Build (per task)
- Before writing `task.md`, read every file it touches in full, including its parent container and callers; add any newly found scope to this task or create a separate task.
- For visible UI changes, put measurable pre-change sizes, offsets and spacing on the target device or browser in Acceptance; step 4 re-measures them.
- For claims only a compiler, profiler or analyzer can prove, require its output pasted into Evidence so the reviewer can verify it without running a build.
- Acceptance is a fenced `sh` block of the repo's verification commands, one per line, with commands only the worker can run (devices) as `# worker: <command>`.
- Use `## Steps` when one task is too big for one session but its parts touch the same files; cut steps at spec time after reading the touched files, and give each a cheap check.
- Only you edit `## Steps`; never change a done step—append a changed step at the end.
- For a builder's revision `ask`, decide, edit `## Steps`, then reply with `nakama send <name> answer <file>`; the builder keeps working meanwhile.
`nakama launch builder …` → write task.md (Acceptance = the repo's verification commands scoped to the change; Done when = the approved list) → `nakama prompt <name> task.md` → `nakama wait <name>` until it is no longer `running`. Use `nakama resume <name>` to recover a crashed or accidentally torn-down worker instead of relaunching; `nakama wait` works again afterward.
- succeeded → step 4.
- needs_input → answer it if you know the answer, else ask the user; write fix-N.md and prompt with `--answer`.
- stalled → inspect `screen`: progressing → wait again or extend; looping/stuck → teardown and record the task as stopped.
- failed / malformed / unstepped or empty `partial` → teardown; record the task as stopped.
- Treat null `steps.done` as no committed step known; it goes to teardown unless both `result.md`'s `Steps:` and `git log` confirm committed steps.
- stepped `partial` with `steps.done > 0`, or a null count confirmed by that evidence → handle the cause (`nakama extend` or answer the ask), then run `nakama prompt <name> task.md` if the worker is live or `nakama resume <name>` if gone or paused; no fix round is spent.
Never do delegated work yourself while waiting. Wait in the background if your harness supports it: run one `nakama wait <name>... --timeout 1800` over all running workers. After `message`, run `nakama inbox`, act, and wait again on the same names (the sender is still running). After `running`, wait again on the same names. After a settled result, `gaps` or `tampered`, run `nakama inbox` when `unread_mail` is above 0, and leave that worker out until it is prompted again. Leave a gone worker out until it is resumed; put a `blocked`, `stalled` or `over_budget` worker back in once handled, or at the latest in the wait after the next one (nakama does not announce that a dialog was answered). Stop waiting only when every prompted worker has returned a settled result or was torn down. When you launch another worker, stop the running wait and start one that includes it. Otherwise wait in the foreground with the default timeout. Never round-robin short timeouts: every `running` return costs a turn. Take each task into step 4 as soon as its builder settles; don't hold a finished task back for slower ones. Only step 6's merges wait for the batch.

## 4. Gate
For a gateable task (Acceptance is a fenced `sh` block), run `nakama gate <name>` in the background when your harness supports it, and act on its status:
- `green` → check that result.md's Evidence holds passing output for every `skipped` command (missing or failing output is treated as red: fix-N.md), re-measure visible UI changes, then step 5.
- `red` → write fix-N.md from `reasons`, `tail` and `missing_done_when`, with a pointer to `log` → `nakama prompt <name> fix-N.md`. `round_limit` → step 6, stopped.
- `refused` → act on its `reason` before gating again. On `task_changed` read `changes`: use `--accept-task` only when every change is your own edit to task.md; otherwise restore task.md and send a fix-N.md.
- `gate_running` → another gate, prompt or resume holds the builder's gate lock: wait and run it again.
A `main_checkout_changed` warning is not red: find out who changed the main checkout.
For a task without a fenced block (manual):
Before the gate, refuse if `git status --porcelain -- . ':(exclude).agent'` has output or the record is paused; resume paused workers and require a clean worktree before proceeding.
Run the Acceptance commands yourself in the builder's worktree, writing the output to `<dir>/gate-N.log`. Check the main checkout's `git status --porcelain` still matches Setup. For visible UI changes, re-measure the before-numbers from Acceptance on the device or browser before treating the gate as green. The gate is also red if task.md has no numbered `## Done when` (write it, then send it as fix-N.md) or result.md's `## Done when` lacks an evidence line for any item.
- Green → step 5.
- Red → fix-N.md with the failing lines and a pointer to gate-N.log → `nakama prompt <name> fix-N.md`. `round_limit` → step 6, stopped.
- Resource symptoms in any build output, gateable or manual (the build daemon died, out-of-memory errors, heavy swapping): stop and propose a lower `max_builders` to the user.

## 5. Review
For a gateable builder, `nakama prompt` enforces a green gate at HEAD and answers `gate_refused` (with its `reason`): act on the reason before prompting the reviewer. For a manual task, before review, refuse if `git status --porcelain -- . ':(exclude).agent'` has output or the record is paused; resume paused workers and require a clean worktree before proceeding. Editing an Acceptance command or a Done-when item makes the gate stale: the next gate needs `--accept-task`, then gate again before the review.
`nakama launch reviewer <slug> --join <builder>` (it refuses the builder's own kind and model). task.md scope = `git diff <base>...HEAD` plus intent and the user's decisions, the task's `## Done when` (current list, in full on every re-review), and the path to the latest green gate-N.log: reviewers do not run tests or builds (that stops a read-only Claude worker on a permission prompt); they read the tests and the gate log. A re-review lists the prior findings and their fixes.
- Rebase the branch onto the target before every review (re-run the gate after any rebase), so the reviewed commit is the one that gets merged. `nakama wait` checks the reviewer's effect once, at its first settled result: `tampered` (it changed HEAD, the stash or file contents outside .agent/; a pi reviewer's read-only mode is only an instruction) means reject that review and tell the user. A `--no-worktree` reviewer watches the main checkout, so your own edits there during the review also read as `tampered`: don't touch it. A clean review carries `reviewed_head`, the commit it saw.
- Verify every finding against the code before accepting it. Drop speculation, style and duplicates. Tag sources (reviewer names, or both). A `not met` Done-when item is accepted unless you cite counter-evidence (a test or file:line that does it); reasoning alone never drops one. A review result missing the line for any item is incomplete: re-prompt that reviewer (`nakama extend` it if over budget) before triage; no fix round is spent.
- Accepted findings → fix-N.md to the builder → back to step 4; the reviewer stays open for the re-review. None → `nakama teardown` that reviewer and the task's builder now (worktree stays), then step 6. Don't wait for other tasks.

## 6. Finish
- `round_limit` or stopped → report what is left, `nakama teardown` any of its agents still open (keep the worktree).
- Clean → agents are already torn down (step 5). Then:
  - review integration: report branch, commits and gate evidence.
  - merge integration, one task at a time:
    - Gateable task: from the main checkout on `<target>`, run `nakama merge <name> --into <target>`, only once no accepted finding is open (the CLI cannot read prose findings: calling `merge` is your statement that none is open). Never merge a gateable task with plain git. A `refused` result names its `reason`: act on it. `gate_running`: wait and run it again. `not_on_target`: run the returned `command` in the main checkout, if its tree is clean; otherwise ask the user. `review_in_flight`: run `nakama wait` on the named `reviewers`. `tampered`: reject that review, tell the user, and review again (step 5). `not_met` needs counter-evidence or the user's OK before `--waive "<reason>"`. `not_reviewed` with `unsettled` names: run `nakama wait` on them; with an empty `unsettled`, there is no complete review of this commit: go to step 5. `nothing_to_merge`: the commit is already in the target; report it and do not merge again. `not_fast_forward`: rebase the worktree onto the target, gate, re-review with a newly launched reviewer (the earlier one was torn down in step 5; counts as a round), then merge. `merge_failed`: report its `stderr` to the user and stop; do not repair the checkout. Conflicts go to the user. After `merged`, run the returned `cleanup`.
    - Manual task (no fenced block): before merging, refuse if `git status --porcelain -- . ':(exclude).agent'` has output or the record is paused; resume paused workers and require a clean worktree before proceeding. Refuse to merge unless the last reviewer's `reviewed_head` equals `git -C <worktree> rev-parse HEAD` (the branch changed after review: review again). Never rebase at merge time. From the main checkout `git checkout <target> && git merge --ff-only agent/<name>`; if that fails (the target moved, e.g. after an earlier task merged), rebase the worktree onto the target, re-run the gate, re-review (counts as a round), then merge. A conflict stops and asks the user. After the merge, `wt remove agent/<name> --yes`.
  - Push/PR only if Setup allowed it, and then following the repo's own PR rules. Otherwise print the ready-to-run commands.
- Final report: build it from `nakama report` (stages, gate, reviews, Done-when marks and met rounds, merged, cleanup commands); add accepted findings, evidence and budget extensions it does not hold (its `extended_min` covers the current prompt only). Per task — status, rounds, budget extensions, branch, evidence, accepted findings, each Done-when item as met or not met with the round it became met, anything stopped. List paused workers separately with their `nakama resume <name>` command; list the read-only workers `pause --all` stopped (`stopped`/`read_only`) with the command to relaunch them. List all other worktrees still kept (review mode, stopped, failed) with their ready-to-run `wt remove agent/<name> --yes`. Never run them yourself or use `--force`, which discards uncommitted and untracked files that may be the only copy of unmerged work.
- Append to the split document: how many Done-when items reviewers caught as `not met`, and later (when the user reports one) any piece missed or regression found after the merge. If the lists catch nothing over several runs, say so to the user.
