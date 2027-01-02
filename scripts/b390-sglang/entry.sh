#!/bin/bash
# The entry of run-sglang's container: Sybil's entrypoint (local-ai-registry, ornith-b390-exl3: the by-path links
# Level Zero looks a render node up by inside a container), then the command as the user who started the container,
# not as root. So the server is this user's process on the host, run through a link named like the engine: listed by
# bin/engine-running, its GPU counters readable by bin/stop-engine, and one SIGTERM from the user enough.
# Kiri's containers are root's on this host (2027-01-01): as root, this user could neither read /proc/<pid>/fdinfo
# nor signal the server. HOME is the mounted cache directory, for the compiler caches the recipe keeps.
# The environment: HOST_UID, HOST_GID (the user), ENGINE_NAME (the link's name, sglang-serve). The command is given
# in full by the launcher: /opt/venv/bin/<ENGINE_NAME> -m sglang.launch_server ...
set -euo pipefail
mkdir -p /dev/dri/by-path
for node in /dev/dri/renderD*; do
  [ -e "$node" ] || continue
  name=${node##*/}
  device=$(readlink -f "/sys/class/drm/$name/device")
  pci=${device##*/}
  ln -sfn "../$name" "/dev/dri/by-path/pci-$pci-render"
done
# The link goes into the environment's own bin, where Python finds its packages: run through a link elsewhere, the
# same file is the system interpreter without them (the base image tried both ways, 2027-01-01).
link=/opt/venv/bin/${ENGINE_NAME:?}
ln -sfn python3 "$link"
mkdir -p "$HOME" && chown "$HOST_UID:$HOST_GID" "$HOME"
echo 1000 > /proc/self/oom_score_adj   # out of memory, the kernel kills this engine first, not the desktop (run-bline)
# No supplementary groups (--clear-groups): the image has a user of this number, whose groups would be other groups
# on the host; the engine needs none, its render node being open to every user.
exec setpriv --reuid "$HOST_UID" --regid "$HOST_GID" --clear-groups --inh-caps=-all "$@"
