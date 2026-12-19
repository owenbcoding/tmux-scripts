#!/usr/bin/env bash
# agents — a nine-pane (3x3) tmux window for orchestrating parallel coding
# agents. Each pane lives in its own sibling git worktree (task-1 ... task-9)
# and launches an agent CLI there.
#
# Usage:
#   agents [project_dir]           create/attach the standalone "agents" session
#   agents --window [project_dir]  add a nine-pane window to the current session
#   agents --kill [project_dir]    close the standalone "agents" session
#
# Config: $AGENTS_CONFIG, or ${XDG_CONFIG_HOME:-~/.config}/agents/config,
# is sourced if it exists. Variables it can set:
#   AGENT_CMD="claude"   # default: first of claude, codex, gemini, opencode, aider, else bash
#
# Environment overrides:
#   AGENTS_SESSION="agents"      # tmux session name (standalone mode only)
#   AGENT_CMD="codex"            # command to launch in every pane
#   WORKTREE_BIN="/path/to/worktree"  # worktree helper to use

die() {
    echo "agents: $*" >&2
    exit 1
}

show_help() {
    cat <<'EOF'
agents — nine-pane (3x3) tmux workspace, one git worktree + agent CLI per pane

Usage:
  agents [project_dir]           create/attach the standalone "agents" session
  agents --window [project_dir]  add a nine-pane window to the current session
  agents --kill [project_dir]    close the standalone "agents" session
  agents --help

Config: $AGENTS_CONFIG, or ${XDG_CONFIG_HOME:-~/.config}/agents/config
  AGENT_CMD="claude"   default: first of claude, codex, gemini, opencode, aider, else bash

Environment:
  AGENTS_SESSION   standalone session name (default: agents)
  AGENT_CMD        command to launch in every pane (overrides config)
  WORKTREE_BIN     worktree helper to use
EOF
}

KILL=0
WINDOW_MODE=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --kill)
            KILL=1
            shift
            ;;
        --window|-w)
            WINDOW_MODE=1
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        --)
            shift
            break
            ;;
        -*)
            die "unknown option '$1' (try 'agents --help')"
            ;;
        *)
            break
            ;;
    esac
done
[ "$#" -le 1 ] || die "usage: agents [project_dir] | agents --window [project_dir] | agents --kill [project_dir]"
[ "$KILL" -eq 1 ] && [ "$WINDOW_MODE" -eq 1 ] && die "--kill and --window cannot be combined"

cd "${1:-.}" 2>/dev/null || die "no such directory: ${1:-.}"
DIR="$(pwd)"

command -v tmux >/dev/null 2>&1 || die "tmux not found — install tmux 3.0+ first"

SESSION="${AGENTS_SESSION:-agents}"

attach() {
    if [ -n "${TMUX:-}" ]; then
        exec tmux switch-client -t "$SESSION"
    fi
    exec tmux attach -t "$SESSION"
}

if [ "$KILL" -eq 1 ]; then
    if tmux has-session -t "$SESSION" 2>/dev/null; then
        tmux kill-session -t "$SESSION" || die "could not close session '$SESSION'"
        echo "agents: closed session '$SESSION'"
        exit 0
    fi
    die "no session '$SESSION' to close"
fi

if [ "$WINDOW_MODE" -eq 1 ] && [ -z "${TMUX:-}" ]; then
    die "--window must be run from inside tmux (omit it to open the standalone session)"
fi

# Already running? Just go there, like devdeck does. (Window mode always makes
# a fresh window in the current session instead.)
if [ "$WINDOW_MODE" -eq 0 ] && tmux has-session -t "$SESSION" 2>/dev/null; then
    attach
fi

# Locate the worktree helper: work from the clone, or from ~/.local/bin.
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKTREE_BIN="${WORKTREE_BIN:-}"
if [ -z "$WORKTREE_BIN" ]; then
    if [ -x "$HERE/worktree.sh" ]; then
        WORKTREE_BIN="$HERE/worktree.sh"
    elif [ -x "$HERE/worktree" ]; then
        WORKTREE_BIN="$HERE/worktree"
    elif command -v worktree >/dev/null 2>&1; then
        WORKTREE_BIN="$(command -v worktree)"
    else
        die "worktree helper not found (expected $HERE/worktree.sh or 'worktree' on PATH)"
    fi
fi

ROOT="$("$WORKTREE_BIN" root 2>/dev/null)" \
    || die "not inside a git repository: $DIR"
cd "$ROOT" || die "could not enter project root: $ROOT"

