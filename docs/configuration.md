# Configuration

All settings are in `goad.conf`. Put your changes in `goad.local.conf`: it is read afterwards and ignored by git.

| Setting | Meaning | Applied by |
|---|---|---|
| `UPLINK` | bridge with internet access | `network` |
| `VM_STORAGE`, `ISO_STORAGE`, `ISO_DIR` | where disks and images go. `ISO_DIR` is the folder of `ISO_STORAGE` | all |
| `PVE_USER`, `PVE_ROLE`, `POOL` | Proxmox account and pool of the lab | `user` |
| `WAN_*`, `MGMT_*`, `LAB_*`, `ATTACK_*` | bridges, VLANs and networks. Networks are the first three numbers | `network`, `opnsense` |
| `VPN_NET`, `VPN_PORT` | WireGuard network and UDP port | `network`, `opnsense` |
| `LAB_INTERNET` | global internet access of the GOAD servers. `no`: never, not even to install (the install then fails) | `./install.sh internet`, `opnsense`, `templates`, `lab` |
| `LAB_INTERNET_INSTALLED` | does the internet stay on once the lab is installed? Empty: as `LAB_INTERNET`. `yes` with `LAB_INTERNET=no` is an error. The install steps turn it on while they run | `./install.sh internet yes\|no` writes it; `opnsense` |
| `LAB_ONBOOT` | `yes`: OPNsense, then the domain controllers, then the other servers start with Proxmox | `./install.sh onboot`, `opnsense`, `lab` |
| `FW_*` | OPNsense: ID, RAM, disk, version, image checksum, mirror | `opnsense`, at creation only |
| `PROV_*` | container: ID, address, RAM, swap, disk | `provisioner`, at creation only |
| `GOAD_REPO`, `GOAD_REF` | GOAD version. Fixed to one commit so that upstream changes cannot break the install | `provisioner` |
| `COMMUNITY_GENERAL_VERSION` | version of an Ansible collection that GOAD does not fix itself | `provisioner` |
| `TERRAFORM_VERSION`, `PACKER_VERSION` | tool versions, checked against HashiCorp's checksums | `provisioner` |
| `HASHICORP_URL` | where Terraform and Packer come from | `provisioner` |
| `WIN2019_*`, `WIN2016_*` | Windows evaluation ISOs. Keep the file names: GOAD's Packer files expect them. See [downloads.md](downloads.md) | `templates` |
| `VIRTIO_URL`, `CLOUDBASE_URL` | Windows drivers and first-boot tool | `templates` |
| `GOAD_RAM_*` | RAM of each server in MB, 2048 or more | `provisioner`, then `lab` |
| `GOAD_RAM_MAX` | refuses a larger total | `provisioner` |

## Sizes for a 32 GB host

```bash
# goad.local.conf
FW_RAM=3072
PROV_RAM=1024
GOAD_RAM_DC01=3096
GOAD_RAM_DC02=3096
GOAD_RAM_DC03=3096
GOAD_RAM_SRV02=6240
GOAD_RAM_SRV03=5120
GOAD_RAM_MAX=20648
```

## Changing something later

- **Server RAM on an installed lab:** change it on the VM (`qm set <id> --memory <MB>`), restart it, put the same value
  in `goad.conf`, then run `./install.sh swap`.
- **OPNsense settings:** use its web page, or remove the VM and run `./install.sh opnsense` again.
- **Newer GOAD:** change `GOAD_REF` and run `./install.sh provisioner`. `lib/goad-ram.sh` stops if GOAD changed the
  format of its sizes.
