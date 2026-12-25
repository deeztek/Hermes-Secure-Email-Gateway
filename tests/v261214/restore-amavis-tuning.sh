#!/usr/bin/env bash
# The upgrade keeps hand-tuned Amavis children (#445): master.cf and
# 50-user.HERMES are on the #361 restore list, and an edit to them survives a
# release that changed other lines. Runs in a scratch git repo; touches
# nothing in the install.
source "$(dirname "$0")/../lib.sh"

lib="scripts/lib/restore_runtime_config.sh"
[[ -f "$lib" ]] || { fail "$lib missing"; done_check; }
command -v git >/dev/null || skip "git not installed"
# shellcheck source=/dev/null
source "$lib"

mc=config/postfix-dkim/etc/postfix/master.cf
uh=config/hermes/opt/hermes/conf_files/50-user.HERMES
for p in "$mc" "$uh"; do
    if runtime_owned_path "$p"; then pass "$p is on the restore list"
    else fail "$p is not on the restore list"; fi
done

t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
r="$t/repo"; mkdir -p "$r/$(dirname "$mc")" "$r/$(dirname "$uh")"
g() { git -C "$r" -c user.name=t -c user.email=t@domain.tld "$@" >/dev/null 2>&1; }
g init -q
printf 'smtp inet n - y - - smtpd\n#\namavis unix - - - - 2 smtp\n#\nretry unix - - - - - error\n' > "$r/$mc"
printf 'use strict;\n#\n$sa_tag_level_deflt = 2.0;\n#\n1;\n' > "$r/$uh"
g add -A; g commit -qm base
# Admin tuning on the install
sed -i 's/- 2 smtp/- 6 smtp/' "$r/$mc"
sed -i 's/^1;$/$max_servers = 6;\n1;/' "$r/$uh"
git -C "$r" diff HEAD > "$t/drift.patch"
# Upgrade: checkout -f to a release that changed another line in each file
g checkout -qf -- .
sed -i 's/^retry unix.*/retry unix - - n - - error/' "$r/$mc"
sed -i 's/^use strict;/use strict;\nuse warnings;/' "$r/$uh"
g commit -qam release

restore_runtime_config "$r" "$t/drift.patch" : : 
grep -q 'amavis unix - - - - 6 smtp' "$r/$mc" && pass "master.cf: amavis 6 kept" || fail "master.cf: amavis edit lost"
grep -q 'retry unix - - n - - error' "$r/$mc" && pass "master.cf: release change kept" || fail "master.cf: release change lost"
grep -q '^\$max_servers = 6;' "$r/$uh" && pass "50-user.HERMES: \$max_servers kept" || fail "50-user.HERMES: \$max_servers lost"
grep -q '^use warnings;' "$r/$uh" && pass "50-user.HERMES: release change kept" || fail "50-user.HERMES: release change lost"
done_check
