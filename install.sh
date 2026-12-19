#!/usr/bin/env bash
# install.sh — install devdeck, split4, worktree + agents to ~/.local/bin and
# the hacker vim theme from vim-theme/, then verify each command works.
#
# Usage:
#   ./install.sh                 # install + verify
#   ./install.sh --no-verify     # install only
#   ./install.sh --no-vim-theme  # skip the vim colorscheme
#   ./install.sh --uninstall     # remove installed commands
#
# After `git pull` on another machine, just re-run `./install.sh` and all
# commands work the same there.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PREFIX="${PREFIX:-$HOME/.local/bin}"
VERIFY=1
VIM_THEME=1

for arg in "$@"; do
    case "$arg" in
        --no-verify) VERIFY=0 ;;
        --no-vim-theme) VIM_THEME=0 ;;
        --uninstall)
            rm -f "$PREFIX/devdeck" "$PREFIX/split4" "$PREFIX/worktree" "$PREFIX/agents"
            rm -f "$HOME/.vim/colors/hacker.vim"
            echo "uninstalled devdeck, split4, worktree + agents from $PREFIX"
            echo "removed ~/.vim/colors/hacker.vim (the colorscheme line in ~/.vimrc stays)"
            exit 0
            ;;
        -h|--help)
            sed -n '1,12p' "$0"
            exit 0
            ;;
        *)
            echo "install.sh: unknown option '$arg' (try --help)" >&2
            exit 1
            ;;
    esac
done

# ── Preconditions ──────────────────────────────────────────────
command -v tmux >/dev/null || { echo "install.sh: tmux not found — install tmux 3.0+ first" >&2; exit 1; }
TMUX_VS="$(tmux -V | grep -oE '[0-9]+\.[0-9]+' | head -1)"
TMUX_MAJOR="${TMUX_VS%%.*}"
if [ "${TMUX_MAJOR:-0}" -lt 3 ]; then
    echo "install.sh: tmux $TMUX_VS found, 3.0+ required" >&2
    exit 1
fi
command -v git >/dev/null || { echo "install.sh: git not found — install git first" >&2; exit 1; }

mkdir -p "$PREFIX"
install -m 755 "$REPO_DIR/devdeck.sh" "$PREFIX/devdeck"
install -m 755 "$REPO_DIR/split4.sh" "$PREFIX/split4"
install -m 755 "$REPO_DIR/worktree.sh" "$PREFIX/worktree"
install -m 755 "$REPO_DIR/agents.sh" "$PREFIX/agents"
echo "installed: $PREFIX/devdeck  $PREFIX/split4  $PREFIX/worktree  $PREFIX/agents"

# ── Vim theme ──────────────────────────────────────────────────
# vim-theme/ ships with the clone, so a fresh machine sets the editor's default
# colorscheme without fetching anything. The installer backs up ~/.vimrc and
# only appends its block when `colorscheme hacker` is missing.
if [ "$VIM_THEME" -eq 1 ]; then
    bash "$REPO_DIR/vim-theme/install.sh"
else
    echo "skip vim theme (--no-vim-theme)"
fi

# Warn (don't fail) if the bin dir isn't on PATH yet.
case ":$PATH:" in
    *":$PREFIX:"*) ;;
    *)
        echo "note: $PREFIX is not on your PATH."
        echo "add this to ~/.bashrc (or ~/.zshrc):"
        echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
        ;;
esac

if [ "$VERIFY" -eq 0 ]; then
    echo "skip verification (--no-verify)"
    exit 0
fi

# ── Verification: prove each installed script builds working panes ──
fail() { echo "verify FAILED: $1" >&2; exit 1; }

# 1) Syntax check every installed script.
bash -n "$PREFIX/devdeck" || fail "devdeck has a syntax error"
bash -n "$PREFIX/split4" || fail "split4 has a syntax error"
bash -n "$PREFIX/worktree" || fail "worktree has a syntax error"
bash -n "$PREFIX/agents" || fail "agents has a syntax error"

