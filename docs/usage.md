# Daily use

## Long steps and progress

```bash
./install.sh templates --background   # also base, lab, all and swap; one at a time
./install.sh status                   # guests, free RAM and disk, progress. `status 40` shows more of the log
```

The step runs as the service `goad-install` and goes on after you log out. Logs are in `/root/.goad-lab/logs`, with
the previous run kept as `<step>.log.old`.

## Connect

Follow `vpn.md` in the project folder on Proxmox. It is written by the `opnsense` step with your lab's own addresses, so
it is not in the repository. `./install.sh vpn` prints the VPN profile. How the VPN is built:
[architecture.md](architecture.md#vpn).

### Names

The VPN sets no DNS, so your computer does not know the lab's names. Addresses are enough for most tools, but Kerberos
(`-k`), certipy and bloodhound need names. Add them once to `/etc/hosts` on your computer:

```bash
sudo tee -a /etc/hosts >/dev/null <<'E'
# GOAD lab (over the VPN)
192.168.10.10  kingslanding.sevenkingdoms.local  kingslanding  sevenkingdoms.local
192.168.10.11  winterfell.north.sevenkingdoms.local  winterfell  north.sevenkingdoms.local
192.168.10.12  meereen.essos.local  meereen  essos.local
192.168.10.22  castelblack.north.sevenkingdoms.local  castelblack
192.168.10.23  braavos.essos.local  braavos
E
```

These are the default addresses (`LAB_NET` in `goad.conf`); `vpn.md` has them with yours. Check with
`ping -c1 kingslanding.sevenkingdoms.local`. Why there is no DNS in the profile, Windows, and other ways (NetExec's
`--generate-hosts-file`, split DNS): `vpn.md`, section "Use names instead of addresses".

## Servers

| Name | Address | Domain |
|---|---|---|
| DC01 kingslanding | 192.168.10.10 | sevenkingdoms.local |
| DC02 winterfell | 192.168.10.11 | north.sevenkingdoms.local |
| DC03 meereen | 192.168.10.12 | essos.local |
| SRV02 castelblack | 192.168.10.22 | north.sevenkingdoms.local |
| SRV03 braavos | 192.168.10.23 | essos.local |

## An attack machine on Proxmox

Create a VM or container on `vmbr12` with VLAN tag 20. It gets its address by DHCP. A 16 GB host has no RAM left for it
while the lab runs: use your own computer over the VPN.

## GOAD's console

`./install.sh shell` opens it. Useful commands: `list`, `use <instance>`, `status`, `provision_lab`, `help`.
For starting, stopping and snapshots, prefer the steps above: they also handle OPNsense and keep the servers together.

## Start and stop

```bash
./install.sh start    # OPNsense, then the domain controllers, then the other servers; waits until each answers
./install.sh stop     # the reverse, then the container: frees all the lab's RAM
```

With `LAB_ONBOOT=yes` (the default), the lab starts with Proxmox: OPNsense first, 60 seconds later the domain
controllers, 30 seconds apart, then the other servers. Proxmox shuts them down in the reverse order. The `opnsense` and
`lab` steps set this; `./install.sh onboot` sets it again after a change of `LAB_ONBOOT`. The container does not
start with Proxmox: it is only needed for install steps and GOAD's console, which start it themselves.

## Tags

Every guest of the lab has the tag `goad-lab`, plus one for its role: `goad-firewall`, `goad-provisioning`,
`goad-template`, `goad-dc` or `goad-server`. In Proxmox's web page, filter the tree by tag. `templates` and `lab`
set them; `./install.sh onboot` sets them again.

## Snapshots

```bash
./install.sh snapshot          # snapshot "clean" of the five servers
./install.sh snapshot before-adcs
./install.sh snapshots         # list them
./install.sh revert            # back to "clean": asks first, then restarts the lab
./install.sh revert before-adcs --yes
./install.sh snapshots delete before-adcs
```

The five servers are snapshotted and reverted together, while they are stopped. The three domains trust each other and
change machine passwords: putting back one server alone, or a snapshot of a running server, can break those links.
A snapshot uses little disk at first and grows as the servers change.

## Internet for the lab

Two settings in `goad.conf`:

| Setting | Meaning |
|---|---|
| `LAB_INTERNET` | global. `no`: the lab servers never reach the internet, not even during the install. Only you change it |
| `LAB_INTERNET_INSTALLED` | once the lab is installed, does the internet stay on? Empty (the default): the same as `LAB_INTERNET`. It cannot be `yes` when `LAB_INTERNET=no`: every step then stops with an error |

`templates` and `lab` turn the lab's internet on while they run (if `LAB_INTERNET=yes`), then put it back as the
settings say, also after a failure or Ctrl-C. The rest of the time the lab has the internet if `LAB_INTERNET_INSTALLED=yes`.

```bash
./install.sh internet no     # LAB_INTERNET_INSTALLED=no: the installed lab loses the internet
./install.sh internet yes    # refused if LAB_INTERNET=no
./install.sh internet        # apply the settings again
```

It changes the rule "Lab: internet" on the running OPNsense, ends the connections already open, and writes
`LAB_INTERNET_INSTALLED` in `goad.conf`. The attack network keeps its internet access.

## The provisioning container

Container 901 (`192.168.2.10`) holds GOAD, Ansible, Terraform and Packer. Enter it from Proxmox:

```bash
pct enter 901                          # on Proxmox
ssh -t root@<proxmox> pct enter 901    # from your computer, in one command
./install.sh shell                     # GOAD's console instead of a shell
```

GOAD is in `/root/GOAD`, its settings and Python environment in `/root/.goad` (`. /root/.goad/.venv/bin/activate`),
the lab's instance in `/root/GOAD/workspace/<instance>/`. Add `/usr/local/bin` to `PATH` for `terraform` and `packer`.
SSH to `192.168.2.10` over the VPN accepts only the lab's key, which stays on Proxmox.

## Secrets, in `/root/.goad-lab` on Proxmox

| File | Content |
|---|---|
| `secrets.env` | `FW_PASSWORD` (OPNsense's `root`), `PVE_PASSWORD` (`goad@pve`), WireGuard keys. Read one value: `grep FW_PASSWORD /root/.goad-lab/secrets.env` |
| `id_ed25519`, `id_ed25519.pub` | SSH key for OPNsense and the container, made once by the installer ([opnsense.md](opnsense.md#the-ssh-key)) |
| `known_hosts` | the identity keys of OPNsense and the container, saved at the first connection |
| `goad-vpn.conf` | VPN profile of your computer |

## Remove the lab

`./install.sh destroy` lists what it will delete and asks. See [changes-on-hosts.md](changes-on-hosts.md).
