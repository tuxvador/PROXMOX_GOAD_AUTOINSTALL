#!/bin/bash
# Remove what the installer created: every VM and container of the pool that is ours, the network, the Proxmox user.
# Kept: the downloads in the ISO folder. Usage: destroy.sh [--yes]
. "$(dirname "$0")/common.sh"
guests=$(pvesh get "/pools/$POOL" --output-format json 2>/dev/null | python3 -c '
import json,sys
for m in json.load(sys.stdin).get("members",[]):
    if m["type"] in ("qemu","lxc"): print(m["type"],m["vmid"],m.get("name",""),"template" if m.get("template") else "")' || true)
echo "This deletes, on $NODE:"; echo "${guests:-  no guests}" | sed 's/^/  /'
echo "  bridges $WAN_BRIDGE $MGMT_BRIDGE $LAB_BRIDGE, user $PVE_USER, role $PVE_ROLE, pool $POOL, $STATE (keys, passwords)"
if [ "${1:-}" != --yes ]; then read -rp "Type 'destroy' to continue: " a || true; [ "$a" = destroy ] || die "cancelled"; fi
# clones before templates: linked clones depend on them
{ grep -v ' template$' <<<"$guests" || true; grep ' template$' <<<"$guests" || true; } | while read -r type id _; do
    [ -n "$id" ] || continue
    if [ "$type" = qemu ]; then qm stop "$id" --skiplock 1 >/dev/null 2>&1 </dev/null || true; qm destroy "$id" --purge 1 >/dev/null </dev/null
    else pct stop "$id" >/dev/null 2>&1 </dev/null || true; pct destroy "$id" --purge 1 >/dev/null </dev/null; fi
    echo "  removed $type $id"
done
"$ROOT/lib/network.sh" down
pveum user delete "$PVE_USER" 2>/dev/null || true; pveum role delete "$PVE_ROLE" 2>/dev/null || true; pveum pool delete "$POOL" 2>/dev/null || true
rm -rf "$STATE" "$ROOT/vpn.md"
say "Done"
