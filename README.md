# tmux-scripts

Small bash scripts for tmux:

| Script | What it does |
| ------ | ------------ |
| [`split4.sh`](split4.sh) | Toggles the current window between one pane and a 2×2 grid of four panes. |
| [`devdeck.sh`](devdeck.sh) | Opens your editor as its own tmux session (one pane). Run `split4` inside it when you want the 2×2 dev workspace. |
| [`worktree.sh`](worktree.sh) | Creates and manages sibling git worktrees from anywhere in a repository or one of its worktrees. |
| [`agents.sh`](agents.sh) | Builds a nine-pane (3×3) tmux session with one worktree and one agent CLI per pane. |

Each is a single file with no dependencies beyond bash and tmux (`worktree` and
`agents` also use git). Only devdeck and agents read a config file.

### Install

```bash
./install.sh                 # install all four commands + vim theme, then verify them
./install.sh --no-verify     # install only
./install.sh --no-vim-theme  # install the commands but leave ~/.vimrc alone
./install.sh --uninstall     # remove them again
```

The same run also installs the `hacker` colorscheme from
[`vim-theme/`](vim-theme/), so the editor pane comes up green-on-black by
default on a fresh clone. The theme installer backs up `~/.vimrc` and only
appends its block when `colorscheme hacker` is missing, so it is safe to re-run.

After `git pull` on another machine, re-run `./install.sh` and all four commands
work the same there.

### Run from the clone (no install)

The repo also ships `devdeck`, `split4`, `worktree` and `agents` wrappers that
exec the sibling scripts, so a clone can be used in place. Put the clone on your
`PATH` once and nothing else is needed:

```bash
export PATH="/path/to/tmux-scripts:$PATH"   # add to ~/.bashrc or ~/.zshrc to keep it
cd ~/code/app && devdeck
cd ~/code/app && agents
```

Same commands, no files copied into `~/.local/bin`: a `git pull` is enough to
pick up changes, and there's no verification step. (`./devdeck.sh` also works
directly from inside the clone if you'd rather not touch `PATH` at all.)

---

## split4.sh

A tiny bash script that toggles one tmux pane into a 2×2 grid of four panes and
back again, with the cursor left in the top-left one after it splits. Run it once
in a single-pane window and you get four panes; run it again and you're back to
the one pane you started in.

```
┌───────────┬───────────┐
│           │           │
│  top-left │ top-right │   <- cursor ends here
│           │           │
├───────────┼───────────┤
│           │           │
│ bot-left  │ bot-right │
│           │           │
└───────────┴───────────┘
```

The whole script is one file: [`split4.sh`](split4.sh).

### Requirements

- `tmux` (3.0 or newer — the script targets panes by name with `{top-right}` /
  `{top-left}`).
- bash.

### Usage

Run it from a shell **inside** a tmux session — the same command toggles:

```bash
./split4.sh    # one pane   -> four panes
./split4.sh    # four panes -> one pane
```

Then start a session if you don't have one, and run it from a pane in that
session:

```bash
tmux new -s work
./split4.sh
```

Running it outside tmux prints `Not inside a tmux session. Start tmux first.`
and exits with status 1, since tmux commands only reach the server you're
attached to. In a window that has neither one nor four panes (two, three, five…)
it prints the count it found and exits with status 1 rather than guessing what
to do.

If you get `Permission denied`, run `chmod +x split4.sh` once.

### Optional shortcut

Bind it to a key in `~/.tmux.conf` and reload the config:

```tmux
bind 4 run-shell "/full/path/to/split4.sh"
```

It's a toggle, so that one binding both opens and closes the grid.

### How it works

The script counts the panes in the current window and branches on that: one pane
splits, four panes collapse, anything else is refused.

**Splitting** — tmux has no single "make a 2×2 grid" command, so the script
builds it in steps. Each `split-window` makes the new pane active: `-h` splits
side by side and `-v` splits top/bottom.

