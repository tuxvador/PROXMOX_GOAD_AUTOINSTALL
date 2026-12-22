# GOAD on Proxmox, behind OPNsense

Installs [GOAD](https://github.com/Orange-Cyberdefense/GOAD) (Game Of Active Directory, the full five-server lab) on a
Proxmox VE host. OPNsense separates the lab from your home network, and a small container runs the installation.

> **Warning:** GOAD is vulnerable on purpose. Never expose it to the internet.

The previous version (pfSense, 2024) is in the [`old-pfsense`](../../tree/old-pfsense) branch.

## What you get

```
home network ── vmbr0 ── Proxmox ── vmbr10 ── OPNsense ─┬─ vmbr11           management  192.168.2.0/24
                             UDP 51821 (WireGuard) ──┘   ├─ vmbr12, VLAN 10   GOAD        192.168.10.0/24
                                                         └─ vmbr12, VLAN 20   attackers   192.168.20.0/24
```

| Guest | ID | RAM | Role |
|---|---|---|---|
| goad-opnsense | 900 | 1.5 GB | firewall, DHCP, DNS, WireGuard |
| goad-provisioning | 901 | 512 MB + 1.5 GB swap | GOAD, Ansible, Terraform, Packer. Stop it after the install |
| DC01, DC02, DC03 | set by Proxmox | 2 GB each | domain controllers, `.10` `.11` `.12` |
| SRV02 | set by Proxmox | 2.5 GB | IIS, SQL Server, `.22` |
| SRV03 | set by Proxmox | 2 GB | SQL Server, certificates, `.23` |

- Lab machines can reach each other, the attack network, VPN clients and the internet.
- They cannot reach your home network, the Proxmox host or OPNsense's web page.
- `LAB_INTERNET` is the global internet switch; `LAB_INTERNET_INSTALLED` (never `yes` when the first is `no`) says
  whether it stays on once installed. The
  install steps turn it on while they run. `./install.sh internet no|yes` changes the second one on the running OPNsense.
- The lab starts with Proxmox, OPNsense first (`LAB_ONBOOT`).
- `./install.sh start`, `stop`, `snapshot` and `revert` run the lab day to day ([docs/usage.md](docs/usage.md)).

## Requirements

- Proxmox VE 9 with internet access, run as root
- **16 GB of RAM** with the sizes above (tight and slow), 32 GB with GOAD's defaults
- About 200 GB of free VM storage, and 20 GB in `local` for the ISOs
- A healthy disk: a bad block in a Windows template damages every server cloned from it

## Install

```bash
git clone https://github.com/tuxvador/PROXMOX_GOAD_AUTOINSTALL.git
cd PROXMOX_GOAD_AUTOINSTALL
nano goad.conf            # or put your changes in goad.local.conf
./install.sh base         # network, user, OPNsense, container
./install.sh templates    # Windows Server 2019 and 2016 (long)
./install.sh lab          # the five servers (long)
```

**[install.md](install.md)** explains every step and option of `install.sh`.

Add `--background` to a long step to keep it running after you log out, and follow it with `./install.sh status`.

Every step can be run again. `./install.sh` alone lists all steps.

If the lab step stops, run it again: it continues where GOAD stopped.

## Attack from your own machine

The `opnsense` step writes **`vpn.md`** in the project folder on Proxmox: how to connect from Linux, Windows or macOS, with
your lab's own addresses.

The VPN listens on the Proxmox host's home address only. Do not forward its port on your router.

## Memory

The server sizes are the `GOAD_RAM_*` values in `goad.conf`. `GOAD_RAM_MAX` refuses a total that is too large.
After changing them, run `./install.sh provisioner` before `./install.sh lab`.

OPNsense documents 3 GB as its minimum. It runs here with 1.5 GB because the ready-made image needs no installer and the
lab uses few of its features.

## Secrets

Keys and passwords are generated on the Proxmox host in `/root/.goad-lab` (root only), never in this repository.
OPNsense's web page is `https://192.168.2.2` over the VPN: user `root`, password `FW_PASSWORD` in
`/root/.goad-lab/secrets.env`.

## Remove

```bash
./install.sh destroy      # lists what it will delete and asks first
```

It removes every guest in the `GOAD` pool, the bridges, the user and the secrets. The downloads in the ISO folder are kept.

## Files

| File | Role |
|---|---|
| `goad.conf` | all settings |
| `lib/network.sh` | bridges, NAT, isolation from the home network |
| `lib/pve-user.sh` | Proxmox pool, role and user, limited to the lab |
| `lib/opnsense.sh`, `opnsense-config.py`, `opnsense-import.py` | firewall VM and its configuration |
| `lib/provisioner.sh`, `lib/goad-ram.sh` | container, tools, GOAD's settings and memory sizes |
| `lib/templates.sh` | Windows ISOs and Packer templates |
| `lib/lab.sh` | GOAD's own installer |
| `lib/destroy.sh` | removal |
