#!/usr/bin/env bash
# worktree — create and manage sibling git worktrees from any directory in a
# repository or one of its linked worktrees.
#
#   worktree add [NAME] [-b BRANCH]   create (or reuse) a worktree
#   worktree list                     list all worktrees
#   worktree path NAME                print a worktree's path
#   worktree remove NAME [--force]    remove a worktree (its branch is kept)
#   worktree cleanup [--force]        remove every task-* worktree (branches kept)
#   worktree root                     print the main checkout's path
#
# A simple NAME lives beside the main checkout as <repo>-<name>:
#   worktree add task-1               -> ../myproject-task-1  (branch task-1)
# A NAME containing a '/' is a path relative to the main checkout:
#   worktree add ../task-1 -b task-1  -> ../task-1            (branch task-1)
# With no NAME, add picks the next free task-N.

usage() {
    cat <<'EOF'
Usage:
  worktree [list]
  worktree add [NAME] [-b BRANCH] [-B BRANCH] [--force]
  worktree path NAME
  worktree remove NAME [--force]
  worktree cleanup [--force]
  worktree root
  worktree --help

Simple names create ../<repo>-<name>; names containing '/' are paths relative
to the main checkout. With no NAME, add picks the next free task-N.
cleanup removes every linked worktree whose branch is named task-* (branches
are kept).
EOF
}

die() {
    echo "worktree: $*" >&2
    exit 1
}

case "${1:-}" in
    -h|--help|help)
        usage
        exit 0
        ;;
esac

git rev-parse --is-inside-work-tree >/dev/null 2>&1 \
    || die "not inside a git repository"

# The first entry in `git worktree list --porcelain` is always the main
# checkout, even when this command is run from a linked worktree.
MAIN="$(git worktree list --porcelain | sed -n '1{s/^worktree //;p;}')"
[ -n "$MAIN" ] || die "could not find the main worktree"
MAIN="$(cd "$MAIN" && pwd -P)" || die "could not enter the main worktree: $MAIN"
PARENT="$(dirname "$MAIN")"
REPO_NAME="$(basename "$MAIN")"

# Print a directory's physical path if it exists, otherwise the path as given.
canon_existing() {
    local resolved
    if resolved="$(cd "$1" 2>/dev/null && pwd -P)"; then
        printf '%s\n' "$resolved"
    else
        printf '%s\n' "$1"
    fi
}

# Resolve a user-supplied name to a path. Paths are anchored at the main
# checkout so `worktree add ../task-2` means the same thing from every worktree.
target_for() {
    case "$1" in
        */*)
            case "$1" in
                /*) printf '%s\n' "$1" ;;
                *) printf '%s\n' "$MAIN/$1" ;;
            esac
            ;;
        *)
            printf '%s\n' "$PARENT/$REPO_NAME-$1"
            ;;
    esac
}

# Print the registered worktree at PATH, if there is one.
find_worktree() {
    local want path line
    want="$(canon_existing "$1")"
    while IFS= read -r line; do
        case "$line" in
            "worktree "*)
                path="${line#worktree }"
                if [ "$(canon_existing "$path")" = "$want" ]; then
                    printf '%s\n' "$path"
                    return 0
                fi
                ;;
        esac
    done < <(git -C "$MAIN" worktree list --porcelain)
    return 1
}

# Print the worktree that currently has branch BRANCH checked out, if any.
# Simple names use this so `worktree add task-1` reuses an existing task-1
# worktree even if it was created by hand at a different sibling path.
find_branch_worktree() {
    local want="refs/heads/$1" path="" line
    while IFS= read -r line; do
        case "$line" in
            "worktree "*) path="${line#worktree }" ;;
            "branch $want")
                if [ -n "$path" ]; then
                    printf '%s\n' "$path"
                    return 0
                fi
                ;;
            "") path="" ;;
        esac
    done < <(git -C "$MAIN" worktree list --porcelain)
    return 1
}

# True for a simple name (task-1), false for a path (../task-1 or /tmp/task-1).
is_simple_name() {
    case "$1" in
        */*) return 1 ;;
        *) return 0 ;;
    esac
}

next_name() {
    local n=1 name candidate
    while :; do
        name="task-$n"
        candidate="$(target_for "$name")"
        if [ ! -e "$candidate" ] && [ ! -L "$candidate" ] \
            && ! find_worktree "$candidate" >/dev/null \
            && ! git -C "$MAIN" show-ref --verify --quiet "refs/heads/$name"; then
            printf '%s\n' "$name"
            return 0
        fi
        n=$((n + 1))
    done
}

