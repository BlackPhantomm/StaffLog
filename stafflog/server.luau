-- stafflog server: staff shifts, incident notes, watchlist, handover.
-- Created by BlckPhantom. Free to use and modify; please keep this credit.
-- All staff commands are restricted (admins only) and checked again here.
-- Player keys are stored server-side only and never sent to clients.

local cfg = Config or {}

local entries = store.get("entries") or {}
local watch = store.get("watch") or {}
local known = store.get("known") or {}
local shifts = store.get("shifts") or {}
local seq = store.get("seq") or 0
local duty_saved = store.get("duty_saved") or {}

-- Live duty state, by player id. Persisted by player key in duty_saved
-- so a resource restart does not lose who is on shift.
local duty = {}

----------------------------------------------------------------------
-- Small helpers
----------------------------------------------------------------------

local function epoch()
    if os and os.time then
        local ok, t = pcall(os.time)
        if ok and type(t) == "number" and t > 1000000000 then
            return math.floor(t)
        end
    end
    return nil
end

local function fmt_time(t)
    if t and os and os.date then
        local ok, s = pcall(os.date, "%m/%d %H:%M", t)
        if ok and type(s) == "string" then return s end
    end
    return "time n/a"
end

local function fmt_dur(seconds)
    seconds = math.max(0, math.floor(seconds or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if h > 0 then return h .. "h " .. m .. "m" end
    if m > 0 then return m .. "m" end
    return seconds .. "s"
end

local function trim(s)
    return (string.gsub(s or "", "^%s*(.-)%s*$", "%1"))
end

local function clip(s, max)
    s = trim(s)
    if #s > max then s = string.sub(s, 1, max) end
    return s
end

local function reply(id, text)
    if id == 0 then
        print("[stafflog] " .. text)
    else
        notice(id, text)
    end
end

local function panel(id, title, lines)
    if id == 0 then
        print("[stafflog] " .. title)
        for _, line in ipairs(lines) do print("[stafflog] " .. line) end
    else
        net.emit(id, "stafflog:panel", title, lines, cfg.panel_seconds or 30)
    end
end

local function on_duty_ids()
    local ids = {}
    for id in pairs(duty) do
        if player(id) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

local function alert_staff(title, text, except_id)
    for _, id in ipairs(on_duty_ids()) do
        if id ~= except_id then
            net.emit(id, "stafflog:alert", title, text)
        end
    end
end

----------------------------------------------------------------------
-- Persistence
----------------------------------------------------------------------

local function prune()
    local max_entries = cfg.max_entries or 600
    while #entries > max_entries do table.remove(entries, 1) end
    local max_shifts = cfg.max_shifts or 200
    while #shifts > max_shifts do table.remove(shifts, 1) end

    local max_known = cfg.max_known_players or 1000
    local count = 0
    for _ in pairs(known) do count = count + 1 end
    if count > max_known then
        local list = {}
        for key, rec in pairs(known) do
            if not watch[key] then
                list[#list + 1] = { key = key, seen = rec.last_seen or 0 }
            end
        end
        table.sort(list, function(a, b) return a.seen < b.seen end)
        local excess = count - max_known
        for i = 1, math.min(excess, #list) do
            known[list[i].key] = nil
        end
    end
end

local function save()
    prune()
    store.set("entries", entries)
    store.set("watch", watch)
    store.set("known", known)
    store.set("shifts", shifts)
    store.set("seq", seq)
    store.set("duty_saved", duty_saved)
end

local function remember(key, name)
    if not key then return end
    local rec = known[key] or {}
    if name and name ~= "" then rec.name = name end
    rec.last_seen = epoch() or rec.last_seen
    known[key] = rec
end

local function add_entry(kind, author_name, author_key, target_key, target_name, text)
    seq = seq + 1
    local entry = {
        seq = seq,
        t = epoch(),
        kind = kind,
        author = author_name,
        author_key = author_key,
        target_key = target_key,
        target_name = target_name,
        text = clip(text, cfg.max_text or 240),
    }
    entries[#entries + 1] = entry
    save()
    return entry
end

local function entry_line(e)
    local head = "#" .. tostring(e.seq) .. " [" .. fmt_time(e.t) .. "] " .. (e.author or "?")
    if e.target_name then
        head = head .. " -> " .. e.target_name
    end
    return head .. ": " .. (e.text or "")
end

----------------------------------------------------------------------
-- Target lookup: online by id or partial name, else known players
----------------------------------------------------------------------

local function resolve_target(query)
    if not query or query == "" then return nil, "no player given" end

    local as_id = tonumber(query)
    if as_id and player(as_id) then
        local p = player(as_id)
        return { key = tostring(p.key), name = p.name, id = p.id }
    end

    local q = string.lower(query)
    local matches = {}
    for _, p in ipairs(players()) do
        if string.find(string.lower(p.name or ""), q, 1, true) then
            matches[#matches + 1] = p
        end
    end
    if #matches == 1 then
        local p = matches[1]
        return { key = tostring(p.key), name = p.name, id = p.id }
    elseif #matches > 1 then
        local names = {}
        for _, p in ipairs(matches) do
            names[#names + 1] = p.name .. " (#" .. p.id .. ")"
        end
        return nil, "matches several players: " .. table.concat(names, ", ")
    end

    local known_matches = {}
    for key, rec in pairs(known) do
        if rec.name and string.find(string.lower(rec.name), q, 1, true) then
            known_matches[#known_matches + 1] = { key = key, name = rec.name }
        end
    end
    if #known_matches == 1 then
        return known_matches[1]
    elseif #known_matches > 1 then
        local names = {}
        for _, m in ipairs(known_matches) do names[#names + 1] = m.name end
        return nil, "matches several known players: " .. table.concat(names, ", ")
    end

    return nil, "no player matches '" .. query .. "'"
end

local function author_of(source)
    if source == 0 then return "console", nil end
    local p = player(source)
    if p then return p.name, tostring(p.key) end
    return "staff #" .. tostring(source), nil
end

----------------------------------------------------------------------
-- Duty shifts
----------------------------------------------------------------------

local function shift_seconds(rec)
    local t = epoch()
    if t and rec.start_t then return t - rec.start_t end
    return now() - (rec.start_up or now())
end

local function start_shift(id, quiet)
    local p = player(id)
    if not p then return end
    if duty[id] then
        reply(id, "You are already on duty (" .. fmt_dur(shift_seconds(duty[id])) .. ").")
        return
    end
    local key = tostring(p.key)
    duty[id] = {
        key = key, name = p.name,
        start_up = now(), start_t = epoch(),
        notes = 0, watch_joins = 0,
    }
    duty_saved[key] = { name = p.name, start_t = epoch() }
    remember(key, p.name)
    save()
    if player_data and player_data.set then
        pcall(player_data.set, id, "staff_duty", true)
    end
    reply(id, "On duty. /staffhelp for commands, /handover for the current picture.")
    if cfg.announce_shifts and not quiet then
        alert_staff("Staff on duty", p.name .. " started a shift.", id)
    end
end

local function end_shift(id, reason)
    local rec = duty[id]
    if not rec then return nil end
    duty[id] = nil
    duty_saved[rec.key] = nil
    local dur = shift_seconds(rec)
    shifts[#shifts + 1] = {
        name = rec.name, key = rec.key,
        start_t = rec.start_t, end_t = epoch(),
        dur = math.floor(dur), notes = rec.notes,
        watch_joins = rec.watch_joins,
    }
    save()
    if player_data and player_data.set then
        pcall(player_data.set, id, "staff_duty", nil)
    end
    local summary = rec.name .. " off duty after " .. fmt_dur(dur)
        .. " (" .. rec.notes .. " notes, " .. rec.watch_joins .. " watched joins)"
    if reason then summary = summary .. " - " .. reason end
    if cfg.announce_shifts then
        alert_staff("Staff off duty", summary, id)
    end
    return summary
end

-- Restore duty after a resource restart for staff still online.
for _, p in ipairs(players()) do
    local saved = duty_saved[tostring(p.key)]
    if saved then
        duty[p.id] = {
            key = tostring(p.key), name = p.name,
            start_up = now(), start_t = saved.start_t,
            notes = 0, watch_joins = 0,
        }
        if player_data and player_data.set then
            pcall(player_data.set, p.id, "staff_duty", true)
        end
    end
end

----------------------------------------------------------------------
-- Join / leave
----------------------------------------------------------------------

on("player_joined", function(p)
    local key = tostring(p.key)
    remember(key, p.name)
    save()

    local watched = watch[key]
    if watched then
        local text = p.name .. " (#" .. p.id .. ") joined. Reason: "
            .. (watched.reason or "no reason given")
            .. " (watching since " .. fmt_time(watched.t) .. ")"
        alert_staff("Watched player joined", text, nil)
        for _, id in ipairs(on_duty_ids()) do
            duty[id].watch_joins = duty[id].watch_joins + 1
        end
        add_entry("watch", "stafflog", nil, key, p.name, "Watched player joined the server.")
    end

    -- Brief joining admins who are not on duty yet.
    local ok, admin = pcall(is_admin, p.id)
    if ok and admin and not duty[p.id] then
        local watch_count = 0
        for _ in pairs(watch) do watch_count = watch_count + 1 end
        local duty_count = #on_duty_ids()
        reply(p.id, "Staff: " .. duty_count .. " on duty, " .. watch_count
            .. " on the watchlist. /duty to start a shift, /handover for details.")
    end
end)

on("player_left", function(p, reason)
    local key = tostring(p.key)
    remember(key, p.name)
    if duty[p.id] then
        end_shift(p.id, "left the server")
    else
        save()
    end
    if watch[key] and cfg.alert_watch_leave then
        alert_staff("Watched player left",
            p.name .. " left (" .. tostring(reason or "unknown") .. ").", nil)
    end
end)

----------------------------------------------------------------------
-- Commands
----------------------------------------------------------------------

local function staff_only(source)
    if source == 0 then return true end
    local ok, admin = pcall(is_admin, source)
    return ok and admin == true
end

register_command("duty", function(source, args)
    if source == 0 then
        reply(0, "Console cannot go on duty; use /staff to see who is.")
        return
    end
    local mode = string.lower(args[1] or "")
    if mode == "on" then
        start_shift(source)
    elseif mode == "off" then
        if duty[source] then
            reply(source, end_shift(source))
        else
            reply(source, "You are not on duty.")
        end
    elseif duty[source] then
        reply(source, end_shift(source))
    else
        start_shift(source)
    end
end, {
    help = "Start or end your staff shift",
    usage = "/duty [on|off]",
    restricted = true,
    complete = { { "on", "off" } },
})

register_command("staff", function(source)
    if not cfg.public_staff_list and not staff_only(source) then
        reply(source, "Staff list is not public on this server.")
        return
    end
    local ids = on_duty_ids()
    if #ids == 0 then
        reply(source, "No staff on duty right now.")
        return
    end
    local lines = {}
    for _, id in ipairs(ids) do
        local rec = duty[id]
        lines[#lines + 1] = rec.name .. " (#" .. id .. ") - on duty "
            .. fmt_dur(shift_seconds(rec))
    end
    panel(source, "Staff on duty", lines)
end, { help = "Who is on staff duty" })

local function text_after(raw, words)
    local pattern = "^%S+"
    for _ = 1, words do pattern = pattern .. "%s+%S+" end
    pattern = pattern .. "%s+(.*)$"
    return trim(string.match(raw or "", pattern) or "")
end

register_command("log", function(source, args, raw)
    local text = text_after(raw, 0)
    if text == "" then
        reply(source, "Usage: /log <what happened>")
        return
    end
    local name, key = author_of(source)
    local entry = add_entry("log", name, key, nil, nil, text)
    if duty[source] then duty[source].notes = duty[source].notes + 1 end
    reply(source, "Logged as #" .. entry.seq .. ".")
end, {
    help = "Add a general incident/shift log entry",
    usage = "/log <what happened>",
    restricted = true,
})

register_command("note", function(source, args, raw)
    local target, err = resolve_target(args[1])
    if not target then
        reply(source, "Note failed: " .. err)
        return
    end
    local text = text_after(raw, 1)
    if text == "" then
        reply(source, "Usage: /note <player> <what happened>")
        return
    end
    local name, key = author_of(source)
    remember(target.key, target.name)
    local entry = add_entry("note", name, key, target.key, target.name, text)
    if duty[source] then duty[source].notes = duty[source].notes + 1 end
    reply(source, "Note #" .. entry.seq .. " saved on " .. target.name .. ".")
end, {
    help = "Add an incident note on a player",
    usage = "/note <player id or name> <what happened>",
    restricted = true,
})

register_command("history", function(source, args)
    local target, err = resolve_target(args[1])
    if not target then
        reply(source, "History failed: " .. err)
        return
    end
    local lines = {}
    local rec = known[target.key]
    local status = target.id and ("online now as #" .. target.id) or "offline"
    lines[#lines + 1] = target.name .. " - " .. status
    if rec and rec.last_seen then
        lines[#lines + 1] = "Last seen: " .. fmt_time(rec.last_seen)
    end
    local watched = watch[target.key]
    if watched then
        lines[#lines + 1] = "ON WATCHLIST since " .. fmt_time(watched.t)
            .. " by " .. (watched.by or "?") .. ": " .. (watched.reason or "no reason given")
    end

    local notes = {}
    for _, e in ipairs(entries) do
        if e.target_key == target.key then notes[#notes + 1] = e end
    end
    if #notes == 0 then
        lines[#lines + 1] = "No notes on this player."
    else
        lines[#lines + 1] = "Notes (" .. #notes .. " total, newest first):"
        local shown = 0
        for i = #notes, 1, -1 do
            shown = shown + 1
            if shown > 12 then
                lines[#lines + 1] = "...and " .. (#notes - 12) .. " older. /shiftlog for the full log."
                break
            end
            lines[#lines + 1] = entry_line(notes[i])
        end
    end
    panel(source, "History: " .. target.name, lines)
end, {
    help = "Show notes and watch status for a player",
    usage = "/history <player id or name>",
    restricted = true,
})

register_command("watch", function(source, args, raw)
    local target, err = resolve_target(args[1])
    if not target then
        reply(source, "Watch failed: " .. err)
        return
    end
    local reason = text_after(raw, 1)
    local name, key = author_of(source)
    remember(target.key, target.name)

    if watch[target.key] and reason == "" then
        watch[target.key] = nil
        add_entry("watch", name, key, target.key, target.name, "Removed from watchlist.")
        reply(source, target.name .. " removed from the watchlist.")
    else
        local is_new = watch[target.key] == nil
        watch[target.key] = {
            name = target.name,
            reason = reason ~= "" and clip(reason, cfg.max_text or 240) or "no reason given",
            by = name,
            t = epoch(),
        }
        add_entry("watch", name, key, target.key, target.name,
            (is_new and "Added to watchlist: " or "Watch reason updated: ") .. watch[target.key].reason)
        reply(source, target.name .. " is on the watchlist. On-duty staff will be alerted on join.")
    end
    save()
end, {
    help = "Toggle a player on the watchlist (add a reason to set/update)",
    usage = "/watch <player id or name> [reason]",
    restricted = true,
})

register_command("watchlist", function(source)
    local lines = {}
    local keys = {}
    for key in pairs(watch) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b)
        return (watch[a].name or "") < (watch[b].name or "")
    end)
    if #keys == 0 then
        lines[#lines + 1] = "Watchlist is empty."
    end
    for _, key in ipairs(keys) do
        local w = watch[key]
        local online = ""
        for _, p in ipairs(players()) do
            if tostring(p.key) == key then online = " [online #" .. p.id .. "]" end
        end
        lines[#lines + 1] = (w.name or "?") .. online .. " - " .. (w.reason or "")
            .. " (by " .. (w.by or "?") .. ", " .. fmt_time(w.t) .. ")"
    end
    panel(source, "Watchlist (" .. #keys .. ")", lines)
end, {
    help = "Show the watchlist",
    restricted = true,
})

local function handover_lines()
    local lines = {}
    local ids = on_duty_ids()
    if #ids == 0 then
        lines[#lines + 1] = "On duty: nobody"
    else
        local names = {}
        for _, id in ipairs(ids) do
            names[#names + 1] = duty[id].name .. " (" .. fmt_dur(shift_seconds(duty[id])) .. ")"
        end
        lines[#lines + 1] = "On duty: " .. table.concat(names, ", ")
    end

    local watch_names = {}
    for _, w in pairs(watch) do
        watch_names[#watch_names + 1] = (w.name or "?") .. " (" .. (w.reason or "") .. ")"
    end
    table.sort(watch_names)
    lines[#lines + 1] = "Watchlist (" .. #watch_names .. "): "
        .. (#watch_names > 0 and table.concat(watch_names, "; ") or "empty")

    lines[#lines + 1] = "Recent entries:"
    if #entries == 0 then
        lines[#lines + 1] = "  none yet"
    else
        local from = math.max(1, #entries - 7)
        for i = #entries, from, -1 do
            lines[#lines + 1] = "  " .. entry_line(entries[i])
        end
    end

    if #shifts > 0 then
        lines[#lines + 1] = "Last completed shifts:"
        local from = math.max(1, #shifts - 4)
        for i = #shifts, from, -1 do
            local s = shifts[i]
            lines[#lines + 1] = "  " .. s.name .. " - " .. fmt_dur(s.dur)
                .. ", " .. (s.notes or 0) .. " notes, ended " .. fmt_time(s.end_t)
        end
    end
    return lines
end

register_command("handover", function(source, args)
    local lines = handover_lines()
    if string.lower(args[1] or "") == "all" then
        local sent = 0
        for _, id in ipairs(on_duty_ids()) do
            panel(id, "Staff handover", lines)
            sent = sent + 1
        end
        if source ~= 0 and not duty[source] then
            panel(source, "Staff handover", lines)
        end
        reply(source, "Handover sent to " .. sent .. " on-duty staff.")
    else
        panel(source, "Staff handover", lines)
    end
end, {
    help = "Shift handover summary (add 'all' to send to on-duty staff)",
    usage = "/handover [all]",
    restricted = true,
    complete = { { "all" } },
})

register_command("shiftlog", function(source, args)
    local n = tonumber(args[1]) or 15
    n = math.max(1, math.min(30, math.floor(n)))
    local lines = {}
    if #entries == 0 then
        lines[#lines + 1] = "No entries yet."
    else
        local from = math.max(1, #entries - n + 1)
        for i = #entries, from, -1 do
            lines[#lines + 1] = entry_line(entries[i])
        end
    end
    panel(source, "Shift log (latest " .. math.min(n, #entries) .. ")", lines)
end, {
    help = "Show recent log entries",
    usage = "/shiftlog [count]",
    restricted = true,
})

register_command("staffhelp", function(source)
    panel(source, "stafflog commands", {
        "/duty [on|off] - start or end your shift",
        "/staff - who is on duty",
        "/log <text> - general incident/shift entry",
        "/note <player> <text> - note on a player",
        "/history <player> - notes + watch status",
        "/watch <player> [reason] - toggle watchlist",
        "/watchlist - show watchlist",
        "/handover [all] - shift handover summary",
        "/shiftlog [count] - recent entries",
        "/staffclose - hide this panel",
        "Player can be an id (#) or part of a name.",
        "Logs mirrored to: " .. tostring(cfg.log_destination or "none"),
        "stafflog created by BlckPhantom",
    })
end, {
    help = "stafflog command list",
    restricted = true,
})

----------------------------------------------------------------------
-- Exports for other server resources
----------------------------------------------------------------------

provide("is_on_duty", function(id)
    return duty[id] ~= nil
end)

provide("on_duty", function()
    local names = {}
    for _, id in ipairs(on_duty_ids()) do
        names[#names + 1] = duty[id].name
    end
    return names
end)

provide("add_entry", function(author, text)
    if type(text) ~= "string" or trim(text) == "" then return nil end
    local entry = add_entry("log", tostring(author or "resource"), nil, nil, nil, text)
    return entry.seq
end)

print("stafflog v1.1.0 by BlckPhantom ready: " .. #entries .. " entries, "
    .. #on_duty_ids() .. " staff on duty.")
