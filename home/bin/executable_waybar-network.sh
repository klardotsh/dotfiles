#!/usr/bin/env bash
# Compact Waybar network indicator.
#
# Backend: iwd controls Wi-Fi association; iwd's built-in network configuration
# (EnableNetworkConfiguration=true in /etc/iwd/main.conf) handles DHCP and DNS.
# Migration note: to move addressing to systemd-networkd later, set
# EnableNetworkConfiguration=false, enable systemd-networkd, and add .network
# files for wlan0/en*. This script needs no changes; it only reads iwd state.
#
# Emits Waybar JSON: a signal-strength icon, plus a badge for the networks
# listed below. Clicking opens impala in Ghostty.
set -u

json_escape() {
	printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

strip_ansi() {
	sed $'s/\033\\[[0-9;]*m//g'
}

trim() {
	printf '%s' "$1" | sed -E 's/[[:space:]]+$//'
}

# Nerd Font / emoji glyphs. \U escapes keep the script encoding-independent.
icon_ethernet=$'\U000F0200' # nf-md-ethernet
icon_off=$'\U000F092E'      # nf-md-wifi_off
icon_0=$'\U000F092F'        # nf-md-wifi_strength_0
icon_1=$'\U000F091F'        # nf-md-wifi_strength_1
icon_2=$'\U000F0922'        # nf-md-wifi_strength_2
icon_3=$'\U000F0925'        # nf-md-wifi_strength_3
icon_4=$'\U000F0928'        # nf-md-wifi_strength_4

station=$(
	NO_COLOR=1 iwctl station list 2>/dev/null | strip_ansi |
		sed -nE 's/^ +([^ ]+) +(connected|disconnected).*/\1/p' |
		sed -n '1p'
)

state=""
essid=""
rssi=""
ipv4=""
if [[ -n ${station} ]]; then
	show=$(NO_COLOR=1 iwctl station "${station}" show 2>/dev/null | strip_ansi)
	state=$(trim "$(printf '%s\n' "${show}" | sed -nE 's/^ +State +(.+)$/\1/p' | sed -n '1p')")
	essid=$(trim "$(printf '%s\n' "${show}" | sed -nE 's/^ +Connected network +(.+)$/\1/p' | sed -n '1p')")
	rssi=$(trim "$(printf '%s\n' "${show}" | sed -nE 's/^ +RSSI +(-?[0-9]+).*$/\1/p' | sed -n '1p')")
	ipv4=$(trim "$(printf '%s\n' "${show}" | sed -nE 's/^ +IPv4 address +(.+)$/\1/p' | sed -n '1p')")
fi

if [[ ${state} == connected && -n ${essid} ]]; then
	badge=""
	case ${essid} in
	Streetlight) badge="🏠" ;;
	Shrines) badge="🛰️" ;;
	"klardotsh's iPhone") badge="📱" ;;
	esac

	if [[ -n ${rssi} ]]; then
		if ((rssi >= -50)); then
			icon=${icon_4}
		elif ((rssi >= -60)); then
			icon=${icon_3}
		elif ((rssi >= -70)); then
			icon=${icon_2}
		else
			icon=${icon_1}
		fi
	else
		icon=${icon_0}
	fi

	if [[ -n ${badge} ]]; then
		text="${badge} ${icon}"
	else
		text=${icon}
	fi

	tooltip=$(json_escape "${essid}")
	[[ -n ${rssi} ]] && tooltip+="\\n${rssi} dBm"
	[[ -n ${ipv4} ]] && tooltip+="\\n$(json_escape "${ipv4}")"
	class=wifi
else
	# No connected Wi-Fi station: show a wired link if one has an IPv4 address.
	wired_name=""
	wired_ip=""
	for sysif in /sys/class/net/*; do
		name=${sysif##*/}
		case ${name} in
		lo | wt* | docker* | veth* | virbr* | br-* | tun* | tap*) continue ;;
		esac
		[[ $(<"${sysif}/operstate") == up ]] || continue
		addr=$(ip -4 -brief addr show dev "${name}" 2>/dev/null |
			awk '$3 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+\// { print $3; exit }')
		if [[ -n ${addr} ]]; then
			wired_name=${name}
			wired_ip=${addr}
			break
		fi
	done

	if [[ -n ${wired_name} ]]; then
		text=${icon_ethernet}
		tooltip="$(json_escape "${wired_name}")\\n$(json_escape "${wired_ip}")"
		class=ethernet
	else
		text=${icon_off}
		tooltip="No network"
		class=disconnected
	fi
fi

printf '{"text":"%s","tooltip":"%s","class":"%s"}\n' "${text}" "${tooltip}" "${class}"
