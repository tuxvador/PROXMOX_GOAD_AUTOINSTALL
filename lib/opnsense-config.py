#!/usr/bin/env python3
"""Print an OPNsense config.xml for the lab. All values come from the environment (see lib/opnsense.sh)."""
import base64
import os
import subprocess
import uuid
from xml.sax.saxutils import escape

env = os.environ
E = {k: escape(v) for k, v in env.items()}
lab, attack, mgmt, vpn = (env[k] + ".0/24" for k in ("LAB_NET", "ATTACK_NET", "MGMT_NET", "VPN_NET"))
PRIVATE = ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10", "169.254.0.0/16")

password = subprocess.run(["openssl", "passwd", "-6", "-stdin"], input=env["FW_PASSWORD"],
                          text=True, capture_output=True, check=True).stdout.strip()
ssh_key = base64.b64encode(env["SSH_PUBKEY"].strip().encode()).decode()

rules = []


def rule(iface, action, src, dst, descr, proto="any", port="", enabled=True):
    n = len(rules) + 1
    rules.append(f"""<rule uuid="{uuid.uuid4()}"><enabled>{int(enabled)}</enabled><statetype>keep</statetype><sequence>{n}</sequence>
<action>{action}</action><quick>1</quick><interfacenot>0</interfacenot><interface>{iface}</interface><direction>in</direction>
<ipprotocol>inet</ipprotocol><protocol>{proto}</protocol><source_net>{src}</source_net><source_not>0</source_not><source_port/>
<destination_net>{dst}</destination_net><destination_not>0</destination_not><destination_port>{port}</destination_port>
<disablereplyto>0</disablereplyto><log>0</log><description>{escape(descr)}</description></rule>""")


rule("wan", "pass", "any", "wanip", "VPN from the home network", "UDP", env["VPN_PORT"])
rule("lan", "pass", "lan", "any", "Management to anywhere")
for net, name in ((lab, "lab"), (attack, "attack")):
    rule("wireguard", "pass", vpn, net, f"VPN to the {name} network")
rule("wireguard", "pass", vpn, mgmt, "VPN to management (OPNsense, container)")
for iface, name, internet in (("opt1", "Lab", env["LAB_INTERNET"] == "yes"), ("opt2", "Attack", True)):
    gw = f"{iface}ip"
    rule(iface, "pass", iface, gw, f"{name}: DNS", "TCP/UDP", "53")
    rule(iface, "pass", iface, gw, f"{name}: ping the gateway", "ICMP")
    rule(iface, "pass", iface, attack if iface == "opt1" else lab, f"{name}: to the other lab network")
    rule(iface, "pass", iface, vpn, f"{name}: to VPN clients")
    rule(iface, "block", iface, "(self)", f"{name}: nothing else on OPNsense")
    for net in PRIVATE:
        rule(iface, "block", iface, net, f"{name}: no other private network")
    # Always written; off unless LAB_INTERNET and LAB_INTERNET_INSTALLED are yes (lib/opnsense.sh passes the result).
    # The install steps and ./install.sh internet switch it later.
    rule(iface, "pass", iface, "any", f"{name}: internet", enabled=internet)


def interface(key, dev, ip, bits, descr, extra=""):
    return (f"<{key}><enable>1</enable><if>{dev}</if><descr>{descr}</descr><ipaddr>{ip}</ipaddr>"
            f"<subnet>{bits}</subnet>{extra}</{key}>")


def vlan(tag, descr):
    return (f'<vlan uuid="{uuid.uuid4()}"><if>vtnet2</if><tag>{tag}</tag><pcp>0</pcp><proto/>'
            f"<descr>{descr}</descr><vlanif>vlan0.{tag}</vlanif></vlan>")


def dhcp(iface, net):
    return (f'<dhcp_ranges uuid="{uuid.uuid4()}"><interface>{iface}</interface><start_addr>{net}.100</start_addr>'
            f"<end_addr>{net}.200</end_addr></dhcp_ranges>")


