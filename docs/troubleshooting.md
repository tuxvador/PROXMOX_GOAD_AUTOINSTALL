# Troubleshooting

| Problem | Cause and fix |
|---|---|
| `... is already in use on this host` | another network uses that range: change it in `goad.conf` |
| `VM 900 exists and is not part of the lab` | change `FW_VMID` or `PROV_VMID` |
| `checksum mismatch` for OPNsense | broken download: run the step again. If it persists, compare with OPNsense's published checksums |
| `console: no '...' after ... s` | the import failed. Remove the VM (`qm stop 900; qm destroy 900`) and run `./install.sh opnsense`. `qm terminal 900` shows the boot |
| The container has no internet | OPNsense must run first: `qm status 900` |
| The `provisioner` step waits a long time | galaxy.ansible.com is often slow. The step retries and can be run again |
| `curl: (22) ... error: 404` | the address moved: see [downloads.md](downloads.md) |
| `Script exited with non-zero exit status: 1` after `cloudbase-init-p2.ps1` | Sysprep shut Windows down during the script. `templates` now adds `/quit` to GOAD's Sysprep command, so Packer shuts the VM down itself. If you see it, check that `lib/templates.sh` still finds that command after a GOAD update |
| `... is left from a failed ... build` | a VM kept by `PACKER_ON_ERROR=abort`: `qm destroy <id>`, then run `templates` again |
| `Windows templates missing` | run `./install.sh templates` before `lab` |
| `over GOAD_RAM_MAX` | lower the `GOAD_RAM_*` sizes, or raise the limit if the host has the RAM |
| GOAD stops during Ansible | common on small hosts. Run `./install.sh lab` again: it continues from GOAD's recorded status (servers created, or not) |
| `GOAD stopped (instance ..., status ...)` | GOAD's own exit code is always 0, so `lab` reads the status GOAD saves in `workspace/<instance>/instance.json`. Run `lab` again to continue |
| `LAB_INTERNET=no: the lab has no internet during the install` | the global switch is off: set `LAB_INTERNET=yes` in `goad.local.conf`, then the step again |
| `LAB_INTERNET_INSTALLED=yes is not possible with LAB_INTERNET=no` | the two settings disagree: set `LAB_INTERNET_INSTALLED=no` (or empty), or `LAB_INTERNET=yes`, in `goad.local.conf` |
| `LAB_INTERNET=no forbids internet for the lab` | `internet yes` cannot override the global switch: change `LAB_INTERNET` first |
| `the lab internet could not be set back` | OPNsense did not answer when an install step ended: `./install.sh internet` applies the settings |
| After a Proxmox restart nothing answers over the VPN | OPNsense may not start with Proxmox (`LAB_ONBOOT=no`, or a lab installed before this setting): `./install.sh start`, and `./install.sh onboot` to fix it for the next restart |
| `... already has a snapshot '...'` | choose another name, or `./install.sh snapshots delete <name>` |
| `... has no snapshot '...'` | a server was added or rebuilt after the snapshot: `./install.sh snapshots` shows which ones have it |
| A domain trust or a machine account breaks after a snapshot change by hand | revert all five servers together, with `./install.sh revert`, never one in Proxmox's web page |
| A Windows server is very slow | check `free -m` on Proxmox. Stop the container after the install and give its RAM to SRV02 |
| VPN connects but nothing answers | ping `192.168.10.1`, not `10.99.0.1`. Check that your computer has no other route to the same networks |
| Windows evaluation expired | the ISOs are 180-day evaluations: rebuild the lab, or run `slmgr /rearm` on the server |

Logs: `./install.sh status` for steps started with `--background`, GOAD's output in the container, `journalctl` on Proxmox, the firewall's live log in OPNsense's web page.
