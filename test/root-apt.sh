#!/bin/sh
# Tests machine/root/sfy-root-apt. The helper installs only a package on the
# allow list, and removes only a package that its record names. It records a
# name before apt-get runs, so a failed install can still be removed.
# SFY_ROOT_TEST_DIR moves the allow list and the record into a temporary folder.
# Fake apt-get, dpkg-query and logger on PATH stand for the system's.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
helper=$here/../machine/root/sfy-root-apt
# The helper ignores SFY_ROOT_TEST_DIR for root, so it would change the machine.
[ "$(id -u)" != 0 ] || { echo "FAIL run this test as a user other than root"; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/fake-root-id"
allow=$tmp/root/etc/sfy-root/apt-allow
record=$tmp/root/var/lib/sfy-root/installed

fail=0
ok() { echo "ok   $1"; }
bad() {
  echo "FAIL $1"
  sed 's/^/     /' "$tmp/out"
  fail=1
}

# dpkg-query prints $tmp/status, and knows no package when the file is missing.
cat >"$tmp/bin/dpkg-query" <<STUB
#!/bin/sh
cat "$tmp/status" 2>/dev/null || exit 1
STUB
# apt-get writes its arguments, the record as it is during the call, and two
# environment variables to $tmp/apt. It changes $tmp/status as the real one
# changes the package. With $tmp/apt-fails present it changes nothing and fails.
cat >"$tmp/bin/apt-get" <<STUB
#!/bin/sh
{
  echo "args: \$*"
  echo "record: \$(cat "$record" 2>/dev/null)"
  echo "env: \${DEBIAN_FRONTEND:-unset} \${APT_CONFIG:-unset}"
} >>"$tmp/apt"
[ ! -e "$tmp/apt-fails" ] || exit 100
case \$1 in
install) echo "ii  1.7.1-3" >"$tmp/status" ;;
remove) echo "rc  1.7.1-3" >"$tmp/status" ;;
esac
STUB
cat >"$tmp/bin/logger" <<STUB
#!/bin/sh
echo "\$*" >>"$tmp/log"
STUB
printf '#!/bin/sh\necho 0\n' >"$tmp/fake-root-id/id"
chmod +x "$tmp/bin/dpkg-query" "$tmp/bin/apt-get" "$tmp/bin/logger" "$tmp/fake-root-id/id"

# Starts a case with jq on the allow list, no package and no record.
reset() {
  rm -rf "$tmp/root" "$tmp/status" "$tmp/apt" "$tmp/apt-fails" "$tmp/log"
  mkdir -p "$(dirname "$allow")" "$(dirname "$record")"
  printf '%s\n' gh jq sfy-test-package >"$allow"
  chmod 0755 "$(dirname "$allow")"
  chmod 0644 "$allow"
}

# Runs the helper. Its output goes to $tmp/out and its exit code to $code.
run() {
  code=0
  APT_CONFIG=/from/the/caller SFY_ROOT_TEST_DIR=$tmp/root \
    PATH=$tmp/bin:$PATH "$helper" "$@" >"$tmp/out" 2>&1 || code=$?
}

recorded() { cat "$record" 2>/dev/null || true; }

reset
run install jq
if [ "$code" = 0 ] && [ "$(cat "$tmp/apt")" = "args: install -y --no-install-recommends -- jq
record: jq
env: noninteractive unset" ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: none -> 1.7.1-3" ] &&
  [ "$(cat "$tmp/log")" = "-t sfy-root-apt jq: none -> 1.7.1-3" ]; then
  ok "install records the name, then runs apt-get once"
else
  bad "install records the name, then runs apt-get once"
fi

rm "$tmp/apt"
run remove jq
if [ "$code" = 0 ] && [ "$(head -n 1 "$tmp/apt")" = "args: remove -y -- jq" ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: 1.7.1-3 -> none" ] && [ -z "$(recorded)" ]; then
  ok "remove removes the package and its record"
else
  bad "remove removes the package and its record"
fi

reset
touch "$tmp/apt-fails"
run install jq
if [ "$code" = 100 ] && [ "$(recorded)" = jq ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: none -> none" ]; then
  ok "a failed install keeps the record"
else
  bad "a failed install keeps the record"
fi

echo "iF  1.7.1-3" >"$tmp/status"
run remove jq
if [ "$code" = 100 ] && [ "$(recorded)" = jq ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: broken iF 1.7.1-3 -> broken iF 1.7.1-3" ]; then
  ok "a failed remove keeps the record"
else
  bad "a failed remove keeps the record"
fi

rm "$tmp/apt" "$tmp/apt-fails"
run install jq
if [ "$code" = 0 ] && [ -e "$tmp/apt" ] && [ "$(recorded)" = jq ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: broken iF 1.7.1-3 -> 1.7.1-3" ]; then
  ok "install repairs a broken package"
else
  bad "install repairs a broken package"
fi

# The operator removed the package without the helper.
rm "$tmp/apt" "$tmp/status"
run remove jq
if [ "$code" = 0 ] && [ ! -e "$tmp/apt" ] && [ -z "$(recorded)" ] &&
  [ "$(tail -n 1 "$tmp/out")" = "jq: none -> none" ]; then
  ok "remove of an absent package drops the record without apt-get"
else
  bad "remove of an absent package drops the record without apt-get"
fi

# Runs the helper with the arguments after the first two, and checks that it
# refuses with the line $2 and runs no apt-get.
refuses() {
  name=$1 line=$2
  shift 2
  run "$@"
  if [ "$code" = 1 ] && [ "$(cat "$tmp/out")" = "$line" ] && [ ! -e "$tmp/apt" ]; then
    ok "$name"
  else
    bad "$name"
  fi
}

reset
echo "ii  1.7.1-3" >"$tmp/status"
refuses "install refuses an installed package" "jq is installed" install jq
refuses "remove refuses a package without a record" \
  "sfy-root-apt did not install jq" remove jq
refuses "a name outside the list is refused" \
  "curl is not in $allow" install curl
refuses "a name with a shell character is refused" \
  "not a package name" install 'jq;x'
chmod 0664 "$allow"
refuses "an allow list that the group can write is refused" \
  "$allow is not safe: only its owner may write it" install jq
chmod 0644 "$allow"
chmod 0757 "$(dirname "$allow")"
refuses "an allow list in a folder that others can write is refused" \
  "$(dirname "$allow") is not safe: only its owner may write it" install jq

# A package that no real allow list names, so the helper changes nothing on a
# machine that has one.
reset
PATH=$tmp/fake-root-id:$PATH
run install sfy-test-package
if [ "$code" = 1 ] && grep -q '^/etc/sfy-root\|not in /etc/sfy-root/apt-allow$' "$tmp/out" &&
  [ ! -e "$tmp/apt" ] && [ ! -e "$record" ]; then
  ok "root ignores SFY_ROOT_TEST_DIR"
else
  bad "root ignores SFY_ROOT_TEST_DIR"
fi

exit "$fail"
