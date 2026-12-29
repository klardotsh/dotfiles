#!/usr/bin/env bash
# Compact Waybar MPRIS indicator.
#
# Shows a play/pause icon while a player reports Playing or Paused. Emits empty
# text when no player exists or playback stops, so the module collapses. The
# tooltip shows the current track, player, and state. Clicking opens the same
# now-playing OSD as Mod+M.
set -u

icon_playing=$'\U000F040A' # nf-md-play
icon_paused=$'\U000F03E4'  # nf-md-pause

json_escape() {
	printf '%s' "$1" | tr '\r\n\t' '   ' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

pango_escape() {
	printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g'
}

emit_hidden() {
	printf '{"text":"","tooltip":"%s","class":"%s"}\n' "$1" "$2"
}

status=$(playerctl status 2>/dev/null || true)
case "${status}" in
	Playing) icon=${icon_playing}; class=playing ;;
	Paused) icon=${icon_paused}; class=paused ;;
	Stopped) emit_hidden "Stopped" stopped; exit 0 ;;
	*) emit_hidden "Nothing playing" empty; exit 0 ;;
esac

artist=$(playerctl metadata --format '{{artist}}' 2>/dev/null || true)
title=$(playerctl metadata --format '{{title}}' 2>/dev/null || true)
player=$(playerctl metadata --format '{{playerName}}' 2>/dev/null || true)

if [[ -n ${artist} && -n ${title} ]]; then
	track="${artist} — ${title}"
elif [[ -n ${title} ]]; then
	track=${title}
elif [[ -n ${artist} ]]; then
	track=${artist}
else
	track="Unknown track"
fi

tooltip="${track}"
if [[ -n ${player} ]]; then
	tooltip="${tooltip} · ${player} (${status})"
else
	tooltip="${tooltip} (${status})"
fi

printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' \
	"${icon}" "$(json_escape "$(pango_escape "${tooltip}")")" "${class}"
