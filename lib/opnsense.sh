#!/bin/bash
# Create the OPNsense VM from the ready-made "nano" image and import our configuration at its first boot.
. "$(dirname "$0")/common.sh"
secrets

# Swap as large as the RAM. OPNsense's own option always makes 2 GB, but it reuses a file that already exists.
add_swap() {
    say "Swap on OPNsense: $FW_RAM MB"
    on_fw sh -s "$FW_RAM" <<'FW'
set -e
f=/usr/swap0
if [ "$(stat -f %z $f 2>/dev/null)" != $(($1 * 1048576)) ]; then
    swapoff /dev/md98 2>/dev/null || true; mdconfig -d -u md98 2>/dev/null || true
    rm -f $f; dd if=/dev/zero of=$f bs=1m count=$1 status=none; chmod 600 $f
fi
cat > /tmp/swapflag.php <<'PHP'
<?php
require_once 'config.inc'; require_once 'util.inc';
if (empty($config['system']['use_swap_file'])) { $config['system']['use_swap_file'] = 2048; write_config('Swap file (goad-lab)'); }
PHP
php /tmp/swapflag.php; rm /tmp/swapflag.php
grep -q use_swap_file /conf/config.xml
swapinfo | grep -q md98 || { mdconfig -a -t vnode -f $f -u md98 >/dev/null; swapon /dev/md98; }
swapinfo -m
FW
}

# The VPN profile (secret) and vpn.md, the guide with this lab's addresses (no keys in it).
vpn_files() {
    local host v args=(); host=$(ip -4 -o addr show "$UPLINK" | awk '{print $4; exit}' | cut -d/ -f1)
    cat > "$STATE/goad-vpn.conf" <<EOF
[Interface]
PrivateKey = $VPN_WG_KEY
Address = $VPN_NET.2/32

[Peer]
PublicKey = $FW_WG_PUB
Endpoint = $host:$VPN_PORT
AllowedIPs = $VPN_NET.1/32, $LAB_NET.0/24, $ATTACK_NET.0/24, $MGMT_NET.0/24
PersistentKeepalive = 25
EOF
    chmod 600 "$STATE/goad-vpn.conf"
    for v in LAB_NET ATTACK_NET MGMT_NET VPN_NET VPN_PORT FW_VMID PROV_IP ROOT; do args+=(-e "s|@$v@|${!v}|g"); done
    sed "${args[@]}" -e "s|@PROXMOX@|$host|g" "$ROOT/lib/vpn.md.in" > "$ROOT/vpn.md"
}

if vm_exists "$FW_VMID"; then
    ours "$FW_VMID" || die "VM $FW_VMID exists and is not part of the lab: change FW_VMID"
    say "OPNsense VM $FW_VMID already exists, not created again (./install.sh destroy removes it)"
    qm status "$FW_VMID" | grep -q running || qm start "$FW_VMID"
    wait_for 180 "SSH on OPNsense" on_fw true; add_swap; "$ROOT/lib/internet.sh"; say "Boot order"; boot_order; vpn_files; say "How to connect: $ROOT/vpn.md"; exit 0
fi
ct_exists "$FW_VMID" && die "container $FW_VMID exists: change FW_VMID"

img="$ISO_DIR/OPNsense-$FW_VERSION-nano-amd64.img"      # a disk image, not an ISO: Proxmox lists .img files there too
if [ ! -f "$img" ]; then
    say "Download OPNsense $FW_VERSION"
    curl -fL --progress-bar -o "$img.bz2" "$FW_MIRROR/${img##*/}.bz2"
    echo "$FW_SHA256  $img.bz2" | sha256sum -c --quiet || die "checksum mismatch"
    bunzip2 -c "$img.bz2" > "$img.part"; mv "$img.part" "$img"; rm -f "$img.bz2"
fi

say "Configuration CD"
work=$(mktemp -d "$STATE/work.XXXX"); iso="$ISO_DIR/goad-fw-config.iso"
trap 'rm -rf "$work" "$iso"' EXIT          # it holds keys and the password hash
mkdir "$work/conf"
li=$(lab_internet)      # before the settings are read again below
( set -a; . "$ROOT/goad.conf"; [ ! -f "$ROOT/goad.local.conf" ] || . "$ROOT/goad.local.conf"; . "$STATE/secrets.env"
  SSH_PUBKEY=$(cat "$STATE/id_ed25519.pub"); LAB_INTERNET=$li; python3 "$ROOT/lib/opnsense-config.py" ) > "$work/conf/config.xml"
python3 -c 'import sys,xml.dom.minidom as m; m.parse(sys.argv[1])' "$work/conf/config.xml"
genisoimage -quiet -r -J -V GOADCONF -o "$iso" "$work/conf/.." 2>/dev/null; chmod 600 "$iso"

say "Create VM $FW_VMID"
qm create "$FW_VMID" --name goad-opnsense --tags goad-lab --pool "$POOL" --ostype other --cpu host --cores 2 \
    --memory "$FW_RAM" --balloon 0 --scsihw virtio-scsi-pci --serial0 socket --onboot 0 \
    --net0 "virtio,bridge=$WAN_BRIDGE" --net1 "virtio,bridge=$MGMT_BRIDGE" --net2 "virtio,bridge=$LAB_BRIDGE" \
    --scsi0 "$VM_STORAGE:0,import-from=$img,discard=on" --boot order=scsi0 \
    --ide2 "$ISO_STORAGE:iso/${iso##*/},media=cdrom" >/dev/null
qm resize "$FW_VMID" scsi0 "$FW_DISK"

say "First boot (a few minutes)"
qm start "$FW_VMID"
python3 "$ROOT/lib/opnsense-import.py" "/var/run/qemu-server/$FW_VMID.serial0" cd0
qm set "$FW_VMID" --ide2 none,media=cdrom >/dev/null; qm set "$FW_VMID" --delete ide2 >/dev/null || true
ssh-keygen -q -R "$MGMT_NET.2" -f "$STATE/known_hosts" >/dev/null 2>&1 || true
wait_for 120 "SSH on OPNsense" on_fw true
on_fw opnsense-version
add_swap
say "Boot order"; boot_order

vpn_files
say "OPNsense is ready. How to connect: $ROOT/vpn.md   Web page: https://$MGMT_NET.2 (root, password in $STATE/secrets.env)"
