#!/usr/bin/env python3
"""Stops unless Local.xcconfig signs with the user's own free Personal Team (macOS only).

Building can register the phone with the configured team, so it has to be the right one.
Never prints team IDs. If the user buys their own membership, extend this check to
that team; do not remove it.
"""
import plistlib
import re
import subprocess
import sys

config = open(sys.argv[1]).read()
found = re.findall(r"^\s*DEVELOPMENT_TEAM\s*=\s*(\w+)", config, re.M)
if not found:
    sys.exit("DEVELOPMENT_TEAM is not set in Local.xcconfig.")

exported = subprocess.run(["defaults", "export", "com.apple.dt.Xcode", "-"],
                          capture_output=True, check=True).stdout
accounts = plistlib.loads(exported).get("IDEProvisioningTeamByIdentifier", {})
teams = [team for account in accounts.values() for team in account
         if team.get("teamID") == found[-1]]
if not teams:
    sys.exit("Xcode does not know the team in Local.xcconfig. "
             "Sign in under Xcode > Settings > Accounts.")
if not all(team.get("isFreeProvisioningTeam") for team in teams):
    sys.exit(f"Refusing to sign with \"{teams[0].get('teamName')}\": "
             "Evict may only use your own Personal Team. Nothing was built or installed.")
print(f"Signing as {teams[0].get('teamName')}")
