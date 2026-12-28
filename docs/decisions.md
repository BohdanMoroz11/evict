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

## 2026-12-26: first version of the app

**D21. A run of precise GPS fixes proves an exit without a descent.** At least 40 m out for 20 seconds. It covers mornings when the app was opened too late to see the way down, including at the bus stop.

**D22. Emergency exit: wait 2 minutes with the app open, then type a fixed sentence and a reason.** The agent proposed 5 minutes; the user has not answered. It is 2 for now because uncalibrated detection could leave the alarm screaming on the street. Raise it once detection is trusted.

**D23. Everything is armed far ahead.** The whole morning (120 alarms) is registered when planned, and the next day's as soon as a morning ends, so no step depends on the app being opened again.

**D24. A morning that was not armed before its wake time never starts.** Opening the app late must not spring an escalation on the user.

**D25. Rehearsals run beside the real morning and are refused after midnight.** Otherwise a rehearsal would be a way to escape.

**D26 (2026-12-28). Sign only with the user's own Personal Team.** A Mac can know several teams, and building can register the phone and app with whichever one is configured. `scripts/install-app` refuses any team that is not a free Personal Team. Never take a team ID from a certificate without checking whose it is, and never use another organisation's team, also not for paid features such as app blocking. When switching teams, use a new bundle prefix so old and new installs can sit side by side.

## 2026-12-28: feedback after two mornings

**D27. The wake alarm repeats until a code is scanned (user).** Asked for as "what Alarmy has". iOS always offers Stop, so each alarm only buys a minute (two after the first 20). Any QR code or barcode works, so nothing has to be printed. The chain ends at the deadline, where the terror phase takes over. Replacing or removing the code is blocked while a morning is locked in. A lost code or broken camera is what the emergency exit is for.

**D28. The decision time is adjustable (user; changes D8).** Between 16:00 and midnight, in half-hour steps. Once it is reached, neither the plan nor the decision time can change until midnight, when the next evening's decision time applies. Midnight still decides when going out counts as an exit. From the decision time on, the emergency exit works and rehearsals are refused (D25).

**D29. An exit needs several fixes in a row (user asked for a bigger margin; changes D13, D19 and D21).** After the way down has ended: at least 40 m from home beyond the claimed error, for 20 seconds and 4 fixes; or 100 steps off Wi-Fi (was 60). Far away needs 3 fixes. Both recorded false exits no longer trigger. Not yet confirmed on the street.

**D30. The UI is overhauled later (user).** The current screens are not user-friendly, and that is accepted during the MVP. Do not polish them piecemeal.

**D31. CI does not compile the app (user).** GitHub often had no free Mac, on both `xcode-27` and `macos-26`, and failed the job after 15 minutes without running any code. The Mac compiles both targets in seconds, so that is done before a PR instead. Do not use the Mac as a self-hosted runner: the repo is public, so a stranger's pull request could run code on it.