# 2) split4: run it inside a throwaway detached session, expect 4 panes, then
#    run it again and expect it to toggle back down to 1.
tmux kill-session -t verify-split4 2>/dev/null || true
tmux new-session -d -s verify-split4 -x 200 -y 50 >/dev/null
# The script refuses to run outside tmux, so feed it to the session's shell.
tmux send-keys -t verify-split4 "$PREFIX/split4" Enter
sleep 1
SPLIT4_COUNT="$(tmux list-panes -t verify-split4 2>/dev/null | wc -l)"
[ "$SPLIT4_COUNT" -eq 4 ] || fail "split4 made $SPLIT4_COUNT panes, expected 4"
tmux send-keys -t verify-split4 "$PREFIX/split4" Enter
sleep 1
SPLIT4_BACK="$(tmux list-panes -t verify-split4 2>/dev/null | wc -l)"
tmux kill-session -t verify-split4 2>/dev/null || true
[ "$SPLIT4_BACK" -eq 1 ] || fail "split4 toggle left $SPLIT4_BACK panes, expected 1"
echo "verify split4: OK (toggles 1 -> 4 -> 1 panes)"

# 3) devdeck: run it against a temp dir. It ends in `attach`, which fails
# without a terminal — that's fine; the detached session should be left
# behind with one pane (the editor). Run with a short timeout so the failed
# attach can't hang us.
# A fixed session name keeps the test independent of the temp dir's basename.
VERIFY_SESSION="verify-devdeck"
tmux kill-session -t "$VERIFY_SESSION" 2>/dev/null || true
TMPDIR_VERIFY="$(mktemp -d)"
if command -v timeout >/dev/null; then
    DEVDECK_SESSION="$VERIFY_SESSION" timeout 10 "$PREFIX/devdeck" "$TMPDIR_VERIFY" >/dev/null 2>&1 || true
else
    DEVDECK_SESSION="$VERIFY_SESSION" "$PREFIX/devdeck" "$TMPDIR_VERIFY" >/dev/null 2>&1 || true
fi
rmdir "$TMPDIR_VERIFY" 2>/dev/null || true
tmux has-session -t "$VERIFY_SESSION" 2>/dev/null || fail "devdeck did not create session '$VERIFY_SESSION'"
DEVDECK_COUNT="$(tmux list-panes -t "$VERIFY_SESSION" 2>/dev/null | wc -l)"
tmux kill-session -t "$VERIFY_SESSION" 2>/dev/null || true
[ "$DEVDECK_COUNT" -eq 1 ] || fail "devdeck made $DEVDECK_COUNT panes, expected 1"
echo "verify devdeck: OK (1 pane, session '$VERIFY_SESSION')"

# 3b) split4 inside that deck: the grid is split4's job, and toggling it back
#     proves the remembered pane returns you to the editor.
DEVDECK_GRID="verify-devdeck-grid"
tmux kill-session -t "$DEVDECK_GRID" 2>/dev/null || true
TMPDIR_GRID="$(mktemp -d)"
DEVDECK_SESSION="$DEVDECK_GRID" timeout 10 "$PREFIX/devdeck" "$TMPDIR_GRID" >/dev/null 2>&1 || true
tmux send-keys -t "$DEVDECK_GRID" "$PREFIX/split4" Enter
sleep 1
GRID_COUNT="$(tmux list-panes -t "$DEVDECK_GRID" 2>/dev/null | wc -l)"
tmux send-keys -t "$DEVDECK_GRID" "$PREFIX/split4" Enter
sleep 1
GRID_BACK="$(tmux list-panes -t "$DEVDECK_GRID" 2>/dev/null | wc -l)"
tmux kill-session -t "$DEVDECK_GRID" 2>/dev/null || true
rmdir "$TMPDIR_GRID" 2>/dev/null || true
[ "$GRID_COUNT" -eq 4 ] || fail "split4 inside the deck made $GRID_COUNT panes, expected 4"
[ "$GRID_BACK" -eq 1 ] || fail "split4 in the deck left $GRID_BACK panes, expected 1"
echo "verify devdeck + split4: OK (one pane -> 4 grid -> back to 1)"

# 4) devdeck projects get their own sessions: two dirs -> two sessions.
PROJ_A="$(mktemp -d)"; PROJ_B="$(mktemp -d)"
SESS_A="deck-$(basename "$PROJ_A")"; SESS_A="${SESS_A//[!a-zA-Z0-9_-]/-}"
SESS_B="deck-$(basename "$PROJ_B")"; SESS_B="${SESS_B//[!a-zA-Z0-9_-]/-}"
tmux kill-session -t "$SESS_A" 2>/dev/null || true
tmux kill-session -t "$SESS_B" 2>/dev/null || true
if command -v timeout >/dev/null; then
    timeout 10 "$PREFIX/devdeck" "$PROJ_A" >/dev/null 2>&1 || true
    timeout 10 "$PREFIX/devdeck" "$PROJ_B" >/dev/null 2>&1 || true
