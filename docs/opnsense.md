# OPNsense

The firewall VM is built without any clicks: `./install.sh opnsense` (also part of `base`) takes OPNsense's
ready-made disk image, writes a complete configuration for it, and has OPNsense import that configuration at its
first boot.

- [How it is built](#how-it-is-built)
- [The generated configuration](#the-generated-configuration)
- [Firewall rules](#firewall-rules)
- [Access](#access)
- [Change something](#change-something)
- [When it fails](#when-it-fails)

## The files

| File | Role |
|---|---|
| `lib/opnsense.sh` | runs everything: download, VM, import, swap, VPN profile |
| `lib/opnsense-config.py` | prints a complete OPNsense `config.xml` |
| `lib/opnsense-import.py` | answers OPNsense's questions on the serial console at first boot |
| `lib/vpn.md.in` | text of `vpn.md`, the guide for connecting |
| `goad.conf` | the settings: `FW_*`, networks, VLANs, VPN port, `LAB_INTERNET`, `LAB_INTERNET_INSTALLED` |
| `/root/.goad-lab/secrets.env` | generated once: OPNsense password, WireGuard keys |

`network` and `user` must run first: they create the bridges and the Proxmox pool the VM needs.

## How it is built

```
goad.conf + secrets.env
        |  opnsense-config.py
        v
   config.xml --> small CD --+
                             +--> VM 900, first boot --> importer --> configured OPNsense --> swap
OPNsense nano image --> disk-+         ^
                                       |  opnsense-import.py types the answers
```

### 1. Look for an existing VM

If VM 900 exists and carries the `goad-lab` tag, the script does not build it again: it starts it if needed, checks
the swap, applies the internet settings, the tags and the boot order, writes the VPN files again and stops there. If the VM exists without that tag, it is not ours, and the script refuses to touch it.

### 2. Get the image

`OPNsense-<version>-nano-amd64.img.bz2` is downloaded from `FW_MIRROR`, compared with the SHA-256 in `goad.conf`, and
unpacked in Proxmox's ISO folder. Later builds reuse it.

The *nano* image is a disk with OPNsense already installed, not an installer ISO, so no installer has to be
automated. Proxmox lists `.img` files next to ISOs, but this one is copied to the VM's disk, not booted as a CD.

### 3. Write the configuration

`opnsense-config.py` gets the settings, the secrets and the SSH public key as environment variables and prints the
XML. `opnsense.sh` checks that it is valid XML and puts it on a CD image as `/conf/config.xml`, the path the importer
looks for.

### 4. Create the VM

| Part | Value | Why |
|---|---|---|
| Disk | copy of the image, enlarged to `FW_DISK` | OPNsense grows its file system at first boot |
| Memory | `FW_RAM`, no ballooning | a firewall needs a fixed amount |
| Network cards | WAN, management, lab trunk, in this order | they become `vtnet0`, `vtnet1`, `vtnet2`, the names used in `config.xml` |
| Serial port | a socket on Proxmox | the import script and `qm terminal` use it |
| CD | the configuration | removed after the import |
| Start with Proxmox | yes, first (`LAB_ONBOOT`) | the servers need its DHCP, DNS and routing; it gets 60 seconds before them |

### 5. Import at first boot

OPNsense offers a *configuration importer* for a few seconds while it boots. `opnsense-import.py` is connected to the
serial console (`/var/run/qemu-server/900.serial0`) and acts as a person would:

| Waits for | At most | Then |
|---|---|---|
| `start the configuration importer:` | 180 s | presses Enter |
| `leave blank to exit:` | 60 s | types `cd0`, the CD drive |
| `Starting import` | 30 s | goes on waiting |
| `login:` | 420 s | OPNsense is up, with our settings |

If a text does not appear in time, the script stops and prints the end of the console output.

### 6. Clean up and check

The CD is detached from the VM and deleted, because it holds the VPN keys and the password hash. The script then waits until
SSH answers with the generated key, which shows that the import worked, and prints the OPNsense version.

### 7. Add swap

OPNsense's own swap option always creates a 2 GB file, but uses a file that is already there. So the script:

1. creates `/usr/swap0` with the size of the RAM,
2. switches the option on in OPNsense's settings, so the swap is used again after every restart,
3. enables the swap at once, without a restart.

### 8. Write the VPN profile and guide

`/root/.goad-lab/goad-vpn.conf` is created for your computer, with Proxmox's own address as the endpoint. Proxmox
forwards the VPN port to OPNsense. `./install.sh vpn` prints the profile.

`vpn.md`, in the project folder, explains how to connect. It is made from `lib/vpn.md.in` with this lab's addresses and
holds no keys. Both files are written again each time the step runs, also when the VM already exists.

## The generated configuration

| Section of `config.xml` | Content |
|---|---|
| `system` | name `goad-fw`, `root` with a hashed password and the SSH key, web page over HTTPS, SSH on management only with the key only, console on screen and serial, hardware offloading off (it causes trouble with virtual network cards) |
| `interfaces` | see the next table |
| `vlans` | `LAB_VLAN` and `ATTACK_VLAN` on `vtnet2` |
| `Gateways` | Proxmox (`WAN_HOST_IP`) as the way out |
| `unbound` | DNS for the internal networks |
| `dnsmasq` | DHCP for lab and attack, `.100` to `.200`. Its own DNS is moved to port 53053 to leave 53 to Unbound |
| `nat` | automatic, towards the WAN |
| `wireguard` | instance `goad`, one client (`attacker`) |
| `Firewall` | the rules below |

| Name in OPNsense | Name in `config.xml` | Card | Default address |
|---|---|---|---|
| WAN | `wan` | `vtnet0` | 10.0.0.2/30 |
| MGMT | `lan` | `vtnet1` | 192.168.2.2/24 |
| LAB | `opt1` | `vlan0.10` on `vtnet2` | 192.168.10.1/24 |
| ATTACK | `opt2` | `vlan0.20` on `vtnet2` | 192.168.20.1/24 |
| WireGuard | `wireguard` | created by the VPN | 10.99.0.1/24 |

There is no IPv6 in the lab.

## Firewall rules

OPNsense reads them from top to bottom and the first match decides. What no rule allows is blocked.

| Interface | Rule |
|---|---|
| WAN | allow the VPN port, nothing else |
| Management | allow everything |
| WireGuard | allow lab, attack and management |
| Lab, Attack | allow DNS and ping to OPNsense |
| Lab, Attack | allow each other and VPN clients |
| Lab, Attack | block the rest of OPNsense and every private range |
| Lab, Attack | allow the internet. The lab's rule is always there: on only if `LAB_INTERNET` and `LAB_INTERNET_INSTALLED` are yes, and during install steps. `./install.sh internet yes\|no` switches it on the running OPNsense |

The order matters: private ranges are blocked *before* the internet is allowed, so the lab cannot reach your home
network. Proxmox blocks the same ranges a second time, in case OPNsense itself is taken over (see
[architecture.md](architecture.md)).

## Access

- Web page: `https://192.168.2.2` over the VPN, user `root`. The certificate is self-signed. The password is
  `FW_PASSWORD` in `/root/.goad-lab/secrets.env` on Proxmox, generated at install time and kept until `destroy`. To
  read it: `grep FW_PASSWORD /root/.goad-lab/secrets.env` on Proxmox, or from your computer
  `ssh root@<proxmox> grep FW_PASSWORD /root/.goad-lab/secrets.env`.
- SSH, from Proxmox: `ssh -i /root/.goad-lab/id_ed25519 root@192.168.2.2`
- Console: `qm terminal 900` (leave with Ctrl+O).

### The SSH key

The installer makes its own key, on Proxmox, the first time a step needs secrets (`secrets()` in `lib/common.sh`):
`ssh-keygen -t ed25519 -N '' -C goad-lab -f /root/.goad-lab/id_ed25519`. It is kept until `destroy` and never leaves
Proxmox.

| Where the public key goes | How |
|---|---|
| OPNsense, user `root` | `opnsense-config.py` writes it in `config.xml` (`authorizedkeys`), imported at the first boot |
| Container 901 | `pct create --ssh-public-keys` |

OPNsense's SSH listens on the management interface only (`192.168.2.2`), with root login and no password login, so
only this key gets in. The scripts reach it through `on_fw` (`lib/common.sh`). OPNsense makes its own host keys at its
first boot; they are saved in `/root/.goad-lab/known_hosts`, and the entry is removed when the VM is rebuilt.

To log in from another computer, add its public key in the web page (**System → Access → Users → root**) or to
`/root/.ssh/authorized_keys` in the container.

## Where config.xml is

Only inside the VM: `/conf/config.xml` is the live configuration, and `/conf/backup/` keeps a copy of each earlier
version (one per change, also when `internet` switches the rule). Proxmox has no copy: `opnsense.sh` writes it to a
temporary folder in `/root/.goad-lab/`, puts it on the CD, and deletes both after the import, because it holds the
WireGuard keys and the password hash.

```bash
ssh -i /root/.goad-lab/id_ed25519 root@192.168.2.2 cat /conf/config.xml    # from Proxmox: holds secrets
```

In the web page: **System → Configuration → Backups** downloads it, or puts an earlier version back.

## Change something

**In the web page:** changes stay until the VM is rebuilt.

**In the project:** the configuration is imported only once, at the first boot. After changing `goad.conf` or
`lib/opnsense-config.py`, rebuild the VM. This loses changes made in the web page and cuts the lab's network meanwhile:

```bash
qm stop 900; qm destroy 900
./install.sh opnsense
```

The password and VPN keys are kept, so your VPN profile stays valid unless you changed the VPN or network settings. For
new bridges or VLANs, run `./install.sh network` first.

To see the configuration without building anything, run this on Proxmox from the project folder. The output holds
**secret keys**:

```bash
( set -a; . ./goad.conf; . /root/.goad-lab/secrets.env
  SSH_PUBKEY=$(cat /root/.goad-lab/id_ed25519.pub); python3 lib/opnsense-config.py )
```

**Add a firewall rule:** add a `rule(...)` line in `opnsense-config.py`, at the right place in the order:

```python
#    interface  action  from   to     description        protocol   port
rule("opt1",    "pass", "opt1", "any", "Lab: web only", "TCP",     "443")
```

**Newer OPNsense:** change `FW_VERSION` and `FW_SHA256` (published next to the image, for the `.img.bz2` file). Check
the import: a new version may word its console questions differently.

**Cut the lab's internet access after the install:** `./install.sh internet no` (see [usage.md](usage.md)). Switching
`Lab: internet` in the web page works too, but the next install step or `./install.sh internet` sets it back to
`goad.conf`.

**Add a VPN client:** create a key pair (`wg genkey | tee key | wg pubkey`), add a peer in the WireGuard page with the
next address (`10.99.0.3/32`), and select it in the `goad` instance. Copy the first profile and change its key and address.

## When it fails

| Message | Meaning |
|---|---|
| `checksum mismatch` | broken download, or `FW_SHA256` does not belong to `FW_VERSION` |
| `console: no '...' after ... s` | the import stopped at that question. The console output below it shows why |
| `timed out waiting for SSH on OPNsense` | OPNsense started without our settings, or the management network is wrong. Look with `qm terminal 900` |
| `VM 900 exists and is not part of the lab` | choose another `FW_VMID` |

After a failed first boot, remove the VM and run the step again: the import only happens on a new disk.
