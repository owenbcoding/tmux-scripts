#!/usr/bin/env bash
# test-clone.sh — prove `devdeck`, `split4`, `worktree` and `agents` work
# straight from a fresh clone: clone the repo, put it on PATH, run the commands.
# No install step involved.
#
# Usage: ./test-clone.sh
# Needs bash, git and tmux 3.0+. Exits non-zero on the first failure.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SESSION="verify-clone-$$"
SPLIT_SESSION="verify-clone-split-$$"
AGENTS_SESSION="verify-clone-agents-$$"
HOST_SESSION="verify-clone-host-$$"
WORK="$(mktemp -d)"
CLONE="$WORK/clone"
PROJ="$WORK/proj"
WT_PROJ="$WORK/wtproj"

cleanup() {
    tmux kill-session -t "$SESSION" 2>/dev/null || true
    tmux kill-session -t "$SPLIT_SESSION" 2>/dev/null || true
    tmux kill-session -t "$AGENTS_SESSION" 2>/dev/null || true
    tmux kill-session -t "$HOST_SESSION" 2>/dev/null || true
    rm -rf "$WORK"
}
trap cleanup EXIT

fail() { echo "test-clone FAILED: $1" >&2; exit 1; }

command -v tmux >/dev/null || fail "tmux not found — install tmux 3.0+ first"
command -v git >/dev/null || fail "git not found"

# 1) A real clone: only tracked files come along, so this also catches a wrapper
#    that exists in the working tree but was never committed.
git clone --quiet "$REPO_DIR" "$CLONE" || fail "could not clone $REPO_DIR"
for wrapper in devdeck split4 worktree agents; do
    [ -x "$CLONE/$wrapper" ] || fail "$wrapper missing or not executable in the clone"
done
echo "OK: clone carries executable devdeck + split4 + worktree + agents"

# 2) Bare `devdeck`, found through PATH from an unrelated directory: it opens
#    a one-pane editor session by default (the 4-pane grid is split4's).
mkdir -p "$PROJ"
( cd "$WORK" && PATH="$CLONE:$PATH" DEVDECK_SESSION="$SESSION" \
    timeout 10 devdeck "$PROJ" >/dev/null 2>&1 || true )
COUNT="$(tmux list-panes -t "$SESSION" 2>/dev/null | wc -l || true)"
[ "$COUNT" -eq 1 ] || fail "devdeck from the clone made $COUNT panes, expected 1"
echo "OK: devdeck from the clone -> 1 pane (default)"

TITLES="$(tmux list-panes -t "$SESSION" -F '#{pane_title}' 2>/dev/null | sort | tr '\n' ' ' || true)"
[ "$TITLES" = "editor " ] || fail "unexpected pane titles: $TITLES"
echo "OK: pane title is the editor ($TITLES)"

# 2b) split4 in a window of the deck adds the 2x2 grid (editor + dev server,
#     logs, git), and toggles back down to one pane. The deck's own pane runs
#     the editor, so the toggle happens in a throwaway shell window instead.
NEW_WIN="$(tmux new-window -t "$SESSION" -n gridtest -c "$PROJ" -P -F '#{window_index}')"
GRID_WINDOW="$SESSION:$NEW_WIN"
echo "DEBUG new window: $GRID_WINDOW"
tmux list-windows -t "$SESSION" -F '#{window_index}:#{window_name}'
# Wait for the new window's pane to be ready before typing into it.
for _ in $(seq 1 40); do
    tmux list-panes -t "$GRID_WINDOW" -F '#{pane_dead}' 2>/dev/null | grep -qx '0' && break
    sleep 0.05
done
tmux send-keys -t "$GRID_WINDOW" "split4" Enter
sleep 1
GRID_COUNT="$(tmux list-panes -t "$GRID_WINDOW" 2>/dev/null | wc -l || true)"
if [ "$GRID_COUNT" -ne 4 ]; then
    echo "DEBUG windows: $(tmux list-windows -t "$SESSION" -F '#{window_index}:#{window_name} panes=#{panes}' 2>&1)"
    echo "DEBUG allpanes: $(tmux list-panes -a -F '#{session_name}:#{window_index}.#{pane_index} #{window_name} #{pane_current_command}' 2>&1)"
    echo "DEBUG grid window cmd: $(tmux display-message -p -t "$GRID_WINDOW" '#{pane_id} #{pane_current_command} #{pane_start_command}' 2>&1)"
    echo "DEBUG all windows: $(tmux list-windows -a -F '#{session_name}:#{window_index} #{window_name} panes=#{panes}' 2>&1)"
fi
[ "$GRID_COUNT" -eq 4 ] || fail "split4 in the deck's window made $GRID_COUNT panes, expected 4"
GRID_TITLES="$(tmux list-panes -t "$GRID_WINDOW" -F '#{pane_title}' 2>/dev/null | sort | tr '\n' ' ' || true)"
[ "$GRID_TITLES" = "dev server editor git logs " ] || fail "unexpected grid pane titles: $GRID_TITLES"
echo "OK: split4 in the deck's window -> 4 panes ($GRID_TITLES)"
tmux send-keys -t "$GRID_WINDOW" "split4" Enter
sleep 1
GRID_BACK="$(tmux list-panes -t "$GRID_WINDOW" 2>/dev/null | wc -l || true)"
[ "$GRID_BACK" -eq 1 ] || fail "split4 in the deck's window left $GRID_BACK panes, expected 1"
echo "OK: split4 in the deck's window toggles 4 -> 1 panes"
tmux kill-window -t "$GRID_WINDOW" 2>/dev/null || true

# 3) --kill through the same PATH lookup, naming the project directory.
( cd "$WORK" && PATH="$CLONE:$PATH" DEVDECK_SESSION="$SESSION" devdeck --kill "$PROJ" >/dev/null ) \
    || fail "devdeck --kill returned non-zero"