| Step | Command | Result |
| ---- | ------- | ------ |
| 0 | `tmux set-option -w @split4-pane …` | remembers the pane the grid was built from |
| 1 | `tmux split-window -h` | left and right, right is active |
| 2 | `tmux split-window -v` | splits the right pane: one tall left pane, two on the right |
| 3 | `tmux select-pane -t '{top-right}'` | focus moves to the top-right pane |
| 4 | `tmux split-window -v` | four panes total |
| 5 | `tmux select-layout tiled` | rebalances all four into an even 2×2 grid |
| 6 | `tmux select-pane -t '{top-left}'` | focus lands in the top-left pane |

Step 5 is doing the real work: steps 1–4 only create four panes, and
`select-layout tiled` is what turns them into a clean grid. Step 6 just decides
where you start typing.

**Collapsing** — `tmux kill-pane -a -t <pane>` closes every other pane in the
window, then focus returns to that pane. The target is the pane recorded in the
`@split4-pane` window option when the grid was created, so you land back where
you were even if you've since clicked into a different pane. If that pane is
gone (closed by hand, or the window was rearranged), the active pane is kept
instead and the option is cleared.

### Caveats

- **Start from a fresh window.** The split path assumes exactly one pane; in a
  window that already has panes it refuses to run rather than building a
  lopsided layout.
- **Panes inherit the current working directory**, so all four start where you
  ran the script.
- **Collapsing kills the other three panes**, so anything running in them stops.
- **State lives in a window option** (`@split4-pane`) set on the tmux server; it
  disappears with the window and is ignored if the remembered pane is gone.
- **It only creates or kills panes, changes the layout, and moves focus** — it
  doesn't resize the terminal, detach, or start any programs.
- **Exit status** is `1` outside tmux, otherwise the status of the last tmux
  command.

### Customizing

- Replace `tiled` with `even-horizontal`, `even-vertical`, or `main-vertical` for
  a different arrangement of the same four panes.
- Delete the final `select-pane -t '{top-left}'` line to leave focus wherever it
  was. (Toggling back still returns to the remembered pane.)
- Add more `split-window` calls before `select-layout` for six or more panes;
  `tiled` keeps balancing the grid.

### Troubleshooting

| Symptom | Fix |
| ------- | --- |
| `Not inside a tmux session.` | Start or attach to a tmux session first. |
| `command not found: tmux` | Install tmux, or check it's on the `PATH` of the shell running the script. |
| `unknown pane` / `can't find pane` | tmux is older than 3.0; upgrade it, or replace `{top-right}` / `{top-left}` with pane indexes (`-t 1`, `-t 0`). |
| `Permission denied` | `chmod +x split4.sh`. |
| `expected 1 or 4 panes… found 3` | The toggle only knows how to go between one and four panes; close panes down to one (or open them up to four) first. |

---

## worktree.sh

A project-agnostic front end for `git worktree` that works from any directory
inside a repository **or** one of its linked worktrees. It always operates from
the main checkout, so running it in `../myapp-task-1` still creates new
worktrees beside `myapp`, not inside the task checkout.

The whole script is [`worktree.sh`](worktree.sh); the `worktree` wrapper runs it
from a clone.

### Usage

```bash
cd ~/code/myapp

worktree add task-1                 # ../myapp-task-1, branch task-1
worktree add                        # next free task-N
worktree add ../task-2 -b task-2    # explicit sibling path, branch task-2
worktree path task-1                # print its path (useful for cd)
worktree list                       # same as: git worktree list
worktree remove task-3              # remove the checkout, keep the branch
worktree cleanup                    # remove every task-* checkout, keep branches
worktree root                       # print the main checkout's path
```

The helper is what `agents` uses under the hood, but it is useful on its own
from any pane:

```bash
cd ~/code/myapp
git worktree add ../task-1 -b task-1   # plain git, relative to myapp
# or, from myapp or any linked worktree:
worktree add task-4
cd "$(worktree path task-4)"
```

- **Simple names** (`task-1`) map to a project-scoped sibling directory
  `../<repo>-task-1`, so two repos in the same parent folder do not collide.
  The branch defaults to the same name (`task-1`).
