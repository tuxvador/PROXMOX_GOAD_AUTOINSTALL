#!/bin/bash
# Create the provisioning container and install GOAD's tools in it.
. "$(dirname "$0")/common.sh"
secrets
if ct_exists "$PROV_VMID"; then
    ours "$PROV_VMID" || die "container $PROV_VMID exists and is not part of the lab: change PROV_VMID"
    pct status "$PROV_VMID" | grep -q running || pct start "$PROV_VMID"
else
    vm_exists "$PROV_VMID" && die "VM $PROV_VMID exists: change PROV_VMID"
    tpl=$(pveam list "$ISO_STORAGE" | awk '{print $1}' | grep "/$PROV_TEMPLATE" | sort -V | tail -1 || true)
    if [ -z "$tpl" ]; then
        pveam update >/dev/null
        name=$(pveam available --section system | awk '{print $2}' | grep "^$PROV_TEMPLATE.*amd64" | sort -V | tail -1)
        say "Download $name"; pveam download "$ISO_STORAGE" "$name" >/dev/null; tpl="$ISO_STORAGE:vztmpl/$name"
    fi
    say "Create container $PROV_VMID"
    pct create "$PROV_VMID" "$tpl" --hostname goad-provisioning --tags goad-lab --pool "$POOL" --unprivileged 1 --features nesting=1 \
        --cores 4 --memory "$PROV_RAM" --swap "$PROV_SWAP" --rootfs "$VM_STORAGE:$PROV_DISK" --onboot 0 \
        --net0 "name=eth0,bridge=$MGMT_BRIDGE,ip=$PROV_IP/24,gw=$MGMT_NET.2" --nameserver "$MGMT_NET.2" --searchdomain goad.internal \
        --ssh-public-keys "$STATE/id_ed25519.pub" >/dev/null
    pct start "$PROV_VMID"
fi
wait_for 60 "internet in the container (through OPNsense)" on_prov getent hosts deb.debian.org

say "Tools (Terraform $TERRAFORM_VERSION, Packer $PACKER_VERSION, GOAD ${GOAD_REF:0:7})"
on_prov bash -s -- "$TERRAFORM_VERSION" "$PACKER_VERSION" "$GOAD_REPO" "$GOAD_REF" "$COMMUNITY_GENERAL_VERSION" <<'IN'
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get -qq update
apt-get -qq -y install --no-install-recommends git curl ca-certificates unzip python3 python3-venv genisoimage sshpass openssh-client rsync tmux locales >/dev/null
[ -e /usr/bin/mkisofs ] || ln -s genisoimage /usr/bin/mkisofs
hashi() {
    [ "$($1 version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)" = "$2" ] && return
    local f="$1_$2_linux_amd64.zip" d; d=$(mktemp -d)
    curl -fsS -o "$d/$f" "https://releases.hashicorp.com/$1/$2/$f"
    curl -fsS "https://releases.hashicorp.com/$1/$2/$1_$2_SHA256SUMS" | grep " $f\$" > "$d/sum"
    (cd "$d" && sha256sum -c --quiet sum && unzip -qo "$f" "$1" -d /usr/local/bin); rm -rf "$d"
}
hashi terraform "$1"; hashi packer "$2"
[ -d /root/GOAD/.git ] || git init -q /root/GOAD
cd /root/GOAD
if [ "$(git rev-parse -q --verify HEAD || true)" != "$4" ]; then
    git fetch -q --depth 1 "$3" "$4"; git checkout -qf FETCH_HEAD
fi
# Same steps as goad.sh, which would otherwise do them in its first interactive start
if [ "$(cat /root/.goad/.ready 2>/dev/null)" != "$4 $5" ]; then
    mkdir -p /root/.goad; rm -rf /root/.goad/.venv; python3 -m venv /root/.goad/.venv; . /root/.goad/.venv/bin/activate
    pip -q install --no-cache-dir --upgrade pip; pip -q install --no-cache-dir -r requirements_311.yml
    cd ansible; git checkout -q -- requirements_311.yml
    sed -i "s/^  - name: community.general\$/&\n    version: $5/" requirements_311.yml; grep -q "version: $5" requirements_311.yml
    ok=no       # galaxy.ansible.com is often slow or silent: retry, finished collections are kept
    for try in 1 2 3 4; do ansible-galaxy install --force-with-deps --timeout 60 -r requirements_311.yml >/dev/null && { ok=yes; break; }; sleep 10; done
    [ $ok = yes ]; echo "$4 $5" > /root/.goad/.ready
fi
apt-get clean
IN

say "GOAD settings"
pct push "$PROV_VMID" "$ROOT/goad.conf" /root/goad.conf
[ ! -f "$ROOT/goad.local.conf" ] || pct push "$PROV_VMID" "$ROOT/goad.local.conf" /root/goad.local.conf
on_prov mkdir -p /root/lib; pct push "$PROV_VMID" "$ROOT/lib/goad-ram.sh" /root/lib/goad-ram.sh --perms 755
on_prov git -C /root/GOAD checkout -q -- ad/GOAD/providers/proxmox/windows.tf
on_prov /root/lib/goad-ram.sh /root/GOAD
tid() { pvesh get /cluster/resources --type vm --output-format json | python3 -c '
import json,sys
ids=[v["vmid"] for v in json.load(sys.stdin) if v.get("template") and v.get("name","").startswith(sys.argv[1])]
print(max(ids) if ids else 0)' "$1"; }
on_prov bash -c 'umask 077; rm -f /root/.goad/goad.ini; cat > /root/.goad/goad.ini' <<EOF
[default]
lab = GOAD
provider = proxmox
provisioner = local
ip_range = $LAB_NET

[proxmox]
pm_api_url = https://$MGMT_NET.1:8006/api2/json
pm_user = $PVE_USER
pm_pass = $PVE_PASSWORD
pm_node = $NODE
pm_pool = $POOL
pm_full_clone = false
pm_storage = $VM_STORAGE
pm_vlan = $LAB_VLAN
pm_network_bridge = $LAB_BRIDGE
pm_network_model = e1000

[proxmox_templates_id]
winserver2019_x64 = $(tid WinServer2019x64)
winserver2016_x64 = $(tid WinServer2016x64)
EOF
say "Container ready: pct enter $PROV_VMID"
