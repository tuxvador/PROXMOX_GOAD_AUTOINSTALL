#!/bin/bash
# What exists, what runs, and how the last background step went. Changes nothing.
. "$(dirname "$0")/common.sh"
lines=${1:-8}

say "Guests"
pvesh get /cluster/resources --type vm --output-format json | python3 -c '
import json, sys
pool, own = sys.argv[1], {int(i) for i in sys.argv[2:]}
rows = [g for g in json.load(sys.stdin) if g.get("pool") == pool or g["vmid"] in own]
for g in sorted(rows, key=lambda g: g["vmid"]):
    state = "template" if g.get("template") else g["status"]
    print("    %-5s %-32s %-9s %5d MB" % (g["vmid"], g.get("name", "?"), state, g.get("maxmem", 0) // 2**20))
if not rows: print("    none")' "$POOL" "$FW_VMID" "$PROV_VMID"

say "Host"
free -m | awk '/^Mem/ {printf "    RAM available: %d of %d MB\n", $7, $2}'
pvesm status --storage "$VM_STORAGE" | awk 'NR==2 {printf "    %s: %d of %d GB free\n", $1, $6/1048576, $4/1048576}'

say "Background step"
if systemctl is-active --quiet "$BG_UNIT"; then
    echo "    running: $(systemctl show -p Description --value "$BG_UNIT.service"), since $(systemctl show -p ActiveEnterTimestamp --value "$BG_UNIT.service")"
else
    echo "    nothing is running"
fi
log=$(ls -t "$LOG_DIR"/*.log 2>/dev/null | head -1) || true
[ -n "$log" ] || exit 0
end=$(tail -c 200 "$log" | grep -a '^EXIT=' || true)
case "$end" in "EXIT=0 "*) echo "    last one finished: $(basename "$log" .log), ${end#EXIT=0 }";;
               EXIT=*)     echo "    last one FAILED: $(basename "$log" .log), $end";; esac
echo "    log: $log"
# Progress bars rewrite one line: keep only its last state, and drop colours.
tail -c 20000 "$log" | sed -E 's/\r+$//; s/.*\r//; s/\x1b\[[0-9;]*[A-Za-z]//g' | grep -av '^[[:space:]]*$' | tail -n "$lines" | cut -c1-160 | sed 's/^/    | /'
