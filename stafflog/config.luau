-- stafflog configuration. Edit, then `restart stafflog` in the server console.
-- Created by BlckPhantom.
Config = {
    -- Let regular players use /staff to see who is on duty.
    -- Set false to make /staff admin-only like everything else.
    public_staff_list = true,

    -- Alert on-duty staff when a watched player leaves, not just joins.
    alert_watch_leave = true,

    -- Announce to on-duty staff when someone starts or ends a shift.
    announce_shifts = true,

    -- Longest note/log text kept, in characters.
    max_text = 240,

    -- Storage caps. Oldest entries are pruned first so store.json
    -- stays well under the 4 MiB limit.
    max_entries = 600,
    max_shifts = 200,
    max_known_players = 1000,

    -- How long the on-screen panel (history, handover, lists) stays up.
    panel_seconds = 30,

    -- Where staff logs are mirrored outside the game:
    -- "none", "discord", "fluxer", or "both".
    -- FasterMP scripts have no web access, so the actual posting is
    -- done by the companion relay in the relay/ folder, running on
    -- the server host. Set the same destination + webhook URL(s) in
    -- relay/relay.json. This setting tells your staff in game where
    -- the logs go (shown in /staffhelp and /handover).
    log_destination = "none",
}
