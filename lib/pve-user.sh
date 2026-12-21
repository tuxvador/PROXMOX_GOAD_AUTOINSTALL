#!/bin/bash
# Pool, role and user that GOAD (Terraform, Packer) uses on Proxmox.
. "$(dirname "$0")/common.sh"
secrets
say "Proxmox pool $POOL, role $PVE_ROLE, user $PVE_USER"
pvesh get "/pools/$POOL" >/dev/null 2>&1 || pveum pool add "$POOL" --comment "GOAD lab"
privs="Datastore.Allocate Datastore.AllocateSpace Datastore.AllocateTemplate Datastore.Audit Pool.Allocate Pool.Audit SDN.Use Sys.Audit Sys.Modify VM.Allocate VM.Audit VM.Clone VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.Console VM.PowerMgmt VM.GuestAgent.Audit VM.GuestAgent.Unrestricted"
pveum role modify "$PVE_ROLE" --privs "$privs" 2>/dev/null || pveum role add "$PVE_ROLE" --privs "$privs"
pveum user list --output-format json | grep -q "\"$PVE_USER\"" || pveum user add "$PVE_USER" --comment "GOAD lab"
printf '%s\n%s\n' "$PVE_PASSWORD" "$PVE_PASSWORD" | pveum passwd "$PVE_USER" >/dev/null
# Only the lab's pool, storages, bridges and this node: not the other guests.
for p in "/pool/$POOL" "/storage/$VM_STORAGE" "/storage/$ISO_STORAGE" "/nodes/$NODE" "/sdn/zones/localnetwork/$LAB_BRIDGE"; do
    pveum acl modify "$p" --users "$PVE_USER" --roles "$PVE_ROLE"
done
