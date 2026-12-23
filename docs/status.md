# Status

Last updated: 2026-12-23

## Where things are

- Core logic (`EvictCore`) is written and tested on the devbox.
- The probe app is written. It has never run on a phone.
- CI runs the core tests and compiles the probe app on every PR.
- **Next step:** SSH to the Mac, then install the probe on the phone and have the user follow [probe.md](probe.md). Record the answers in `architecture.md` before building the app.

Set up on the devbox: Swift 6.4.4 in `~/.local/share/swift/6.4.4` (signature verified). Not set up: SSH to the Mac, signing, installing on the phone.

## Build plan

### Phase 0: setup

- [x] Swift toolchain on the devbox
- [x] Project skeleton, build scripts, CI
- [ ] SSH from devbox to the Mac (see requirements below)
- [ ] On the Mac: Xcode 27 signed in with the user's Apple account; XcodeGen via Homebrew
- [x] Install script (`scripts/install-app`, written on Linux, never run)
- [ ] `Local.xcconfig` with the team ID
- [ ] The app installs and launches on the phone

### Phase 1: probe build (throwaway)

- [x] Probe app and log replay tool
- [ ] The user runs the tests in `probe.md`
- [ ] Answers recorded, design adjusted

### Phase 2: core framework

- [x] Plan and lock rules, session, director, layer interface, exit detection, history
- [ ] Emergency exit rules (waiting for the product decision)
- [ ] Detector thresholds and alarm budget from probe results

### Phase 3: MVP app

- Plan screen (wake time, deadline, skip tomorrow, midnight lock)
- Wake alarm
- Guide phase: countdown and nudges
- Terror phase: re-firing alarm and nagging notifications with rotating content
- Exit detection with calibration walk and "check now"
- Emergency exit
- History log
- Expiry warning and weekly re-install script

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
