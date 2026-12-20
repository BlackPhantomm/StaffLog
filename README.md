# stafflog

**Your staff team's memory, built into the server.**
Created by **BlckPhantom** · Free (MIT) · For FasterMP servers

Every community server loses the same things between shifts: who was
warned, who's being watched, what happened last night. stafflog keeps
it all in game, where your staff already are. No database, no
dependencies, no paid tiers. Drop the folder in, start it, and your
staff team stops starting every shift blind.

## What it looks like in game

Clock in, and the server keeps track:

```
On duty. /staffhelp for commands, /handover for the current picture.
```

A watched player joins, every on-duty staff member gets alerted
instantly:

```
[Watched player joined]
TroubleTom (#7) joined. Reason: repeat ramming after warning
```

Shift change? One command gives the next team the full picture:

```
Staff handover
--------------
On duty: Zach (1h 23m), Mia (42m)
Watchlist (2): TroubleTom (repeat ramming); xXGhostXx (suspected mod menu)
Recent entries:
  #14 Mia -> TroubleTom: Ramming cars at spawn, warned once
  #13 Zach: Busy night at the airport, two reports handled
Last completed shifts:
  Dre - 3h 10m, 6 notes, ended 19:30
(/staffclose to hide, F9 to copy)
```

Panels show on the left of the screen and also print to the F9
console, so a handover copies straight into Discord or Fluxer.

## Features

- **Shifts** — `/duty` clocks staff in and out. Shift length, notes
  written, and watched joins are recorded when a shift ends, even on
  disconnect. Anyone mid-shift stays on duty across resource restarts.
- **Incident log** — `/log` for general entries, `/note` to attach a
  note to a specific player. `/history` pulls a player's full record:
  notes, watch status, last seen.
- **Watchlist** — `/watch` a repeat offender with a reason. Every
  on-duty staff member is alerted the moment they join (and optionally
  when they leave). Works on offline players the server has seen.
- **Handover** — `/handover` builds the summary above from live data.
  `/handover all` pushes it to every on-duty staff member at once.
- **Admin briefing** — admins who join get a one-line summary: staff
  on duty, watchlist size.
- **Safe by design** — every staff command is admin-restricted and
  enforced server-side. Player keys stay on the server and are never
  sent to clients. Old entries prune automatically.
- **Exports** — other resources can check who's on duty or write log
  entries (anticheat flags, report systems) through `call`.

## Install

1. Copy the `stafflog` folder into your server's `resources/` folder.
2. In the server console: `refresh`, then `start stafflog`.
   It autostarts on later server starts.
3. Make sure your staff are server admins. That's it.

After editing config or scripts: `restart stafflog`. Connected
players get the new client script without rejoining.

## Commands

| Command | What it does |
| --- | --- |
| `/duty [on\|off]` | Start or end your staff shift |
| `/staff` | Who is on duty and for how long |
| `/log <text>` | General incident/shift log entry |
| `/note <player> <text>` | Incident note attached to a player |
| `/history <player>` | A player's notes, watch status, last seen |
| `/watch <player> [reason]` | Add/update watchlist entry; no reason toggles off |
| `/watchlist` | Everyone on the watchlist, with online markers |
| `/handover [all]` | Handover summary; `all` sends to all on-duty staff |
| `/shiftlog [count]` | Latest log entries (default 15, max 30) |
| `/staffhelp` | Command list in game |
| `/staffclose` | Hide the on-screen panel |

`<player>` is a player id or part of a name, online or known-offline.
Ambiguous names list the matches instead of guessing.

## Config

Edit `stafflog/config.luau`: public `/staff` list, watch-leave
alerts, shift announcements, text length, storage caps, panel
display time. Then `restart stafflog`.

## Exports for other resources

Server-side, via `call`:

```lua
call("stafflog", "is_on_duty", player_id)   --> true/false
call("stafflog", "on_duty")                 --> { "Name", ... }
call("stafflog", "add_entry", "anticheat", "Flagged teleport x3")
--> entry number, e.g. 42
```

Going on duty also sets a public `staff_duty` flag on the player
that other resources and client scripts can read.

## Notes and limits

- Data lives in the resource's `store.json` on your server. It holds
  player keys and staff notes — keep it private, never commit it to
  GitHub (the included `.gitignore` already blocks it).
- Timestamps use the server clock when the script sandbox exposes
  it; on builds where it does not, entries show "time n/a" and
  ordering is by entry number. Shift lengths are always correct.
- History is keyed by the player's server key. If your server resets
  player keys, old notes stay in the log but stop matching that player.
- This is a staff memory tool, not a reports system or an anticheat.
  Pair it with your moderation resource for kicks and bans.
- FasterMP scripts have no web access, so the resource itself cannot
  post to Discord or Fluxer. The companion relay below does it from
  the server host; F9 copy-paste remains the no-setup fallback.

## Discord / Fluxer log mirror (relay)

Want staff logs posted to your Discord, your Fluxer, or both?
FasterMP scripts can't reach the web, so stafflog ships a tiny
companion relay that runs on the same machine as your server. It
watches `store.json` and posts every new log entry, watch alert, and
completed shift to the webhook(s) you choose. Player keys are never
posted.

1. In `stafflog/config.luau`, set `log_destination` to `"discord"`,
   `"fluxer"`, or `"both"` (this is what your staff see in game).
2. Copy `relay/relay.example.json` to `relay/relay.json`, set the
   same destination, and paste your webhook URL(s). Create webhooks
   in your Discord/Fluxer channel settings — Fluxer accepts the same
   webhook format as Discord.
3. Run it: `python3 relay/stafflog-relay.py`
   Keep it running as a service or scheduled task. First run sets a
   baseline and does not dump old history.

Webhook URLs are secrets. `relay.json` is already in `.gitignore`;
never commit or share it.

## Changelog

- **1.1.0** — Discord/Fluxer log mirror via companion relay, with
  `log_destination` choice (none/discord/fluxer/both) shown in game.
- **1.0.0** — First release: shifts, notes, watchlist, handover.

## Testing status

v1.1.0. Syntax- and logic-tested against a simulated FasterMP API.
Checked on a real FasterMP build 197 server: loads, every command,
notes and watchlist on a test bot, restart and saving all work, and
the relay posted a new entry. Looking for the first live-server
testers. If anything errors, screenshot the server console or F9
with the command you ran and it will get fixed fast.

## Runner notes

stafflog runs on FasterMP, and FasterMP is what players join your server
with. The runner a player uses to run the game on PC (Vodka, LarpCity,
or another one) sits under the game, not under this script, so this
script does not depend on it and needs no runner-specific setup.
This script is server-side with simple text panels in game, so the runner does not change anything.
If something looks off for players on one runner but fine on another,
tell me which runner and version and what they saw, and I will look
into it.

Created by BlckPhantom

## License

MIT. Free to use, modify, and share for your server. Please keep
the BlckPhantom credit.

## Safety

Only download FasterMP from its own site and docs. Anyone selling
SixM access, keys, or a "GTA 6 PC" download is running a scam, and
fake GTA 6 downloads have carried password-stealing malware.
