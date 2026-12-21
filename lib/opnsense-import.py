#!/usr/bin/env python3
"""Answer OPNsense's first-boot configuration importer over the VM's serial console, then wait for the login prompt.
Usage: opnsense-import.py <serial socket> <device holding /conf/config.xml>"""
import socket
import sys
import time

path, device = sys.argv[1:3]
sock = socket.socket(socket.AF_UNIX)
sock.connect(path)
sock.settimeout(1)
seen = ""


def expect(text, seconds):
    """Read until text appears; return what followed it."""
    global seen
    end = time.time() + seconds
    while text not in seen:
        if time.time() > end:
            sys.exit(f"[!] console: no '{text}' after {seconds} s. Last output:\n{seen[-1500:]}")
        try:
            data = sock.recv(4096)
            if not data:
                sys.exit("[!] console closed")
            seen += data.decode("utf-8", "replace")
        except socket.timeout:
            pass
    seen = seen.split(text, 1)[1]


expect("start the configuration importer:", 180)
sock.sendall(b"\n")
print("    importer started", flush=True)
expect("leave blank to exit:", 60)
sock.sendall(device.encode() + b"\n")
expect("Starting import", 30)
print(f"    importing from {device}", flush=True)
expect("login:", 420)
print("    OPNsense is up", flush=True)
