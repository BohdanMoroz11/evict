# Architecture

`EvictCore`, the `Evict` app, the probe app and CI exist.

## Stack

- Swift and SwiftUI, native iOS. No cross-platform layer: everything valuable is in Apple system frameworks.
- No backend. Local storage only.
- Xcode project generated from `project.yml` with XcodeGen, so targets and settings are edited as text.
- Deployment target iOS 26.1: AlarmKit arrived in 26.0, and its current alert API in 26.1. The user's device runs iOS 27.

## The constraint that shapes everything

iOS does not let an app run freely in the background. So Evict works as a **dead-man's switch**: when a morning is armed, the app registers the whole escalation with the system ahead of time (alarms, notifications). Those fire whether or not the app is running. Detecting an exit is the only thing that cancels them.

During a session the app also tries to stay alive in the background through a location session, so it can read sensors and react live. That is an improvement on top of the pre-scheduled plan, never a requirement for it.

## Modules

```
EvictCore/        Swift package, no Apple-only imports, tested on Linux (built)
  Plan            wake time, deadline, lock, skip and carry-over rules
  Session         one morning; phase is computed from the clock: armed > guiding > terror > ended | lapsed
  Director        turns a session into a timeline of layer actions; owns novelty
  Content         lines and sounds, and the deck that rotates them
  Layer           protocol each pressure layer implements; Escalation arms them all
  ExitDetector    combines sensor samples into "outside: yes/no"
  Calibration     thresholds from a recorded walk; log format
  History         log models
  Ledger          all remembered state; decides which morning is armed; rehearsal
  BailOut         emergency exit rules
  evict-replay    command-line tool that replays a recorded walk

Probe/            throwaway app that tests platform behaviour (built, see probe.md)

Shared/           SensorFeed (barometer, GPS, steps, Wi-Fi) and log files, used by both apps

Evict/            iOS app target (built)
  Engine          keeps iOS in step with the ledger; runs the sensors during a morning
  Layers          AlarmKit and notification implementations of Layer, alarm button intents
  Store           saved state in one JSON file; install expiry date
  RootView        evening, morning and emergency exit screens

(later)           widget extension for Live Activity; Screen Time extensions
```

The director is deterministic: the same morning always yields the same timeline. So whenever the app is awake it can recompute and top up what is registered with iOS, without storing the timeline or duplicating alarms.

The split has two purposes: the logic can be tested without a phone, and it can be built on the Linux devbox.

## What iOS allows

Verified against Apple docs (2026-12-19 and 2026-12-23):

- **AlarmKit** needs only the `NSAlarmKitUsageDescription` Info.plist key and user authorization. No entitlement is documented.
- AlarmKit alarms override silent mode and Focus.
- An alarm's alert always has a stop control supplied by the system, and an optional secondary button, which either repeats the alarm after a delay or opens the app. The app can attach App Intents to both.
- There is a cap on scheduled alarms (`AlarmError.maximumLimitReached`); its size is not documented. The director works within a budget, `DirectorConfig.alarmLimit`.
- AlarmKit supports custom sounds, one-off and weekly schedules, and countdown timers. A widget extension is expected only if the app uses the countdown presentation.
- **Free accounts** get only: App Groups, Background Modes, Data Protection, HealthKit, HomeKit, Inter-App Audio, Keychain Sharing, Maps, Wireless Accessory Configuration ([table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)). So no Family Controls (app blocking), no Time Sensitive Notifications, no Push, no Wi-Fi name access.

Verified on the user's phone (iPhone 14, iOS 27.3.1, 2026-12-26). Not yet confirmed on a free Personal Team build (D26):

- AlarmKit can be authorized, and alarms ring. Both alarm buttons run the app's code.
- 300 alarms can be scheduled at once without an error.
- A chain of 8 alarms a minute apart all rang after the app was force-quit. Pressing Stop on the first one relaunched the killed app in the background and ran its code.
- A custom alarm sound is named with its extension (`siren.wav`). Without it iOS plays the default sound.
- Under a Focus, ordinary notifications go silently to Notification Centre. Not yet tried with the app allowed in that Focus.
- On two real mornings the app stayed alive in the background from the wake alarm to the exit (37 and 56 minutes), with no gap over a minute. The barometer kept reporting.
- GPS inside the building can be about 50 m off while claiming about 20 m accuracy, for a few fixes in a row.

Every AlarmKit alarm has a Stop button that an app cannot remove. So "scan to stop" is a chain of alarms that ends with the scan (D27).

Unverified, to settle with the probe build (`probe.md`):

- What happens when an alarm is left ringing: whether the sound loops, and whether the next one takes over. In the chain test every alarm was stopped within seconds.
- Whether alarms still fire after the 7-day install expires.
- How visible ordinary notifications are under a Focus once the app is allowed in it.
- What the sensors report on the street. Both recordings stop inside the building; the app now keeps recording for 5 minutes after an exit.
- Whether scan alarms a minute apart work while the camera is open.

## Development workflow

- **Devbox (Linux):** editing, `EvictCore` build and tests, replaying recorded walks. Swift lives in `~/.local/share/swift/<version>`; `scripts/swift` finds it.
- **GitHub Actions:** core tests on Linux, and compiling the app with Xcode 27 on a macOS runner, on every PR. When GitHub has no free Mac the job fails after 15 minutes without running; rerun it. This checks app code without the Mac.
- **Mac over SSH:** generating the project, compiling the app, installing on the phone.
- **Phone:** all real behaviour. Alarms, sensors and background execution cannot be trusted in the simulator.
- **Weekly re-install:** free-account installs expire after 7 days. A script on the Mac re-signs and re-installs; the app warns before expiry.

`scripts/install-app` only signs with the user's own Personal Team (`scripts/check-team.py`, D26).

Signing details (team ID, bundle ID) go in a git-ignored `Local.xcconfig`; copy `Config/Local.example.xcconfig`. Home location and calibration data live only on the device.
