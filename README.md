# ForeverFlight

One flight addon for **World of Warcraft: Forever** (`_forever_` client), consolidating three features:

- **Flight timer** — there is no API for flight durations, so the addon *learns*
  them. First flight on a route counts up; every flight after counts down with
  your estimated arrival time.
- **Flight stats (bingo)** — records every landing: milestones, first visits,
  personal records, total time airborne, favorite hubs, and the occasional
  landing quip.
- **Route planner** - every taxi map you open teaches the addon which flight
  masters connect. Pick two and it shows the fastest trip it knows.

Click the minimap button to open the 4-tab window: **Planner** (with leg-by-leg times and Swap), **Flight Log** (summary cards, personal record, top destinations and launch points), **Routes** (searchable, sortable, click any route to plan it), and **Settings** (timer preview, lock, sound, size, minimap button, reset, clear data). Right-click the timer, or the minimap button, for quick timer settings.

## Install

1. Copy the `ForeverFlight` folder into:
   `<WoW install>/_forever_/Interface/AddOns/`
   (you should end up with `.../AddOns/ForeverFlight/ForeverFlight.toc`)
2. Restart the game and make sure **ForeverFlight** is checked in the
   AddOns list on the character selection screen.

## Commands (`/ffly`, alias `/fft`)

Everything here except `export`, `status` and `minimap` is also in the UI.

| Command | What it does |
|---|---|
| `/ffly plan` | Open the route planner |
| `/ffly plan A => B` | Print the fastest known route in chat |
| `/ffly stats` | Flight records and milestones |
| `/ffly masters` | Flight masters and their direct connections |
| `/ffly routes` | Every timed route |
| `/ffly export` | Print timed routes as `FFLY\|from\|to\|seconds` |
| `/ffly test <sec>` | Preview the timer without flying |
| `/ffly lock` / `unlock` | Forbid / allow dragging the timer |
| `/ffly scale 1.2` | Resize the timer (0.5 - 3) |
| `/ffly reset` | Default timer position and size |
| `/ffly sound` | Landing sound on/off |
| `/ffly minimap` | Show/hide the minimap button |
| `/ffly status` | Debug info |
| `/ffly clear` | Forget routes, network and stats (asks first) |

## How detection works on this client

- `PLAYER_CONTROL_LOST/GAINED` never fire for taxi flights here, so takeoff
  and landing are detected by polling `UnitOnTaxi("player")` after the
  taxi-map click (same pattern ForeverDungeonJournal uses).
- If you log in or `/reload` mid-flight, the destination is unrecoverable, so
  the timer counts up only.
- Routes are keyed `origin => destination` by flight master name. The origin is
  the taxi map node marked `CURRENT`.
- Connections come from the hops the taxi map reports for each reachable node
  (`GetNumRoutes` / `TaxiGetNodeSlot`).
- Flights ended early are not saved, since the time would be too short.

## Code layout

| File | Role |
|---|---|
| `ForeverFlight.lua` | Shared helpers, saved data, events, slash commands |
| `Flight.lua` | Takeoff/landing detection and timing |
| `Timer.lua` | On-screen timer |
| `Stats.lua` | Flight log |
| `Mapper.lua` | Connection learning and pathfinding |
| `Planner.lua` | Route planner window |
| `Minimap.lua` | Minimap button and menu |
| `Libs/` | LibStub, CallbackHandler, LibDataBroker, LibDBIcon (each under its own license) |

## Data

Everything lives in `WTF/Account/<account>/SavedVariables/ForeverFlight.lua`,
written at logout/reload. It is human-readable, portable, and safe to back up.

## License

[MIT](LICENSE) — do what you like, credit appreciated. Bug reports and
feature ideas welcome on the issue tracker.
