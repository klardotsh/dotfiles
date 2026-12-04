#!/usr/bin/env bash
# Show the current MPRIS track as a SwayOSD popup.
set -u

msg=$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null || true)
msg=$(printf '%s' "${msg}" | sed -E 's/^ - //; s/ - $//')
if [[ -z ${msg} ]]; then
	msg="Nothing playing"
fi

swayosd-client --custom-message "${msg}" --custom-icon audio-x-generic
