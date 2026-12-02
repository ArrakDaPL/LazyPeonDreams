# Lazy Peon Dreams

## Core loop

Lazy Peon Dreams is an idle game inside WoW Forever. In his dream, a peon runs, practices on a training dummy, hammers on an anvil, and sleeps. Ordinary WoW activity earns XP for those four tracks. Track levels determine how fast each track's own multiplier grows. Power is the product of the four current multipliers. Reaching Power thresholds unlocks one-time dream victories against bosses from WoW history.

The track structure and multiplicative Power are design decisions. The numeric values below are first-playtest defaults and should live in one tunable configuration.

## Activity and XP

| Dream track | Qualifying WoW activity | XP per qualifying second | Assumed seconds per mixed hour | Expected XP |
|---|---|---:|---:|---:|
| Run | Player-controlled movement, including mounted travel and moving jumps | 0.10 | 900 | 90 |
| Combat | Time in combat while the player is free of WoW’s AFK flag | 0.15 | 600 | 90 |
| Working | Active profession casts and channels, including fishing | 1.00 | 90 | 90 |
| Resting | Time resting with Zs or riding a flight path | 0.30 | 300 | 90 |

The sample hour is a balancing assumption, not measured player telemetry. Overlap is allowed. For example, running during combat earns both kinds of XP. Time outside the listed activities earns no XP. Flight paths earn Resting XP only. Run includes moving on foot, mounted, walking, swimming, flying under player control, and moving while jumping. Resting begins when the client reports active resting or taxi travel and shows an immediate on-screen notice.

Working counts actual active cast or channel duration, including the elapsed portion of an interruption. Fishing earns XP for the time its channel is active at the same rate as other professions. Credit each cast once, including each cast within a batch. Casting ordinary spells, having a profession window open, instant actions without measurable cast time, and waiting between casts grant no Working XP. Use the client’s trade-skill flag, learned recipe data, or a conservative list of verified profession spell IDs.

Run credits elapsed time between position samples only when the character changes position. If the client withholds position data, Run waits for readable samples to resume.
Run discounts repeated short back-and-forth movement. A position stops awarding XP after two separate visits nearby in the preceding eight seconds. A visit must move outside a wider radius before another return can count.

Combat earns XP from time in combat and pauses when WoW flags the player AFK. Total combat time includes periods flagged AFK. The AFK check applies to Combat XP.

## Leveling

Each track starts at level 0, with 0 XP toward the next level and a multiplier of 1.00. For current whole-number level L:

    xpEarned = qualifyingSeconds * trackXpPerSecond
    xpToNext(0) = 1
    xpToNext(L) = 10 * 1.18^L for L >= 1

Retain fractional XP internally. On level-up, subtract the completed level's cost and carry excess XP forward. Process all crossed levels if one update awards enough XP. The first three costs are 1, 11.8, and 13.924 XP. At the listed rates, the first level takes 10 seconds of Run, about 6.7 seconds of combat, 1 second of profession activity, or about 3.3 seconds of Resting. Exactly 90 XP gives level 6 with about 4.58 XP toward level 7.

## Multipliers and Power

Each track grows at its own rate whenever the character is logged in, including when the addon window is closed and while the player does other activities. No offline catch-up in this prototype.

    trackGrowthPerSecond(L) = 0.0001 * L
    trackMultiplier += trackGrowthPerSecond(L) * elapsedSeconds
    power = runMultiplier * combatMultiplier * anvilMultiplier * sleepMultiplier

Growth is additive within a track over time and multiplicative across tracks when computing Power. Level 0 grows at zero. Level 5 adds 0.03 to its multiplier per minute. If all tracks are level 5 and start a 10-minute interval at 1.00, each ends at 1.30 and Power becomes 2.8561. Power starts at 1 and is calculated from the four multipliers. There is no separate Power balance or Power-per-second stat.

Use actual elapsed time and update about four times a second. Credit elapsed multiplier growth using the levels at the start of each update, then process that interval's XP and apply new rates from the next update. For time-based activity, use available transitions and periodic sampling to estimate elapsed qualifying time without counting time before login or counting the same seconds twice. Display rounding must never alter stored values or milestone comparisons.

## Dream victories

| Power threshold | Prototype victory |
|---:|---|
| 2 | Hogger |
| 5 | VanCleef |
| 15 | Ragnaros |
| 50 | Onyxia |
| 200 | The Lich King |

Each crossing records a victory and announces it once in chat. Process every newly reached milestone in threshold order if several are reached in one update. Victories are automatic and never spend Power. Use stable milestone IDs and store cleared IDs so a reload does not replay announcements. Show the last victory and next threshold in the panel. After the last milestone, show that all current dreams are cleared and let the tracks continue growing. Boss choices, ordering, and thresholds are provisional.

## Prototype UI and storage

Use a plain in-game frame, accessible through /lpd, with text and stock status bars. Show Power and milestone status on every tab. Give Run, Combat, Working, and Resting individual tabs with level, current XP and cost, multiplier, growth rate, and activity time. Track qualifying mounted and unmounted movement, total combat time, profession casts and channels, and rest and taxi time. Show enough precision to make low-level growth visible.

Store progression per character using WoW SavedVariables. Persist each track's level, XP toward the next level, multiplier, activity time, activity breakdowns, and cleared milestone IDs. Activity timers start at zero on older saves. Recompute Power and growth rates from saved state. Initialize missing fields safely and preserve existing progress across reloads and logouts. Start an elapsed-time baseline on login or reload. Keep game math independent of frames and API detection so it can be verified in isolation.

## Prototype checks


- A fresh character has four level-0 tracks and Power 1.00.
- At level 0, 10 qualifying seconds of movement or 1 qualifying second of crafting earns exactly one level for its respective track, subject to sampling tolerance.
- Awarding 25 XP from level 0 gives level 2 with 12.2 XP remaining toward level 3.
- Track levels affect growth even outside their qualifying activities and with the UI closed.
- Multipliers of 2.00, 1.50, 1.10, and 1.00 yield Power 3.30.
- Skipping across several milestones records each once. A reload preserves progress and produces no offline gains.
- Check movement (including mounted travel and jumping), combat, resting and taxi transitions, crafting, gathering, fishing, and cast interruption in WoW Forever. Report any checks that require a live client or remain unverified.
