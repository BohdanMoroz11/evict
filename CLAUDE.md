# Evict

iPhone app that forces its one user out of the flat in the morning: wake alarm, countdown, then escalating pressure that only stops when the phone detects they are outside.

Read these before working, in this order:

1. `docs/status.md`: current state, next step, setup that exists. Start here.
2. `docs/concept.md`: what the product does and why.
3. `docs/architecture.md`: stack, module layout, iOS constraints.
4. `docs/decisions.md`: decision log. Don't reopen a decision without a new reason.

## How the user works

- Single user, personal app. They engage with product behaviour (layers, friction, novelty), not with technical choices.
- Make technical decisions yourself. Tell them the major ones briefly in plain language; don't ask for approval on them. Do ask about product behaviour.
- They run agents on a Linux devbox and own a Mac (reached over SSH) for building and installing. Anything that needs the physical phone is tested by them.

## Hard constraints

- **Free Apple account.** No paid Developer Program. Installs expire after 7 days; Family Controls (app blocking) and Time Sensitive Notifications are unavailable. Don't design MVP features that need paid capabilities.
- **Device:** iPhone 14, iOS 27. Minimum deployment target iOS 26.1 (AlarmKit).
- **Public repo.** Never commit home coordinates, addresses, floor numbers, Apple team IDs, bundle ID prefixes tied to the user, or secrets. Location config lives on the device only; signing config lives in a git-ignored `Local.xcconfig`.
- **No backend, no accounts, no analytics.** Everything stays on the phone.

## Working rules

- Keep `docs/status.md` current in the same change as the work. A new session must be able to continue from it alone.
- Add a dated entry to `docs/decisions.md` for any decision a future agent might otherwise undo.
- Pure logic goes in the `EvictCore` Swift package (no Apple-only imports) with tests that run on Linux. iOS glue goes in the app target.
- Verify Apple API behaviour against current docs before relying on it. Apple doc pages are JS-rendered; the JSON form works: `https://developer.apple.com/tutorials/data/documentation/<framework>/<symbol>.json`.
- Mark platform claims in docs as verified (docs or device) or unverified.
- Work in branches and open PRs; don't push to `main` unless the user asks.

## Commands

- `scripts/swift test`: run the `EvictCore` tests (devbox or Mac).
- `scripts/swift run evict-replay <file.evictlog>`: replay a recorded walk through the exit detector.
- `scripts/build-app [target]`: generate the Xcode project and compile without signing (macOS only). CI does not compile the app, so run it on the Mac over SSH for `Evict` and `EvictProbe` before opening or updating a PR that touches app code.
- `scripts/install-app [target]`: build, sign and install on the paired iPhone (Mac only, needs `Local.xcconfig`; the user runs it, see `docs/status.md`). Default target `Evict`; the test app is `EvictProbe`.
- `scripts/make-sounds.py`, `scripts/make-probe-sound.py`: regenerate the alarm sounds.

The Xcode project is generated from `project.yml` and git-ignored. Edit `project.yml`, never the project.
