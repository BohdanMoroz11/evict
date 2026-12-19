# Status

Last updated: 2026-12-19

## Where things are

- Concept agreed with the user. Docs written. No code.
- Waiting for the user's go-ahead to start building.
- Nothing is set up yet: no Swift toolchain on the devbox, no SSH to the Mac, no Xcode project.

## Build plan

### Phase 0: setup

- Install a Swift toolchain on the devbox.
- SSH from devbox to the Mac (see requirements below).
- On the Mac: Xcode that supports iOS 27, signed in with the user's Apple account; XcodeGen via Homebrew.
- Skeleton: `project.yml`, empty app target, `EvictCore` package, `.gitignore`d `Local.xcconfig`, a build script.
- Confirm an empty app installs and launches on the phone.

### Phase 1: probe build (throwaway)

One screen that:

- schedules a test alarm, a chain of alarms, and test notifications;
- logs barometer, GPS, pedometer and network path to a file during a background session;
- exports the log.

The user then does one walk from the flat to the street and bus stop, and tries force-quitting. This answers the unverified list in `architecture.md`. Record the answers there and adjust the design before Phase 2.

### Phase 2: core framework

`EvictCore`: plan and lock rules, session state machine, director and timeline, layer protocol, exit-evidence logic, history models. Fully tested on the devbox.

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