- **Names containing `/`** (`../task-1`, `/tmp/task-1`) are used as paths,
  resolved relative to the main checkout. This gives the literal
  `git worktree add ../task-1 -b task-1` layout.
- **Existing worktrees are reused.** `worktree add task-1` is safe to re-run. If
  branch `task-1` is already checked out (even at a hand-made path like
  `../task-1`), it prints that path instead of failing, and `worktree path
  task-1` returns the same path.
- **Branches are kept on remove.** `worktree remove` mirrors `git worktree
  remove`; pass `--force` to discard uncommitted changes. The branch itself is
  not deleted.
- **Clean up when finished.** `worktree cleanup` removes every linked worktree
  whose branch is named `task-*` (the ones `agents` creates) in one go, keeping
  the branches. Pass `--force` to discard uncommitted changes in them; the main
  checkout is never touched.
- `-b BRANCH` checks out a specific branch (creating it if needed); `-B BRANCH`
  resets it if it exists. `--force` is passed through to git.

Requires bash and git 2.5+.

---

## agents.sh

Builds a nine-pane (3×3) tmux session for running several coding agents in
parallel. Each pane gets its own git worktree (`task-1` through `task-9`),
starts in that directory, and launches the agent CLI:

```
┌───────────┬───────────┬───────────┐
│  agent 1  │  agent 2  │  agent 3  │
├───────────┼───────────┼───────────┤
│  agent 4  │  agent 5  │  agent 6  │
├───────────┼───────────┼───────────┤
│  agent 7  │  agent 8  │  agent 9  │
└───────────┴───────────┴───────────┘
```

The nine panes are split to exact sizes into three rows of three, with equal
widths and equal heights (a leftover row or column goes to the top-left panes
first, so cells differ by at most one line or column). Agents 1–3 sit on the
top row, 4–6 in the middle and 7–9 on the bottom row; every pane's border
shows its agent number and worktree name.

### Usage

```bash
cd ~/code/myapp
agents                  # session "agents", nine worktrees, one agent per pane
agents ~/code/other     # open another project instead
agents --window         # nine panes in a new window of the current tmux session
agents --kill           # close the session (worktrees and branches are kept)
AGENTS_SESSION=agents-other agents ~/code/other   # second session
```

Before creating the session, `agents` runs the worktree helper for `task-1`
through `task-9`. Existing worktrees are reused, so re-running `agents` after a
restart picks up the same branches and any work already in them. The session
name defaults to `agents`; `AGENTS_SESSION` overrides it, and `WORKTREE_BIN`
overrides the helper it calls. Like `devdeck`, if that session already exists,
`agents` simply attaches to it.

Run `agents --window` from inside tmux to add the nine-pane grid as a new window
(`agents`, then `agents-2`, …) in your current session instead of creating a
standalone session. It keeps your existing session's status bar and mouse
settings and applies only the pane borders and titles to the new window. Run
`agents --window` from outside tmux and it exits with an error.

### Agent command

`agents` launches the same command in every pane. By default it uses the first
agent CLI it finds on `PATH` — `claude`, `codex`, `gemini`, `opencode`, then
`aider` — and falls back to `bash` if none is installed. Set `AGENT_CMD` to pick
something else, either per run or in the config file:

```bash
AGENT_CMD="codex" agents
```

```bash
# ~/.config/agents/config  (or $AGENTS_CONFIG)
# Also: ${XDG_CONFIG_HOME:-~/.config}/agents/config
AGENT_CMD="claude"          # any shell command, e.g. "aider --model sonnet"
```

The environment wins over the config file, so a one-off `AGENT_CMD=... agents`
is not overridden by it. The config is sourced after `agents` moves to the main
checkout, so relative paths there point at the project.

### Notes

- Requires tmux 3.0+, bash and git. If a hand-built tmux session named `agents`
  already exists, run `agents --kill` once before the first launch so this
  script can build the nine-pane session.
