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

```bash
./install.sh attack                 # creates Kali, or starts it and updates its keys and tools
./install.sh attack --background    # the first time takes 15 to 30 minutes
```

The step downloads Kali's cloud image (`KALI_URL`, checked with `KALI_SHA256`, kept in the ISO folder), makes it into
VM 902 `goad-kali` on the attack network (`vmbr12`, VLAN 20) at `KALI_IP` (`192.168.20.10`), with 2 GB of RAM and a
2 GB swap file. cloud-init creates the user `kali` (sudo without password, SSH key only); the step then installs the
guest agent and `KALI_PACKAGES` (`kali-linux-headless`: nxc, impacket, responder, certipy, bloodhound-python...).
With `ATTACK_AFTER_INSTALL=yes` the lab install ends with this step.

It reaches the lab, the VPN clients and the internet, but not your home network. DNS is OPNsense's; the lab's names are
not added to `/etc/hosts` on Kali: give the tools a domain controller as DNS server (`-dns-ip 192.168.10.10`,
`-ns 192.168.10.10`...) or use addresses.

**Log in**

```bash
# from Proxmox, through OPNsense (Proxmox has no route to the attack network)
K=/root/.goad-lab/id_ed25519
ssh -i $K -o ProxyCommand="ssh -i $K -W %h:%p root@192.168.2.2" kali@192.168.20.10
# from your computer, VPN up: first send your public key, then run the step again
ssh-add -L                                    # the keys your ssh-agent holds: pick yours
ssh-add -L | grep '<comment of your key>' | ssh root@<proxmox> 'cat >> /root/.goad-lab/attack_keys'
ssh root@<proxmox> /root/PROXMOX_GOAD_AUTOINSTALL/install.sh attack
ssh kali@192.168.20.10
```

`ssh-add -L` prints the public half of each key loaded in your ssh-agent, so it works whatever the key's file is
called, or if there is no `.pub` file. `The agent has no identities` means none is loaded: `ssh-add <your key file>`
first. Without the `grep`, every key of the agent is sent. A key for the lab only is another way:
`ssh-keygen -t ed25519 -f ~/.ssh/goad_kali -C goad-kali`, send `~/.ssh/goad_kali.pub` the same way, then
`ssh -i ~/.ssh/goad_kali kali@192.168.20.10`.

The step writes `~kali/.ssh/authorized_keys` each time: the lab key plus every key in `/root/.goad-lab/attack_keys`.
To take a key away, delete its line there and run the step again.

**RAM**: on a 16 GB host about 2.4 GB stayed available with the lab and Kali running. Keep the container stopped meanwhile.
Kali does not start with Proxmox; `./install.sh stop` shuts it down with the lab, `./install.sh attack` starts it.
It is not in the snapshots of the five servers: snapshot it alone with `qm snapshot 902 <name>`.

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
`goad-template`, `goad-dc`, `goad-server` or `goad-attack`. In Proxmox's web page, filter the tree by tag. `templates` and `lab`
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
| `attack_keys` | public keys allowed to log in to Kali as `kali`, one per line, written by you ([An attack machine](#an-attack-machine-on-proxmox)) |

## Remove the lab

`./install.sh destroy` lists what it will delete and asks. See [changes-on-hosts.md](changes-on-hosts.md).
