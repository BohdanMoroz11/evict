#!/usr/bin/env python3
"""Prints the UDID of the one iPhone paired with this Mac. Reads devicectl's JSON file."""
import json
import sys

devices = json.load(open(sys.argv[1]))["result"]["devices"]
hardware = [d.get("hardwareProperties", {}) for d in devices]
# Simulators are listed too.
phones = [h["udid"] for h in hardware
          if h.get("deviceType") == "iPhone" and h.get("reality") == "physical"]
if len(phones) != 1:
    sys.exit(f"Expected one paired iPhone, found {len(phones)}. "
             "Plug it in and unlock it, or set EVICT_DEVICE to its UDID.")
print(phones[0])
