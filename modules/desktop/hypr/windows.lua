hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },

    suppress_event = "maximize",
})

local activeOpacity, inactiveOpacity = 0.97, 0.9
hl.window_rule({
    match    = { class = ".*" },
    opacity  = activeOpacity .. " " .. inactiveOpacity,
})

-- umu sets every window's class to steam_app_<GAMEID>, so Battle.net,
-- Hearthstone and HDT all share one class. Keep them opaque.
hl.window_rule({
    name    = "wine-games-opaque",
    match   = { class = "^steam_app_battlenet$" },

    opacity = "1 override 1 override",
})

-- HDT draws its overlay as a transparent, borderless window over the game,
-- and positions it itself. HDT hides it when the game isn't focused.
-- Keep it undecorated and unblurred, and don't let it take focus from the game.
hl.window_rule({
    name  = "hdt-overlay",
    match = { class = "^steam_app_battlenet$", title = "^HearthstoneOverlay$" },

    float            = true,
    no_focus         = true,
    no_initial_focus = true,
    no_follow_mouse  = true,
    -- Wine asks to fullscreen the overlay when it covers the monitor.
    suppress_event   = "fullscreen maximize",
    no_blur          = true,
    no_shadow        = true,
    no_anim          = true,
    border_size      = 0,
    rounding         = 0,
})

-- Keep the overlay on Hearthstone's workspace and above the game. Pinning
-- would show it on every workspace. Clicking the game raises it over the
-- overlay without an event, so a timer raises the overlay back while the
-- game is focused. Floating the overlay can also resize it without HDT
-- noticing, so it follows the game's geometry too.
-- Based on hoxbro/dotfiles and phibkro/hdt-proton-hyprland.
-- Fractional scaling rounds sizes and positions by a pixel. Ignore that, or
-- every tick would resize the overlay again.
local function hdtDiffers(a, b)
    return math.abs(a.x - b.x) > 2 or math.abs(a.y - b.y) > 2
end

local function hdtOverlayFollowGame()
    local overlay = hl.get_window("title:^HearthstoneOverlay$")
    local game    = hl.get_window("title:^Hearthstone$")
    if not (overlay and game and overlay.class == "steam_app_battlenet" and game.class == "steam_app_battlenet") then
        return
    end

    -- Resizing keeps the centre, so resize before moving.
    local target = "address:" .. overlay.address
    if hdtDiffers(overlay.size, game.size) then
        hl.dispatch(hl.dsp.window.resize({ x = game.size.x, y = game.size.y, window = target }))
    end
    if hdtDiffers(overlay.at, game.at) then
        hl.dispatch(hl.dsp.window.move({ x = game.at.x, y = game.at.y, window = target }))
    end
    overlay = hl.get_window(target)
    if overlay.workspace and game.workspace and overlay.workspace.id ~= game.workspace.id then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(game.workspace.id), window = target, follow = false }))
    end

    local active = hl.get_active_window()
    if active and active.address == game.address then
        hl.dispatch(hl.dsp.window.alter_zorder({ window = target, mode = "top" }))
    end
end

hl.on("window.open", hdtOverlayFollowGame)
hl.on("window.active", hdtOverlayFollowGame)
hl.on("window.move_to_workspace", hdtOverlayFollowGame)
hl.timer(hdtOverlayFollowGame, { timeout = 100, type = "repeat" })

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },

    no_focus = true,
})

hl.window_rule({
    name  = "waybar-tui-float",
    match = { class = "^(wiremix|bluetui|wlctl|btop)$" },

    float  = true,
    size   = "900 600",
    center = true,
})

-- RuneLite sizes its window from its own game size setting, scaled for
-- the monitor it started on, so only float and center it. Its tooltips and
-- popups share the class but have titles like win3, so match the title too,
-- or the rule would center every tooltip.
hl.window_rule({
    name  = "runelite-float",
    match = { class = "^net-runelite-client-RuneLite$", title = "^RuneLite" },

    float  = true,
    center = true,
})

-- Java draws tooltips as separate XWayland windows under the cursor. When one
-- takes focus, RuneLite loses hover and hides it, then shows it again, so the
-- tooltip and the border flicker. Keep focus on RuneLite.
hl.window_rule({
    name  = "runelite-tooltips",
    match = { class = "^net-runelite-client-RuneLite$", title = "^win[0-9]+$" },

    no_focus         = true,
    no_initial_focus = true,
})

hl.window_rule({
    name  = "powr-float",
    match = { class = "^powr$" },

    float  = true,
    center = true,
})

local waybarHeight, gapsOut = 26, 10
local calendarW, calendarH = 240, 200
hl.window_rule({
    name  = "waybar-calendar",
    match = { class = "^waybar-calendar$" },

    float = true,
    size  = calendarW .. " " .. calendarH,
    -- window_w here is kitty's remembered size from its last closed window,
    -- not the size above, so center on the known width instead.
    move  = "monitor_w*0.5-" .. calendarW / 2 .. " " .. waybarHeight + gapsOut,
})
