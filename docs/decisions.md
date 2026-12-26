# Decisions

Newest at the bottom. Each entry: what was decided, and why. Product decisions come from the user; technical ones from the agent unless noted.

## 2026-12-19: project kickoff

**D1. Personal app, public repo.** One user. Publishing later is possible but out of scope. The repo is public from the first commit, so no personal data or signing details are committed. No licence file for now: that keeps all rights reserved while the future of the project is open.

**D2. Native Swift and SwiftUI, no backend.** The app is mostly glue around Apple system frameworks (AlarmKit, CoreLocation, CoreMotion, later Screen Time). Cross-platform tools add cost and no value.

**D3. Dead-man's switch.** The escalation is pre-scheduled with iOS and cancelled on exit, because iOS gives no reliable background execution and the user must not be able to stop it by killing the app.

**D4. Layers behind one interface, with a director.** Layers and their order will keep changing, and novelty needs a single place that varies them.

**D5. Pure logic in `EvictCore`.** Testable without a phone and buildable on Linux, where the agent runs.

**D6. XcodeGen for the project file.** Agents cannot use the Xcode GUI, and hand-editing the project file is error-prone.

**D7. No paid Apple account for the MVP (user).** The user will consider paying once the MVP proves useful. Consequences: 7-day install expiry, no app blocking.

**D8. The plan is set the day before and locks at midnight (user).** Changing it in the morning must be hard. Skipping a day is done the day before.

**D9. Evict is also the wake-up alarm (user).** One app guides the whole morning: wake, countdown, eviction.

**D10. Mornings only for the MVP (user).**

**D11. There is always an emergency exit, with friction (user).** Life is unpredictable and the app can be buggy.

**D12. Sound is annoying, not loud (user).** Neighbours must not have cause to complain. Phone speaker only.

**D13. "Outside" is detected from combined evidence, calibrated on a real walk.** A distance threshold alone fails near the building, where the user may be standing at a bus stop a minute away. Height drop from the barometer is the primary signal and works for both elevator and stairs. Any real exit counts; no minimum time outside.

**D14. Probe build before the framework.** Several platform behaviours the design depends on are unverified (see `architecture.md`). A throwaway logging build answers them before real code is written on top.

## 2026-12-23: core and probe

**D15. An untouched evening repeats the last planned morning; a skip does not repeat.** Forgetting to plan must not be a loophole. Assumed by the agent, offered to the user, not explicitly confirmed.

**D16. The phase is computed from the clock, not stored.** The app may be dead when a phase changes.

**D17. The director is deterministic, seeded by the date.** Re-arming mid-morning reproduces the same alarms and adds later ones, which is how a long escalation fits under the iOS limits.

**D18. Alarms are the main weapon, notifications are support.** Time-sensitive notifications need a paid account, so a Focus can mute notifications. AlarmKit alarms ignore Focus.

**D19. Losing Wi-Fi or walking is not enough evidence alone.** After a descent the detector needs either a confident GPS fix or both of those together. Otherwise fetching the mail would end the session.

**D20. Location runs through `CLLocationManager` with automatic pausing off.** The newer live-updates API stops when the phone is still, and a phone lying in bed is exactly when the app must stay awake. Whether this holds is a probe question.
