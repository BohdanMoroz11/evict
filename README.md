# Evict

An iPhone alarm that does not stop until you are outside.

Evict is a personal commitment device. You set tomorrow's wake time and "out by" deadline the evening before. In the morning it wakes you, counts you down, and then escalates until the phone can tell you have left the building. The aim is to make staying in cost more than going out.

**Status:** first version, being tried out by its one user. See [docs/status.md](docs/status.md).

## How it works

- **Plan the evening before.** Wake time and deadline lock at a decision time you choose, midnight at the latest. Skipping a day is free if done the day before.
- **Layers of pressure.** Alarm sound that re-fires, nagging notifications, and later app blocking. Layers rotate and vary so they don't wear off.
- **Leaving is the only off switch.** Everything is scheduled with iOS in advance, so killing the app doesn't stop it. Detection combines height drop, GPS, Wi-Fi and steps.
- **An emergency exit exists**, and it is slow and annoying on purpose.

## Docs

- [Concept](docs/concept.md): the problem, the morning flow, the layers
- [Architecture](docs/architecture.md): stack, structure, what iOS allows
- [Decisions](docs/decisions.md): what was decided and why
- [Status](docs/status.md): where the work is and what comes next

This is a personal project built for one user. It is not on the App Store.
