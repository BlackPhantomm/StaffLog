# stafflog — listing / pitch copy

## Short pitch (Discord DM or forum post)

**stafflog — staff shifts, incident notes, watchlist alerts, and handover for FasterMP**

Running a server with a Discord community? Your staff team loses
everything between shifts: who was warned, who's being watched, what
happened last night. stafflog fixes that in game.

- `/duty` — staff clock in and out, with shift summaries
- `/note <player> <text>` — permanent incident notes on any player
- `/watch <player> <reason>` — watchlist with instant alerts to
  on-duty staff when that player joins
- `/history <player>` — full record in one command
- `/handover` — shift-change summary, copyable straight into Discord
- Admins get a briefing when they join; players can see who's on duty

Admin-only commands, data saved on your server, config file for the
options, exports for other resources. Drop the folder in `resources/`,
`refresh`, `start stafflog`. Done.

Built by a Discord server builder with years of FiveM RP community
experience. Happy to help install and configure it for your server.

## One-liner

stafflog: duty shifts, incident notes, watchlist join alerts, and
handover summaries for FasterMP staff teams.

## Feature list (for a shop listing)

- Staff duty toggle with shift length, notes count, watched-join count
- Incident log + per-player notes, persistent across restarts
- Watchlist with join/leave alerts to on-duty staff only
- Player history lookup by id or partial name, online or offline
- Handover summary panel, prints to F9 for Discord copy-paste
- Join briefing for admins; public or private `/staff` list
- Config: alerts, announcements, storage caps, panel time
- Exports: `is_on_duty`, `on_duty`, `add_entry`
- Automatic pruning keeps the store small; player keys never leave
  the server

## Where to pitch (checked Dec 18, 2026)

1. FasterMP community on Fluxer — server owners, help, servers to
   play on: https://fluxer.gg/5G405E0X
2. sixM Shop — publish your own script; paid scripts run $2.99-$9.99:
   https://sixmshop.com
3. Public server list — see who is actually running servers:
   https://sixm-servers.vercel.app
4. XEL roleplay framework — RP servers on XEL are ideal stafflog users:
   https://docs.sixm.cc/frameworks/xel

## GitHub repo description (short)

Staff shifts, incident notes, watchlist join alerts, and handover summaries for FasterMP servers. Free, admin-only, zero setup beyond dropping in the folder.

## GitHub README intro

# stafflog

**Your staff team's memory, built into the server.**

Every community server loses the same things between shifts: who was
warned, who's being watched, what happened last night. stafflog keeps
it all in game, where your staff already are.

Clock in with `/duty`. Log incidents with `/log`, attach notes to
players with `/note`, and put repeat offenders on a watchlist that
alerts every on-duty staff member the moment they join. When the next
shift takes over, `/handover` gives them the full picture in one
panel — who's on duty, who's being watched, and what just happened —
ready to copy straight into Discord.

Free and open for any FasterMP server. No database, no dependencies,
no paid tiers. Drop the folder in `resources/`, `refresh`,
`start stafflog`, and your staff team stops starting every shift blind.

## Saved links
- FasterMP scripting docs (saved by Zach, Dec 18, 2026): https://fastermp.app/docs/scripting

Runner note: works with FasterMP no matter which runner players use (Vodka, LarpCity, etc.) — the script does not depend on the runner. Created by BlckPhantom.
