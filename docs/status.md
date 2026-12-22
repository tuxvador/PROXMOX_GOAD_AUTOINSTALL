# Status

Last test: 22 December 2026, Proxmox VE 9.3.1, OPNsense 26.7, 16 GB host, GOAD 74af01e.

## Tested

| What | Result |
|---|---|
| `base` from nothing | network, user, OPNsense and container are created without any input |
| OPNsense with 1.5 GB of RAM | about 1 GB free while idle |
| OPNsense after a restart | settings, VPN and swap are back in 30 seconds |
| Lab machine to the internet | works, with DHCP and DNS from OPNsense |
| Lab machine to the router, home computers, Proxmox, OPNsense's web page and SSH, container | blocked |
| OPNsense itself to the home network and Proxmox | blocked by Proxmox |
| VPN from another machine on the home network | reaches the lab, the container and OPNsense's web page |
| GOAD's own check | passes |
| Packer files | valid |
| Proxmox account `goad@pve` | logs in from the container and sees the lab's pool |
| `lab` without templates | stops with an explanation |
| `destroy` | asks first, then leaves the network and firewall as they were |
| `templates` | both Windows templates built in 23 minutes (2019: 12.5, 2016: 10.5), after a 14 GB download. Their IDs reach GOAD's settings |
| A failed build kept with `PACKER_ON_ERROR=abort` | its disk could be read; the next build refuses to start until it is removed |
| `--background` and `status` | the step goes on as a service; `status` shows progress, the end and failures. A second step is refused while one runs |
| Every download address in `goad.conf` | answers (21 December 2026) |
| `vpn.md` | written by `opnsense` with the lab's addresses; the profile works from a Linux computer |
| `lab` | Terraform (`bpg/proxmox` 0.65) creates the five servers on Proxmox 9.3; GOAD's Ansible ends with 0 failed tasks. 1 h 38 min in all, the container at 512 MB |
| Memory during `lab` | at worst 762 MB of host RAM available and 27 MB of host swap used; no process killed |
| `swap` after `lab` | each Windows server gets a page file equal to its RAM, then restarts |
| `lab` stopped at GOAD's question | GOAD exits 0 anyway; `lab` now answers it and judges the result by the instance status |
| The lab from a Linux computer over the VPN | the five servers answer; each domain's DNS names its controller; one user per domain logs in; a `north` user queries the `sevenkingdoms` controller through the trust |
| `internet no` / `yes` | DC01 loses and gets back the internet (TCP to 1.1.1.1:443, HTTPS to github.com); the VPN still reaches the lab. A second run changes nothing |
| Internet during an install step | with `LAB_INTERNET_INSTALLED=no`, the step turns it on and turns it off again at its end, also when its process group is killed. With `LAB_INTERNET=no` it stays off, with a warning, and `internet yes` is refused (tested from a copy of the project). Every combination of the two settings checked: `no` with `yes` stops every step, an empty `LAB_INTERNET_INSTALLED` follows `LAB_INTERNET` |
| Tags | `onboot` tags the nine guests (templates, servers, OPNsense, container) with `goad-lab` and their role |
| Start at boot | Proxmox's `startall`: OPNsense, 60 s later DC02, DC03, DC01 30 s apart, then SRV02 and SRV03; the container stays off |
| `LAB_INTERNET=no` in a new OPNsense configuration | the "Lab: internet" rule is written switched off, the attack network's stays on. The `opnsense` step now writes it on only if `LAB_INTERNET` and `LAB_INTERNET_INSTALLED` are yes |
| `snapshot` | the five servers shut down cleanly, are snapshotted, and start again: 1 min 45 s |
| `revert` | a file written on DC01 after the snapshot is gone, logins in the three domains still work: 1 min 36 s. Without `--yes` and without an answer it cancels |
| `attack` | Kali 2026.3's cloud image made into VM 902 with `kali-linux-headless`: 15 min the first time, 5 s for a second run. From Kali: nxc, impacket, certipy, bloodhound-python, responder, evil-winrm present; the lab's SMB and DNS answer (`nxc` names KINGSLANDING); internet works; the home network, Proxmox and OPNsense are blocked. 2.4 GB of host RAM stayed available with the lab and Kali running. `servers()` leaves it out of snapshots and the boot order. From a Linux computer over the VPN, a key sent with `ssh-add -L` into `attack_keys` logs in as `kali`, and `nxc` there sees the five servers |
| `ATTACK_AFTER_INSTALL`, `PROV_AFTER_INSTALL` | tested from a copy with throwaway containers: wrong values stop every step; `keep` does nothing; `destroy` refuses a container without the `goad-lab` tag, removes one with it, and does nothing a second time; without the container, steps that need it say so |
| `stop` / `start` | stop: 44 s, 13 GB of RAM free afterwards; start: 1 min 45 s, logins work again, also through the trust. A second `stop` changes nothing |

## Not tested yet

`stop` with the attack machine running (one added line), `ATTACK_AFTER_INSTALL=yes` and `PROV_AFTER_INSTALL` at the end of a real lab install. GOAD's extensions (Exchange, ELK and others) are not covered: they need more RAM than a 16 GB host has.
