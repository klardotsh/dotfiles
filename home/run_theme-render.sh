#!/bin/sh
# Render generated app colors for the current darkman mode after apply.
set -eu

mode=$(darkman get 2>/dev/null || true)
case "$mode" in
	light) ;;
	dark) ;;
	*) mode=dark ;;
esac

"$HOME/bin/theme-render" "$mode"
