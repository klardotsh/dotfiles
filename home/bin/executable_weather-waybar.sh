#!/bin/bash

# Restored from the pre-chezmoi bin/weather-waybar.sh, with the fetch
# updated for wttr.in's current format endpoint. Icons use Nerd Font
# MDI weather glyphs so they render in the bar's Monaspace Krypton NF
# font; clicking the module opens weathr(1), right-click toggles the
# location format.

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

# Material Design Icons weather glyphs, present in Monaspace Krypton NF.
case "$condition_lc" in
    *thunder*rain*|*rain*thunder*)
        icon=$'\U000F0594'
        ;;
    *thunder*)
        icon=$'\U000F0593'
        ;;
    *snow*rain*|*sleet*)
        icon=$'\U000F059B'
        ;;
    *snow*|*blizzard*)
        icon=$'\U000F059A'
        ;;
    *drizzle*|*light*rain*|*patchy*rain*)
        icon=$'\U000F0599'
        ;;
    *pouring*|*heavy*rain*|*shower*)
        icon=$'\U000F0598'
        ;;
    *rain*)
        icon=$'\U000F0599'
        ;;
    *fog*|*mist*)
        icon=$'\U000F0591'
        ;;
    *overcast*)
        icon=$'\U000F0590'
        ;;
    *"partly cloudy"*|*"mostly cloudy"*)
        icon=$'\U000F0597'
        ;;
    *cloud*)
        icon=$'\U000F0590'
        ;;
    *clear*|*sunny*)
        icon=$'\U000F059C'
        ;;
    *)
        icon=$'\U000F0590'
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
