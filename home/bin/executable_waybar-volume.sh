#!/usr/bin/env bash
# Compact Waybar volume indicator.
#
# One icon, no percentage in the bar. The icon and CSS class distinguish full
# (100%), attenuated (<100%), muted, and overamplified. Hovering shows the
# exact level; clicking opens pwvucontrol.
#
# On the desktop (JDS Labs Element IV) the sink exposes no USB mixer controls,
# so any sink level below 100% is software attenuation. The "full" glyph/class
# makes that visible; use the amplifier's knob for level control there.
set -u

icon_high=$'\U000F057E'  # nf-md-volume_high
icon_med=$'\U000F0580'   # nf-md-volume_medium
icon_low=$'\U000F057F'   # nf-md-volume_low
icon_muted=$'\U000F075F' # nf-md-volume_mute

raw=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null || true)
if [[ ! ${raw} =~ Volume:\ ([0-9.]+) ]]; then
	printf '{"text":"%s","tooltip":"No audio sink","class":"muted"}\n' "${icon_muted}"
	exit 0
fi

vol=${BASH_REMATCH[1]}
pct=$(awk -v v="${vol}" 'BEGIN { printf "%d", v * 100 + 0.5 }')

if [[ ${raw} == *MUTED* ]]; then
	text=${icon_muted}
	class=muted
	tooltip="Muted (${pct}%)"
elif ((pct > 100)); then
	text=${icon_high}
	class=overamplified
	tooltip="${pct}% (overamplified)"
elif ((pct >= 100)); then
	text=${icon_high}
	class=full
	tooltip="100%"
elif ((pct >= 50)); then
	text=${icon_med}
	class=attenuated
	tooltip="${pct}% (below full)"
else
	text=${icon_low}
	class=attenuated
	tooltip="${pct}% (below full)"
fi

printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' "${text}" "${tooltip}" "${class}"
