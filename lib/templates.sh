#!/bin/bash
# Download the Windows evaluation ISOs and build GOAD's two templates with Packer. Long: ~15 GB to download, then
# roughly an hour per template. Usage: templates.sh [2019|2016]   (default: both)
. "$(dirname "$0")/common.sh"
secrets
ours "$PROV_VMID" || die "run './install.sh provisioner' first"
prov_up; internet_for_install

fetch() {   # fetch <file> <url>
    [ -f "$ISO_DIR/$1" ] && return
    say "Download $1"
    curl -fL -C - --retry 3 --progress-bar -o "$ISO_DIR/$1.part" "$2"; mv "$ISO_DIR/$1.part" "$ISO_DIR/$1"
}
which=${1:-"2019 2016"}
PACKER_ON_ERROR=${PACKER_ON_ERROR:-cleanup}      # abort: keep a failed build VM, to look at it
if [ "${CHECK_ONLY:-no}" = no ]; then
free=$(df --output=avail -BG "$ISO_DIR" | tail -1 | tr -dc 0-9); [ "$free" -ge 18 ] || die "need 18 GB free in $ISO_DIR, have $free"
fetch virtio-win.iso "$VIRTIO_URL"
for y in $which; do v="WIN${y}_ISO"; u="WIN${y}_URL"; fetch "${!v}" "${!u}"; done
fi

say "Prepare Packer in the container"
on_prov bash -s -- "$LAB_BRIDGE" "$LAB_VLAN" "$CLOUDBASE_URL" <<'IN'
set -euo pipefail
cd /root/GOAD/packer/proxmox; git checkout -q -- .
msi=scripts/sysprep/CloudbaseInitSetup_Stable_x64.msi
[ -s "$msi" ] || curl -fsSL -o "$msi" "$3"
sed -i "s/bridge = \"vmbr3\"/bridge = \"$1\"/; s/vlan_tag = \"10\"/vlan_tag = \"$2\"/" packer.json.pkr.hcl
grep -q "bridge = \"$1\"" packer.json.pkr.hcl
sed -i -E 's/^(vm_disk_format *= *)"qcow2"/\1"raw"/' ./*.pkvars.hcl      # LVM storage has no qcow2
# Sysprep shuts Windows down by itself, which cuts Packer's connection while the script still runs: Packer sees exit
# code 1 and gives up before making the template. With /quit Sysprep only exits, and Packer shuts the VM down itself.
sed -i 's|/generalize /oobe /mode:vm /unattend|/generalize /oobe /mode:vm /quit /unattend|' scripts/sysprep/cloudbase-init-p2.ps1
grep -q '/mode:vm /quit /unattend' scripts/sysprep/cloudbase-init-p2.ps1
mkdir -p iso; bash build_proxmox_iso.sh >/dev/null 2>&1 || true          # upstream also lists a Windows 11 folder that is missing
ls iso/scripts_withcloudinit.iso iso/Autounattend_winserver201[69]_cloudinit.iso >/dev/null
IN
pct pull "$PROV_VMID" /root/GOAD/packer/proxmox/iso/scripts_withcloudinit.iso "$ISO_DIR/scripts_withcloudinit.iso"
on_prov bash -c 'umask 077; rm -f /root/GOAD/packer/proxmox/config.auto.pkrvars.hcl; cat > /root/GOAD/packer/proxmox/config.auto.pkrvars.hcl' <<EOF
proxmox_url             = "https://$MGMT_NET.1:8006/api2/json"
proxmox_username        = "$PVE_USER"
proxmox_password        = "$PVE_PASSWORD"
proxmox_skip_tls_verify = "true"
proxmox_node            = "$NODE"
proxmox_pool            = "$POOL"
proxmox_iso_storage     = "$ISO_STORAGE"
proxmox_vm_storage      = "$VM_STORAGE"
EOF
on_prov bash -c 'cd /root/GOAD/packer/proxmox && packer init . >/dev/null'
for y in $which; do
    on_prov bash -c "cd /root/GOAD/packer/proxmox && packer validate -var-file=windows_server${y}_proxmox_cloudinit.pkvars.hcl ."
    [ "${CHECK_ONLY:-no}" = no ] || continue
    left=$(pvesh get /cluster/resources --type vm --output-format json | python3 -c '
import json, sys
for v in json.load(sys.stdin):
    if v.get("name", "").startswith(sys.argv[1]): print(v["vmid"], "template" if v.get("template") else "vm")' "WinServer${y}x64-cloudinit")
    if grep -q ' template$' <<<"$left"; then say "Template $y already exists"; continue; fi
    [ -z "$left" ] || die "VM $(cut -d' ' -f1 <<<"$left" | tr '\n' ' ')is left from a failed $y build: remove it first (qm destroy <id>)"
    say "Build the Windows Server $y template"
    on_prov bash -c "cd /root/GOAD/packer/proxmox && packer build -on-error=$PACKER_ON_ERROR -var-file=windows_server${y}_proxmox_cloudinit.pkvars.hcl ."
done
[ "${CHECK_ONLY:-no}" = no ] || { say "Packer files are valid, nothing was built"; exit 0; }
"$ROOT/lib/provisioner.sh"      # writes the new template IDs into GOAD's settings
say "Tags"; tag_lab
