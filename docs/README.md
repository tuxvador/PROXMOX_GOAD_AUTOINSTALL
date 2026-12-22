# Documentation

| Page | Content |
|---|---|
| [../install.md](../install.md) | `install.sh`: every step and option, running steps again, logs, failures |
| [architecture.md](architecture.md) | networks, traffic rules, the VPN, guests, memory and swap |
| [installation.md](installation.md) | every install step, what it does, how to check it |
| [configuration.md](configuration.md) | every setting of `goad.conf`, 16 GB and 32 GB sizes |
| [downloads.md](downloads.md) | every download, its address and setting, replacing a dead link |
| [opnsense.md](opnsense.md) | how the firewall is built, how its scripts work, rules, access, changes |
| [usage.md](usage.md) | VPN, start and stop, snapshots, internet on/off, credentials |
| [changes-on-hosts.md](changes-on-hosts.md) | what each step changes on Proxmox and how it is undone |
| [troubleshooting.md](troubleshooting.md) | known problems and fixes |
| [status.md](status.md) | what has been tested and what has not |

`vpn.md`, how to connect to the lab, is written in the project folder when OPNsense is installed (from
`lib/vpn.md.in`). Git ignores it because it holds your own addresses.

`docs/local/` is ignored by git: keep notes with real addresses and host names there.
