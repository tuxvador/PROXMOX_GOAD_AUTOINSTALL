#!/bin/bash
# Internet access of the lab servers, on the running OPNsense. Usage: internet.sh [yes|no]
# With yes or no, the choice is also written to goad.local.conf, so a later './install.sh opnsense' keeps it.
# Without an argument, LAB_INTERNET from the settings is applied. The attack network keeps its internet access.
. "$(dirname "$0")/common.sh"
want=${1:-$LAB_INTERNET}
case "$want" in yes|no) ;; *) die "usage: ./install.sh internet [yes|no]";; esac

if [ -n "${1:-}" ]; then
    f="$ROOT/goad.local.conf"; touch "$f"
    if grep -q '^LAB_INTERNET=' "$f"; then sed -i "s/^LAB_INTERNET=.*/LAB_INTERNET=$want/" "$f"
    else echo "LAB_INTERNET=$want                # set by ./install.sh internet" >> "$f"; fi
fi

say "Internet for the lab servers: $want"
on_fw sh -s "$([ "$want" = yes ] && echo 1 || echo 0)" "$LAB_NET.0/24" <<'FW'
set -e
cat > /tmp/goad-internet.php <<'PHP'
<?php
require_once 'script/load_phalcon.php';
$want = $argv[1]; $found = 0; $changed = 0;
$m = new \OPNsense\Firewall\Filter();
foreach ($m->rules->rule->iterateItems() as $r) {
    if ((string)$r->description !== 'Lab: internet') continue;
    $found++;
    if ((string)$r->enabled !== $want) { $r->enabled = $want; $changed++; }
}
if ($found != 1) { fwrite(STDERR, "found $found rules named 'Lab: internet', expected 1\n"); exit(1); }
if ($changed) { $m->serializeToConfig(); \OPNsense\Core\Config::getInstance()->save(); }
echo $changed ? "changed\n" : "unchanged\n";
PHP
r=$(php /tmp/goad-internet.php "$1"); rm -f /tmp/goad-internet.php
echo "    rule 'Lab: internet': $r"
configctl filter reload >/dev/null
# Connections the lab opened before stay open in the state table: end them.
[ "$1" = 1 ] || pfctl -k "$2" >/dev/null 2>&1 || true
FW
[ "$want" = yes ] || say "Install steps (templates, lab) need it: run './install.sh internet yes' before them"
