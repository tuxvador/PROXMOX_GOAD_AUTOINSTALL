# Architecture

## Networks

| Network | Bridge | Proxmox | OPNsense | Use |
|---|---|---|---|---|
| Home | `vmbr0` | its home address | - | internet access, VPN entry |
| WAN `10.0.0.0/30` | `vmbr10` | `10.0.0.1` | `10.0.0.2` | link between Proxmox and OPNsense |
| Management `192.168.2.0/24` | `vmbr11` | `.1` | `.2` | container `.10`, OPNsense's web page |
| Lab `192.168.10.0/24` | `vmbr12`, VLAN 10 | none | `.1` | the GOAD servers |
| Attack `192.168.20.0/24` | `vmbr12`, VLAN 20 | none | `.1` | attack machines running on Proxmox: Kali at `.10` (`./install.sh attack`) |
| VPN `10.99.0.0/24` | WireGuard | - | `.1` | your own computer, `.2` |

Proxmox has no address in the lab and attack networks, so the lab cannot talk to it directly.
DHCP gives `.100` to `.200` in the lab and attack networks. The GOAD servers have fixed addresses.

## Who can reach what

| From | Lab | Attack | VPN | Management | Internet | Home network, Proxmox |
|---|---|---|---|---|---|---|
| Lab | yes | yes | yes | no | during installs; afterwards if `LAB_INTERNET` and `LAB_INTERNET_INSTALLED` | **no** |
| Attack | yes | yes | yes | no | yes | **no** |
| VPN | yes | yes | - | yes | no | no |
| Management | yes | yes | yes | yes | yes | container to Proxmox port 8006 only |
| Home network | no | no | only through WireGuard | no | - | - |

Lab machines may open connections to the attack and VPN networks because reverse shells need it.

Two independent barriers protect the home network:

1. **OPNsense** blocks every private range from the lab and attack networks.
2. **Proxmox** (`/usr/local/sbin/goad-lab-firewall`) drops private ranges, IPv6 and access to itself on the lab's
   bridges, even if OPNsense is misconfigured or compromised.

## VPN

WireGuard runs on OPNsense. Proxmox forwards it, so your computer only needs to reach Proxmox's home address.

```
your computer --UDP 51821--> Proxmox (home address) --DNAT--> OPNsense WAN 10.0.0.2 --> WireGuard "goad" 10.99.0.1
                                                                                     --> lab, attack, management
```

| Part | Set by | What it does |
|---|---|---|
| Keys | `secrets()` in `lib/common.sh` | `wg genkey` makes two key pairs once: OPNsense's (`FW_WG_*`) and your computer's (`VPN_WG_*`), in `secrets.env` |
| Forwarding | `lib/network.sh` (chains `GOAD_DNAT`, `GOAD_FWD`) | UDP `VPN_PORT` arriving at Proxmox's home address goes to OPNsense's WAN |
| Server | `lib/opnsense-config.py` (`<wireguard>`) | instance `goad` on `VPN_PORT`, address `VPN_NET.1/24`, one client at `VPN_NET.2/32` |
| Rules | `lib/opnsense-config.py` | WAN lets `VPN_PORT` in; the VPN may reach the lab, attack and management networks; the lab and attack networks may answer it |
| Your profile | `vpn_files()` in `lib/opnsense.sh` | `/root/.goad-lab/goad-vpn.conf` (mode 600): your key, address `.2`, endpoint Proxmox:`VPN_PORT`, keepalive 25 s |
| Guide | `lib/vpn.md.in` | `vpn.md` in the project folder, with this lab's addresses, no keys |

The profile routes only `VPN_NET.1`, the lab, the attack network and management through the tunnel: the internet and
your home network go the normal way. It sets no DNS server (a `DNS =` line would send all your lookups to the lab): add the lab's names to your hosts file, see [usage.md](usage.md#names). Every `./install.sh opnsense` writes the profile and `vpn.md`
again with the same keys, so an installed profile stays valid. `vpn.md` explains how to connect, add a second computer
and change the keys.

## Guests

| Guest | ID | Cores | RAM | Swap |
|---|---|---|---|---|
| goad-opnsense (VM) | 900 | 2 | 1536 MB | 1536 MB file |
| goad-provisioning (container) | 901 | 4 | 512 MB | 1536 MB |
| DC01, DC02, DC03 | given by Proxmox | 2 | 2048 MB | 2048 MB page file |
| SRV02 | given by Proxmox | 2 | 2560 MB | 2560 MB page file |
| SRV03 | given by Proxmox | 2 | 2048 MB | 2048 MB page file |
| goad-kali (VM, optional) | 902 | 2 | 2048 MB | 2048 MB file |

Swap equals RAM on every machine except the container, which has more because Ansible needs it.
Swap keeps a full machine from crashing. It does not make the lab fit on a smaller host: every machine's RAM is still
taken from Proxmox.

Total on a 16 GB host: about 15 GB, of which about 2.5 GB is Proxmox and VM overhead (partly estimated).

## Who does what

- **Shell scripts** (`install.sh`, `lib/`) build the network, OPNsense and the container on Proxmox.
- **Packer**, in the container, builds the Windows templates.
- **GOAD** (`goad.sh`), in the container, creates the five servers with Terraform and configures them with Ansible.
