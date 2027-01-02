#!/usr/bin/env bash
# What a chain reads from this machine around an engine's start (sourced by scripts/b390-sglang/round.sh and
# scripts/b390-strata/round.sh; nothing here runs by itself): the power, the memory state, the driver's pool drained
# before a start, an engine's process tree, and what it keeps resident on the GPU.
power() { echo "$(sed 's/1/on mains/;s/0/on battery/' /sys/class/power_supply/AC/online), battery $(cat /sys/class/power_supply/BAT0/capacity)%"; }
gi() { awk -v k="$1" '$1 == k":" { printf "%.2f", $2 / 1048576 }' /proc/meminfo; }
state() { echo "GPUActive $(gi GPUActive) GiB, pool $(gi GPUReclaim) GiB, MemAvailable $(gi MemAvailable) GiB"; }
# the driver's pool back to the host before a start (memory.md): passes until under 1 GiB, three at most
drain() {
  local pass
  for pass in 1 2 3; do
    awk '/^GPUReclaim:/ { exit !($2 < 1048576) }' /proc/meminfo && return
    "$HOME/local/bin/gpu-reclaim-pressure" 2>&1 | tail -1
  done
}
tree() {  # a process, and its children, recursively
  local c
  echo "$1"
  for c in $(pgrep -P "$1"); do tree "$c"; done
}
root_of() {  # the pid engine-running gives an engine by its name there ("sglang-serve, pid N"): its main process
  "$HOME/local/bin/engine-running" | awk -v n="$1, pid " 'index($0, n) == 1 { print substr($0, length(n) + 1); exit }'
}
gtt() {  # GiB the processes of the engine named (as engine-running names it) keep resident on the GPU: the kernel's
         # figure per DRM client (drm-resident-gtt, KiB, the same on every fd of one client), summed over the clients
         # of the file descriptors of the engine's main process and its children
  local root p
  root=$(root_of "$1")
  [ -n "$root" ] || { echo 0.00; return; }
  for p in $(tree "$root"); do cat /proc/"$p"/fdinfo/* 2>/dev/null; done \
    | awk -F'[: \t]+' '/^drm-client-id/ {id=$2} /^drm-resident-gtt/ {r[id]=$2} END {s=0; for (i in r) s+=r[i]; printf "%.2f", s/1048576}'
}
