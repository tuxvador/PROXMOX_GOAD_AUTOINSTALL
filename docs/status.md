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

## Not tested yet

| What | Why it matters |
|---|---|
| `LAB_INTERNET=no` | only the rule generation exists |
