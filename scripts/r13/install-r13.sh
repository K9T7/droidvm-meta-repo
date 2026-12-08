#!/system/bin/sh
# R13 installer for the exact R3 host used by the A830 reference device.
set -eu
cd "$(dirname "$0")"
[ "$(id -u)" = 0 ] || { echo "Run through su after stopping all VMs and the daemon."; exit 1; }
fail() { echo "ERROR: $*" >&2; exit 1; }
base=d51071eea75ccca0047a6103e72c4d95b541c4764eccb5f144e58b4bcb180919
r13=123a0a757806e0d00db3ad4f461c7cf4b83b89bc40d03519f842a4596f6469db
hash() { sha256sum "$1" | awk '{print $1}'; }
action=$1
pkg=$2
case "$pkg" in cn.classfun.droidvm|cn.classfun.droidvu) ;; *) fail "Specify cn.classfun.droidvm or cn.classfun.droidvu";; esac
case "$action" in install|rollback) ;; *) fail "Use install or rollback";; esac
for name in crosvm crosvm-v3-real droidvmd droidvm-daemon; do
    if pidof "$name" >/dev/null 2>&1; then fail "Stop all VMs and daemon first: $name"; fi
done
dir="/data/data/$pkg/usr/bin"
target="$dir/crosvm-v3-real"
wrapper="$dir/crosvm"
backup="$target.r12-backup"
tmp="$target.r13-new"
[ -f "$wrapper" ] && [ ! -L "$wrapper" ] && grep -qF crosvm-v3-real "$wrapper" || fail "Expected R3 wrapper not found"
[ -f "$target" ] && [ ! -L "$target" ] || fail "Expected R3 executable not found"
[ ! -e "$tmp" ] && [ ! -L "$tmp" ] || fail "Temporary file already exists: $tmp"
current=$(hash "$target")
if [ "$action" = rollback ]; then
    [ "$current" = "$r13" ] || fail "Installed executable is not the exact R13"
    [ -f "$backup" ] && [ ! -L "$backup" ] && [ "$(hash "$backup")" = "$base" ] || fail "Valid R3 backup not found"
    mv -f "$backup" "$target"
    echo "R3 restored: $target"
    exit 0
fi
[ "$current" = "$base" ] || fail "Installed CrosVM is not the verified R3 base. No files changed."
[ -f crosvm ] && [ "$(hash crosvm)" = "$r13" ] || fail "R13 binary checksum mismatch"
[ ! -e "$backup" ] && [ ! -L "$backup" ] || fail "Backup already exists"
trap 'rm -f "$tmp"' EXIT
cp -p "$target" "$tmp"
cat crosvm > "$tmp"
ctx=$(ls -Zd "$target" | awk '{print $1}')
[ "$(ls -Zd "$tmp" | awk '{print $1}')" = "$ctx" ] || chcon "$ctx" "$tmp"
[ "$(ls -Zd "$tmp" | awk '{print $1}')" = "$ctx" ] || fail "SELinux label mismatch"
[ "$(stat -c '%u:%g:%a' "$target")" = "$(stat -c '%u:%g:%a' "$tmp")" ] || fail "Metadata mismatch"
[ "$(hash "$tmp")" = "$r13" ] || fail "Staged hash mismatch"
# Preserve the original inode and switch the executable atomically.
ln "$target" "$backup"
if ! mv -f "$tmp" "$target"; then
    echo "Replacement failed; original and backup retained." >&2
    exit 1
fi
echo "R13 installed: $target"
echo "Backup: $backup"
sha256sum "$target"
