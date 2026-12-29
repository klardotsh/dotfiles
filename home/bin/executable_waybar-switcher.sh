#!/usr/bin/env bash
# Output one Waybar switcher button with its niri keybind tooltip.
set -u

case "${1:-}" in
	overview)
		icon=$'\U000F0A07' # nf-md-monitor_dashboard
		tooltip='Overview · Mod+Ctrl+Tab'
		;;
	window)
		icon=$'\U000F05B1' # nf-md-window_open
		tooltip='Window switcher · Mod+Space'
		;;
	workspace)
		icon=$'\U000F0570' # nf-md-view_grid
		tooltip='Workspace switcher · Mod+Shift+Space'
		;;
	move-column)
		icon=$'\U000F056D' # nf-md-view_column
		tooltip='Move column to workspace · Mod+Ctrl+Space'
		;;
	move-window)
		icon=$'\U000F05B2' # nf-md-window_restore
		tooltip='Move window to workspace · Mod+Ctrl+Shift+Space'
		;;
	*)
		printf 'usage: %s overview|window|workspace|move-column|move-window\n' "$0" >&2
		exit 2
		;;
esac

printf '{"text":"%s","tooltip":"%s"}\n' "${icon}" "${tooltip}"