- Panes are titled `agent N · task-N`, with the same top status bar, mouse mode
  and yellow active border as `devdeck`.
- `agents` needs the `worktree` helper beside it (they are installed together,
  and a clone has `worktree.sh`) or on `PATH`.
- `agents --kill` closes tmux only. Remove checkouts when you are done with
  `worktree remove task-N`, or all of them at once with `worktree cleanup`;
  branches stay until you delete them with git.
- `agents --window` requires tmux to be running and always adds a new window in
  the current session; use `--kill` only for the standalone session.

---

## vim-theme

The custom green-on-black CRT colorscheme (`hacker`, not tokyonight) used in
the editor pane, kept in the repo so a clone carries it to every machine:

| File | Purpose |
| ---- | ------- |
| [`hacker.vim`](vim-theme/hacker.vim) | the colorscheme, installed to `~/.vim/colors/hacker.vim` |
| [`vimrc`](vim-theme/vimrc) | full reference `~/.vimrc` |
| [`install.sh`](vim-theme/install.sh) | safe installer: copies the theme, backs up `~/.vimrc`, appends only if needed |

`./install.sh` runs it for you; to do just the theme, run
`bash vim-theme/install.sh`. It copies from the clone, so no network access or
GitHub token is involved.

---

## devdeck.sh

Opens your editor in its own session, `deck-<project>` (one per project directory, so two projects get two decks), in a single pane. The four-zone view (editor, dev server, logs, git) is still available — run `split4` inside the session to toggle between that one pane and the 2×2 grid:

```
┌───────────────────────┬──────────────┐
│                       │  dev server  │
│                       ├──────────────┤
│       EDITOR          │     logs     │
│   (nvim/vim/bash)     ├──────────────┤
│                       │     git      │
└───────────────────────┴──────────────┘
```

By default the session has one pane running your editor. `split4` turns it into the full grid — editor on the left 65%, and the right 35% split into dev server, logs and git — and runs the same commands the previous layout used, so `EDITOR_WIDTH`, `SERVER_CMD`, `LOGS_CMD` and `GIT_CMD` in the config still work. With one pane there is no `EDITOR_WIDTH` to set, so an invalid value is ignored rather than erroring. Every pane gets a title, and the border above it shows `index ● title`, so you can see at a glance which pane is which.

### Usage

```bash
./devdeck.sh              # use the current directory
./devdeck.sh ~/code/app   # open a specific project
./devdeck.sh --kill       # close this project's deck
./devdeck.sh --kill ~/code/app   # close that project's deck
```

The directory is resolved to an absolute path before tmux sees it, and the
script exits with status `1` (printing `devdeck: no such directory: …`) if it
doesn't exist.

The session is created detached, sized to the terminal you launched from, and
then attached. If that project's deck already exists the script just goes to it
— switching the current client when you're already inside tmux instead of trying
to nest one. Set `DEVDECK_SESSION` to override the session name entirely.

`--kill` closes the deck for the given directory (or the current one), which is
handy from a key binding, and exits with status `1` if there's nothing to close.

### Requirements

- tmux 3.0 or newer (`pane-border-status`, pane titles, `switch-client`).
- bash, plus `nvim` or `vim` for the main pane — without either it falls back to
  bash.

### Configuration

On startup the script sources a config file if one exists: `$DEVDECK_CONFIG`,
otherwise `${XDG_CONFIG_HOME:-~/.config}/devdeck/config`. It's plain bash, so
it can run anything bash can, but these are the variables it looks for:

```bash
# ~/.config/devdeck/config
EDITOR_WIDTH=60             # percent of the window, 1-99 (default: 65)
EDITOR_CMD="nvim ."         # default: nvim, else vim, else bash
SERVER_CMD="npm run dev"    # default: a one-line hint in the pane
LOGS_CMD="tail -f dev.log"  # default: a one-line hint in the pane
GIT_CMD="git status -sb"    # default: branch name + short status
```

