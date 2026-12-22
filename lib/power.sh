#!/bin/bash
# Start, stop and snapshot the lab.
# Usage: power.sh start | stop | snapshot [name] | revert [name] [--yes] | snapshots [delete <name>]
# The servers are the VMs of the pool that are not templates and not OPNsense. They are always snapshotted
# and reverted together, while stopped: the three domains then stay consistent with each other.
. "$(dirname "$0")/common.sh"

# "id name" of each lab server, domain controllers first.
servers() {
    pvesh get "/pools/$POOL" --output-format json | python3 -c '
import json, sys
fw = int(sys.argv[1])
rows = [(m.get("name", ""), m["vmid"]) for m in json.load(sys.stdin).get("members", [])
        if m["type"] == "qemu" and not m.get("template") and m["vmid"] != fw]
for name, vmid in sorted(rows, key=lambda r: (not r[0].upper().startswith("DC"), r[0])): print(vmid, name)' "$FW_VMID"
}
dcs()    { servers | awk 'toupper($2) ~ /^DC/'; }
others() { servers | awk 'toupper($2) !~ /^DC/'; }
running() { qm status "$1" 2>/dev/null | grep -q running; }

# Start a group of servers and wait until Windows answers through the guest agent.
start_group() {
    local id name
    while read -r id name; do [ -z "$id" ] || running "$id" || { echo "    start $name ($id)"; qm start "$id" </dev/null >/dev/null; }; done
}
wait_group() {
    local id name
    while read -r id name; do [ -z "$id" ] || { wait_for 600 "$name to start" qm agent "$id" ping; echo "    $name is up"; }; done
}
# Shut a group down in parallel; after 5 minutes a server is switched off.
stop_group() {
    local id name pids=()
    while read -r id name; do
        [ -n "$id" ] && running "$id" || continue
        echo "    shut down $name ($id)"; qm shutdown "$id" --timeout 300 --forceStop 1 </dev/null & pids+=($!)
    done
    [ ${#pids[@]} = 0 ] || wait "${pids[@]}"
}

start_lab() {
    [ -n "$(servers)" ] || die "no lab servers in pool $POOL: run './install.sh lab' first"
    say "OPNsense"
    running "$FW_VMID" || qm start "$FW_VMID"
    wait_for 180 "SSH on OPNsense" on_fw true; echo "    OPNsense is up"
    say "Domain controllers"; dcs | start_group; dcs | wait_group
    say "Member servers";     others | start_group; others | wait_group
}
stop_servers() { say "Member servers"; others | stop_group; say "Domain controllers"; dcs | stop_group; }
has_snap() { qm listsnapshot "$1" | awk '{print $2}' | grep -qx "$2"; }

cmd=${1:-}; shift || true
yes=no; args=()
for a in "$@"; do if [ "$a" = --yes ]; then yes=yes; else args+=("$a"); fi; done
set -- "${args[@]}"
if [ "$cmd" = snapshots ] && [ "${1:-}" = delete ]; then sub=delete; name=${2:-}; [ -n "$name" ] || die "usage: ./install.sh snapshots delete <name>"
else sub=; name=${1:-clean}; fi
[[ "$name" =~ ^[A-Za-z][A-Za-z0-9_-]{0,39}$ ]] || die "a snapshot name starts with a letter and has letters, digits, '-' and '_' only (40 at most)"

case "$cmd" in
start)
    start_lab
    say "Lab started. The container $PROV_VMID is only needed for installs: it stays as it is";;
stop)
    stop_servers
    say "OPNsense";  running "$FW_VMID" && { echo "    shut down"; qm shutdown "$FW_VMID" --timeout 180 --forceStop 1; }
    say "Container"; pct status "$PROV_VMID" 2>/dev/null | grep -q running && { echo "    shut down"; pct shutdown "$PROV_VMID" --timeout 60 --forceStop 1; }
    say "Lab stopped";;
snapshot)
    list=$(servers); [ -n "$list" ] || die "no lab servers in pool $POOL"
    while read -r id n; do ! has_snap "$id" "$name" || die "$n already has a snapshot '$name': choose another name, or delete it with './install.sh snapshots delete $name'"; done <<<"$list"
    was=$(while read -r id n; do running "$id" && echo "$id $n"; done <<<"$list" || true)
    say "Snapshot '$name' of the five servers, taken while they are stopped"
    stop_servers
    while read -r id n; do qm snapshot "$id" "$name" --description "goad-lab $(date '+%F %R')" </dev/null >/dev/null; echo "    $n: done"; done <<<"$list"
    [ -z "$was" ] || start_lab
    say "Snapshot '$name' taken. Go back to it with './install.sh revert $name'";;
revert)
    list=$(servers); [ -n "$list" ] || die "no lab servers in pool $POOL"
    while read -r id n; do has_snap "$id" "$name" || die "$n has no snapshot '$name' (see './install.sh snapshots')"; done <<<"$list"
    echo "This puts the five servers back to snapshot '$name'. Everything done on them since is lost:"
    sed 's/^/  /' <<<"$list"
    if [ "$yes" = no ]; then read -rp "Type 'revert' to continue: " a || true; [ "$a" = revert ] || die "cancelled"; fi
    say "Switch the servers off and go back to '$name'"
    while read -r id n; do running "$id" && qm stop "$id" </dev/null; qm rollback "$id" "$name" </dev/null >/dev/null; echo "    $n: back to '$name'"; done <<<"$list"
    start_lab
    say "Lab back to '$name'";;
snapshots)
    if [ "$sub" = delete ]; then
        servers | while read -r id n; do has_snap "$id" "$name" && { qm delsnapshot "$id" "$name" </dev/null; echo "    $n: '$name' deleted"; } || true; done
        exit 0
    fi
    servers | while read -r id n; do
        printf '    %-6s %-4s ' "$n" "$id"
        pvesh get "/nodes/$NODE/qemu/$id/snapshot" --output-format json | python3 -c '
import json, sys, time
s = [x for x in json.load(sys.stdin) if x["name"] != "current"]
print(", ".join("%s (%s)" % (x["name"], time.strftime("%Y-%m-%d %H:%M", time.localtime(x["snaptime"]))) for x in sorted(s, key=lambda x: x["snaptime"])) or "none")'
    done;;
*) die "usage: $0 start|stop|snapshot [name]|revert [name] [--yes]|snapshots [delete <name>]";;
esac
