# Architecture

Nothing here is built yet. This is the intended shape; update it as it becomes real.

## Stack

- Swift and SwiftUI, native iOS. No cross-platform layer: everything valuable is in Apple system frameworks.
- No backend. Local storage only.
- Xcode project generated from `project.yml` with XcodeGen, so targets and settings are edited as text.
- Deployment target iOS 26 (AlarmKit minimum). The user's device runs iOS 27.

## The constraint that shapes everything

iOS does not let an app run freely in the background. So Evict works as a **dead-man's switch**: when a morning is armed, the app registers the whole escalation with the system ahead of time (alarms, notifications). Those fire whether or not the app is running. Detecting an exit is the only thing that cancels them.

During a session the app also tries to stay alive in the background through a location session, so it can read sensors and react live. That is an improvement on top of the pre-scheduled plan, never a requirement for it.

## Modules

```
EvictCore/        Swift package, no Apple-only imports, tested on Linux
  Plan            wake time, deadline, lock and skip rules
  Session         state machine: planned > armed > guiding > terror > exited | bailed
  Director        turns a plan into a timeline of layer actions; owns novelty
  Layer           protocol each pressure layer implements
  ExitEvidence    combines verifier signals into "outside: yes/no"
  History         log models

Evict/            iOS app target
  UI              plan screen, session screen, emergency exit, history
  Layers          AlarmKit and notification implementations of Layer
  Sensors         barometer, GPS, pedometer, network path as verifiers
  Storage         local persistence

(later)           widget extension for Live Activity; Screen Time extensions
```

The split has two purposes: the logic can be tested without a phone, and it can be built on the Linux devbox.

## What iOS allows

Verified against Apple docs (2026-12-19):

- **AlarmKit** needs only the `NSAlarmKitUsageDescription` Info.plist key and user authorization. No entitlement is documented.
- AlarmKit alarms override silent mode and Focus.
- An alarm's alert has a stop button and an optional secondary button, which either repeats the alarm after a delay or opens the app. The app can attach App Intents to both buttons.
- AlarmKit supports custom sounds, one-off and weekly schedules, and countdown timers. A widget extension is expected only if the app uses the countdown presentation.
- **Family Controls** (app blocking) is not available to free accounts.

Unverified, to settle with the probe build:

- Whether AlarmKit works at all when signed with a free account.
- Whether there is a limit on scheduled alarms, and how a chain of re-firing alarms behaves.
- Whether the stop button can be omitted. Assume it cannot; the design does not need it to be.
- Whether alarms still fire after the app is force-quit, and after the 7-day install expires.
- Whether time-sensitive notifications are available to free accounts.
- Whether a background location session keeps the app alive for a whole morning, and whether the barometer delivers updates in that state.
- What the sensors actually report on the route from the flat to the street.

## Development workflow

- **Devbox (Linux):** editing, `EvictCore` build and tests (needs a Swift toolchain installed).
- **Mac over SSH:** generating the project, compiling the app, installing on the phone.
- **Phone:** all real behaviour. Alarms, sensors and background execution cannot be trusted in the simulator.
- **Weekly re-install:** free-account installs expire after 7 days. A script on the Mac re-signs and re-installs; the app warns before expiry.

Signing details (team ID, bundle ID) go in a git-ignored `Local.xcconfig`. Home location and calibration data live only on the device.
