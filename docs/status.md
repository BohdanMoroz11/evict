# Status

Last updated: 2026-12-28

## Where things are

- **Evict, first version**, was used on the mornings of 2026-12-27 and 2026-12-28. Alarms, background running (no gap over a minute), carry-over and re-arming worked.
- **Signed with the user's Personal Team** since 2026-12-28 (D26). The first install runs out on 2027-01-04.
- **Built after the user's feedback, not yet used for a real morning** (D27 to D30): scanning a code to stop the wake alarm, adjustable decision time with two evening reminders, stricter exit detection, and recording for 5 minutes after an exit. The simulator has no camera, so scanning itself is untested.
- **Terror phase probably not exercised yet:** the log of the first two mornings shows no terror alarm being stopped, and no rehearsal was run.
- **Next step:** the user installs this version, sets a code, rehearses, and uses it. Then pull the logs, check with `evict-replay` that the exit was seen on the street and how late, and tune D29.
- **Later:** a full UI overhaul, asked for by the user but not during the MVP.
- Assumed until the user says otherwise: the emergency exit design (D22), placeholder copy, carry-over (D15).

Set up on the devbox: Swift 6.4.4 in `~/.local/share/swift/6.4.4` (signature verified).

The Mac: reached over Tailscale with the devbox key `~/.ssh/evict_mac`, as the user's own macOS account (host and user are not written here because the repo is public; ask the user or look at `tailscale status`). Xcode 27.3, Homebrew and XcodeGen are installed, and the repo is cloned in `~/projects/evict`. Non-interactive SSH shells need `export PATH=/opt/homebrew/bin:$PATH`.

**After every Xcode update** the user has to finish its setup: open Xcode once, or run `sudo xcodebuild -runFirstLaunch` in Terminal. Until then compiling works, but `devicectl` stops with "Authorisation is required to install the packages". This was still pending for 27.3 on 2026-12-28; `xcodebuild -checkFirstLaunchStatus` exits 0 once it is done.

**Signing fails over SSH** (`errSecInternalComponent`): the login keychain is locked for remote sessions. Compile over SSH; signed installs have to be started by the user in Terminal on the Mac with `scripts/install-app`. Never ask for their keychain password.

**Reading logs from the phone** works over SSH while it is connected to the Mac:

```
xcrun devicectl device copy from --device <udid> --domain-type appDataContainer \
  --domain-identifier <bundle id> --source Documents --destination <folder>
```

`scripts/find-iphone.py` finds the UDID; the bundle ID is the prefix in `Local.xcconfig` plus `.app` or `.probe`. Morning logs (`morning-*.evictlog`) hold distances from home, never coordinates. Do not commit them.

**Simulator check:** launching with `EVICT_REHEARSE=1` starts a rehearsal, and `EVICT_CODE=x` sets a wake-up code, for when nobody can tap.

## Build plan

### Phase 0: setup

- [x] Swift toolchain on the devbox
- [x] Project skeleton, build scripts, CI
- [x] SSH from devbox to the Mac
- [x] On the Mac: Xcode 27, a signing certificate, XcodeGen via Homebrew
- [x] iPhone paired with the Mac, Developer Mode on
- [x] Install script (`scripts/install-app`, written on Linux, never run)
- [x] `Local.xcconfig` on the Mac (bundle prefix and Personal Team ID)
- [x] Installed with the Personal Team, old installs removed
- [x] The probe installs and launches on the phone

### Phase 1: probe build (throwaway)

- [x] Probe app and log replay tool
- [ ] The user runs the tests in `probe.md`
- [ ] Answers recorded, design adjusted

### Phase 2: core framework

- [x] Plan and lock rules, session, director, layer interface, exit detection, history
- [x] Emergency exit rules, ledger (which morning is armed), rehearsal
- [ ] Detector thresholds and alarm budget from probe results

### Phase 3: MVP app

- [x] Everything listed under "Where things are"
- [x] Works on the phone for a real morning
- [ ] Calibrated thresholds
- [ ] Copy in the agreed tone
- [ ] Weekly re-install made painless (the app warns a day before expiry; `scripts/install-app` renews)

### Phase 4: live with it

The user runs it for a week or two. Tune thresholds, sounds and timing from the history log. Then decide on the paid account and app blocking.

## What the user needs to provide

- **Mac reachable from the devbox over SSH** (Remote Login on; the devbox's public key authorised; Tailscale or LAN).
- **Xcode** installed and signed in with their Apple account (free Personal Team).
- **Homebrew** on the Mac.
- **iPhone:** Developer Mode on, paired with the Mac, and after the first install the developer profile trusted in Settings.
- **Time for the probe walk** in Phase 1.

Known risk: code signing over SSH often fails because the Mac's keychain is locked for remote sessions. If it does, compiling still works over SSH and the user installs to the phone by pressing Run in Xcode, or unlocks the keychain once per boot.

## Open questions

Product (for the user): see the end of `concept.md`.

Technical: see "Unverified" in `architecture.md`.
