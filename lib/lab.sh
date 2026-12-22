#!/bin/bash
# Run GOAD's own installer in the container. Usage: lab.sh check|install|shell|swap
. "$(dirname "$0")/common.sh"
secrets
ours "$PROV_VMID" || die "run './install.sh provisioner' first"
prov_up
goad() {
    pct exec "$PROV_VMID" -- env HOME=/root LANG=C.UTF-8 LC_ALL=C.UTF-8 PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin TERM="${TERM:-xterm}" TF_VAR_pm_password="$PVE_PASSWORD" \
        TF_CLI_ARGS_apply=-auto-approve bash -c 'cd /root/GOAD && ./goad.sh "$@"' goad "$@"
}
# The GOAD instance of this lab, if one was created, and its status.
instance() { on_prov bash -c 'for f in /root/GOAD/workspace/*/instance.json; do [ -f "$f" ] || continue
    python3 -c "import json,sys; d=json.load(open(sys.argv[1])); print(d[\"id\"]) if d.get(\"lab\")==\"GOAD\" and d.get(\"provider\")==\"proxmox\" else None" "$f"; done' | head -1; }
inst_status() { [ -n "$1" ] || return 0; on_prov python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("status",""))' "/root/GOAD/workspace/$1/instance.json"; }
case "${1:-install}" in
check)   goad -t check -l GOAD -p proxmox -ip "$LAB_NET";;
shell)   goad -l GOAD -p proxmox -ip "$LAB_NET";;
install)
    on_prov grep -qE '^winserver20(16|19)_x64 = 0$' /root/.goad/goad.ini && die "Windows templates missing: run './install.sh templates' first"
    # GOAD's exit code is always 0, even after a crash: judge by the status it records in the instance.
    # Running this step again continues an install that stopped.
    inst=$(instance); state=$(inst_status "$inst")
    [ "$state" = installed ] || internet_for_install
    case "$state" in
    installed)                say "The lab is already installed ($inst)";;
    "ready for provisioning") say "Servers exist: continue with GOAD's Ansible configuration ($inst). Several hours"
                              goad -t install -i "$inst" -a yes;;
    "not provided")           say "Continue the install of $inst. Several hours"
                              goad -t install -i "$inst";;
    "")                       say "GOAD install: the five servers, then Active Directory. Several hours"
                              printf 'y\n' | goad -t install -l GOAD -p proxmox -ip "$LAB_NET"   # answers "Create lab with these settings?"
                              inst=$(instance);;
    *)                        die "GOAD instance $inst is in an unknown state: '$state'";;
    esac
    state=$(inst_status "$inst")
    [ "$state" = installed ] || die "GOAD stopped (instance ${inst:-not created}, status '${state:-none}'). Run './install.sh lab' again to continue"
    say "GOAD lab installed ($inst)"
    say "Tags and boot order"; tag_lab; boot_order
    "$ROOT/lib/lab.sh" swap
    "$ROOT/lib/after-install.sh";;
swap)    # Windows page file as large as the RAM (by default Windows chooses the size itself)
    inv=$(on_prov bash -c 'ls -td /root/GOAD/workspace/*/inventory 2>/dev/null | head -1')
    [ -n "$inv" ] || die "no lab instance yet"
    for vm in dc01 dc02 dc03 srv02 srv03; do
        ram="GOAD_RAM_${vm^^}"; ram=${!ram}
        say "$vm: page file $ram MB, then restart"
        on_prov bash -c 'cd /root/GOAD/ansible && . /root/.goad/.venv/bin/activate &&
            ansible "$1" -i ../ad/GOAD/data/inventory -i "$2" -m community.windows.win_pagefile \
                -a "drive=C initial_size=$3 maximum_size=$3 override=true automatic=false state=present test_path=false" &&
            ansible "$1" -i ../ad/GOAD/data/inventory -i "$2" -m ansible.windows.win_reboot' _ "$vm" "$inv" "$ram"
    done;;
*) die "usage: $0 check|install|shell|swap";;
esac
