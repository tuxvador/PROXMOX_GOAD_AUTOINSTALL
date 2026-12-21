# OPNsense

## How it is built

1. The "nano" image is a ready-made disk, not an installer ISO. It becomes the VM's disk and grows to `FW_DISK`.
2. `lib/opnsense-config.py` writes a complete `config.xml` from `goad.conf` and the generated secrets.
3. That file goes on a small CD. At its first boot OPNsense offers a configuration importer.
   `lib/opnsense-import.py` answers it over the serial console.
4. The CD holds keys, so it is deleted right after the import.
5. A swap file as large as the RAM is created and enabled in OPNsense's settings.

The image stays in Proxmox's ISO folder. Proxmox lists `.img` files there next to ISOs.

## What is configured

| Function | Setting |
|---|---|
| Interfaces | `vtnet0` WAN, `vtnet1` management, `vtnet2` with VLANs 10 (lab) and 20 (attack) |
| DNS | Unbound, on every internal network |
| DHCP | Dnsmasq, lab and attack networks, `.100` to `.200` |
| NAT | automatic, towards the WAN |
| VPN | WireGuard, one peer (`attacker`) |
| SSH | management network only, with the generated key, no password |

## Rules, in order

| Interface | Rule |
|---|---|
| WAN | allow the VPN port, nothing else |
| Management | allow everything |
| WireGuard | allow lab, attack and management |
| Lab, Attack | allow DNS and ping to OPNsense |
| Lab, Attack | allow each other and VPN clients |
| Lab, Attack | block the rest of OPNsense and every private range |
| Lab, Attack | allow the internet (lab: only if `LAB_INTERNET=yes`) |

## Access

- Web page: `https://192.168.2.2` over the VPN, user `root`. The password is `FW_PASSWORD` in
  `/root/.goad-lab/secrets.env` on Proxmox. The certificate is self-signed.
- SSH, from Proxmox: `ssh -i /root/.goad-lab/id_ed25519 root@192.168.2.2`
- Console: `qm terminal 900` (leave with Ctrl+O).

## Cut the lab's internet access after the install

In the web page, open the firewall rules, disable `Lab: internet` and apply.

## Add a VPN client

Create a key pair (`wg genkey | tee key | wg pubkey`), add a peer in the WireGuard page with the next address
(`10.99.0.3/32`), and select it in the `goad` instance. Copy the first profile and change its key and address.
