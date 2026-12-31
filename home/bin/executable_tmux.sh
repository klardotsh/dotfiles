#!/bin/sh

# Attach to a tmux session, or reuse/create a helper session.
# With no SESSION-NAME, choose a session with a dmenu-compatible picker.

default_picker='fzf --height=100% --reverse --no-info --prompt="session> " --delimiter="\t" --with-nth=2,3 --accept-nth=2 --preview="tmux capture-pane -ep -t {1}:" --preview-window="right,60%" --header="Enter: attach | Esc: cancel"'

die()
{
    printf '%s\n' "$*" >&2
    exit 1
}

usage()
{
    printf '%s\n' \
        "Usage: ${0##*/} [OPTION]... [SESSION-NAME]" \
        '' \
        'Attach to SESSION-NAME.' \
        'With no SESSION-NAME, open the session picker.' \
        '' \
        'Options:' \
        '  -h, --help             Show this help and exit' \
        '  -l, --list             Choose a session from the picker' \
        '  -p, --picker=COMMAND   Picker command (default: fzf)' \
        '      --clean            Kill unattached BASE-N helper sessions' \
        '                         for SESSION-NAME, after confirmation' \
        '      --                 End option parsing' \
        '' \
        'Environment:' \
        '  TMUX_SESSION_PICKER    dmenu-compatible picker command. It must' \
        '                         read items from stdin and write the' \
        '                         selection to stdout. It must exit nonzero' \
        '                         when canceled. It is run with sh -c.' \
        '                         Examples:' \
        '                           fzf' \
        '                           dmenu' \
        '                           fuzzel --dmenu' \
        '' \
        'Examples:' \
        '  tmux.sh work' \
        '  tmux.sh' \
        '  tmux.sh --clean work'
}

die_with_usage()
{
    if [ "$#" -gt 0 ]; then
        printf 'Error: %s\n' "$*" >&2
    fi
    usage >&2
    exit 1
}

require_tmux()
{
    command -v tmux >/dev/null 2>&1 || die 'tmux is not installed'
}

session_exists()
{
    [ -n "$(session_id_for_name "$1")" ]
}

session_has_clients()
{
    client_session=$1
    client_id=$(session_id_for_name "$client_session")
    [ -n "$client_id" ] || return 1
    [ -n "$(tmux list-clients -t "$client_id" -F '#{client_name}' 2>/dev/null)" ]
}

session_id_for_name()
{
    name=$1
    tab=$(printf '\t')
    tmux list-sessions -F "#{session_id}${tab}#{session_name}" 2>/dev/null |
        SESSION_NAME="$name" awk -F"$tab" '
            $2 == ENVIRON["SESSION_NAME"] { print $1; exit }'
}

list_slave_sessions()
{
    base=$1
    tmux list-sessions -F '#{session_name}' 2>/dev/null |
        BASE="$base" awk '
            BEGIN { prefix = ENVIRON["BASE"] "-" }
            index($0, prefix) == 1 {
                number = substr($0, length(prefix) + 1)
                if (number ~ /^[0-9]+$/) print $0
            }'
}

find_available_slave_session()
{
    base=$1
    list_slave_sessions "$base" | while IFS= read -r name; do
        if ! session_has_clients "$name"; then
            printf '%s\n' "$name"
            break
        fi
    done
}

next_slave_number()
{
    base=$1
    list_slave_sessions "$base" |
        awk -F- 'BEGIN { max = 0 } { number = $NF + 0; if (number > max) max = number } END { print max + 1 }'
}

new_session_name()
{
    base=$1
    printf '%s-%s\n' "$base" "$(next_slave_number "$base")"
}

get_slave_session_name()
{
    base=$1
    name=$(find_available_slave_session "$base")
    if [ -n "$name" ]; then
        printf '%s\n' "$name"
        return 0
    fi

    name=$(new_session_name "$base")
    base_id=$(session_id_for_name "$base")
    [ -n "$base_id" ] || die "cannot find session: $base"
    tmux new-session -d -t "$base_id" -s "$name" ||
        die "cannot create helper session: $name"
    printf '%s\n' "$name"
}

attach_or_switch()
{
    target=$1
    target_id=$(session_id_for_name "$target")
    [ -n "$target_id" ] || die "cannot find session: $target"
    if [ -n "${TMUX:-}" ]; then
        tmux switch-client -t "$target_id"
    else
        exec tmux attach-session -t "$target_id"
    fi
}

create_base_session()
{
    base=$1
    if [ -n "${TMUX:-}" ]; then
        tmux new-session -d -s "$base" ||
            die "cannot create session: $base"
        attach_or_switch "$base"
    else
        exec tmux new-session -s "$base"
    fi
}

attach_session()
{
    base=$1
    if session_exists "$base"; then
        if ! session_has_clients "$base"; then
            attach_or_switch "$base"
        else
            attach_or_switch "$(get_slave_session_name "$base")"
        fi
    else
        create_base_session "$base"
    fi
}

