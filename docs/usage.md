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
it is not in the repository. `./install.sh vpn` prints the VPN profile.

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

`./install.sh shell` opens it. Useful commands: `list`, `use <instance>`, `status`, `start`, `stop`, `snapshot`,
`reset`, `provision_lab`, `help`.

## Start and stop

Nothing starts with Proxmox. Start OPNsense first (`qm start 900`), then the servers, domain controllers first.
Stop in the reverse order.

## Secrets, in `/root/.goad-lab` on Proxmox

| File | Content |
|---|---|
| `secrets.env` | OPNsense password, `goad@pve` password, WireGuard keys |
| `id_ed25519` | SSH key for OPNsense and the container |
| `goad-vpn.conf` | VPN profile of your computer |

## Remove the lab

`./install.sh destroy` lists what it will delete and asks. See [changes-on-hosts.md](changes-on-hosts.md).
