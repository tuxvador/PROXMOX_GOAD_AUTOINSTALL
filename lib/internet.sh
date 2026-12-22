#!/bin/bash
# Internet access of the lab servers, on the running OPNsense. Usage: internet.sh [yes|no|--install]
#   yes|no     sets LAB_INTERNET_INSTALLED (internet once installed) in goad.conf, and applies it
#   (nothing)  applies the settings: on only if LAB_INTERNET and LAB_INTERNET_INSTALLED are yes
#   --install  on for an install step if LAB_INTERNET=yes, not recorded (templates and lab, then set back)
# LAB_INTERNET=no forbids it everywhere. The attack network keeps its internet access.
. "$(dirname "$0")/common.sh"
case "${1:-}" in
"")        want=$(lab_internet);;
--install) want=$LAB_INTERNET
           [ "$want" = yes ] || echo "[!] LAB_INTERNET=no: the lab has no internet during the install, GOAD's downloads will fail" >&2;;
yes|no)    want=$1
           [ "$want" = no ] || [ "$LAB_INTERNET" = yes ] || die "LAB_INTERNET=no forbids internet for the lab: change it in goad.conf first"
           # The value is changed in goad.conf, its comment kept.
           grep -q '^LAB_INTERNET_INSTALLED=' "$ROOT/goad.conf" || die "no LAB_INTERNET_INSTALLED= line in goad.conf"
           sed -i -E "s/^LAB_INTERNET_INSTALLED=[^[:space:]#]*/LAB_INTERNET_INSTALLED=$want/" "$ROOT/goad.conf"
           echo "    LAB_INTERNET_INSTALLED=$want in goad.conf";;
*)         die "usage: ./install.sh internet [yes|no]";;
esac

say "Internet for the lab servers: $want$([ "${1:-}" = --install ] && echo ', for this install step' || true)"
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
