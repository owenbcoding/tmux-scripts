#!/usr/bin/env bash
# tmux4 — toggle the current tmux window between one pane and a 2x2 grid of 4
#
#   split4        one pane  -> 2x2 grid (focus top-left)
#   split4        four panes -> back to the pane you started from

if [ -z "${TMUX:-}" ]; then
    echo "Not inside a tmux session. Start tmux first."
    exit 1
fi

# Window option remembering the pane the grid was built from, so toggling back
# returns you to that pane instead of whichever one happens to be active.
MARKER="@split4-pane"

WINDOW="$(tmux display -p '#{window_id}')"
PANE_COUNT="$(tmux list-panes -t "$WINDOW" -F '#{pane_id}' | wc -l | tr -d ' ')"

# ── One pane: build the 2x2 grid ────────────────────────────────
if [ "$PANE_COUNT" -eq 1 ]; then
    tmux set-option -w -t "$WINDOW" "$MARKER" "$(tmux display -p '#{pane_id}')"

    tmux split-window -h
    tmux split-window -v
    tmux select-pane -t '{top-right}'
    tmux split-window -v
    tmux select-layout tiled
    tmux select-pane -t '{top-left}'
    exit 0
fi

# ── Four panes: collapse back to the pane the grid came from ────
if [ "$PANE_COUNT" -eq 4 ]; then
    TARGET="$(tmux show-option -wqv -t "$WINDOW" "$MARKER" 2>/dev/null || true)"

    # The remembered pane may have been closed or moved since; fall back to the
    # active one so the toggle still works.
    if [ -z "$TARGET" ] || ! tmux list-panes -t "$WINDOW" -F '#{pane_id}' | grep -qxF "$TARGET"; then
        TARGET="$(tmux display -p '#{pane_id}')"
    fi

    tmux kill-pane -a -t "$TARGET"
    tmux select-pane -t "$TARGET"
    tmux set-option -wu -t "$WINDOW" "$MARKER"
    exit 0
fi

echo "split4: expected 1 or 4 panes in this window, found $PANE_COUNT" >&2
exit 1
