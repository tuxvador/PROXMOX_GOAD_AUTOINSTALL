#!/bin/bash
# The end of the lab install ('lab' and 'all'), as set in goad.conf: ATTACK_AFTER_INSTALL, PROV_AFTER_INSTALL.
. "$(dirname "$0")/common.sh"
[ "$ATTACK_AFTER_INSTALL" = no ] || { say "Attack machine (ATTACK_AFTER_INSTALL=yes)"; "$ROOT/lib/attack.sh"; }
case "$PROV_AFTER_INSTALL" in
keep) ;;
stop)
    pct status "$PROV_VMID" 2>/dev/null | grep -q running || exit 0
    say "Stop the provisioning container $PROV_VMID (PROV_AFTER_INSTALL=stop)"
    pct shutdown "$PROV_VMID" --timeout 60 --forceStop 1 </dev/null;;
destroy)
    ct_exists "$PROV_VMID" || exit 0
    ours "$PROV_VMID" || die "container $PROV_VMID is not part of the lab: not removed"
    say "Remove the provisioning container $PROV_VMID and GOAD's state in it (PROV_AFTER_INSTALL=destroy)"
    pct stop "$PROV_VMID" >/dev/null 2>&1 </dev/null || true
    pct destroy "$PROV_VMID" --purge 1 >/dev/null </dev/null
    echo "    './install.sh provisioner' makes a new one; check, shell, swap, templates and lab need it";;
esac
