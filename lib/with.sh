# shellcheck shell=sh
# Reads and writes the with key of <home>/.sfy/config.toml, for install.sh.
# Source it with a dot. Only the lines above the first line that starts with [
# count, because a key below a table header belongs to that table.

# with_key_line FILE prints the number of the line with the with key, or nothing.
with_key_line() {
	awk '/^\[/ { exit } /^[[:space:]]*with[[:space:]]*=/ { print NR; exit }' "$1"
}

# with_folders FILE prints each folder of the with list. The list may span lines.
with_folders() {
	awk '
	!in_list && /^\[/ { exit }
	!in_list && /^[[:space:]]*with[[:space:]]*=[[:space:]]*\[/ {
		in_list = 1
		sub(/^[^[]*\[/, "")
	}
	in_list {
		# \047 is a single quote. A # or ] inside a string is part of the string.
		while (match($0, /"[^"]*"|\047[^\047]*\047|#|\]/)) {
			token = substr($0, RSTART, RLENGTH)
			if (token == "#") break
			if (token == "]") exit
			print substr(token, 2, length(token) - 2)
			$0 = substr($0, RSTART + RLENGTH)
		}
	}' "$1"
}

# with_state REPO HOME prints "listed" when the with list names REPO/defaults,
# "absent" when there is no with key, and "own-list" otherwise.
with_state() (
	config=${2%/}/.sfy/config.toml
	folder=$1/defaults
	short=$folder
	case $folder in
	"${2%/}"/*) short="~/${folder#"${2%/}"/}" ;;
	esac
	if [ ! -f "$config" ] || [ -z "$(with_key_line "$config")" ]; then
		echo absent
	elif with_folders "$config" | grep -qxF -e "$folder" -e "$short"; then
		echo listed
	else
		echo own-list
	fi
)

# real_file PATH follows the links at PATH, so that a write keeps a linked
# config.toml a link.
real_file() (
	path=$1
	while [ -L "$path" ]; do
		target=$(readlink "$path")
		case $target in
		/*) path=$target ;;
		*) path=$(dirname "$path")/$target ;;
		esac
	done
	printf '%s\n' "$path"
)

# prepend_line LINE FILE prints LINE and then FILE, when FILE exists.
prepend_line() {
	printf '%s\n' "$1"
	[ ! -f "$2" ] || cat "$2"
}

# drop_line NUMBER FILE prints FILE without the line NUMBER. It keeps every
# other byte, also a missing final newline.
drop_line() {
	# The head of macOS refuses a count of 0.
	[ "$1" -eq 1 ] || head -n $(($1 - 1)) "$2"
	tail -n +$(($1 + 1)) "$2"
}

# write_config HOME COMMAND... replaces HOME's config.toml with the output of
# COMMAND and keeps the file's mode. When sfy then fails to load the config, it
# puts the old file back, prints sfy's first line and exits 4.
write_config() (
	home=$1
	shift
	config=$(real_file "$home/.sfy/config.toml")
	new=$(mktemp "$config.XXXXXX")
	old=$(mktemp "$config.XXXXXX")
	trap 'rm -f "$new" "$old"' EXIT
	existed=
	if [ -f "$config" ]; then
		existed=yes
		cp -p "$config" "$old"
		# The copy gives the new file the old file's mode.
		cp -p "$config" "$new"
	fi
	"$@" >"$new"
	mv "$new" "$config"
	if ! output=$(cd "$home" && unset SFY_HOME && HOME=$(pwd) sfy config 2>&1); then
		if [ -n "$existed" ]; then
			mv "$old" "$config"
		else
			rm "$config"
		fi
		echo "restored: $config is as before, because sfy config failed:" >&2
		printf '%s\n' "$output" | head -n 1 >&2
		exit 4
	fi
)

# add_with REPO HOME makes HOME's with list name REPO/defaults. It exits 3 and
# keeps a with list that does not name the folder, because the list is the
# user's.
add_with() (
	config=$2/.sfy/config.toml
	folder=$1/defaults
	mkdir -p "$2/.sfy"
	# sfy skips a ~/.sfy and a config.toml that others can write.
	chmod go-w "$2/.sfy"
	[ ! -f "$config" ] || chmod go-w "$config"
	case $(with_state "$1" "$2") in
	listed) echo "ok: $config already lists $folder" ;;
	own-list)
		echo "~/.sfy/config.toml has its own with list. Add \"$folder\" to it." >&2
		exit 3
		;;
	absent)
		write_config "$2" prepend_line "with = [\"$folder\"]" "$config"
		echo "added: the with line for $folder to $config"
		;;
	esac
)

# remove_with REPO HOME removes the with line that add_with wrote for REPO. It
# keeps and names any other with line.
remove_with() (
	config=$2/.sfy/config.toml
	[ -f "$config" ] || exit 0
	number=$(with_key_line "$config")
	[ -n "$number" ] || exit 0
	line=$(sed -n "${number}p" "$config")
	if [ "$line" = "with = [\"$1/defaults\"]" ]; then
		write_config "$2" drop_line "$number" "$config"
		echo "removed: the with line for $1/defaults from $config"
	else
		echo "kept: line $number of $config stays: $line"
	fi
)
