# Status

Last test: 21 December 2026, Proxmox VE 9.3.1, OPNsense 26.7, 16 GB host.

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

## Not tested yet

| What | Why it matters |
|---|---|
| Building the Windows templates | long downloads and a healthy disk are needed |
| Creating the five servers with Terraform | needs the templates. GOAD uses an older Terraform provider (`bpg/proxmox` 0.65), not checked against Proxmox 9.3 |
| GOAD's Ansible configuration with these small sizes | servers with 2 GB may be too slow and make steps time out |
| Ansible with 512 MB in the container | may need more RAM while it configures five servers |
| The Windows page files (`swap` step) | needs the servers |
| `LAB_INTERNET=no` | only the rule generation exists |