else
    "$PREFIX/devdeck" "$PROJ_A" >/dev/null 2>&1 || true
    "$PREFIX/devdeck" "$PROJ_B" >/dev/null 2>&1 || true
fi
COUNT_A="$(tmux list-panes -t "$SESS_A" 2>/dev/null | wc -l)"
COUNT_B="$(tmux list-panes -t "$SESS_B" 2>/dev/null | wc -l)"
# --kill resolves the session from the directory, so run it before rmdir.
"$PREFIX/devdeck" --kill "$PROJ_A" >/dev/null 2>&1 || tmux kill-session -t "$SESS_A" 2>/dev/null || true
"$PREFIX/devdeck" --kill "$PROJ_B" >/dev/null 2>&1 || tmux kill-session -t "$SESS_B" 2>/dev/null || true
rmdir "$PROJ_A" "$PROJ_B" 2>/dev/null || true
tmux kill-session -t "$SESS_B" 2>/dev/null || true
([ "$COUNT_A" -eq 4 ] && [ "$COUNT_B" -eq 4 ]) || fail "per-project decks made $COUNT_A/$COUNT_B panes, expected 4/4"
echo "verify devdeck projects: OK (two dirs -> two 4-pane sessions)"

# 5) worktree + agents: create a throwaway repo, make worktrees from both the
#    main checkout and a linked one, then let agents build its nine panes.
WT_TMP="$(mktemp -d)"
mkdir -p "$WT_TMP/proj"
git -C "$WT_TMP/proj" init -q || { rm -rf "$WT_TMP"; fail "could not init temp git repo"; }
git -C "$WT_TMP/proj" -c user.name=verify -c user.email=verify@example.invalid \
    commit -q --allow-empty -m init || { rm -rf "$WT_TMP"; fail "could not commit in temp git repo"; }
( cd "$WT_TMP/proj" && "$PREFIX/worktree" add task-1 >/dev/null ) \
    || { rm -rf "$WT_TMP"; fail "worktree add task-1 failed"; }
[ -d "$WT_TMP/proj-task-1" ] \
    || { rm -rf "$WT_TMP"; fail "worktree add task-1 did not create ../proj-task-1"; }
( cd "$WT_TMP/proj-task-1" && "$PREFIX/worktree" add ../task-explicit -b task-explicit >/dev/null ) \
    || { rm -rf "$WT_TMP"; fail "worktree add from a linked worktree failed"; }
[ -d "$WT_TMP/task-explicit" ] \
    || { rm -rf "$WT_TMP"; fail "explicit worktree was not created beside the main checkout"; }
( cd "$WT_TMP/proj-task-1" && [ "$("$PREFIX/worktree" root)" = "$(cd "$WT_TMP/proj" && pwd -P)" ] ) \
    || { rm -rf "$WT_TMP"; fail "worktree root did not resolve to the main checkout"; }
echo "verify worktree: OK (simple + explicit worktrees, resolved from a linked checkout)"

AGENTS_VERIFY_SESSION="verify-agents"
tmux kill-session -t "$AGENTS_VERIFY_SESSION" 2>/dev/null || true
if command -v timeout >/dev/null; then
    AGENTS_SESSION="$AGENTS_VERIFY_SESSION" AGENTS_CONFIG=/dev/null AGENT_CMD=":" \
        timeout 10 "$PREFIX/agents" "$WT_TMP/proj" >/dev/null 2>&1 || true
else
    AGENTS_SESSION="$AGENTS_VERIFY_SESSION" AGENTS_CONFIG=/dev/null AGENT_CMD=":" \
        "$PREFIX/agents" "$WT_TMP/proj" >/dev/null 2>&1 || true
fi
if ! tmux has-session -t "$AGENTS_VERIFY_SESSION" 2>/dev/null; then
    rm -rf "$WT_TMP"
    fail "agents did not create session '$AGENTS_VERIFY_SESSION'"
