# GOAD on Proxmox, behind OPNsense

Installs [GOAD](https://github.com/Orange-Cyberdefense/GOAD) (Game Of Active Directory, the full five-server lab) on a
Proxmox VE host, without any clicks. OPNsense separates the lab from your home network, a small container runs the
installation, and you attack the lab from your own computer over WireGuard.

> **Warning:** GOAD is vulnerable on purpose. Never expose it to the internet.

Tested end to end on 22 December 2026: Proxmox VE 9.3.1 on a 16 GB host, OPNsense 26.7, GOAD at commit `74af01e`
([docs/status.md](docs/status.md)). The previous version (pfSense, 2024) is in the
[`old-pfsense`](../../tree/old-pfsense) branch.

## What you get

```
home network ── vmbr0 ── Proxmox ── vmbr10 ── OPNsense ─┬─ vmbr11           management  192.168.2.0/24
                             UDP 51821 (WireGuard) ──┘   ├─ vmbr12, VLAN 10   GOAD        192.168.10.0/24
                                                         └─ vmbr12, VLAN 20   attackers   192.168.20.0/24
```

| Guest | ID | RAM | Role | Tags |
|---|---|---|---|---|
| goad-opnsense | 900 | 1.5 GB + 1.5 GB swap | firewall, DHCP, DNS, WireGuard | `goad-lab`, `goad-firewall` |
| goad-provisioning | 901 | 512 MB + 1.5 GB swap | GOAD, Ansible, Terraform, Packer. Only needed for installs | `goad-lab`, `goad-provisioning` |
| Windows Server 2019 and 2016 | set by Proxmox | - | templates the servers are cloned from | `goad-lab`, `goad-template` |
| DC01, DC02, DC03 | set by Proxmox | 2 GB each | domain controllers `sevenkingdoms.local`, `north.sevenkingdoms.local`, `essos.local`, at `.10` `.11` `.12` | `goad-lab`, `goad-dc` |
| SRV02 | set by Proxmox | 2.5 GB | IIS, SQL Server, `.22` | `goad-lab`, `goad-server` |
| SRV03 | set by Proxmox | 2 GB | SQL Server, certificates, `.23` | `goad-lab`, `goad-server` |
| goad-kali (optional, `./install.sh attack`) | 902 | 2 GB + 2 GB swap | Kali without a desktop, `192.168.20.10` on the attack network | `goad-lab`, `goad-attack` |

Every Windows server has a page file as large as its RAM. All guests are in the Proxmox pool `GOAD`.

**Who can reach what**
- Lab machines reach each other, the attack network, VPN clients and, if allowed, the internet.
- They cannot reach your home network, the Proxmox host or OPNsense's web page and SSH.
- Your computer reaches the lab, the attack network and the management network through the VPN only.

Details: [docs/architecture.md](docs/architecture.md).

## Requirements

- Proxmox VE 9 with internet access, run as root
- **16 GB of RAM** with the sizes above (tight: about 2 GB stays free with everything on), 32 GB with GOAD's defaults
- About 200 GB of free VM storage, and 20 GB in `local` for the ISOs
- A healthy disk: a bad block in a Windows template damages every server cloned from it

## Install

```bash
git clone https://github.com/tuxvador/PROXMOX_GOAD_AUTOINSTALL.git
cd PROXMOX_GOAD_AUTOINSTALL
nano goad.conf                         # the only settings file: sizes, networks, internet, start at boot
./install.sh base                      # network, Proxmox user, OPNsense, container: about 10 minutes
./install.sh templates --background    # Windows Server 2019 and 2016: a 14 GB download, then about 25 minutes
./install.sh lab --background          # the five servers and Active Directory: about 1 h 40 on a 16 GB host
./install.sh status                    # progress of a step started with --background
```

- `./install.sh all` runs the three steps in a row. `./install.sh` alone lists every step.
- Every step can be run again. If `lab` stops, run it again: it continues where GOAD stopped.
- At the end, `lab` sets the page files, the tags and the start order. Then take a snapshot: `./install.sh snapshot`.

**[install.md](install.md)** explains every step and option, what a step does when run again, and what to do when it
fails. Each install step is described in [docs/installation.md](docs/installation.md).

## Connect from your computer

The lab is reached over WireGuard. Proxmox forwards UDP 51821 from its home address to OPNsense, which runs the
VPN server. Your computer gets `10.99.0.2`, and only the lab's networks go through the tunnel.

The `opnsense` step writes **`vpn.md`** in the project folder on Proxmox: how to connect from Linux, Windows or macOS,
with your lab's own addresses. `./install.sh vpn` prints your profile (it holds a private key). The keys are made once
and kept, so the profile stays valid when OPNsense is set up again.

The VPN listens on the Proxmox host's home address only. Do not forward its port on your router.
How it is built: [docs/architecture.md](docs/architecture.md#vpn).

The VPN sets no DNS server, so your computer does not know names like `kingslanding.sevenkingdoms.local`. Kerberos
tools need them: add the lab's servers to `/etc/hosts` once, as shown in
[docs/usage.md](docs/usage.md#names) and `vpn.md`.

## Day to day

```bash
./install.sh start                # OPNsense, then the domain controllers, then the other servers
./install.sh stop                 # the reverse, then the container: frees all the lab's RAM
./install.sh snapshot [name]      # the five servers together, while stopped (default name: clean)
./install.sh revert [name]        # back to a snapshot; asks first
./install.sh snapshots            # list them; "snapshots delete <name>" removes one
./install.sh internet no|yes      # the installed lab's internet, on the running OPNsense
./install.sh shell                # GOAD's own console
./install.sh attack               # Kali without a desktop on the attack network (creates it, or starts it)
```

- **Start at boot** (`LAB_ONBOOT=yes`): Proxmox starts OPNsense first, the domain controllers 60 seconds later, then the
  other servers, and stops them in the reverse order. The container stays off: the install steps start it.
- **Snapshots** always cover the five servers together: putting back one server alone can break the trusts and
  machine accounts between the domains.
- **Internet**, two settings in `goad.conf`. `LAB_INTERNET` is the global switch: `no` means never, not even to install.
  `LAB_INTERNET_INSTALLED` says whether it stays on once the lab is installed; it cannot be `yes` when `LAB_INTERNET=no`.
  `templates` and `lab` turn it on while they run, then set it back. `internet no|yes` changes `LAB_INTERNET_INSTALLED`
  in `goad.conf`.
- **The container**: `pct enter 901` on Proxmox. GOAD is in `/root/GOAD`. `PROV_AFTER_INSTALL` (`keep`, `stop` or
  `destroy`) says what becomes of it when the lab install ends.
- **Attack machine**: `./install.sh attack` makes Kali's cloud image into VM 902 with `kali-linux-headless`, at
  `192.168.20.10`. `ATTACK_AFTER_INSTALL=yes` creates it at the end of the lab install. It does not start with Proxmox;
  `stop` shuts it down. SSH from your computer over the VPN: [docs/usage.md](docs/usage.md#an-attack-machine-on-proxmox).

More: [docs/usage.md](docs/usage.md).

## Settings and memory

`goad.conf` holds every setting, with a comment for each ([docs/configuration.md](docs/configuration.md)). The download
addresses are there too ([docs/downloads.md](docs/downloads.md)).

The server sizes are the `GOAD_RAM_*` values; `GOAD_RAM_MAX` refuses a total that is too large. After changing them, run
`./install.sh provisioner` before `./install.sh lab`. During the install on a 16 GB host, at worst 762 MB of RAM
stayed free and 27 MB of swap was used.

OPNsense documents 3 GB as its minimum. It runs here with 1.5 GB because the ready-made image needs no installer and the
lab uses few of its features.

## Secrets and access

Keys and passwords are generated on the Proxmox host in `/root/.goad-lab` (root only), never in this repository:

| File | Content |
|---|---|
| `secrets.env` | OPNsense's `root` password, the `goad@pve` password, the WireGuard keys |
| `id_ed25519` | the SSH key for OPNsense and the container, made by the installer |
| `goad-vpn.conf` | your VPN profile |

- OPNsense's web page: `https://192.168.2.2` over the VPN, user `root`, password `FW_PASSWORD` in `secrets.env`. Read it
  on Proxmox with `grep FW_PASSWORD /root/.goad-lab/secrets.env`.
- OPNsense over SSH, from Proxmox: `ssh -i /root/.goad-lab/id_ed25519 root@192.168.2.2`. It accepts this key only.
- OPNsense's configuration exists only inside the VM, in `/conf/config.xml`
  ([docs/opnsense.md](docs/opnsense.md)).

## Remove

```bash
./install.sh destroy      # lists what it will delete and asks first
```

It removes every guest in the `GOAD` pool (templates included), the bridges and their firewall rules, the Proxmox user
and the secrets. The downloads in the ISO folder are kept. Every change made on the host:
[docs/changes-on-hosts.md](docs/changes-on-hosts.md).

## Files

| File | Role |
|---|---|
| `install.sh` | runs the steps ([install.md](install.md)) |
| `goad.conf` | all settings |
| `lib/common.sh` | shared helpers: settings, secrets, SSH to OPNsense, tags, start order |
| `lib/network.sh` | bridges, NAT, VPN forwarding, isolation from the home network |
| `lib/pve-user.sh` | Proxmox pool, role and user, limited to the lab |
| `lib/opnsense.sh`, `opnsense-config.py`, `opnsense-import.py` | firewall VM, its configuration and its first-boot import |
| `lib/vpn.md.in` | template of `vpn.md` |
| `lib/provisioner.sh`, `lib/goad-ram.sh` | container, tools, GOAD's settings and memory sizes |
| `lib/templates.sh` | Windows ISOs and Packer templates |
| `lib/lab.sh` | GOAD's own installer, page files |
| `lib/after-install.sh` | the end of the lab install: `ATTACK_AFTER_INSTALL`, `PROV_AFTER_INSTALL` |
| `lib/attack.sh` | the Kali attack machine |
| `lib/power.sh` | start, stop, snapshots, start at boot |
| `lib/internet.sh` | the lab's internet on the running OPNsense |
| `lib/background.sh`, `lib/status.sh` | `--background` and `status` |
| `lib/destroy.sh` | removal |
| `docs/` | the documentation ([docs/README.md](docs/README.md)), including known problems in [troubleshooting.md](docs/troubleshooting.md) |
