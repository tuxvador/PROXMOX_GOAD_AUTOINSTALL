# Shared by all scripts: settings, generated secrets, small helpers. Sourced, not run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/goad.conf"
[ ! -f "$ROOT/goad.local.conf" ] || . "$ROOT/goad.local.conf"
STATE=/root/.goad-lab
LOG_DIR=$STATE/logs
BG_UNIT=goad-install             # service that runs a step started with --background
NODE="$(hostname)"

say()  { printf '\n[+] %s\n' "$*"; }
die()  { printf '[!] %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" = 0 ] && command -v pveversion >/dev/null || die "run this as root on the Proxmox host"

# Secrets are generated once and kept, so every step can be run again.
secrets() {
    umask 077; mkdir -p "$STATE"
    [ -f "$STATE/id_ed25519" ] || ssh-keygen -q -t ed25519 -N '' -C goad-lab -f "$STATE/id_ed25519"
    local s="$STATE/secrets.env" k p; touch "$s"       # only what is missing is generated
    grep -q '^FW_PASSWORD=' "$s"  || echo "FW_PASSWORD=$(openssl rand -hex 12)" >> "$s"
    grep -q '^PVE_PASSWORD=' "$s" || echo "PVE_PASSWORD=$(openssl rand -hex 16)" >> "$s"
    for k in FW VPN; do
        grep -q "^${k}_WG_KEY=" "$s" || { p=$(wg genkey); echo "${k}_WG_KEY=$p"; echo "${k}_WG_PUB=$(wg pubkey <<<"$p")"; } >> "$s"
    done
    . "$STATE/secrets.env"; umask 022
}

vm_exists() { qm status "$1" >/dev/null 2>&1; }
ct_exists() { pct status "$1" >/dev/null 2>&1; }
# Refuse to touch a guest that has our ID but is not ours.
ours()      { { qm config "$1" 2>/dev/null || pct config "$1" 2>/dev/null; } | grep -qE '^tags:.*goad-lab'; }
SSH_OPTS=(-i "$STATE/id_ed25519" -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$STATE/known_hosts" -o ConnectTimeout=5 -o BatchMode=yes)
on_fw()     { ssh "${SSH_OPTS[@]}" "root@$MGMT_NET.2" "$@"; }
on_prov()   { pct exec "$PROV_VMID" -- env HOME=/root LANG=C.UTF-8 LC_ALL=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin "$@"; }

# The provisioning container is stopped when no install runs ('./install.sh stop'): start it when needed.
prov_up() {
    pct status "$PROV_VMID" | grep -q running && return 0
    say "Start the provisioning container $PROV_VMID"; pct start "$PROV_VMID"
    wait_for 60 "the container" on_prov true
}
# GOAD's installs download from the internet through the lab network.
need_internet() { [ "$LAB_INTERNET" = yes ] || die "the lab has no internet (LAB_INTERNET=no): run './install.sh internet yes' first"; }

wait_for() {   # wait_for <seconds> <what> <command...>
    local t=$1 what=$2; shift 2
    local end=$((SECONDS + t))
    until "$@" >/dev/null 2>&1 </dev/null; do [ $SECONDS -lt $end ] || die "timed out waiting for $what"; sleep 3; done
}
