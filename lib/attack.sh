#!/bin/bash
# Kali without a desktop on the attack network: Kali's cloud image, set up by cloud-init, then its tools over SSH.
# Run again: starts the VM, and updates its keys and tools. Proxmox has no route to the attack
# network, so SSH goes through OPNsense (allowed from management).
. "$(dirname "$0")/common.sh"
secrets
img="$ISO_DIR/$(basename "$KALI_URL")"
keys="$STATE/attack_keys"          # optional: more public keys for the kali user, one per line (your computer's)
on_kali() { ssh "${SSH_OPTS[@]}" -o ServerAliveInterval=30 -o "ProxyCommand=ssh ${SSH_OPTS[*]} -W %h:%p root@$MGMT_NET.2" "kali@$KALI_IP" "$@"; }
running() { qm status "$1" 2>/dev/null | grep -q running; }
all_keys() { cat "$STATE/id_ed25519.pub"; [ ! -f "$keys" ] || grep -E '^(ssh|ecdsa|sk-)' "$keys" || true; }

running "$FW_VMID" || die "OPNsense ($FW_VMID) is not running: run './install.sh start' or './install.sh opnsense' first"
if vm_exists "$KALI_VMID"; then
    ours "$KALI_VMID" || die "VM $KALI_VMID exists and is not part of the lab: change KALI_VMID"
else
    ct_exists "$KALI_VMID" && die "container $KALI_VMID exists: change KALI_VMID"
    if [ ! -f "$img" ] || ! echo "$KALI_SHA256  $img" | sha256sum -c --status; then
        say "Download Kali $KALI_VERSION's cloud image (about 250 MB)"
        curl -fL --retry 3 -o "$img.part" "$KALI_URL"
        echo "$KALI_SHA256  $img.part" | sha256sum -c --status || { rm -f "$img.part"; die "wrong checksum for $KALI_URL: check KALI_SHA256"; }
        mv "$img.part" "$img"
    fi
    tmp=$(mktemp -d /var/tmp/goad-kali.XXXXXX); trap 'rm -rf "$tmp"' EXIT
    say "Unpack the disk (25 GB, sparse: about 1 GB used)"
    tar -xJf "$img" -C "$tmp" disk.raw
    all_keys > "$tmp/keys"
    say "Create VM $KALI_VMID ($KALI_NAME, $KALI_RAM MB, $KALI_IP)"
    qm create "$KALI_VMID" --name "$KALI_NAME" --pool "$POOL" --tags "goad-lab;goad-attack" --ostype l26 \
        --cores "$KALI_CORES" --memory "$KALI_RAM" --agent 1 --onboot 0 --serial0 socket --vga serial0 \
        --scsihw virtio-scsi-single --scsi0 "$VM_STORAGE:0,import-from=$tmp/disk.raw,discard=on" --boot order=scsi0 \
        --ide2 "$VM_STORAGE:cloudinit" --net0 "virtio,bridge=$LAB_BRIDGE,tag=$ATTACK_VLAN" \
        --ciuser kali --sshkeys "$tmp/keys" --ipconfig0 "ip=$KALI_IP/24,gw=$ATTACK_NET.1" --nameserver "$ATTACK_NET.1" >/dev/null
    qm disk resize "$KALI_VMID" scsi0 "$KALI_DISK" >/dev/null 2>&1 || echo "    disk kept at the image's size (KALI_DISK=$KALI_DISK is not larger)"
    rm -rf "$tmp"; trap - EXIT
    ssh-keygen -q -R "$KALI_IP" -f "$STATE/known_hosts" >/dev/null 2>&1 || true     # a new VM has new host keys
fi
running "$KALI_VMID" || { say "Start $KALI_NAME"; qm start "$KALI_VMID" </dev/null >/dev/null; }
wait_for 300 "SSH on $KALI_NAME" on_kali true
on_kali sudo cloud-init status --wait </dev/null >/dev/null 2>&1 || true

say "SSH keys: the lab key$( [ -f "$keys" ] && echo ", and $keys")"
all_keys | on_kali 'umask 077; mkdir -p ~/.ssh; cat > ~/.ssh/authorized_keys'

say "Swap, guest agent, $KALI_PACKAGES (the first time about 15 to 30 minutes)"
on_kali sudo bash -s -- "$KALI_RAM" "$KALI_PACKAGES" <<'IN'
set -euo pipefail
ram=$1 pkgs=$2
# No lab names in /etc/hosts (owner's choice): remove the ones a first version of this step wrote.
for f in /etc/hosts /etc/cloud/templates/hosts.debian.tmpl; do [ ! -f "$f" ] || sed -i '/^# GOAD lab$/,/^# end GOAD lab$/d' "$f"; done
if [ ! -f /swapfile ]; then fallocate -l "${ram}M" /swapfile; chmod 600 /swapfile; mkswap -q /swapfile; fi
grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
swapon --show=NAME --noheadings | grep -qx /swapfile || swapon /swapfile
export DEBIAN_FRONTEND=noninteractive
apt-get -qq update
apt-get -qq -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold install qemu-guest-agent $pkgs >/dev/null
systemctl start qemu-guest-agent || true
apt-get -qq clean
IN
qm agent "$KALI_VMID" ping >/dev/null 2>&1 && echo "    guest agent answers" || echo "    guest agent: answers after the next restart of the VM"

say "Kali is ready: $KALI_IP on the attack network"
echo "    From Proxmox:  ssh -i $STATE/id_ed25519 -o ProxyCommand=\"ssh -i $STATE/id_ed25519 -W %h:%p root@$MGMT_NET.2\" kali@$KALI_IP"
echo "    From your computer (VPN up): ssh kali@$KALI_IP, once your public key is in $keys and this step ran again"
echo "      send it with: ssh-add -L | ssh root@<this host> 'cat >> $keys'"
echo "    It does not start with Proxmox; './install.sh stop' shuts it down, './install.sh attack' starts it."
