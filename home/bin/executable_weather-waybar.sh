#!/bin/bash

# Restored from the pre-chezmoi bin/weather-waybar.sh, with the fetch
# updated for wttr.in's current format endpoint. Icons use the original
# Font Awesome weather glyphs; bar text remains sans-serif. Clicking
# the module opens weathr(1); right-click toggles the location format.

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

# These are the Symbols Nerd Font mappings of the old Font Awesome/Weather
# glyphs. The FA6 package renamed or removed some of the original FA5
# codepoints (notably U+F744), so use the symbols-only font that actually
# covers them.
case "$condition_lc" in
    "clear" | "sunny")
        icon=$'\uf185' # fa-sun
        ;;
    "partly cloudy")
        icon=$'\ueef0' # fa-cloud-sun
        ;;
    "cloudy" | "overcast")
        icon=$'\uf0c2' # fa-cloud
        ;;
    "mist" | "fog" | "freezing fog")
        icon=$'\uef29' # fa-smog
        ;;
    "patchy rain possible" | "patchy light drizzle" | "light drizzle" | "patchy light rain" | "light rain" | "light rain shower" | "rain")
        icon=$'\uef1c' # fa-cloud-rain
        ;;
    "moderate rain at times" | "moderate rain" | "heavy rain at times" | "heavy rain" | "moderate or heavy rain shower" | "torrential rain shower" | "rain shower")
        icon=$'\uef1d' # fa-cloud-showers-heavy
        ;;
    "patchy snow possible" | "patchy sleet possible" | "patchy freezing drizzle possible" | "freezing drizzle" | "heavy freezing drizzle" | "light freezing rain" | "moderate or heavy freezing rain" | "light sleet" | "ice pellets" | "light sleet showers" | "moderate or heavy sleet showers")
        icon=$'\ue3ad' # weather-sleet
        ;;
    "blowing snow" | "moderate or heavy sleet" | "patchy light snow" | "light snow" | "light snow showers")
        icon=$'\uf2dc' # fa-snowflake
        ;;
    "blizzard" | "patchy moderate snow" | "moderate snow" | "patchy heavy snow" | "heavy snow" | "moderate or heavy snow with thunder" | "moderate or heavy snow showers")
        icon=$'\uf2dc' # fa-snowflake
        ;;
    "thundery outbreaks possible" | "patchy light rain with thunder" | "moderate or heavy rain with thunder" | "patchy light snow with thunder")
        icon=$'\uef2c' # fa-cloud-bolt
        ;;
    *)
        icon=$'\uf06a' # fa-exclamation-circle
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
