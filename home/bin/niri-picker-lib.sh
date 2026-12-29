#!/bin/sh
# Shared helpers for the niri picker scripts and the Waybar workspace module.

if command -v jaq >/dev/null 2>&1; then
	JSON_FILTER=jaq
elif command -v jq >/dev/null 2>&1; then
	JSON_FILTER=jq
else
	printf 'niri-picker: jaq or jq is required\n' >&2
	exit 127
fi

jqf() {
	"$JSON_FILTER" "$@"
}

niri_action() {
	local output
	if ! output=$(niri msg action "$@" 2>&1); then
		printf '%s\n' "${output:-niri action failed}" >&2
		return 1
	fi
}

focused_output_name() {
	local output
	if ! output=$(niri msg --json focused-output 2>/dev/null); then
		return 1
	fi
	printf '%s' "$output" | jqf -r '.name // ""'
}

focus_workspace() {
	local workspace_json target_output workspace_name workspace_idx current_output
	workspace_json=$1
	target_output=$(printf '%s' "$workspace_json" | jqf -r '.output // ""')
	workspace_name=$(printf '%s' "$workspace_json" | jqf -r '.name // ""')
	workspace_idx=$(printf '%s' "$workspace_json" | jqf -r '.idx // ""')
	current_output=$(focused_output_name || true)
	if [ -n "$target_output" ] && [ -n "$current_output" ] && [ "$target_output" != "$current_output" ]; then
		niri_action focus-monitor "$target_output" || return 1
	fi
	if [ -n "$workspace_name" ]; then
		niri_action focus-workspace "$workspace_name"
	else
		niri_action focus-workspace "$workspace_idx"
	fi
}

moved_workspace_reference() {
	local workspace_json workspace_name workspace_idx target_output current_output
	workspace_json=$1
	workspace_name=$(printf '%s' "$workspace_json" | jqf -r '.name // ""')
	if [ -n "$workspace_name" ]; then
		printf '%s' "$workspace_name"
		return 0
	fi
	target_output=$(printf '%s' "$workspace_json" | jqf -r '.output // ""')
	workspace_idx=$(printf '%s' "$workspace_json" | jqf -r '.idx // ""')
	current_output=$(focused_output_name || true)
	if [ -n "$target_output" ] && [ -n "$current_output" ] && [ "$target_output" != "$current_output" ]; then
		return 1
	fi
	[ -n "$workspace_idx" ] || return 1
	printf '%s' "$workspace_idx"
}

# Print one TSV record per desktop entry: desktop id, StartupWMClass, Name.
desktop_index_tsv() {
	local data_home data_dirs old_ifs share dir
	data_home=${XDG_DATA_HOME:-$HOME/.local/share}
	data_dirs=${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
	old_ifs=$IFS
	IFS=:
	set -- "$data_home" $data_dirs
	IFS=$old_ifs
	for share in "$@"; do
		dir=$share/applications
		[ -d "$dir" ] || continue
		awk '
			function unescape(s,    out, i, n, c) {
				out = ""
				n = length(s)
				for (i = 1; i <= n; i++) {
					c = substr(s, i, 1)
					if (c == "\\" && i < n) {
						i++
						c = substr(s, i, 1)
						if (c == "s") out = out " "
						else if (c == "n") out = out "\n"
						else if (c == "t") out = out "\t"
						else if (c == "r") out = out "\r"
						else if (c == "\\") out = out "\\"
						else out = out "\\" c
					} else {
						out = out c
					}
				}
				return out
			}
			function clean(s) {
				gsub(/[ \t\r\n]+/, " ", s)
				sub(/^ /, "", s)
				sub(/ $/, "", s)
				return s
			}
			function flush() {
				if (current != "" && name != "") {
					id = current
					sub(/^.*\//, "", id)
					sub(/\.desktop$/, "", id)
					printf "%s\t%s\t%s\n", id, wmclass, name
				}
			}
			FNR == 1 {
				flush()
				current = FILENAME
				section = ""
				name = ""
				wmclass = ""
			}
			$0 == "[Desktop Entry]" { section = "entry"; next }
			/^\[/ { section = "other"; next }
			section == "entry" && /^Name=/ {
				if (name == "") {
					line = $0
					sub(/^Name=/, "", line)
					name = clean(unescape(line))
				}
				next
			}
			section == "entry" && /^StartupWMClass=/ {
				if (wmclass == "") {
					line = $0
					sub(/^StartupWMClass=/, "", line)
					wmclass = unescape(line)
				}
				next
			}
			END { flush() }
		' "$dir"/*.desktop 2>/dev/null || true
	done
}

# Read app IDs from $1 and print a JSON object mapping each ID to a friendly
# desktop Name, or to the ID itself when no desktop entry matches.
friendly_names_json() {
	local ids_file index_file names_file status
	ids_file=$1
	if [ ! -s "$ids_file" ]; then
		printf '{}\n'
		return 0
	fi
	index_file=$(mktemp "${TMPDIR:-/tmp}/niri-desktop-index.XXXXXX") || return 1
	names_file=$(mktemp "${TMPDIR:-/tmp}/niri-names.XXXXXX") || {
		rm -f "$index_file"
		return 1
	}
	desktop_index_tsv > "$index_file"
	awk -F '\t' '
		FILENAME == ARGV[1] {
			if (!($1 in by_id)) by_id[$1] = $3
			if ($2 != "" && !($2 in by_wm)) by_wm[$2] = $3
			next
		}
		{
			id = $0
			if (id == "") next
			if (id in by_id) print id "\t" by_id[id]
			else if (id in by_wm) print id "\t" by_wm[id]
			else print id "\t" id
		}
	' "$index_file" "$ids_file" > "$names_file"
	jqf -Rs -c '
		split("\n")
		| map(select(length > 0) | split("\t") | {key: .[0], value: .[1]})
		| from_entries
	' < "$names_file"
	status=$?
	rm -f "$index_file" "$names_file"
	return "$status"
}

fuzzel_select() {
	local entries_file prompt placeholder lines
	entries_file=$1
	prompt=$2
	placeholder=$3
	[ -s "$entries_file" ] || return 0
	lines=$(awk 'END { n = NR; if (n < 1) n = 1; if (n > 20) n = 20; print n }' "$entries_file")
	fuzzel --dmenu --with-nth=2 --accept-nth=1 --match-nth=2 --no-run-if-empty \
		--prompt "$prompt" --placeholder "$placeholder" --lines "$lines" \
		--width 80 --log-no-syslog < "$entries_file"
}
