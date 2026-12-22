# Shared by all scripts: settings, generated secrets, small helpers. Sourced, not run.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
. "$ROOT/goad.conf"
STATE=/root/.goad-lab
LOG_DIR=$STATE/logs
BG_UNIT=goad-install             # service that runs a step started with --background
NODE="$(hostname)"

say()  { printf '\n[+] %s\n' "$*"; }
die()  { printf '[!] %s\n' "$*" >&2; exit 1; }

LAB_INTERNET_INSTALLED=${LAB_INTERNET_INSTALLED:-$LAB_INTERNET}     # empty: the same as LAB_INTERNET
case "$LAB_INTERNET/$LAB_INTERNET_INSTALLED" in
yes/yes|yes/no|no/no) ;;
no/yes) die "LAB_INTERNET_INSTALLED=yes is not possible with LAB_INTERNET=no (the global switch): change one of them in goad.conf";;
*)      die "LAB_INTERNET and LAB_INTERNET_INSTALLED must be yes or no (now '$LAB_INTERNET' and '$LAB_INTERNET_INSTALLED')";;
esac

ATTACK_AFTER_INSTALL=${ATTACK_AFTER_INSTALL:-no}; PROV_AFTER_INSTALL=${PROV_AFTER_INSTALL:-keep}
case "$ATTACK_AFTER_INSTALL" in yes|no) ;; *) die "ATTACK_AFTER_INSTALL must be yes or no (now '$ATTACK_AFTER_INSTALL')";; esac
case "$PROV_AFTER_INSTALL" in keep|stop|destroy) ;; *) die "PROV_AFTER_INSTALL must be keep, stop or destroy (now '$PROV_AFTER_INSTALL')";; esac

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
    ct_exists "$PROV_VMID" || die "no provisioning container $PROV_VMID (removed by PROV_AFTER_INSTALL=destroy?): run './install.sh provisioner'"
    pct status "$PROV_VMID" | grep -q running && return 0
    say "Start the provisioning container $PROV_VMID"; pct start "$PROV_VMID"
    wait_for 60 "the container" on_prov true
}
# The lab's internet outside the install steps: on only if LAB_INTERNET (global) and LAB_INTERNET_INSTALLED are yes.
lab_internet() { echo "$LAB_INTERNET_INSTALLED"; }     # the check above makes it no whenever LAB_INTERNET=no
# GOAD's installs download through the lab network: the step turns the internet on (if LAB_INTERNET=yes), and puts
# back lab_internet when it ends, also after a failure or Ctrl-C.
internet_for_install() {
    "$ROOT/lib/internet.sh" --install
    trap '"$ROOT/lib/internet.sh" || echo "[!] the lab internet could not be set back: run ./install.sh internet" >&2' EXIT
    trap 'exit 130' INT TERM HUP
}

# "id name" of each lab server, domain controllers first (not OPNsense, not the attack machine).
servers() {
    pvesh get "/pools/$POOL" --output-format json | python3 -c '
import json, sys
fw, kali = int(sys.argv[1]), int(sys.argv[2])
rows = [(m.get("name", ""), m["vmid"]) for m in json.load(sys.stdin).get("members", [])
        if m["type"] == "qemu" and not m.get("template") and m["vmid"] not in (fw, kali)]
for name, vmid in sorted(rows, key=lambda r: (not r[0].upper().startswith("DC"), r[0])): print(vmid, name)' "$FW_VMID" "$KALI_VMID"
}
dcs()    { servers | awk 'toupper($2) ~ /^DC/'; }
others() { servers | awk 'toupper($2) !~ /^DC/'; }

# Tags of the lab's guests: goad-lab on all, plus their role. Packer and Terraform create the templates and servers
# without tags. Replaces the guest's tags.
tag_lab() {
    local id n
    qm set "$FW_VMID" --tags "goad-lab;goad-firewall" >/dev/null
    ! ct_exists "$PROV_VMID" || pct set "$PROV_VMID" --tags "goad-lab;goad-provisioning" >/dev/null
    ! ours "$KALI_VMID" || qm set "$KALI_VMID" --tags "goad-lab;goad-attack" >/dev/null
    templates | while read -r id n; do [ -z "$id" ] || qm set "$id" --tags "goad-lab;goad-template" >/dev/null; done
    dcs       | while read -r id n; do [ -z "$id" ] || qm set "$id" --tags "goad-lab;goad-dc" >/dev/null; done
    others    | while read -r id n; do [ -z "$id" ] || qm set "$id" --tags "goad-lab;goad-server" >/dev/null; done
    echo "    tags: goad-lab, and goad-firewall, goad-provisioning, goad-attack, goad-template, goad-dc or goad-server"
}
# "id name" of the Windows templates in the pool.
templates() {
    pvesh get "/pools/$POOL" --output-format json | python3 -c '
import json, sys
for m in json.load(sys.stdin).get("members", []):
    if m["type"] == "qemu" and m.get("template"): print(m["vmid"], m.get("name", ""))'
}

# What Proxmox starts at boot (LAB_ONBOOT): OPNsense, then the domain controllers, then the other servers.
# Proxmox stops them in the reverse order. The container stays off: the install steps start it.
boot_order() {
    local on=0 id n; [ "$LAB_ONBOOT" = yes ] && on=1
    qm set "$FW_VMID" --onboot $on --startup order=1,up=60 >/dev/null
    dcs    | while read -r id n; do [ -z "$id" ] || qm set "$id" --onboot $on --startup order=2,up=30 >/dev/null; done
    others | while read -r id n; do [ -z "$id" ] || qm set "$id" --onboot $on --startup order=3 >/dev/null; done
    echo "    start with Proxmox: $LAB_ONBOOT (OPNsense, then the domain controllers, then the other servers)"
}

wait_for() {   # wait_for <seconds> <what> <command...>
    local t=$1 what=$2; shift 2
    local end=$((SECONDS + t))
    until "$@" >/dev/null 2>&1 </dev/null; do [ $SECONDS -lt $end ] || die "timed out waiting for $what"; sleep 3; done
}
