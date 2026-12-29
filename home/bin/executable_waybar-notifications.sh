#!/usr/bin/env bash
# Waybar notification history and Do Not Disturb indicator.
set -u

icon_empty=$'\U000F009C' # nf-md-bell_outline
icon_has=$'\U000F009A'   # nf-md-bell
icon_dnd=$'\U000F009B'   # nf-md-bell_off

json_escape() {
	printf '%s' "$1" | tr '\r\n\t' '   ' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

pango_escape() {
	printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

state_file=${XDG_STATE_HOME:-$HOME/.local/state}/notification-center/dnd
dnd=off
if [[ -r ${state_file} ]]; then
	IFS= read -r value < "${state_file}" || true
	[[ ${value:-} == on ]] && dnd=on
fi

jq_bin=
if command -v jaq >/dev/null 2>&1; then
	jq_bin=jaq
elif command -v jq >/dev/null 2>&1; then
	jq_bin=jq
fi

count=0
available=1
if ! command -v histui >/dev/null 2>&1; then
	available=0
fi
if [[ ${available} -eq 1 ]]; then
	status_json=$(histui status --source histuid --all 2>/dev/null) || status_json=
	if [[ -n ${status_json} && -n ${jq_bin} ]]; then
		count=$(printf '%s' "${status_json}" | "${jq_bin}" -r '.text // ""' 2>/dev/null || true)
	fi
	case "${count}" in
		''|*[!0-9]*) count=0 ;;
	esac
fi

if [[ ${dnd} == on ]]; then
	icon=${icon_dnd}
	class=dnd
	if [[ ${available} -eq 0 ]]; then
		tooltip='Do Not Disturb: on · history unavailable · Mod+Shift+N or right/middle-click to unmute'
	elif [[ ${count} -gt 0 ]]; then
		tooltip="Do Not Disturb: on · ${count} in history · Mod+Shift+N or right/middle-click to unmute"
	else
		tooltip='Do Not Disturb: on · No history · Mod+Shift+N or right/middle-click to unmute'
	fi
elif [[ ${available} -eq 0 ]]; then
	icon=${icon_empty}
	class='empty unavailable'
	tooltip='Notification history unavailable · histui is not installed'
elif [[ ${count} -gt 0 ]]; then
	icon=${icon_has}
	class=has-notifications
	tooltip="${count} in history · Mod+N: open · right/middle-click: toggle DND"
else
	icon=${icon_empty}
	class=empty
	tooltip='No notifications in history · Mod+N: open · right/middle-click: toggle DND'
fi

printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' \
	"${icon}" "$(json_escape "$(pango_escape "${tooltip}")")" "${class}"