peer = uuid.uuid4()
print(f"""<?xml version="1.0"?>
<opnsense>
<theme>opnsense</theme>
<system>
<optimization>normal</optimization><hostname>goad-fw</hostname><domain>goad.internal</domain>
<dnsserver>1.1.1.1</dnsserver><dnsserver>9.9.9.9</dnsserver>
<group><name>admins</name><description>System Administrators</description><scope>system</scope><gid>1999</gid><member>0</member><priv>page-all</priv></group>
<user><name>root</name><descr>System Administrator</descr><scope>system</scope><groupname>admins</groupname>
<password>{escape(password)}</password><uid>0</uid><authorizedkeys>{ssh_key}</authorizedkeys></user>
<timezone>Etc/UTC</timezone><timeservers>0.opnsense.pool.ntp.org 1.opnsense.pool.ntp.org</timeservers>
<webgui><protocol>https</protocol></webgui>
<disablenatreflection>yes</disablenatreflection><usevirtualterminal>1</usevirtualterminal><disableconsolemenu/>
<disablechecksumoffloading>1</disablechecksumoffloading><disablesegmentationoffloading>1</disablesegmentationoffloading><disablelargereceiveoffloading>1</disablelargereceiveoffloading>
<serialspeed>115200</serialspeed><primaryconsole>video</primaryconsole><secondaryconsole>serial</secondaryconsole>
<bogons><interval>monthly</interval></bogons><pf_share_forward>1</pf_share_forward><lb_use_sticky>1</lb_use_sticky>
<ssh><group>admins</group><noauto>1</noauto><enabled>enabled</enabled><permitrootlogin>1</permitrootlogin><interfaces>lan</interfaces></ssh>
</system>
<interfaces>
{interface("wan", "vtnet0", E["WAN_FW_IP"], 30, "WAN", "<gateway>WAN_GW</gateway>")}
{interface("lan", "vtnet1", env["MGMT_NET"] + ".2", 24, "MGMT")}
{interface("opt1", "vlan0." + env["LAB_VLAN"], env["LAB_NET"] + ".1", 24, "LAB")}
{interface("opt2", "vlan0." + env["ATTACK_VLAN"], env["ATTACK_NET"] + ".1", 24, "ATTACK")}
</interfaces>
<vlans version="1.0.0">{vlan(env["LAB_VLAN"], "GOAD servers")}{vlan(env["ATTACK_VLAN"], "Attack machines")}</vlans>
<dnsmasq><enable>1</enable><port>53053</port><interface>opt1,opt2</interface>
{dhcp("opt1", env["LAB_NET"])}{dhcp("opt2", env["ATTACK_NET"])}</dnsmasq>
<unbound><enable>1</enable></unbound>
<nat><outbound><mode>automatic</mode></outbound></nat>
<filter/>
<rrd><enable/></rrd>
<ntpd><prefer>0.opnsense.pool.ntp.org</prefer></ntpd>
<OPNsense>
<Gateways><gateway_item uuid="{uuid.uuid4()}"><disabled>0</disabled><name>WAN_GW</name><descr>Proxmox host</descr><interface>wan</interface>
<ipprotocol>inet</ipprotocol><gateway>{E["WAN_HOST_IP"]}</gateway><defaultgw>1</defaultgw><monitor_disable>1</monitor_disable><priority>255</priority><weight>1</weight></gateway_item></Gateways>
<wireguard>
<general><enabled>1</enabled></general>
<server><servers><server uuid="{uuid.uuid4()}"><enabled>1</enabled><name>goad</name><instance>0</instance><pubkey>{E["FW_WG_PUB"]}</pubkey><privkey>{E["FW_WG_KEY"]}</privkey>
<port>{E["VPN_PORT"]}</port><tunneladdress>{E["VPN_NET"]}.1/24</tunneladdress><disableroutes>0</disableroutes><peers>{peer}</peers></server></servers></server>
<client><clients><client uuid="{peer}"><enabled>1</enabled><name>attacker</name><pubkey>{E["VPN_WG_PUB"]}</pubkey><tunneladdress>{E["VPN_NET"]}.2/32</tunneladdress></client></clients></client>
</wireguard>
<Firewall><Filter><rules>
{chr(10).join(rules)}
</rules></Filter></Firewall>
</OPNsense>
</opnsense>""")
