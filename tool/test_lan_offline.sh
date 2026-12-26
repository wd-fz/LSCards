#!/usr/bin/env bash
# Linux only. Nothing touches host interfaces. Use a private user/net namespace,
# or run just the isolated phase via sudo in CI when user namespaces are blocked.
set -euo pipefail
if [[ ${1:-} != --isolated ]]; then
  tmp="$(mktemp -d)"
  trap 'rm -r -- "$tmp"' EXIT
  mkdir "$tmp/discovery" "$tmp/manual"
  dart compile exe tool/lan_probe.dart -o "$tmp/client"
  if unshare -Urn true 2>/dev/null; then
    unshare -Urn bash "$0" --isolated "$tmp"
  else
    sudo -n unshare -n bash "$0" --isolated "$tmp" "$(id -u)" "$(id -g)"
  fi
  exit
fi
tmp="$2"
# The CI fallback needs root for network namespaces only. Keep clients and
# result directories owned by the runner so the outer cleanup also succeeds.
client=("$tmp/client")
if [[ $# == 4 ]]; then
  client=(setpriv --reuid "$3" --regid "$4" --clear-groups --no-new-privs "${client[@]}")
fi
ip link set lo up
unshare -n bash -c 'ip link set lo up; touch "$1/guest"; exec sleep 110' _ "$tmp" &
guest=$!
trap 'kill "$guest" 2>/dev/null || true' EXIT
for _ in {1..100}; do [[ -e $tmp/guest ]] && break; sleep .05; done
test -e "$tmp/guest"
in_guest() { nsenter -t "$guest" -n -- "$@"; }
ip link add host0 type veth peer name guest0
ip link set guest0 netns "$guest"
ip addr add 192.168.72.1/24 dev host0
ip link set host0 up
in_guest ip addr add 192.168.72.2/24 dev guest0
in_guest ip link set guest0 up
test -z "$(ip route show default)"
test -z "$(in_guest ip route show default)"
ip route
in_guest ip route
# Even an unreachable system proxy must not interfere with LAN sockets.
export http_proxy=http://192.168.72.253:8080 https_proxy=http://192.168.72.253:8080
for mode in discovery manual; do
  dir="$tmp/$mode"
  timeout 40 "${client[@]}" host "$mode" "$dir" > "$dir/host-result" &
  host=$!
  for _ in {1..150}; do [[ -e $dir/ready ]] && break; sleep .05; done
  test -e "$dir/ready"
  if [[ $mode == discovery ]]; then test ! -e "$dir/invite"; fi
  in_guest timeout 35 "${client[@]}" guest "$mode" "$dir" > "$dir/guest-result"
  wait "$host"
  grep -Eq '^[0-9a-f]{64}$' "$dir/guest-result"
  cmp "$dir/host-result" "$dir/guest-result"
  echo "$mode • two offline peers, six moves, reconnect, resignation and identical final hashes"
done
