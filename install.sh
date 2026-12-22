#!/bin/bash
# GOAD on Proxmox, behind OPNsense. Run as root on the Proxmox host. Every step can be run again.
cd "$(dirname "$0")" || exit 1
usage() { cat <<'EOF'
Usage: ./install.sh <step> [--background]
  base         network + user + opnsense + provisioner (no Windows, about 10 minutes)
  network      bridges and isolation rules
  user         Proxmox pool, role and user for GOAD
  opnsense     firewall VM with DHCP, DNS and VPN
  provisioner  container with GOAD, Ansible, Terraform and Packer
  templates    Windows Server 2019 and 2016 templates (long)
  lab          the five GOAD servers (long)
  all          base, then templates, then lab
  swap         Windows page files as large as each server's RAM (done by "lab" too)
  status       what exists, and the progress of a step started with --background
  check        GOAD's own dependency check
  shell        GOAD's console (status, start, stop, snapshot, reset, provision_lab...)
  start        OPNsense, then the domain controllers, then the other servers
  stop         the servers, OPNsense and the container (frees all their RAM)
  snapshot [name]     snapshot the five servers together (default name: clean)
  revert [name]       put the five servers back to a snapshot (asks first; --yes to skip)
  snapshots [delete <name>]   list the snapshots, or delete one
  internet [yes|no]   internet once installed (LAB_INTERNET_INSTALLED), on the running OPNsense
  onboot       tags of the lab guests, and LAB_ONBOOT: start OPNsense, then the servers, with Proxmox (done by lab)
  attack       Kali without a desktop on the attack network (KALI_* in goad.conf; not part of "all")
  vpn          print the WireGuard profile for your attack machine
  destroy      remove everything the installer created

--background (base, templates, lab, all, swap, attack): the step goes on after you log out.
EOF
}
set -e
args=(); background=no
for a in "$@"; do if [ "$a" = --background ]; then background=yes; else args+=("$a"); fi; done
set -- "${args[@]}"
[ "$background" = no ] || exec lib/background.sh "$@"
case "${1:-}" in
network)     lib/network.sh up;;
user)        lib/pve-user.sh;;
opnsense)    lib/opnsense.sh;;
provisioner) lib/provisioner.sh;;
base)        lib/network.sh up; lib/pve-user.sh; lib/opnsense.sh; lib/provisioner.sh;;
templates)   lib/templates.sh "${@:2}";;
lab)         lib/lab.sh install;;
all)         "./$(basename "$0")" base; lib/templates.sh; lib/lab.sh install;;
check|shell|swap) lib/lab.sh "$1";;
status)      lib/status.sh "${@:2}";;
start|stop|snapshot|revert|snapshots|onboot) lib/power.sh "$@";;
internet)    lib/internet.sh "${@:2}";;
attack)      lib/attack.sh;;
vpn)         cat /root/.goad-lab/goad-vpn.conf;;
destroy)     lib/destroy.sh "${@:2}";;
*)           usage; exit 1;;
esac