# Config file, with environment variables taking precedence over it.
CONFIG="${AGENTS_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/agents/config}"
ENV_AGENT_CMD_SET=0
ENV_AGENT_CMD=""
if [ "${AGENT_CMD+x}" = x ]; then
    ENV_AGENT_CMD_SET=1
    ENV_AGENT_CMD="$AGENT_CMD"
fi
AGENT_CMD=""
if [ -r "$CONFIG" ]; then
    # shellcheck disable=SC1090
    . "$CONFIG"
fi
if [ "$ENV_AGENT_CMD_SET" -eq 1 ]; then
    AGENT_CMD="$ENV_AGENT_CMD"
fi

# Pick an agent CLI if none was configured. Falling back to bash keeps the
# window useful on a machine with no agent installed yet.
if [ -z "$AGENT_CMD" ]; then
    AGENT_CMD="bash"
    for candidate in claude codex gemini opencode aider; do
        if command -v "$candidate" >/dev/null 2>&1; then
            AGENT_CMD="$candidate"
            break
        fi
    done
fi

# One worktree per pane. The helper is idempotent, so existing task-N
# worktrees are reused instead of failing or losing work.
WORKTREES=()
for i in 1 2 3 4 5 6 7 8 9; do
    NAME="task-$i"
    "$WORKTREE_BIN" add "$NAME" >/dev/null || die "could not prepare worktree '$NAME'"
    PATH_FOR_PANE="$("$WORKTREE_BIN" path "$NAME")" \
        || die "could not locate worktree '$NAME'"
    WORKTREES+=("$PATH_FOR_PANE")
done

if [ "$WINDOW_MODE" -eq 1 ]; then
    TARGET_SESSION=""
    if [ -n "${TMUX_PANE:-}" ]; then
        TARGET_SESSION="$(tmux display -p -t "$TMUX_PANE" '#{session_id}' 2>/dev/null || true)"
    fi
    if [ -z "$TARGET_SESSION" ]; then
        TARGET_SESSION="$(tmux display -p '#{session_id}' 2>/dev/null || true)"
    fi
    [ -n "$TARGET_SESSION" ] || die "could not determine the current tmux session"

    WINDOW_NAME="agents"
    n=2
    while tmux list-windows -t "$TARGET_SESSION" -F '#{window_name}' 2>/dev/null \
        | grep -qxF "$WINDOW_NAME"; do
        WINDOW_NAME="agents-$n"
        n=$((n + 1))
    done

    PANE1="$(tmux new-window -d -t "$TARGET_SESSION" -n "$WINDOW_NAME" \
        -c "${WORKTREES[0]}" -P -F '#{pane_id}')" \
        || die "could not create tmux window '$WINDOW_NAME'"
else
    # Size the detached session like the terminal we launched from; otherwise
    # tmux starts at 80x24 and the layout comes out cramped once attached.
    COLS="$(tput cols 2>/dev/null || true)"
    LINES="$(tput lines 2>/dev/null || true)"
    if [ -n "${TMUX:-}" ] && [ -n "${TMUX_PANE:-}" ]; then
        COLS="$(tmux display -p -t "$TMUX_PANE" '#{window_width}' 2>/dev/null || echo "${COLS:-80}")"
        LINES="$(tmux display -p -t "$TMUX_PANE" '#{window_height}' 2>/dev/null || echo "${LINES:-24}")"
    fi
    COLS="${COLS:-80}"
    LINES="${LINES:-24}"

    PANE1="$(tmux new-session -d -s "$SESSION" -n agents -c "${WORKTREES[0]}" \
        -x "$COLS" -y "$LINES" -P -F '#{pane_id}')" \
        || die "could not create tmux session '$SESSION'"
fi
WINDOW="$(tmux display -p -t "$PANE1" '#{window_id}')"

# A 3x3 grid with equal cells: agents 1-3 on top, 4-6 in the middle, 7-9 on
# the bottom. tmux's `tiled` layout does not give a 3x3 grid, so the panes are
# split to exact sizes instead. With pane-border-status top, every row costs
# one border line and the two column separators cost two columns; subtract
# those first, then share any leftover out one cell at a time from the
# top-left.
tmux set-option -w -t "$WINDOW" pane-border-status top
read -r WIN_W WIN_H < <(tmux display -p -t "$WINDOW" '#{window_width} #{window_height}')
if [ -z "${WIN_W:-}" ] || [ -z "${WIN_H:-}" ]; then
    die "could not read the window size"
