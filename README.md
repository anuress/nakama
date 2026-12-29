# nakama (仲間)

Coding agents work well alone and badly in groups. Hand one a big task and it
loses the thread; run three side by side and they trample each other's files.
nakama is a small way to run a *crew*: you split the work, each worker gets its
own git worktree and its own terminal tab, and a different model reviews what they build before anything merges.

It is deliberately thin: a few skills and one CLI. No daemon, no MCP server, no
framework to learn. Workers and orchestrator talk through plain files and the
terminal's own prompt and status commands, so you can watch every agent in its
tab and step in whenever you like. nakama runs on three terminals:
[herdr](https://herdr.dev) (the TUI), the Herdr app, and
[Rex](https://www.superlogical.com/rex).

## How a session goes

You tell your agent, inside a herdr TUI pane, a Herdr app terminal or a Rex block, "use nakama-orchestrate to …". The
orchestrator proposes a split and waits for your OK. For each task it launches
a worker in a fresh [worktrunk](https://worktrunk.dev) worktree and writes a
`task.md` describing the goal, the constraints and the exact commands that
prove it's done.

The worker does the job, commits locally, and writes a `result.md` with a
`Status:` line and its evidence. The orchestrator is waiting on that file. When
it appears, the orchestrator runs `nakama gate`, which runs the fenced
Acceptance block from `task.md` in the worker's worktree and records a green or
red gate. It then launches a reviewer on a different model; `nakama prompt`
refuses to start a reviewer for a gateable builder without a current green
gate. Findings go back to the builder as a `fix-N.md`, for at most two rounds.
Then the work is merged with `nakama merge` or reported, and each worker's pane
is torn down. Worktrees are kept until you remove them.

`nakama gate` runs the commands in the fenced `sh` block of a task's
`## Acceptance` in the builder's worktree and records green or red; `nakama
merge` fast-forwards the target branch to that exact gated and reviewed commit
and returns a cleanup command. `nakama report` prints each builder's stage,
gate, reviews, Done-when marks and merge state as JSON. `merge` never rebases,
runs the gate or removes the worktree, and never merges a red or stale gate, a
missing review, or a `not met` item without `--waive`.

Nothing here assumes the workers are special. A worker is any coding agent CLI
the terminal can run and read the state of, given a persona and a file to read.

### Talking mid-task

Sometimes the plan changes while a worker is busy, or a worker would rather ask
than guess. For that there's a mailbox: `nakama send <to> <kind> <file>` puts a
message in the recipient's inbox, and for a live worker it also nudges its pane,
so the pointer arrives at its next step. A worker's `ask` or `blocker` to the
orchestrator wakes the orchestrator's `nakama wait`. Workers may only message
the orchestrator unless their role opts in with `peers: true`. Orchestrator
inboxes and `nakama send @all` are scoped to the current session, so concurrent
orchestrators do not consume each other's mail or broadcast to each other's
workers. The session defaults to the orchestrator's own pane (`HERDR_PANE_ID`,
or the Herdr app or Rex terminal); set `NAKAMA_SESSION` to keep the same session
when restarting an orchestrator in a new pane.

### Handing a session over

In the herdr TUI, `nakama session start <name> --about "<one line>"` names the
current session so another orchestrator can pick it up later. `nakama session ls`
lists named sessions with their workers, notes and unread mail. From the new
pane, `nakama takeover <name>` rebinds the session there and repoints its
workers, and `nakama brief` prints what it needs to get its bearings. Along the
way, `nakama note "<line>"` appends to the session's handoff notes, and
`nakama digest` condenses the orchestrator's transcript into a markdown file
that an agent of another kind can read. `nakama session rm <name> --yes` removes
a finished session; it never removes worktrees.

## Which agents work today

The orchestration is agent-agnostic; the launch step isn't yet. nakama can
start **pi** and **Claude Code** workers out of the box, because those are the
two CLIs it has launch flags for and whose state each terminal can read (`kind: pi|claude`
in a role). Supporting another CLI is a small, local change: teach `agent_args` in
`bin/nakama` how to start it, and make sure your terminal can detect its state. Roles
choose the CLI and model per task, so mixing them is normal.

## Herdr app terminals (hc)

Inside a Herdr app terminal (`HC_TERMINAL_ID` set, run by herdr-core `hc` 0.1.19 or newer) nakama starts
workers with `hc run` in the caller's GUI space. Limits for now: `--layout split` is refused, named sessions
(`session start`, `takeover`, `session about`) need the herdr TUI, and a GUI worker's tab keeps the default
title. `HERDR_ENV=1` wins when both are set.

## Rex blocks

Inside a [Rex](https://www.superlogical.com/rex) block (`REX_BLOCK` set, `rex` 1.0.0 or newer) nakama starts
each worker in a background tab with `rex window new` (`--layout split` uses `rex split` beside your block).
Agent status comes from the terminal's own program-status record, which pi and Claude Code both report; a
pi Ask User dialog is still reported as `working`, so `nakama wait` spots it on screen and returns `blocked`.
Named sessions (`session start`, `takeover`, `session about`) need the herdr TUI and `nakama space` the Herdr app. `HERDR_ENV=1`
wins over `HC_TERMINAL_ID`, which wins over `REX_BLOCK`.

## Requirements

One terminal: herdr ≥ 0.9.3 (with `herdr integration install` for each agent CLI
you use), the Herdr app with herdr-core `hc` ≥ 0.1.19, or Rex ≥ 1.0.0. The Herdr app
and Rex read agent state themselves and need no integration. Plus worktrunk (`wt`),
git ≥ 2.31, python3 ≥ 3.10, and at least one supported agent CLI. `nakama doctor`
checks the set for the terminal it runs in.

## Install

With Homebrew. The formula lives in this repo, so the tap needs the explicit URL:

```bash
brew tap anuress/nakama https://github.com/anuress/nakama
brew install nakama
brew install herdr     # one terminal: herdr, or --cask herdr-app, or --cask rex-app
$(brew --prefix nakama)/libexec/install.sh --skills-only   # link skills into your agents
brew upgrade nakama                                         # later; skill links follow
```

nakama no longer pulls in herdr as a Homebrew dependency. If an earlier install
brought herdr in and you want to keep it, run `brew tab --installed-on-request herdr`
so `brew autoremove` leaves it alone.

Or from a clone:

```bash
git clone https://github.com/anuress/nakama ~/.local/share/nakama
~/.local/share/nakama/install.sh     # symlinks + nakama doctor
```

Update with `git -C ~/.local/share/nakama pull`; uninstall with
`~/.local/share/nakama/install.sh --uninstall`. `install.sh` links
`~/.local/bin/nakama` and both skills into `~/.agents/skills` and
`~/.claude/skills`, and never overwrites a file it did not create. Any clone
location works.

Per repo (optional): `nakama init <gitignored files worktrees need>`, for
example `nakama init .env local.properties`. It writes `.worktreeinclude` and
hides it via `.git/info/exclude`, so nothing gets committed.

## Driving it yourself

The orchestrator skill is just a script of these commands:

```bash
nakama launch builder fix-login      # b1-fix-login: own tab, worktree on agent/b1-fix-login
$EDITOR <dir>/task.md                # format: skills/nakama/SKILL.md
nakama prompt b1-fix-login task.md
nakama wait b1-fix-login             # repeat while it says running
nakama gate b1-fix-login             # run Acceptance; green before review
nakama launch reviewer fix-login --join b1-fix-login
$EDITOR <dir>/task.md                # reviewer task: git diff, Done when, gate log path
nakama prompt r1-fix-login task.md   # gate_refused if the gate is not green at HEAD
nakama wait r1-fix-login
nakama merge b1-fix-login --into main # fast-forward target; returns cleanup
nakama report b1-fix-login           # read-only JSON state
nakama teardown b1-fix-login
```

`nakama list` and `nakama sweep` show open and orphaned workers, `nakama extend`
adds budget, and `nakama inbox` reads mail. `nakama <command> --help` covers
each one; `skills/nakama/SKILL.md` has the full table.

With several workers running, `nakama wait <name>...` watches them all: run one
background wait over all running workers. After `message`, run `nakama inbox`,
act on it, and wait again on the same names (the sender is still running). After
`running`, wait again on the same names. After a settled result, `gaps` or
`tampered`, run `nakama inbox` when `unread_mail` is above 0, and leave that
worker out until it is prompted again; leave a gone worker out until it is resumed; put a `blocked`, `stalled`
or `over_budget` worker back in once handled, or at the latest in the wait after
the next one (nakama does not announce that a dialog was answered). Stop waiting
only when every prompted worker has returned a settled result or was torn down.
When you launch another worker, stop the running wait and start one that includes
it.

For tasks too large for one session but touching the same files, define ordered `## Steps` in `task.md` and commit each checked step with a `Nakama-Step: <k>/<N>` trailer. To pause, `nakama pause <name>|--all` asks builders to leave changes uncommitted and write `## Resume`, then closes their tabs (`--all` also stops the read-only reviewers in that session); `nakama resume <name>` continues from the retained worktree and keeps the budget already spent.

## One Herdr app space per ticket

`nakama space PROJ-1234` focuses the Herdr app space named for that ticket, or opens it on the
ticket's own branch with an orchestrator agent in that worktree; the workers you launch from that
orchestrator land as tabs in the same space. A re-run focuses the space instead of creating a
second one. A branch holding the key as a whole word is reused; with none, `--slug cart` names a
new `feature/PROJ-1234-cart` (`--base` starts it from a ref, by default `$NAKAMA_BASE` when set,
else wt's own default). `--branch` picks one branch by hand (several matches otherwise exit 2), and
`--kind`/`--model` choose the orchestrator's CLI (default `claude`). It needs the Herdr app
(`HC_TERMINAL_ID`), not the herdr TUI.

Two runs for one key at the same time may race: there is no lock, and re-running repairs what a
failed run left. A fresh worktree may open on Claude's "trust this folder" dialog; answer it in the
orchestrator tab, nakama never accepts it for you.

## Roles

A role is a markdown file: frontmatter plus a persona. Bundled ones live in
`roles/`; add or override yours in `~/.config/nakama/roles/`. `nakama roles`
lists them all. A user role with frontmatter only (nothing after the closing `---`)
overrides just those fields and keeps the bundled persona, so upgrades still reach it;
for example a `reviewer.md` holding only `kind: pi` and `model: litellm/z-ai/glm-5.3:max`.
An optional `_common.md` in either roles directory is prepended to every
role's persona, with the user roles directory taking precedence. Frontmatter fields:

| field | meaning |
|---|---|
| `prefix` | name prefix for launched agents (`b` gives `b1-…`) |
| `kind` | agent CLI to run: `pi` or `claude` |
| `model` | model id for that CLI (optional) |
| `mode` | `read` or `write` |
| `budget` | minutes before `nakama wait` reports `over_budget` |
| `names` | optional name pool |
| `spawns` | optional; lets the role launch its own agents (off by default, so a worker can't recursively spawn a crew) |
| `peers` | optional; lets the role message peers, not only the orchestrator (off by default) |
| `pi_args` | optional; extra pi CLI flags, space-separated (e.g. `--no-skills`), passed on every pi launch of the role; ignored for claude |

Claude workers always get an explicit `--permission-mode` (`acceptEdits` for
write, `default` for read), because a user default of auto mode would override
the allow list. Allow your project's build and test commands in that repo's
`.claude/settings.local.json`; Claude reads it from worktrees too.

## Safety

Worker panes get environment variables that make `git push`, git over HTTPS and
`gh` fail. That is an accident guard, not a sandbox: an agent that deliberately
clears its environment can get around it.

Read-only roles are enforced only for Claude workers (permission mode
`default` with a read allow list). For pi workers they are an instruction
contract: read mode uses pi's defaults with `edit` excluded, plus `grep`,
`find`, and `ls`; `bash` and `write` remain available, and extension and MCP
tools are kept. The orchestrator checks afterwards that `git status`, `HEAD`
and `git stash list` are unchanged.

## Development

`python3 tests/test_nakama.py` runs against fake `herdr` and `wt` binaries, so
no herdr session is needed.

## Releasing

Bump `VERSION` in `bin/nakama`, commit, `git tag -a vX.Y.Z -m "nakama X.Y.Z"`, and
push both. Then point `url` in `Formula/nakama.rb` at the new tag's tarball
(`https://github.com/anuress/nakama/archive/refs/tags/vX.Y.Z.tar.gz`), set
`sha256` to `curl -sL <url> | shasum -a 256`, and push that commit too. GitHub can
serve a different tarball for a minute after the tag push, so hash it twice, a
little apart, and pin only a hash both downloads agree on.
