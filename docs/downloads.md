# Downloads

Everything the installer fetches, where the address is set, and how to replace it. All addresses the scripts use
directly are in `goad.conf`: change them there. They were all checked on 21 December 2026.

Total: about 14 GB, nearly all of it Windows. Windows and drivers stay in Proxmox's ISO folder (`ISO_DIR`), so a
rebuilt lab does not download them again.

## Set in `goad.conf`

| What | Setting | From | Size | Step | Checked with |
|---|---|---|---|---|---|
| OPNsense nano image | `FW_MIRROR`, `FW_VERSION` | pkg.opnsense.org | 0.5 GB (3.2 GB unpacked) | `opnsense` | SHA-256 in `FW_SHA256` |
| Windows Server 2019 evaluation | `WIN2019_URL`, saved as `WIN2019_ISO` | Microsoft | 5.7 GB | `templates` | HTTPS only |
| Windows Server 2016 evaluation | `WIN2016_URL`, saved as `WIN2016_ISO` | Microsoft | 7.0 GB | `templates` | HTTPS only |
| VirtIO drivers for Windows | `VIRTIO_URL` | fedorapeople.org | 0.9 GB | `templates` | HTTPS only |
| Cloudbase-Init, gives each server its name and address | `CLOUDBASE_URL` | cloudbase.it | 64 MB | `templates` | HTTPS only |
| Terraform | `HASHICORP_URL`, `TERRAFORM_VERSION` | releases.hashicorp.com | 27 MB | `provisioner` | HashiCorp's SHA-256 list |
| Packer | `HASHICORP_URL`, `PACKER_VERSION` | releases.hashicorp.com | 15 MB | `provisioner` | HashiCorp's SHA-256 list |
| GOAD | `GOAD_REPO`, `GOAD_REF` | github.com | 0.2 GB | `provisioner` | fixed Git commit |
| Kali cloud image (generic cloud, amd64) | `KALI_URL`, `KALI_VERSION` | kali.download | 0.25 GB (25 GB sparse disk, about 1 GB used) | `attack` | SHA-256 in `KALI_SHA256` (from the folder's `SHA256SUMS`) |

The full address of the versioned files is built by the scripts:

```
$FW_MIRROR/OPNsense-$FW_VERSION-nano-amd64.img.bz2
$HASHICORP_URL/terraform/$TERRAFORM_VERSION/terraform_${TERRAFORM_VERSION}_linux_amd64.zip
$HASHICORP_URL/packer/$PACKER_VERSION/packer_${PACKER_VERSION}_linux_amd64.zip
```

The VirtIO and Cloudbase-Init addresses always give the current stable version, so two builds months apart can differ.

## Fetched by other tools

These come from the tools' standard sources and have no setting here.

| What | From | Step |
|---|---|---|
| Debian 13 container template (`PROV_TEMPLATE`) | Proxmox's template list (`pveam`) | `provisioner` |
| Debian packages | Debian's mirrors | `provisioner` |
| Kali packages (`KALI_PACKAGES`, the guest agent) | http.kali.org, by Kali itself | `attack` |
| Python packages, Ansible included | pypi.org, list in GOAD's `requirements_311.yml` | `provisioner` |
| Ansible collections | galaxy.ansible.com, often slow | `provisioner` |
| Packer's Proxmox plugin | github.com | `templates` |
| Terraform's Proxmox provider | registry.terraform.io | `lab` |
| Windows features, SQL Server and other lab software | Microsoft and others, chosen by GOAD's Ansible roles | `lab` |

The last row is downloaded by the Windows servers themselves. This is why `LAB_INTERNET=yes` is needed: `templates` and `lab` turn the lab's internet on while they run.

## When an address stops working

Microsoft moves its evaluation ISOs from time to time.

1. Find the new address, for Windows in Microsoft's [Evaluation Center](https://www.microsoft.com/evalcenter): the
   **ISO, 64-bit, English (United States)**. Other languages do not match GOAD's answer files.
2. Test it on Proxmox: `curl -sIL "<address>" | grep -iE '^HTTP|^content-length'` must end with `200` and a size of
   several GB.
3. Put it in `goad.conf`, for example `WIN2016_URL=https://...`
4. Run the step again. A download that was cut off continues where it stopped. If the address changed, delete the
   unfinished `*.part` file in `ISO_DIR` first.

## Use files you already have

Copy them to `ISO_DIR` (`/var/lib/vz/template/iso`) with these exact names, and the download is skipped:

| File | Name |
|---|---|
| Windows Server 2019 | `windows_server2019_x64FREE_en-us.iso` |
| Windows Server 2016 | `windows_server_2016_14393.0_eval_x64.iso` |
| VirtIO drivers | `virtio-win.iso` |
| OPNsense, unpacked | `OPNsense-26.7-nano-amd64.img` |

A file that is already there is used as it is, without a checksum test.

To free the space once the templates exist, delete the two Windows ISOs. They are downloaded again only if you run
`templates` again.
