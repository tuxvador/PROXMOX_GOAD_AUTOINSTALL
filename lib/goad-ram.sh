#!/bin/bash
# Write the GOAD_RAM_* sizes of goad.conf into a GOAD checkout. Run it before "goad.sh -t install".
# Usage: install/goad-ram.sh <GOAD checkout>      (safe to run again after a git pull)
set -euo pipefail

conf="$(cd "$(dirname "$0")/.." && pwd)/goad.conf"
tf="${1:?usage: $0 <GOAD checkout>}/ad/GOAD/providers/proxmox/windows.tf"
[ -f "$tf" ] || { echo "not found: $tf" >&2; exit 1; }

value() { grep -E "^$1=[0-9]+[[:space:]]*$" "$conf" | tail -1 | cut -d= -f2 | tr -d '[:space:]' || true; }

max=$(value GOAD_RAM_MAX); [ -n "$max" ] || { echo "GOAD_RAM_MAX missing in goad.conf" >&2; exit 1; }
total=0; new=$(mktemp); trap 'rm -f "$new" "$new.2"' EXIT; cp "$tf" "$new"

for vm in dc01 dc02 dc03 srv02 srv03; do
    ram=$(value "GOAD_RAM_${vm^^}")
    [ -n "$ram" ] && [ "$ram" -ge 2048 ] || { echo "GOAD_RAM_${vm^^}: need a number, 2048 or more" >&2; exit 1; }
    awk -v vm="\"$vm\"" -v ram="$ram" '
        $1 == vm { inside = 1 }
        inside && $1 == "memory" { sub(/[0-9]+/, ram); n++ }
        /^}/ { inside = 0 }
        { print }
        END { exit n != 1 }' "$new" > "$new.2" || { echo "$vm: memory line not found, GOAD changed its format" >&2; exit 1; }
    mv "$new.2" "$new"
    total=$((total + ram)); printf '%-6s %5d MB\n' "$vm" "$ram"
done

printf 'total  %5d MB (limit %d)\n' "$total" "$max"
[ "$total" -le "$max" ] || { echo "over GOAD_RAM_MAX, nothing changed" >&2; exit 1; }
cat "$new" > "$tf"
