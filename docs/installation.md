# Installation

Run everything as root on the Proxmox host. Every step can be run again.

## Before you start

- Check the disk: `smartctl -a /dev/nvme0n1`. Replace a disk that reports media errors or failed self-tests.
- Read `goad.conf`. Change any bridge name, network or ID that you already use. The `network` step stops when one of its
  networks is already in use.

## Steps

### 1. `./install.sh network`
Creates the bridges and the isolation rules.
Check: `ip -br addr` shows `vmbr10`, `vmbr11`, `vmbr12`, and Proxmox still has internet access.

### 2. `./install.sh user`
Creates the pool `GOAD`, a role and the user `goad@pve`. The user has rights on the lab's pool, storages, bridge and
this node only.

### 3. `./install.sh opnsense`
Downloads the OPNsense image, checks its checksum, creates the VM, imports the configuration, adds swap and writes the
VPN profile. About a minute plus the download (490 MB).
Check: it ends with `OPNsense is ready`.

### 4. `./install.sh provisioner`
Creates the container, installs Terraform, Packer, Ansible and GOAD, and writes GOAD's settings and server sizes.
Check: `./install.sh check`.

`./install.sh base` runs steps 1 to 4.

### 5. `./install.sh templates`
Downloads the Windows Server 2019 and 2016 evaluation ISOs, the VirtIO drivers and Cloudbase-Init, then builds the two
templates one after the other. `./install.sh templates 2019` builds only one. Each build uses 4 GB of RAM.
To keep a failed build VM for a closer look instead of deleting it: `PACKER_ON_ERROR=abort ./install.sh templates 2019`.
Remove it afterwards with `qm destroy <id>`: the next build refuses to start while it exists.
To check the Packer files without downloading Windows or building: `CHECK_ONLY=yes ./install.sh templates`.

### 6. `./install.sh lab`
Creates and configures the five servers, then sets their page files. Several hours. Run it in `tmux`, so that a lost
connection does not stop it.

### 7. Afterwards
1. Take a snapshot: `./install.sh snapshot` (named "clean").
2. Stop the container: `pct stop 901`. The steps that need it start it again.
3. Cut the lab's internet if you want: `./install.sh internet no` (`LAB_INTERNET_INSTALLED=no`).
