#!/usr/bin/env bash
# Show the current MPRIS track as a transient 3-second notification.
set -u

msg=$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null || true)
msg=$(printf '%s' "${msg}" | sed -E 's/^ - //; s/ - $//')
if [[ -z ${msg} ]]; then
	msg="Nothing playing"
fi

exec notify-send --app-name=now-playing --transient \
	--expire-time=3000 --icon=audio-x-generic "${msg}"