fi
ROW_SUM=$((WIN_H - 3))
COL_SUM=$((WIN_W - 2))
CELL_H=$((ROW_SUM / 3))
ROW_EXTRA=$((ROW_SUM - CELL_H * 3))
ROW_H_1=$((CELL_H + (ROW_EXTRA >= 1 ? 1 : 0)))
ROW_H_2=$((CELL_H + (ROW_EXTRA >= 2 ? 1 : 0)))
ROW_H_3=$CELL_H
CELL_W=$((COL_SUM / 3))
COL_EXTRA=$((COL_SUM - CELL_W * 3))
COL_W_1=$((CELL_W + (COL_EXTRA >= 1 ? 1 : 0)))
COL_W_2=$((CELL_W + (COL_EXTRA >= 2 ? 1 : 0)))
COL_W_3=$CELL_W
if [ "$CELL_H" -lt 1 ] || [ "$CELL_W" -lt 1 ]; then
    die "window too small for a 3x3 grid (${WIN_W}x${WIN_H})"
fi

# Bottom row first, then the middle row: split the full-height pane from the
# bottom up, which leaves PANE1 as the top row.
PANE7="$(tmux split-window -v -l "$ROW_H_3" -t "$PANE1" -c "${WORKTREES[6]}" -P -F '#{pane_id}')" \
    || die "could not split pane 7"
PANE4="$(tmux split-window -v -l "$ROW_H_2" -t "$PANE1" -c "${WORKTREES[3]}" -P -F '#{pane_id}')" \
    || die "could not split pane 4"

# Each row into three columns: rightmost first, then the middle one, which
# leaves the row's original pane on the left.
PANE3="$(tmux split-window -h -l "$COL_W_3" -t "$PANE1" -c "${WORKTREES[2]}" -P -F '#{pane_id}')" \
    || die "could not split pane 3"
PANE2="$(tmux split-window -h -l "$COL_W_2" -t "$PANE1" -c "${WORKTREES[1]}" -P -F '#{pane_id}')" \
    || die "could not split pane 2"
PANE6="$(tmux split-window -h -l "$COL_W_3" -t "$PANE4" -c "${WORKTREES[5]}" -P -F '#{pane_id}')" \
    || die "could not split pane 6"
PANE5="$(tmux split-window -h -l "$COL_W_2" -t "$PANE4" -c "${WORKTREES[4]}" -P -F '#{pane_id}')" \
    || die "could not split pane 5"
PANE9="$(tmux split-window -h -l "$COL_W_3" -t "$PANE7" -c "${WORKTREES[8]}" -P -F '#{pane_id}')" \
    || die "could not split pane 9"
PANE8="$(tmux split-window -h -l "$COL_W_2" -t "$PANE7" -c "${WORKTREES[7]}" -P -F '#{pane_id}')" \
    || die "could not split pane 8"

PANES=("$PANE1" "$PANE2" "$PANE3" "$PANE4" "$PANE5" "$PANE6" "$PANE7" "$PANE8" "$PANE9")

for idx in 0 1 2 3 4 5 6 7 8; do
    n=$((idx + 1))
    pane="${PANES[$idx]}"
    tmux select-pane -t "$pane" -T "agent $n · task-$n"
    tmux send-keys -t "$pane" "$AGENT_CMD" Enter
done

# ── Styling ─────────────────────────────────────────────
tmux set-option -w -t "$WINDOW" pane-border-format " #{pane_index} ● #{pane_title} "
tmux set-option -w -t "$WINDOW" pane-border-style "fg=colour238"
tmux set-option -w -t "$WINDOW" pane-active-border-style "fg=colour51"

if [ "$WINDOW_MODE" -eq 1 ]; then
    tmux select-window -t "$WINDOW" || die "could not switch to window '$WINDOW_NAME'"
    tmux select-pane -t "$PANE1"
    exit 0
fi

tmux set-option -t "$SESSION" mouse on
tmux set-option -t "$SESSION" status-position top
tmux set-option -t "$SESSION" status-style "bg=colour236,fg=colour250"
tmux set-option -t "$SESSION" status-left "#[bg=colour51,fg=colour235,bold] 🤖 AGENTS #[default] #[fg=colour51]#S "
tmux set-option -t "$SESSION" status-right "#[fg=colour51]%a %d %b #[fg=colour250]%H:%M "
tmux set-option -t "$SESSION" window-status-current-format "#[fg=colour51,bold]● #W "

tmux select-pane -t "$PANE1"
attach
