# shellcheck shell=sh
# Lists each file that lagom links into a home, with its source in the clone.
# Shared by install.sh and machine/install.sh. Source lib/link.sh first, then
# source this file with a dot.

# layout GROUP prints one "SOURCE TARGET" line for each file of GROUP. SOURCE is
# relative to the clone and TARGET is relative to the home. Neither holds a
# space, so a caller can split a line with read. It fails on an unknown group.
layout() {
	case $1 in
	commands)
		echo "bin/mdwatch .local/bin/mdwatch"
		echo "bin/sfy-rex .local/bin/sfy-rex"
		echo "bin/lagom-trust .local/bin/lagom-trust"
		echo "bin/lagom-lead .local/bin/lagom-lead"
		echo "bin/lagom-status .local/bin/lagom-status"
		;;
	lfy) echo "bin/lfy .local/bin/lfy" ;;
	rex-templates) echo "machine/rex.toml .sfy/config.d/50-lagom-rex.toml" ;;
	slice)
		echo "bin/sfy-slice .local/bin/sfy-slice"
		echo "machine/systemd/sfy.slice .config/systemd/user/sfy.slice"
		echo "machine/systemd/sfy-agents.slice .config/systemd/user/sfy-agents.slice"
		;;
	slice-config) echo "machine/agents.toml .sfy/config.d/60-lagom-agents.toml" ;;
	rex-weight) echo "machine/systemd/rex.service.d/50-lagom.conf .config/systemd/user/rex.service.d/50-lagom.conf" ;;
	rex-resume) echo "machine/rex/lagom.lua .config/rex/lagom.lua" ;;
	*)
		echo "error: unknown layout group $1" >&2
		return 1
		;;
	esac
}

# link_group REPO HOME GROUP links each file of GROUP from the clone REPO into
# HOME. It stops with failure at the first link that fails.
link_group() {
	lg_files=$(layout "$3") || return 1
	while read -r lg_src lg_dst; do
		link "$1/$lg_src" "$2/$lg_dst" || return 1
	done <<EOF
$lg_files
EOF
}

# group_installed HOME GROUP succeeds when every target of GROUP exists in
# HOME, also when it links into another clone. A dangling link counts as
# missing.
group_installed() {
	gi_files=$(layout "$2") || return 1
	while read -r _ gi_dst; do
		[ -e "$1/$gi_dst" ] || return 1
	done <<EOF
$gi_files
EOF
}
