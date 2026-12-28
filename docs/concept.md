# Concept

## The problem

The user wakes up, sometimes showers or does chores, and then drifts back to bed and stays there: scrolling, watching something, listening to music, or lying in silence. Once they are outside, this never happens. So the app has one job: get them out of the building.

## Principle

iOS does not let any app be inescapable. The phone can be powered off and the app deleted. The goal is friction: at every moment, going outside should be the easier option than staying or cheating.

A second principle shapes all the rules: **decisions made the day before are free, decisions made in the morning are expensive.** The evening self plans; the morning self is not trusted.

## The morning flow (MVP)

1. **Plan, the day before.** Set tomorrow's wake time and "out by" deadline, or mark tomorrow as skipped. The plan locks at the decision time, which is midnight unless the user moved it earlier. Reminders 3 hours and 30 minutes before it name the plan for tomorrow. If nothing is changed, the previous plan carries over (see open questions).
2. **Wake.** An alarm at wake time. Once the user has chosen a code (any QR code or barcode away from the bed), it comes back every minute, later every two, until that code is scanned. Evict is the user's alarm clock as well as the eviction tool.
3. **Guide phase**, from wake to deadline. The app shows the time left and nudges at milestones. Pressure rises as the deadline gets close. This phase is meant to guide the morning, not punish it.
4. **Terror phase**, from the deadline until the user is outside. The alarm re-fires on a shrinking interval, notifications nag, and sounds and copy rotate.
5. **Exit.** When the phone detects the user is outside, everything pending is cancelled and the morning is logged as a success. Any real exit counts; there is no minimum time outside.
6. **Emergency exit.** Available at any point; see below.

Mornings only for now. On-demand sessions later in the day are out of scope.

## Layers

A layer is one kind of pressure. Layers are independent modules; a director decides which fire, when, and how hard.

| Layer | MVP | Notes |
|---|---|---|
| Wake alarm | yes | AlarmKit |
| Countdown and nudges | yes | Notifications, possibly a Live Activity |
| Re-firing terror alarm | yes | AlarmKit; stopping one alarm only buys time until the next |
| Nagging notifications | yes | Rotating copy. A Focus mutes them unless the user allows the app in it |
| App blocking | no | Needs a paid Apple account; first addition if the user gets one |

Sound limit: annoying, not neighbour-disturbing. Phone speaker only. Unpleasantness comes from the character of the sound and its persistence, not from volume.

Layers map to the forms of rot. Sound attacks lying in music or silence. App blocking would attack scrolling and watching. Rotting on a laptop or TV is not covered.

## Detecting "outside"

"Outside" means: down from the flat and on the street. It must work within about a minute's walk of the building (the nearest bus stop is that close), so a plain distance threshold is not enough.

Detection combines evidence:

- **Height drop.** The barometer measures the descent from the flat to ground level. It works the same for the elevator and the stairs.
- **Evidence of being past the lobby**, one of: confident GPS fixes some tens of metres from home that hold for a while after the way down has ended, or a number of steps walked after the descent while off Wi-Fi. Wi-Fi alone proves nothing (it drops inside elevators), and neither do steps alone (they happen in the lobby).
- **Far away.** A few confident GPS fixes well away from home counts by itself, in case the barometer fails.
- **Manual "check now".** A button that takes a fresh reading, for when automatic detection lags.

Thresholds come from a calibration walk recorded once on the real route, not from guesses. Each signal is a pluggable verifier so the mix can change after real-world testing.

Assumption: the user always carries the phone when leaving.

## Emergency exit

Life is unpredictable and the app can be buggy, so there must be a way to turn everything off. It has to cost enough that it is not used casually:

- It takes time and effort (for example a wait plus a typing task; the exact design is open).
- It is logged, with a reason.
- It must not depend on outside-detection working.

The last resort is deleting the app, which is always possible.

## Novelty

Anything repeated stops working. Novelty belongs to the director, not to individual layers: it rotates sounds and copy, varies order and timing by day, and can introduce new layers over time. The history log records how long each morning took and which layer was active at exit, so worn-out layers show up in the data.

## Out of scope for MVP

- App blocking (paid account)
- Sessions outside the morning
- Other users, App Store distribution, any backend
- Minimum time outside, or proof of activity once outside

## Open product questions

- **Plan carry-over.** If the user doesn't touch the plan in the evening, does yesterday's plan repeat (current assumption, so forgetting is not a loophole) or is there no session?
- **Emergency exit design.** What the friction consists of.
- **Tone of the nagging.** Guilt, humour, insult; which language.
