#!/bin/bash
# Run one install step as a service, so it goes on when you log out. Usage: background.sh <step> [options]
. "$(dirname "$0")/common.sh"
step=$1
case "$step" in base|templates|lab|all|swap|attack) ;; *) die "--background is for base, templates, lab, all, swap and attack";; esac
running=$(systemctl show -p Description --value "$BG_UNIT.service")
! systemctl is-active --quiet "$BG_UNIT" || die "'$running' is still running: see ./install.sh status"
mkdir -p "$LOG_DIR"; chmod 700 "$STATE" "$LOG_DIR"
log="$LOG_DIR/$step.log"; [ ! -f "$log" ] || mv "$log" "$log.old"
env=(--setenv=HOME=/root)       # the service starts with an empty environment: pass on the settings meant for the step
for v in PACKER_ON_ERROR CHECK_ONLY; do [ -z "${!v:-}" ] || env+=(--setenv="$v=${!v}"); done
systemd-run --quiet --collect --unit="$BG_UNIT" --description="GOAD: $*" "${env[@]}" --working-directory="$ROOT" \
    bash -c 'log=$1; shift; umask 077; echo "START $(date "+%F %T")" >"$log"
        rc=0; ./install.sh "$@" >>"$log" 2>&1 </dev/null || rc=$?
        printf "\nEXIT=%s %s\n" "$rc" "$(date "+%F %T")" >>"$log"; exit "$rc"' bash "$log" "$@"
say "'$*' runs in the background. Follow it with: ./install.sh status"
echo "    Full log: $log"
