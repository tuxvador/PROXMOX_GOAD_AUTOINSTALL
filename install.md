# install.sh

`install.sh` builds, runs and removes the lab. It is the only command you need: every other script in `lib/` is
started by it.

Run it **as root on the Proxmox host**, from the project folder:

```bash
./install.sh <step> [options] [--background]
./install.sh                # lists the steps
```

- [Quick start](#quick-start)
- [Steps](#steps)
- [Options](#options)
- [Long steps: --background and status](#long-steps---background-and-status)
- [Running a step again](#running-a-step-again)
- [Files it writes](#files-it-writes)
- [Settings](#settings)
- [When a step fails](#when-a-step-fails)

## Quick start

```bash
git clone https://github.com/tuxvador/PROXMOX_GOAD_AUTOINSTALL.git
cd PROXMOX_GOAD_AUTOINSTALL
nano goad.conf                          # optional: change the settings, see "Settings"
./install.sh base                       # network, Proxmox user, OPNsense, container: about 10 minutes
./install.sh templates --background     # Windows templates: download, then about 25 minutes
./install.sh status                     # repeat until it says "finished"
./install.sh lab --background           # the five servers and Active Directory: several hours
./install.sh status
```

Then connect your computer with the VPN: see `vpn.md`, written in the project folder by the OPNsense step.

## Steps

Run them in this order. `provisioner`, `templates` and `lab` stop with an explanation when a step they need has not run.

| Step | What it does | Time | Needs |
|---|---|---|---|
| `network` | the three lab bridges and Proxmox's isolation rules | seconds | - |
| `user` | the Proxmox pool `GOAD`, a role and the user `goad@pve`, limited to the lab | seconds | - |
| `opnsense` | the firewall VM, with its configuration, swap, VPN profile and `vpn.md` | 1 to 3 min, plus a 490 MB download | `network`, `user` |
| `provisioner` | the container with GOAD, Ansible, Terraform and Packer, and GOAD's settings | 3 to 10 min | `opnsense` running |
| **`base`** | `network`, `user`, `opnsense`, `provisioner` | about 10 min | - |
| `templates` | Windows Server 2019 and 2016 templates, built with Packer | about 25 min, plus a 14 GB download | `provisioner` |
| `lab` | GOAD's five servers (Terraform), Active Directory (Ansible), the page files (`swap`), then `ATTACK_AFTER_INSTALL` and `PROV_AFTER_INSTALL` | several hours | `templates` |
| **`all`** | `base`, `templates`, `lab` | several hours | - |
| `swap` | sets each server's Windows page file to the size of its RAM, and restarts it | a few min | `lab` |
| `attack` | Kali without a desktop on the attack network, VM 902 at `192.168.20.10` (not part of `all`, unless `ATTACK_AFTER_INSTALL=yes`) | 15 to 30 min, plus a 250 MB download | `opnsense` running |

Other commands:

| Command | What it does |
|---|---|
| `status` | lists the lab's guests, the free RAM and disk, and the progress of a step started with `--background` |
| `check` | GOAD's own check of its tools and settings |
| `start` | starts OPNsense, then the domain controllers, then the other servers, and waits until each answers |
| `stop` | shuts the servers down (domain controllers last), then the attack machine, OPNsense and the container. A server still running after 5 minutes is switched off |
| `snapshot [name]` | stops the five servers, snapshots them together, and starts them again if they were running. Default name `clean`. Refuses a name already taken |
| `revert [name]` | puts the five servers back to a snapshot (default `clean`) and starts the lab. Asks first: everything since is lost |
| `snapshots [delete <name>]` | lists each server's snapshots, or deletes one on all of them |
| `onboot` | tags every lab guest (`goad-lab`, plus `goad-firewall`, `goad-provisioning`, `goad-template`, `goad-dc`, `goad-server` or `goad-attack`), then applies `LAB_ONBOOT`: Proxmox starts OPNsense, then the domain controllers, then the other servers at boot, and stops them in reverse. `lab` does both, `templates` the tags, `opnsense` the boot order |
| `internet yes\|no` | sets `LAB_INTERNET_INSTALLED` (internet once installed) in `goad.conf` and applies it on the running OPNsense. `yes` is refused if `LAB_INTERNET=no`. Without an argument it applies the settings |
| `shell` | GOAD's console. From another computer: `ssh -t root@<proxmox> .../install.sh shell` |
| `vpn` | prints the VPN profile of your computer. It holds a private key |
| `destroy` | removes everything the installer created, after asking. See [Remove the lab](#remove-the-lab) |

## Options

| Option | Steps | Effect |
|---|---|---|
| `--background` | `base`, `templates`, `lab`, `all`, `swap` | runs the step as a service, which goes on after you log out |
| `2019` or `2016` | `templates` | builds only that template. Without it, both |
| a number | `status` | shows that many lines of the step's log (default 8), e.g. `status 40` |
| `--yes` | `destroy`, `revert` | does not ask. For scripts |

Environment variables, written before the command:

| Variable | Step | Effect |
|---|---|---|
| `CHECK_ONLY=yes` | `templates` | checks GOAD's Packer files and stops: nothing is downloaded or built |
| `PACKER_ON_ERROR=abort` | `templates` | keeps a failed build VM so that you can look at it. By default it is deleted |

```bash
CHECK_ONLY=yes ./install.sh templates
PACKER_ON_ERROR=abort ./install.sh templates 2019 --background
```

`--background` passes both variables on to the step.

## Long steps: --background and status

```bash
./install.sh lab --background
./install.sh status
```

The step runs as the systemd service `goad-install`. Only one step runs at a time: a second `--background` is
refused while one is running.

`status` shows the end of the log, and once the step has ended, whether it `finished` or `FAILED` and when. The full
logs are in `/root/.goad-lab/logs/<step>.log`; the previous run of a step is kept as `<step>.log.old`.

| To | Command |
|---|---|
| follow the log live | `tail -f /root/.goad-lab/logs/lab.log` |
| stop the step | `systemctl stop goad-install` |
| see the service | `systemctl status goad-install` |

Stopping `templates` leaves Packer's build VM behind: remove it with `qm destroy <id>`. Stopping `lab` can leave a
GOAD instance half done: `./install.sh lab` continues it.

Without `--background`, a step stops when your SSH connection drops. Run it in `tmux` if you prefer to watch it.

## Running a step again

Every step can be run again. What it does then:

| Step | When run again |
|---|---|
| `network` | rewrites its files and rules with the current settings |
| `user` | updates the role and resets the user's password to the one in `secrets.env` |
| `opnsense` | leaves the existing VM alone: starts it if needed, checks the swap, applies the internet settings and the boot order, writes the VPN profile and `vpn.md` again. To apply new OPNsense settings, remove the VM first ([docs/opnsense.md](docs/opnsense.md#change-something)) |
| `provisioner` | installs what is missing or of another version, and writes GOAD's settings again (server sizes, template IDs) |
| `templates` | skips a template that already exists. Downloads finished files only once and continues unfinished ones |
| `lab` | continues from GOAD's recorded status: creates the servers if they are missing, runs the Ansible configuration if it did not finish. On an installed lab it only sets the page files again |
| `swap` | sets the page files again |
| `start`, `stop`, `internet` | only change what is not already in the wanted state |

Passwords and keys are generated only once, so running a step again does not change them.

## Files it writes

| Where | What |
|---|---|
| `/root/.goad-lab/` (mode 700) | `secrets.env` (passwords, VPN keys), `id_ed25519` (SSH key for OPNsense and the container), `goad-vpn.conf` (VPN profile), `logs/`, `attack_keys` (your public keys for Kali, written by you) |
| `vpn.md`, in the project folder | how to connect, with this lab's addresses. Ignored by git |
| `/etc/network/interfaces.d/goad-lab` | the three bridges |
| `/usr/local/sbin/goad-lab-firewall` | the isolation rules, applied when the bridges come up |
| `ISO_DIR` (`/var/lib/vz/template/iso`) | the OPNsense image, Windows ISOs, drivers, Kali's cloud image |
| Proxmox | VM 900, container 901, the templates and servers, VM 902 (attack machine, if made), all in the pool `GOAD` and tagged `goad-lab`; user `goad@pve` |

Details, and how each change is undone: [docs/changes-on-hosts.md](docs/changes-on-hosts.md).

## Settings

`install.sh` reads its settings from `goad.conf` only: change the values there. `git pull` keeps your changes, or
stops and asks you to commit them if the same lines changed upstream.

```bash
# in goad.conf: example for a 32 GB host
GOAD_RAM_DC01=3096
GOAD_RAM_DC02=3096
GOAD_RAM_DC03=3096
GOAD_RAM_SRV02=6240
GOAD_RAM_SRV03=5120
GOAD_RAM_MAX=20648
```

Every setting, and which step applies it: [docs/configuration.md](docs/configuration.md). Every download address:
[docs/downloads.md](docs/downloads.md).

## When a step fails

A step stops at the first error, with a line that starts with `[!]`. Fix the cause and run the same step again.

| Step | Usual cause |
|---|---|
| `network` | a bridge name or network of `goad.conf` already used on this host |
| `opnsense` | a failed download, or the first-boot import: the message shows the end of OPNsense's console |
| `provisioner` | galaxy.ansible.com slow or down: run it again later |
| `templates` | a moved download address ([docs/downloads.md](docs/downloads.md)), or a build error: keep the VM with `PACKER_ON_ERROR=abort` to look at it |
| `lab` | Ansible stopped on a slow server. `lab` again continues. GOAD always ends with exit code 0, so the step reads GOAD's recorded status to know whether it really finished |

More: [docs/troubleshooting.md](docs/troubleshooting.md).

## Remove the lab

```bash
./install.sh destroy
```

It lists what it will delete, then asks you to type `destroy`. It removes every guest in the `GOAD` pool (servers before
templates), so do not put other guests in that pool. Then the bridges and isolation rules, the Proxmox user, role and pool,
`/root/.goad-lab` and `vpn.md`. It keeps the downloads in `ISO_DIR`, so a new install does not fetch them again.