cmd_add() {
    local name="" branch="" branch_flag="-b" force=0
    local target exist extra=()

    while [ "$#" -gt 0 ]; do
        case "$1" in
            -b|-B)
                [ "$#" -ge 2 ] || die "$1 needs a branch name"
                branch="$2"
                [ "$1" = "-B" ] && branch_flag="-B"
                shift 2
                ;;
            -f|--force)
                force=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            --)
                shift
                [ "$#" -le 1 ] || die "only one worktree name/path is allowed"
                if [ "$#" -eq 1 ]; then
                    [ -z "$name" ] || die "only one worktree name/path is allowed"
                    name="$1"
                fi
                shift
                ;;
            -*)
                die "unknown option '$1' (try 'worktree --help')"
                ;;
            *)
                [ -z "$name" ] || die "unexpected argument '$1' (try 'worktree --help')"
                name="$1"
                shift
                ;;
        esac
    done

    if [ -z "$name" ]; then
        if [ -n "$branch" ]; then
            case "$branch" in
                */*) die "branch '$branch' contains '/', so pass an explicit worktree path (for example '../$branch')" ;;
            esac
            name="$branch"
        else
            name="$(next_name)"
        fi
    fi

    # A simple name means "the worktree for this task". If its branch is
    # already checked out somewhere, reuse that worktree rather than trying to
    # create a second checkout of the same branch.
    if is_simple_name "$name" && { [ -z "$branch" ] || [ "$branch" = "$name" ]; }; then
        if exist="$(find_branch_worktree "$name")"; then
            printf 'worktree: %s already exists at %s\n' "$name" "$exist"
            return 0
        fi
    fi

    target="$(target_for "$name")"

    if exist="$(find_worktree "$target")"; then
        printf 'worktree: %s already exists at %s\n' "$name" "$exist"
        return 0
    fi
    if [ -e "$target" ] || [ -L "$target" ]; then
        die "path exists but is not a registered worktree: $target"
    fi

    if [ -z "$branch" ]; then
        if is_simple_name "$name"; then
            branch="$name"
        else
            branch="$(basename "$target")"
        fi
    fi
    [ "$force" -eq 1 ] && extra=(--force)

    if git -C "$MAIN" show-ref --verify --quiet "refs/heads/$branch"; then
        if [ "$branch_flag" = "-B" ]; then
            git -C "$MAIN" worktree add "${extra[@]}" -B "$branch" -- "$target" \
                || die "could not add worktree '$name'"
        else
            git -C "$MAIN" worktree add "${extra[@]}" -- "$target" "$branch" \
                || die "could not add worktree '$name'"
        fi
    else
        git -C "$MAIN" worktree add "${extra[@]}" "$branch_flag" "$branch" -- "$target" \
            || die "could not add worktree '$name'"
    fi

    exist="$(find_worktree "$target")" \
        || die "worktree was created but could not be found: $target"
    printf 'worktree: %s -> %s (branch %s)\n' "$name" "$exist" "$branch"
}

cmd_path() {
    [ "$#" -eq 1 ] || die "usage: worktree path NAME"
    local target exist
    if is_simple_name "$1" && exist="$(find_branch_worktree "$1")"; then
        printf '%s\n' "$exist"
        return 0
    fi
    target="$(target_for "$1")"
    if exist="$(find_worktree "$target")"; then
        printf '%s\n' "$exist"
    else
        die "no worktree named '$1'"
    fi
}

cmd_remove() {
    [ "$#" -ge 1 ] || die "usage: worktree remove NAME [--force]"
    local name="$1" target exist
    shift
    if is_simple_name "$name" && exist="$(find_branch_worktree "$name")"; then
        :
    else
        target="$(target_for "$name")"
        exist="$(find_worktree "$target")" || die "no worktree named '$name'"
    fi
    if [ "$(canon_existing "$exist")" = "$MAIN" ]; then
        die "refusing to remove the main worktree"
    fi
    git -C "$MAIN" worktree remove "$@" "$exist" \
        || die "could not remove worktree '$name' (use --force to discard changes)"
    printf 'worktree: removed %s (%s)\n' "$name" "$exist"
}

cmd_cleanup() {
    local force=0 args=()
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -f|--force)
                force=1
                shift
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                die "usage: worktree cleanup [--force]"
                ;;
        esac
    done

    local path="" branch="" line i removed=0 failed=0
    local -a targets=() target_branches=()

    # Read every registered worktree and keep the linked ones whose branch is
    # task-*. The main checkout is never touched even if its branch is task-*.
    while IFS= read -r line; do
        case "$line" in
            "worktree "*) path="${line#worktree }" ;;
            "branch refs/heads/"*) branch="${line#branch refs/heads/}" ;;
            "")
                if [ -n "$path" ] && [ -n "$branch" ] \
                    && [ "$(canon_existing "$path")" != "$MAIN" ]; then
                    case "$branch" in
                        task-*)
                            targets+=("$path")
                            target_branches+=("$branch")
                            ;;
                    esac
                fi
                path=""
                branch=""
                ;;
        esac
    done < <(git -C "$MAIN" worktree list --porcelain; printf '\n')

    for i in "${!targets[@]}"; do
        args=()
        [ "$force" -eq 1 ] && args=(--force)
        if git -C "$MAIN" worktree remove "${args[@]}" -- "${targets[$i]}"; then
            printf 'worktree: removed %s (%s)\n' "${target_branches[$i]}" "${targets[$i]}"
            removed=$((removed + 1))
        else
            printf 'worktree: could not remove %s (%s); use --force to discard changes\n' \
                "${target_branches[$i]}" "${targets[$i]}" >&2
            failed=1
        fi
    done

    git -C "$MAIN" worktree prune >/dev/null 2>&1 || true
    if [ "$removed" -eq 0 ] && [ "$failed" -eq 0 ]; then
        echo "worktree: nothing to clean up"
    fi
    [ "$failed" -eq 0 ] || exit 1
}

COMMAND="${1:-list}"
[ "$#" -gt 0 ] && shift

case "$COMMAND" in
    add)
        cmd_add "$@"
        ;;
    list)
        [ "$#" -eq 0 ] || die "usage: worktree list"
        git -C "$MAIN" worktree list
        ;;
    path)
        cmd_path "$@"
        ;;
    remove|rm)
        cmd_remove "$@"
        ;;
    cleanup)
        cmd_cleanup "$@"
        ;;
    root)
        [ "$#" -eq 0 ] || die "usage: worktree root"
        printf '%s\n' "$MAIN"
        ;;
    *)
        die "unknown command '$COMMAND' (try 'worktree --help')"
        ;;
esac