if tmux has-session -t "$SESSION" 2>/dev/null; then
    fail "session survived devdeck --kill"
fi
echo "OK: devdeck --kill closed the session"

# 4) split4 from the clone. It refuses to run outside tmux, so feed it to a
#    throwaway session's shell the way install.sh does.
tmux new-session -d -s "$SPLIT_SESSION" -x 200 -y 50 >/dev/null
tmux send-keys -t "$SPLIT_SESSION" "export PATH=\"$CLONE:\$PATH\"; split4" Enter
sleep 1.5
COUNT="$(tmux list-panes -t "$SPLIT_SESSION" 2>/dev/null | wc -l || true)"
[ "$COUNT" -eq 4 ] || fail "split4 from the clone made $COUNT panes, expected 4"
echo "OK: split4 from the clone -> 4 panes"

# 5) worktree from the clone against a throwaway git repo.
mkdir -p "$WT_PROJ"
git -C "$WT_PROJ" init -q || fail "could not init temp git repo"
git -C "$WT_PROJ" -c user.name=verify -c user.email=verify@example.invalid \
    commit -q --allow-empty -m init || fail "could not commit in temp git repo"
( cd "$WT_PROJ" && PATH="$CLONE:$PATH" worktree add task-1 >/dev/null ) \
    || fail "worktree add from the clone failed"
[ -d "$WORK/wtproj-task-1" ] || fail "worktree add did not create ../wtproj-task-1"
echo "OK: worktree from the clone -> ../wtproj-task-1"

# 6) agents standalone from the clone: 9 panes in 9 worktrees.
if command -v timeout >/dev/null; then
    ( cd "$WORK" && PATH="$CLONE:$PATH" AGENTS_SESSION="$AGENTS_SESSION" \
        AGENTS_CONFIG=/dev/null AGENT_CMD=: timeout 10 agents "$WT_PROJ" >/dev/null 2>&1 || true )
else
    ( cd "$WORK" && PATH="$CLONE:$PATH" AGENTS_SESSION="$AGENTS_SESSION" \
        AGENTS_CONFIG=/dev/null AGENT_CMD=: agents "$WT_PROJ" >/dev/null 2>&1 || true )
fi
AGENTS_COUNT="$(tmux list-panes -t "$AGENTS_SESSION" -F '#{pane_id}' 2>/dev/null | wc -l | tr -d ' ' || true)"
AGENTS_PATHS="$(tmux list-panes -t "$AGENTS_SESSION" -F '#{pane_current_path}' 2>/dev/null | sort -u | wc -l | tr -d ' ' || true)"
tmux kill-session -t "$AGENTS_SESSION" 2>/dev/null || true
[ "$AGENTS_COUNT" -eq 9 ] || fail "agents from the clone made $AGENTS_COUNT panes, expected 9"
[ "$AGENTS_PATHS" -eq 9 ] || fail "agents from the clone used $AGENTS_PATHS distinct pane dirs, expected 9 worktrees"
echo "OK: agents from the clone -> 9 panes in 9 worktrees"

# 7) agents --window inside an existing tmux session.
tmux new-session -d -s "$HOST_SESSION" -x 200 -y 50 >/dev/null
tmux send-keys -t "$HOST_SESSION" \
    "export PATH=\"$CLONE:\$PATH\"; AGENTS_CONFIG=/dev/null AGENT_CMD=: agents --window '$WT_PROJ'" Enter
WIN_COUNT=0
for _ in $(seq 1 20); do
    WIN_COUNT="$(tmux list-panes -t "$HOST_SESSION":agents -F '#{pane_id}' 2>/dev/null | wc -l | tr -d ' ' || true)"
    [ "$WIN_COUNT" -eq 9 ] && break
    sleep 0.25
done
HOST_WINDOWS="$(tmux list-windows -t "$HOST_SESSION" 2>/dev/null | wc -l | tr -d ' ' || true)"
WIN_PATHS="$(tmux list-panes -t "$HOST_SESSION":agents -F '#{pane_current_path}' 2>/dev/null | sort -u | wc -l | tr -d ' ' || true)"
tmux kill-session -t "$HOST_SESSION" 2>/dev/null || true
[ "${HOST_WINDOWS:-0}" -ge 2 ] || fail "agents --window did not add a window to the host session"
[ "$WIN_COUNT" -eq 9 ] || fail "agents --window from the clone made $WIN_COUNT panes, expected 9"
[ "$WIN_PATHS" -eq 9 ] || fail "agents --window from the clone used $WIN_PATHS distinct pane dirs, expected 9 worktrees"
echo "OK: agents --window from the clone -> 9-pane window in the host session"

# 8) cleanup from the clone removes the task worktrees but keeps the branches.
( cd "$WT_PROJ" && PATH="$CLONE:$PATH" worktree cleanup >/dev/null ) \
    || fail "worktree cleanup from the clone failed"
[ ! -d "$WORK/wtproj-task-1" ] || fail "worktree cleanup left ../wtproj-task-1"
LEFT="$(git -C "$WT_PROJ" worktree list --porcelain | grep -c '^worktree ' || true)"
[ "$LEFT" -eq 1 ] || fail "worktree cleanup left $LEFT worktrees, expected only the main checkout"
BRANCHES="$(git -C "$WT_PROJ" for-each-ref --format='%(refname:short)' refs/heads | grep -c '^task-' || true)"
[ "$BRANCHES" -ge 9 ] || fail "worktree cleanup deleted branches (found $BRANCHES task-* branches)"
echo "OK: worktree cleanup removed task worktrees, kept branches"

echo "all good — a fresh clone runs all four commands with only PATH set"
