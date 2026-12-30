#!/usr/bin/env bash
# The shipped profiles against the launchers they were taken from: for each profile, the command
# xenithium-server@.service assembles (through the user manager, /bin/echo in place of the server: a test copy of the
# unit with the system-only lines dropped and the profile paths under /tmp/opencode) against the command the launcher
# execs (the launcher itself, under bwrap with a fake /usr/bin/xenithium-server that prints its arguments one a line).
# The two sides are compared as option -> values, so the order of the flags does not count. Paths under
# /var/lib/xenithium stand for the launchers' ~/local/models folders and the unit's port 8000 for the launchers' 8092;
# the unit always passes --kv-pool-tokens, which two launchers leave to the server's default (auto,
# tools/server/options.cpp), so that value is dropped on the unit's side. Needs no engine running and starts none.
# Exit status: the number of profiles that differ.
set -uo pipefail
export LC_ALL=C
here=$(dirname "$(readlink -f "$0")")
R=${R:-$here/pacman/b-line-ptl-h-git}
T=/tmp/opencode/profcheck; rm -rf $T; mkdir -p $T/share $T/etc $T/out
U=~/.config/systemd/user/xenithium-profile-test@.service
trap 'rm -rf $T; rm -f "$U"; systemctl --user daemon-reload' EXIT
cp "$R"/*.env $T/share/
sys_only='/^User=/d;/^Group=/d;/^SupplementaryGroups=/d;/^StateDirectory=/d;/^ProtectSystem=/d;/^ProtectHome=/d'
sys_only="$sys_only;/^PrivateTmp=/d;/^NoNewPrivileges=/d;/^OOMScoreAdjust=/d;/^OOMPolicy=/d"
sed -e 's#^ExecStart=/usr/bin/xenithium-server#ExecStart=/bin/echo#' \
    -e "s#-/usr/share/xenithium-server/%i.env#-$T/share/%i.env#" \
    -e "s#-/etc/xenithium-server/common.env#-$T/etc/common.env#" \
    -e "s#-/etc/xenithium-server/%i.env#-$T/etc/%i.env#" \
    -e "$sys_only" "$R/xenithium-server@.service" > "$U"
printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > $T/fake-server; chmod 755 $T/fake-server
systemctl --user daemon-reload
norm() { sed -e "s#^$HOME/local/models/b-line/#/var/lib/xenithium/#" \
             -e "s#^$HOME/local/models/#/var/lib/xenithium/#" -e 's#^8092$#8000#'; }
pairs() { awk '/^--/{o=$0; next} {print o" "$0}' | sort; }   # one line per option and value, in a fixed order
all=0; bad=0
while read -r profile launcher env; do
  unit_u="xenithium-profile-test@$profile.service"
  systemctl --user start "$unit_u" 2>/dev/null; sleep 0.4
  journalctl --user -u "$unit_u" --no-pager -o cat --since "-30s" | grep -m1 '^--model ' \
    | tr ' ' '\n' | grep -v -A1 -x -- '--kv-pool-tokens' | grep -v -x -- auto > $T/out/unit
  env $env bwrap --bind / / --dev /dev --proc /proc --bind $T/fake-server /usr/bin/xenithium-server -- "$launcher" \
    > $T/out/argv 2>$T/out/err
  norm < $T/out/argv > $T/out/launch
  if diff <(pairs < $T/out/unit) <(pairs < $T/out/launch) > $T/out/diff; then
    echo "  $profile = ${launcher##*/} ${env:-(defaults)}: the same $(grep -c '^--' $T/out/launch) flags"
  else
    bad=$((bad+1)); echo "  $profile = ${launcher##*/}: DIFFER"; sed 's/^/    /' $T/out/diff | head -12
  fi
  all=$((all+1))
done <<EOF
qwen38-27b-dspine $HOME/local/bin/run-bline-qwen38
qwen38-27b-mtp $HOME/local/bin/run-bline-qwen38 DRAFTER= MTP_DEPTH=3
qwen38-27b-dflash2 $HOME/local/bin/run-bline-qwen38 DRAFTER=$HOME/local/models/b-line/Qwen3.8-27B-DFlash2
qwen4-35b-a3b $HOME/local/bin/run-bline
muse-glimmer-1.5-30b $HOME/local/bin/run-bline-muse
inkling-2-mini $HOME/local/bin/run-bline-inkling
EOF
echo "profiles: $all, differing: $bad"
exit $bad
