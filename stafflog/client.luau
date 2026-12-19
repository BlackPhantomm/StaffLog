-- stafflog client: shows staff alerts and text panels.
-- Created by BlckPhantom.
-- Nothing secret lives here; the server decides who gets what.

local panel_timer = nil

local function hide_panel()
    if panel_timer then
        clear_timer(panel_timer)
        panel_timer = nil
    end
    ui.hide("left")
end

-- Short alert, e.g. a watched player joining.
net.on("stafflog:alert", function(title, text)
    local shown = false
    if ui.game_notice then
        local ok, result = pcall(ui.game_notice, "toast", title, text, 8)
        shown = ok and result == true
    end
    if not shown then
        ui.notify(title .. ": " .. text, 8000)
    end
    print("[stafflog] " .. title .. ": " .. text)
end)

-- Longer output (history, handover, lists) as an on-screen panel.
-- Lines also go to the F9 console so they can be copied for Discord.
net.on("stafflog:panel", function(title, lines, seconds)
    local rows = {}
    rows[#rows + 1] = { spans = { { 0, title } } }
    rows[#rows + 1] = { spans = { { 0, string.rep("-", math.min(#title, 44)) } } }
    for _, line in ipairs(lines) do
        rows[#rows + 1] = { spans = { { 0, line } } }
        print("[stafflog] " .. line)
    end
    rows[#rows + 1] = { spans = { { 0, "(/staffclose to hide, F9 to copy)" } } }

    local widest = #title
    for _, line in ipairs(lines) do
        if #line > widest then widest = #line end
    end
    local columns = math.max(24, math.min(72, widest + 2))

    local ok = pcall(ui.show, "left", columns, rows)
    if not ok then
        -- Panel unavailable on this build: fall back to a notice.
        ui.notify(title .. " - see F9 console", 6000)
        return
    end

    if panel_timer then clear_timer(panel_timer) end
    panel_timer = set_timeout((seconds or 30) * 1000, hide_panel)
end)

register_command("staffclose", function()
    hide_panel()
end, { help = "Hide the stafflog panel" })
