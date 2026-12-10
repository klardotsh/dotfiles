#!/bin/bash

# Restored from the pre-chezmoi bin/weather-waybar.sh, with the fetch
# updated for wttr.in's current format endpoint. Clicking the module
# opens weathr(1); right-click toggles the location format.

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/weather-waybar"
cache_file="$cache_dir/current"
mkdir -p "$cache_dir"

age=0
if [ -s "$cache_file" ]; then
    age=$(($(date +%s) - $(stat -c %Y "$cache_file")))
fi

if [ ! -s "$cache_file" ] || [ "$age" -gt 1740 ]; then
    data=$(curl -fsS --max-time 10 'https://wttr.in/?format=%l%7C%C%7C%t&m' 2>/dev/null || true)
    case "$data" in
        *'|'*'|'*) printf '%s\n' "$data" > "$cache_file" ;;
    esac
fi

if ! IFS='|' read -r location condition temperature < "$cache_file" 2>/dev/null; then
    printf '{"text":"","tooltip":"Weather unavailable"}\n'
    exit 0
fi

condition=$(printf '%s' "$condition" | sed -E 's/[[:space:]]+$//')
temperature=$(printf '%s' "$temperature" | sed -E 's/[[:space:]]+$//')

if [ -z "$temperature" ]; then
    printf '{"text":"","tooltip":"Weather unavailable"}\n'
    exit 0
fi

[ -n "$condition" ] || condition="Unknown"
condition_lc=$(printf '%s' "$condition" | tr '[:upper:]' '[:lower:]')

case "$condition_lc" in
    *thunder*)
        icon=""
        ;;
    *blizzard*|*"heavy snow"*)
        icon=""
        ;;
    *"light snow"*|*sleet*|*"freezing drizzle"*)
        icon=""
        ;;
    *snow*)
        icon=""
        ;;
    *"light rain"*|*drizzle*|*"patchy rain"*)
        icon=""
        ;;
    *rain*|*shower*)
        icon=""
        ;;
    *fog*|*mist*)
        icon=""
        ;;
    *overcast*)
        icon=""
        ;;
    *"partly cloudy"*|*"mostly cloudy"*)
        icon=""
        ;;
    *cloud*)
        icon=""
        ;;
    *clear*|*sunny*)
        icon=""
        ;;
    *)
        icon=""
        ;;
esac

json_escape() {
    printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

text="$icon $temperature"
tooltip="$location: $temperature $condition"

printf '{"text":"%s","alt":"%s","tooltip":"%s"}\n' \
    "$(json_escape "$text")" \
    "$(json_escape "$location")" \
    "$(json_escape "$tooltip")"