fi
AGENTS_COUNT="$(tmux list-panes -t "$AGENTS_VERIFY_SESSION" -F '#{pane_id}' 2>/dev/null | wc -l | tr -d ' ')"
AGENTS_PATHS="$(tmux list-panes -t "$AGENTS_VERIFY_SESSION" -F '#{pane_current_path}' 2>/dev/null | sort -u | wc -l | tr -d ' ')"
tmux kill-session -t "$AGENTS_VERIFY_SESSION" 2>/dev/null || true
[ "$AGENTS_COUNT" -eq 9 ] || { rm -rf "$WT_TMP"; fail "agents made $AGENTS_COUNT panes, expected 9"; }
[ "$AGENTS_PATHS" -eq 9 ] || { rm -rf "$WT_TMP"; fail "agents used $AGENTS_PATHS distinct pane dirs, expected 9 worktrees"; }
echo "verify agents: OK (9 panes, one worktree each, session '$AGENTS_VERIFY_SESSION')"

# 5b) in-session window mode: run agents --window inside a throwaway session.
HOST_SESSION="verify-agents-host"
tmux kill-session -t "$HOST_SESSION" 2>/dev/null || true
tmux new-session -d -s "$HOST_SESSION" -x 200 -y 50 >/dev/null
tmux send-keys -t "$HOST_SESSION" \
    "AGENTS_CONFIG=/dev/null AGENT_CMD=: '$PREFIX/agents' --window '$WT_TMP/proj'" Enter
AGENTS_WIN_COUNT=0
for _ in $(seq 1 20); do
    AGENTS_WIN_COUNT="$(tmux list-panes -t "$HOST_SESSION":agents -F '#{pane_id}' 2>/dev/null | wc -l | tr -d ' ' || true)"
    [ "$AGENTS_WIN_COUNT" -eq 9 ] && break
    sleep 0.25
done
HOST_WINDOWS="$(tmux list-windows -t "$HOST_SESSION" 2>/dev/null | wc -l | tr -d ' ' || true)"
AGENTS_WIN_PATHS="$(tmux list-panes -t "$HOST_SESSION":agents -F '#{pane_current_path}' 2>/dev/null | sort -u | wc -l | tr -d ' ' || true)"
tmux kill-session -t "$HOST_SESSION" 2>/dev/null || true
[ "${HOST_WINDOWS:-0}" -ge 2 ] || { rm -rf "$WT_TMP"; fail "agents --window did not add a window to the host session"; }
[ "$AGENTS_WIN_COUNT" -eq 9 ] || { rm -rf "$WT_TMP"; fail "agents --window made $AGENTS_WIN_COUNT panes, expected 9"; }
[ "$AGENTS_WIN_PATHS" -eq 9 ] || { rm -rf "$WT_TMP"; fail "agents --window used $AGENTS_WIN_PATHS distinct pane dirs, expected 9 worktrees"; }
echo "verify agents --window: OK (9 panes in a new window of the host session)"

# 5c) cleanup removes every task-* worktree while keeping the branches.
( cd "$WT_TMP/proj" && "$PREFIX/worktree" cleanup >/dev/null ) \
    || { rm -rf "$WT_TMP"; fail "worktree cleanup failed"; }
WT_LEFT="$(git -C "$WT_TMP/proj" worktree list --porcelain | grep -c '^worktree ' || true)"
WT_BRANCHES="$(git -C "$WT_TMP/proj" for-each-ref --format='%(refname:short)' refs/heads | grep -c '^task-' || true)"
[ "$WT_LEFT" -eq 1 ] || { rm -rf "$WT_TMP"; fail "worktree cleanup left $WT_LEFT worktrees, expected only the main checkout"; }
[ "$WT_BRANCHES" -ge 9 ] || { rm -rf "$WT_TMP"; fail "worktree cleanup deleted branches (found $WT_BRANCHES task-* branches)"; }
echo "verify worktree cleanup: OK (removed task-* checkouts, kept branches)"
rm -rf "$WT_TMP"

# 6) vim theme: a headless vim reports the colorscheme as active.
if [ "$VIM_THEME" -eq 1 ]; then
    if ! command -v vim >/dev/null; then
        echo "verify vim theme: SKIPPED (vim not installed)"
    elif vim -Nu "$HOME/.vimrc" -es -S /dev/stdin >/dev/null 2>&1 <<'VIMTEST'
set nomore
if get(g:, 'colors_name', '') !=# 'hacker'
  cquit 1
endif
qa!
VIMTEST
    then
        echo "verify vim theme: OK (colors_name=hacker)"
    else
        fail "vim did not load the hacker colorscheme"
    fi
fi

echo "all good — re-run ./install.sh after every git pull."
