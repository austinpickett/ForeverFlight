# ForeverFlight

One flight addon for **World of Warcraft: Forever** (`_forever_` client), consolidating three features:

- **Flight timer** — there is no API for flight durations, so the addon *learns*
  them. First flight on a route counts up; every flight after counts down with
  your estimated arrival time.
- **Flight stats (bingo)** — records every landing: milestones, first visits,
  personal records, total time airborne, favorite hubs, and the occasional
  landing quip.
- **Network mapper** — every taxi map you open reveals that master's direct
  connections; every flight adds a measured time. `/ffly plan` routes across
  the network you've personally discovered.

## Install

1. Copy the `ForeverFlight` folder into:
   `<WoW install>/_forever_/Interface/AddOns/`
   (you should end up with `.../AddOns/ForeverFlight/ForeverFlight.toc`)
2. Remove the old `ForeverFlightTimer` folder if it is still installed
   (this addon replaces it and imports your settings automatically).
3. Restart the game and make sure **ForeverFlight** is checked in the
   AddOns list on the character selection screen.

## Commands (`/ffly`, legacy alias `/fft`)

| Command | What it does |
|---|---|
| `/ffly stats` | Flight records, milestones, network summary |
| `/ffly masters` | Discovered flight masters and their connections |
| `/ffly plan A B` | Best known route between two masters, with estimate |
| `/ffly routes` | Every learned route and its time |
| `/ffly export` | Print learned routes (`FFLY\|from\|to\|seconds`) for sharing |
| `/ffly test <sec>` | Preview the timer without flying |
| `/ffly status` | Debug info |
| `/ffly unlock` / `lock` | Allow / forbid dragging the timer |
| `/ffly scale 1.2` | Resize the timer (0.5 - 3) |
| `/ffly reset` | Move the timer back to the default spot |
| `/ffly sound` | Landing ding on/off |
| `/ffly clear` | Forget routes, network and stats |

## How detection works on this client

- `PLAYER_CONTROL_LOST/GAINED` never fire for taxi flights here, so takeoff
  and landing are detected by polling `UnitOnTaxi("player")` after the
  taxi-map click (same pattern ForeverDungeonJournal uses).
- If you log in or `/reload` mid-flight, the destination is unrecoverable, so
  the timer counts up only.
- Routes are keyed `origin => destination`; the origin is derived from the
  taxi map and only needs to be consistent, not canonical.

## Data

Everything lives in `WTF/Account/<account>/SavedVariables/ForeverFlight.lua`,
written at logout/reload. It is human-readable, portable, and safe to back up.
Settings and routes from the old *Forever Flight Timer* addon are imported
automatically on first login.

## License

[MIT](LICENSE) — do what you like, credit appreciated. Bug reports and
feature ideas welcome on the issue tracker.
