# tmux-scripts

Small bash scripts for tmux:

| Script | What it does |
| ------ | ------------ |
| [`devdeck.sh`](devdeck.sh) | Opens your editor as its own tmux session (one pane). |
| [`worktree.sh`](worktree.sh) | Creates and manages sibling git worktrees from anywhere in a repository or one of its worktrees. |
| [`agents.sh`](agents.sh) | Builds a six-pane (3×2) tmux session with one worktree and one agent CLI per pane. |

Each is a single file with no dependencies beyond bash and tmux (`worktree` and
`agents` also use git). Only `devdeck` and `agents` read a config file.

### Install

```bash
./install.sh                 # install the commands + vim theme, then verify them
./install.sh --no-verify     # install only
./install.sh --no-vim-theme  # install the commands but leave ~/.vimrc alone
./install.sh --uninstall     # remove the commands (and the theme) again
```

The same run also installs the `hacker` colorscheme from
[`vim-theme/`](vim-theme/), so the editor pane comes up green-on-black by
default on a fresh clone. The theme installer backs up `~/.vimrc` and only
appends its block when `colorscheme hacker` is missing, so it is safe to re-run.

After `git pull` on another machine, re-run `./install.sh` and the commands
work the same there.

### Run from the clone (no install)

The repo also ships `devdeck`, `worktree` and `agents` wrappers that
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

## devdeck.sh

Opens your editor in its own tmux session, `deck-<project>` (one per project
directory, so two projects get two decks). The deck is a single pane running
your editor: `nvim` if it is installed, otherwise `vim`, otherwise `bash`. The
pane starts in the project directory, and a one-line status bar shows the
deck's name and the time.

```
┌────────────────────────────────────────────┐
│ 1 ● editor                                 │
│                                            │
│                                            │
│                                            │
└────────────────────────────────────────────┘
```

Re-running `devdeck` for the same project does not rebuild it: it switches you
to the deck that is already there, so anything you arranged by hand is left
alone. `devdeck` has no pane-splitting layout of its own — use a normal tmux
split inside the session when you want more panes, or `agents` for a six-pane
workspace.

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
then attached. If that project's deck already exists the script just goes to
it — switching the current client when you're already inside tmux instead of
trying to nest one. Set `DEVDECK_SESSION` to override the session name
entirely.

`--kill` closes the deck for the given directory (or the current one), which is
handy from a key binding, and exits with status `1` if there's nothing to close.

### Requirements

- tmux 3.0 or newer.
- bash, plus `nvim` or `vim` for the main pane — without either it falls back
  to bash.

### Configuration

On startup the script sources a config file if one exists: `$DEVDECK_CONFIG`,
otherwise `${XDG_CONFIG_HOME:-~/.config}/devdeck/config`. It's plain bash, so
it can run anything bash can:

```bash
# ~/.config/devdeck/config
EDITOR_CMD="nvim ."         # default: nvim, else vim, else bash
```

`EDITOR_CMD` is the only setting the script reads. It is sent to the single
pane, so it can be any shell command; leave it empty to keep the automatic
nvim → vim → bash choice. The config is read after the script moves into the
project directory, so relative paths point at the project.

### How it works

| Step | Command | Result |
| ---- | ------- | ------ |
| 1 | `new-session -d … -x COLS -y LINES` | detached session at your terminal's size, one pane is the editor |
| 2 | `select-pane -T` + `set-option -w` | the `editor` pane title and the border format |
| 3 | `attach` / `switch-client` | hands you the session |

Three details matter for the layout to look right:

- **The session is created at your terminal's size.** Detached sessions default
  to 80×24, so the pane would fill a smaller screen than the one you opened it
  from. The script asks tmux for the window size when it is already inside
  tmux.
- **The pane is tracked by id** (`-P -F '#{pane_id}'`), not by index, so a
  `pane-base-index` or `base-index` setting in your tmux config can't move the
  targets out from under the script.
- **Styling is scoped to this session and window.** Your other sessions keep
  their status bar, mouse settings and borders.

### Notes

- `devdeck` is one pane by design. It does not run a dev server, logs or a
  git pane, and it does not set any `EDITOR_WIDTH` or similar knob.
- The editor is chosen at launch. Panes you open later get whatever your shell
  starts.
- Re-running for the same project attaches to its existing deck, so it won't
  rebuild a layout you have since rearranged.
- `--kill` closes the whole session, so anything running in it stops.

### Troubleshooting

| Symptom | Fix |
| ------- | --- |
| `devdeck: no such directory` | Pass a path that exists; it's resolved before tmux starts. |
| `devdeck: no session 'deck-<project>' to close` | That project has no open deck; `--kill` exits 1. |
| `command not found: tmux` | Install tmux, or check it's on the `PATH` of the shell running the script. |
| `Permission denied` | `chmod +x devdeck.sh`. |

---

## worktree.sh

A project-agnostic front end for `git worktree` that works from any directory
inside a repository **or** one of its linked worktrees. It always operates from
the main checkout, so running it in `../myapp-task-1` still creates new
worktrees beside `myapp`, not inside the task checkout.

The whole script is [`worktree.sh`](worktree.sh); the `worktree` wrapper runs
it from a clone.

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

Builds a six-pane (3×2) tmux session for running several coding agents in
parallel. Each pane gets its own git worktree (`task-1` through `task-6`),
starts in that directory, and launches the agent CLI:

```
┌───────────┬───────────┬───────────┐
│  agent 1  │  agent 2  │  agent 3  │
├───────────┼───────────┼───────────┤
│  agent 4  │  agent 5  │  agent 6  │
└───────────┴───────────┴───────────┘
```

The six panes are split to exact sizes into two rows of three, with equal
widths and equal heights (a leftover row or column goes to the top-left panes
first, so cells differ by at most one line or column). Agents 1–3 sit on the
top row and 4–6 on the bottom row; every pane's border shows its agent number
and worktree name.

### Usage

```bash
cd ~/code/myapp
agents                  # session "agents", six worktrees, one agent per pane
agents ~/code/other     # open another project instead
agents --window         # six panes in a new window of the current tmux session
agents --kill           # close the session (worktrees and branches are kept)
AGENTS_SESSION=agents-other agents ~/code/other   # second session
```

Before creating the session, `agents` runs the worktree helper for `task-1`
through `task-6`. Existing worktrees are reused, so re-running `agents` after a
restart picks up the same branches and any work already in them. The session
name defaults to `agents`; `AGENTS_SESSION` overrides it, and `WORKTREE_BIN`
overrides the helper it calls. Like `devdeck`, if that session already exists,
`agents` simply attaches to it.

Run `agents --window` from inside tmux to add the six-pane grid as a new window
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
  script can build the six-pane session.
- Panes are titled `agent N · task-N`, with the same top status bar, mouse
  mode and yellow active border as `devdeck`.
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

### Neovim default

`devdeck` uses `nvim` when available. The default configuration is the official
[Kickstart.nvim `lazy` branch](https://github.com/nvim-lua/kickstart.nvim/tree/lazy)
at `~/.config/nvim`; this branch uses `lazy.nvim` and works with Neovim 0.11.6.
It keeps the local relative line numbers, cursorline, four-space indentation,
and the `hacker` colorscheme from `vim-theme/`. Kickstart installs its plugins
on first launch, so that first start needs network access. The previous Neovim
configuration was preserved in a timestamped backup beside `~/.config/nvim`.
The config also installs [nvim-training](https://github.com/Weyaaron/nvim-training)
through `lazy.nvim`; run `:Training Start` to begin a practice session. Audio
feedback is disabled, so SoX is not required.
