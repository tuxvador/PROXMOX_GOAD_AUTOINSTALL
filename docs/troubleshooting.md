# Troubleshooting

| Problem | Cause and fix |
|---|---|
| `... is already in use on this host` | another network uses that range: change it in `goad.conf` |
| `VM 900 exists and is not part of the lab` | change `FW_VMID` or `PROV_VMID` |
| `checksum mismatch` for OPNsense | broken download: run the step again. If it persists, compare with OPNsense's published checksums |
| `console: no '...' after ... s` | the import failed. Remove the VM (`qm stop 900; qm destroy 900`) and run `./install.sh opnsense`. `qm terminal 900` shows the boot |
| The container has no internet | OPNsense must run first: `qm status 900` |
| The `provisioner` step waits a long time | galaxy.ansible.com is often slow. The step retries and can be run again |
| `Windows templates missing` | run `./install.sh templates` before `lab` |
| `over GOAD_RAM_MAX` | lower the `GOAD_RAM_*` sizes, or raise the limit if the host has the RAM |
| GOAD stops during Ansible | common on small hosts. `./install.sh shell`, `use <instance>`, `provision_lab` |
| A Windows server is very slow | check `free -m` on Proxmox. Stop the container after the install and give its RAM to SRV02 |
| VPN connects but nothing answers | ping `192.168.10.1`, not `10.99.0.1`. Check that your computer has no other route to the same networks |
| Windows evaluation expired | the ISOs are 180-day evaluations: rebuild the lab, or run `slmgr /rearm` on the server |

Logs: GOAD's output in the container, `journalctl` on Proxmox, the firewall's live log in OPNsense's web page.
