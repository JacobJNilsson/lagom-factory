# Shared by bin/lfy and by wrappers of lfy. Source it with a dot.

# add_base FOLDER DIR: add the line DIR to FOLDER/bases. sfy reads each folder
# in that file as a layer below the factory folder, and a later line wins.
# - The file holds the line already: change nothing.
# - Otherwise keep every line, because a wrapper adds its own, and put DIR last.
# It writes a temporary file and renames it, so sfy never reads half a file.
# The body is a subshell, so no variable leaks to the caller.
add_base() (
	bases=$1/bases
	if [ -f "$bases" ] && grep -Fqx -- "$2" "$bases"; then
		exit 0
	fi
	tmp=$(mktemp "$bases.XXXXXX") &&
		{
			# awk ends a last line that has no newline.
			if [ -f "$bases" ]; then awk 1 "$bases"; fi &&
				printf '%s\n' "$2"
		} >"$tmp" &&
		mv "$tmp" "$bases"
)