The grid commands are only used when `split4` builds the four panes, so on a one-pane `devdeck` only `EDITOR_CMD` matters (it's still validated as a number, so a typo shows up rather than silently changing the grid). Each `*_CMD` is sent to its pane and run there, so it can be any shell command;
leave `EDITOR_CMD` empty to keep the automatic nvim → vim → bash choice. The
config is read after the script moves into the project directory, so relative
paths like `dev.log` point at the project. With no config file at all, the
layout and commands match the diagram. `EDITOR_WIDTH`, `SERVER_CMD`,
`LOGS_CMD` and `GIT_CMD` only apply when `split4` builds the four panes — on a
one-pane `devdeck` they're ignored.

### How it works

| Step | Command | Result |
| ---- | ------- | ------ |
| 1 | `new-session -d … -x COLS -y LINES` | detached session at your terminal's size, one pane is the editor |
| 2 | `split-window -h` (`split4`) | right column |
| 3 | `split-window -v` (`split4`) | dev server on top, logs and git below |
| 4 | `split-window -v` (`split4`) | the third pane in the right column |
| 5 | `set-option -w main-pane-width` + `select-layout main-vertical` | editor at `EDITOR_WIDTH`% on the left (65 by default), right column split evenly |
| 6 | `select-pane -T` + `set-option -w` | pane titles and border styling |
| 7 | `attach` / `switch-client` | hands you the session |

Three details matter for the layout to land where the diagram says:

- **Sizes come from the layout, not from the splits.** tmux 3.4's
  `split-window` takes `-l` but not `-p`, so no percentage is passed to the
  splits; `main-vertical` with `main-pane-width` is what sets the 65/35 ratio,
  and it overrides whatever the splits chose.
- **The session is created at your terminal's size.** Detached sessions default
  to 80×24, so percentage splits computed from one size and applied to another
  produce lopsided panes once you attach.
- **Panes are tracked by id** (`-P -F '#{pane_id}'`), not by index, so a
  `pane-base-index` or `base-index` setting in your tmux config can't move the
  targets out from under the script.

### Notes

- `devdeck` on its own is a one-pane editor session; `split4` inside it adds
  the dev server, logs and git panes. See [`split4.sh`](split4.sh).
- By default the right-hand panes print a one-line hint; set `SERVER_CMD`,
  `LOGS_CMD` and `GIT_CMD` in the config to run your own commands instead.
- Styling (mouse mode, top status bar, borders, yellow accents) is applied to
  this session and window only — your other sessions are untouched.
- The editor is chosen at launch. Panes you open later get whatever your shell
  starts.
- tmux shares space added by a terminal resize evenly between panes rather than
  scaling the 65/35 split, so a much wider window drifts from the diagram; drag
  the border to put it back.
- Re-running for the same project attaches to its existing deck, so it won't
re-tile a layout you have since rearranged.

### Troubleshooting

| Symptom | Fix |
| ------- | --- |
| `devdeck: no such directory` | Pass a path that exists; it's resolved before tmux starts. |
| `devdeck: editor width must be…` | `EDITOR_WIDTH` in the config isn't a whole number from 1 to 99 — but it's now only read when `split4` builds the grid, so a stale value won't block a one-pane `devdeck`. |
| `devdeck: no session 'deck-<project>' to close` | That project has no open deck; `--kill` exits 1. |
| `command not found: tmux` | Install tmux, or check it's on the `PATH` of the shell running the script. |
| Borders show `0 ● hostname` | tmux older than 3.0, where `select-pane -T` doesn't set titles; upgrade, or drop the `pane-border-status` lines. |
| `●` or the emoji render as boxes | Use a UTF-8 terminal and a font that has those glyphs. |
| Right column feels cramped | The grid's right column is fixed at 35%; widen the terminal, or drag the border with the mouse (mouse mode is on). |
| `split4: expected 1 or 4 panes…` | `split4` toggles between one and four panes only; run it in a window that has one pane to start the grid, or close panes down to one to leave. |
| `Permission denied` | `chmod +x devdeck.sh`. |