build_fzf_input()
{
    tab=$(printf '\t')
    current_session=
    if [ -n "${TMUX:-}" ]; then
        current_session=$(tmux display-message -p '#{session_name}' 2>/dev/null)
    fi

    tmux list-sessions -F "#{session_id}${tab}#{session_name}${tab}#{session_attached}${tab}#{session_windows}" 2>/dev/null |
        while IFS="$tab" read -r id name attached windows; do
            if [ "$name" = "$current_session" ]; then
                marker='*'
            else
                marker=' '
            fi
            printf '%s\t%s\t%s %s attached, %s windows\n' \
                "$id" "$name" "$marker" "$attached" "$windows"
        done
}

pick_session()
{
    session_names=$(tmux list-sessions -F '#{session_name}' 2>/dev/null) ||
        die 'No tmux server is running. Pass SESSION-NAME to create a session.'
    [ -n "$session_names" ] ||
        die 'No tmux sessions. Pass SESSION-NAME to create a session.'

    if [ -n "$picker_cmd" ]; then
        use_builtin_picker=0
    elif [ -n "${TMUX_SESSION_PICKER:-}" ]; then
        picker_cmd=$TMUX_SESSION_PICKER
        use_builtin_picker=0
    else
        picker_cmd=$default_picker
        use_builtin_picker=1
    fi

    if [ "$use_builtin_picker" -eq 1 ]; then
        picker_input=$(build_fzf_input)
    else
        picker_input=$session_names
    fi

    picker_output=$(printf '%s\n' "$picker_input" | sh -c "$picker_cmd")
    picker_status=$?
    case "$picker_status" in
        0) ;;
        1 | 130) exit 0 ;;
        127) die "picker command not found: $picker_cmd" ;;
        *) die "picker failed with status $picker_status: $picker_cmd" ;;
    esac

    selection=$(printf '%s\n' "$picker_output" | tail -n 1)
    [ -n "$selection" ] || exit 0

    printf '%s\n' "$session_names" |
        grep -Fqx -e "$selection" ||
        die "invalid session selected: $selection"

    attach_or_switch "$selection"
}

clean_helper_sessions()
{
    base=$1
    tmux list-sessions >/dev/null 2>&1 ||
        die 'No tmux server is running.'
    unattached=$(list_slave_sessions "$base" | while IFS= read -r name; do
        if ! session_has_clients "$name"; then
            printf '%s\n' "$name"
        fi
    done)

    if [ -z "$unattached" ]; then
        printf 'No unattached helper sessions for %s.\n' "$base" >&2
        return 0
    fi

    printf 'Unattached helper sessions for %s:\n' "$base" >&2
    printf '%s\n' "$unattached" | while IFS= read -r name; do
        printf '  %s\n' "$name" >&2
    done

    printf 'Are you sure? [y/N] ' >&2
    answer=
    read -r answer || true
    case "$answer" in
        [yY] | [yY][eE][sS]) ;;
        *)
            printf '%s\n' 'Aborted.' >&2
            return 1
            ;;
    esac

    printf '%s\n' "$unattached" | while IFS= read -r name; do
        if session_has_clients "$name"; then
            printf 'Skipping %s (now attached).\n' "$name" >&2
        else
            kill_id=$(session_id_for_name "$name")
            if [ -z "$kill_id" ] ||
                ! tmux kill-session -t "$kill_id" 2>/dev/null; then
                printf 'Failed to kill %s.\n' "$name" >&2
            fi
        fi
    done
    return 0
}

main()
{
    mode=attach
    clean=0
    picker_cmd=
    session_name=

    while [ "$#" -gt 0 ]; do
        case "$1" in
            -h | --help)
                usage
                exit 0
                ;;
            -l | --list)
                mode=pick
                ;;
            -p | --picker)
                [ "$#" -ge 2 ] || die_with_usage "option $1 requires an argument"
                picker_cmd=$2
                [ -n "$picker_cmd" ] || die_with_usage 'picker command is empty'
                shift
                ;;
            --picker=*)
                picker_cmd=${1#*=}
                [ -n "$picker_cmd" ] || die_with_usage 'picker command is empty'
                ;;
            --clean)
                clean=1
                ;;
            --)
                shift
                break
                ;;
            -*)
                die_with_usage "unknown option: $1"
                ;;
            *)
                break
                ;;
        esac
        shift
    done

    [ "$#" -le 1 ] || die_with_usage 'too many arguments'
    if [ "$#" -eq 1 ]; then
        session_name=$1
    fi

    if [ "$clean" -eq 1 ]; then
        [ -n "$session_name" ] || die_with_usage '--clean requires SESSION-NAME'
        [ "$mode" = attach ] || die_with_usage '--clean cannot be combined with --list'
        require_tmux
        clean_helper_sessions "$session_name"
        exit
    fi

    if [ -z "$session_name" ]; then
        require_tmux
        pick_session
        exit 0
    fi

    [ "$mode" = attach ] || die_with_usage '--list cannot be combined with SESSION-NAME'
    require_tmux
    attach_session "$session_name"
}

main "$@"
