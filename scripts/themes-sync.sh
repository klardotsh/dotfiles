#!/bin/sh
set -eu

if [ "$#" -ne 2 ]; then
    printf 'usage: %s THEMES_DIR THEMES_REPO\n' "$0" >&2
    exit 2
fi

themes_dir=$1
themes_repo=$2

if [ -d "$themes_dir/.git" ]; then
    if git -C "$themes_dir" fetch --quiet --depth 1 --no-tags origin 2>/dev/null; then
        git -C "$themes_dir" reset --hard FETCH_HEAD >/dev/null
    else
        printf 'warning: could not update %s; using cached themes\n' "$themes_dir" >&2
    fi
else
    if ! git clone --quiet --depth 1 --filter=blob:none --sparse "$themes_repo" "$themes_dir"; then
        printf '%s\n' 'error: no cached theme checkout and clone failed' >&2
        exit 1
    fi
    git -C "$themes_dir" sparse-checkout set ghostty >/dev/null
fi
