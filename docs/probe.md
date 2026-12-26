# Probe build

`EvictProbe` is a throwaway app that measures what iOS really allows on the user's phone. Its results decide details of the MVP. Delete it once the answers are recorded in `architecture.md`.

## What the user does

About 20 minutes plus one walk. Tap **Allow everything** first and accept every prompt.

**The walk** (do this first, it matters most)

1. In the flat, with Wi-Fi on: **Start recording**. Lock the phone and lie or sit still for 10 minutes, as on a bad morning.
2. Tap **Leaving the flat** at the door. Go down the usual way.
3. Tap **I'm on the street** the moment you step outside.
4. Walk to the bus stop, tap **At the bus stop**, wait there 2 minutes.
5. **Stop recording**. If the way down varies (elevator or stairs), a second recording the other way is useful.

**Alarms**

1. Turn on silent mode and a Focus. Run **One alarm in 1 min** once per sound option. Does it ring, which sound plays, does it loop?
2. Run the **Chain of 8**, then force-quit the app. Stop some alarms with the button and let one ring without touching it. Do all 8 arrive?
3. **Find the alarm limit** and read the result.
4. **One alarm in 8 days**, then don't re-install until it is due. Does it ring after the install has expired?

**Notifications**

With the Focus on, run **5 notifications**. Do they show or make a sound? Then allow Evict Probe in that Focus's settings and repeat.

**Logs**

Share the files from the Logs section to the Mac.

## What the agent does with the logs

`scripts/swift run evict-replay <file>` prints gaps in each sensor, the markers, the measured height drop and when the detector would have fired. Logs hold distances from the first GPS fix, never coordinates, but keep them out of the repo anyway (`*.evictlog` is git-ignored).
