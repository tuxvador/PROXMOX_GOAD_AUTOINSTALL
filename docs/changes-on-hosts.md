# What the installer changes, host by host

## Proxmox host

| Step | Change | Undone by `destroy` |
|---|---|---|
| `network` | `/etc/network/interfaces.d/goad-lab`: three bridges | yes |
| `network` | `/usr/local/sbin/goad-lab-firewall`: chains `GOAD_FWD`, `GOAD_IN`, `GOAD_DNAT`, `GOAD_SNAT` (IPv4), `GOAD6` (IPv6) | yes |
| `network` | turns on IP forwarding while the bridges are up | no, a restart resets it |
| `user` | pool `GOAD`, role `GOADProv`, user `goad@pve`, access rules | yes |
| `opnsense` | VM 900, `/root/.goad-lab` (secrets), `vpn.md` in the project folder | yes |
| `opnsense` | `OPNsense-*-nano-amd64.img` in the ISO folder | no |
| `provisioner` | container 901 | yes |
| `provisioner` | Debian template, if missing | no |
| `templates` | two VM templates | yes |
| `templates` | Windows, VirtIO and scripts ISOs | no |
| `lab` | five VMs | yes |
| `lab` with `PROV_AFTER_INSTALL=destroy` | removes container 901 | - |
| `attack` | VM 902, in the pool `GOAD` | yes |
| `attack` | Kali's cloud image `.tar.xz` in the ISO folder; its disk is unpacked in `/var/tmp/goad-kali.*` while the VM is made, then deleted | no (the image) |
| `opnsense`, `lab`, `onboot` | the guests' "start at boot" and start order (`LAB_ONBOOT`) | yes, with the guests |
| `templates`, `lab`, `onboot` | the guests' tags: `goad-lab` and a role tag (Packer and Terraform create them without tags) | yes, with the guests |
| `snapshot` | snapshots of the five VMs (on their own disks) | yes, with the VMs |
| `internet yes\|no` | the value of `LAB_INTERNET_INSTALLED=` in `goad.conf` (never `LAB_INTERNET`, no new file) | no: set it back |
| `templates`, `lab` | the rule "Lab: internet" on for the step, then back to the settings | yes |

`/etc/network/interfaces`, other guests and other firewall rules are not modified. The lab's chains are placed first in
`INPUT`, `FORWARD`, but only match the lab's bridges and the VPN port.

## OPNsense VM

Complete configuration imported at the first boot, SSH key for `root`, swap file `/usr/swap0`. `internet` switches the
rule "Lab: internet" on or off in that configuration.

## Container

Debian packages, Terraform and Packer in `/usr/local/bin`, GOAD in `/root/GOAD`, its Python environment and settings in
`/root/.goad`. The settings file holds the `goad@pve` password and is readable by root only.

## Attack machine

cloud-init: user `kali` with the lab key, fixed address, OPNsense as DNS. Then the guest agent, `KALI_PACKAGES`, a swap
file `/swapfile` the size of its RAM, and `~kali/.ssh/authorized_keys` rewritten from the lab key and `attack_keys` on
each run. No lab names in `/etc/hosts`.

## GOAD servers

Everything GOAD does on purpose (users, weak settings, vulnerable services), then a fixed page file.

## Your computer

Nothing, except the VPN profile if you install it.
