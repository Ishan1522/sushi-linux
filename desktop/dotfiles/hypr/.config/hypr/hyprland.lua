-- Sushi Linux Hyprland config.
-- Hyprland 0.55+ reads Lua (hyprland.lua), not the old hyprland.conf.
-- Reference: https://wiki.hypr.land/configuring/
--
-- Palette: nori #0b1611, rice #e6ebe6, salmon #ff8c69.
-- Eye candy follows /etc/sushi/perf ("full" or "light"); change it with `sushi effects`.

local terminal    = "kitty"
local fileManager = "thunar"
local browser     = "firefox"
local menu        = "wofi --show drun"
local mainMod     = "SUPER"

-- "full" = blur, shadows, animations. "light" = none of that (old or virtual GPUs).
local function effects_tier()
    local f = io.open("/etc/sushi/perf", "r")
    if not f then return "light" end
    local v = f:read("*l")
    f:close()
    return v == "full" and "full" or "light"
end
local fancy = effects_tier() == "full"

-- Monitors: auto-detect resolution/position/scale
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

-- Environment
hl.env("XCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "Adwaita")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Adwaita")
hl.env("GTK_THEME", "Adwaita:dark")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("MOZ_ENABLE_WAYLAND", "1")

-- Autostart
hl.on("hyprland.start", function()
    hl.exec_cmd("swaybg -i /usr/share/backgrounds/sushi/sushi.png -m fill")
    hl.exec_cmd("waybar")
    hl.exec_cmd("mako")
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
end)

-- Look and feel
hl.config({
    general = {
        gaps_in     = 6,
        gaps_out    = 14,
        border_size = 2,
        col = {
            active_border   = { colors = { "rgba(ff8c69ee)", "rgba(ffc9b0ee)" }, angle = 45 },
            inactive_border = "rgba(2a3d33aa)",
        },
        layout = "dwindle",
    },

    decoration = {
        rounding         = 12,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = fancy and 0.94 or 1.0,

        shadow = {
            enabled      = fancy,
            range        = 18,
            render_power = 3,
            color        = 0xee050a08,
        },

        blur = {
            enabled  = fancy,
            size     = 7,
            passes   = 2,
            vibrancy = 0.17,
        },
    },

    animations = {
        enabled = fancy,
    },

    dwindle = {
        preserve_split = true,
    },

    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo   = true,
    },

    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        touchpad = {
            natural_scroll = true,
        },
    },
})

if fancy then
    hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1},   {0.32, 1} } })
    hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5},  {0.75, 1} } })
    hl.curve("quick",        { type = "bezier", points = { {0.15, 0},   {0.1, 1}  } })
    hl.animation({ leaf = "global",     enabled = true, speed = 10,   bezier = "default" })
    hl.animation({ leaf = "windows",    enabled = true, speed = 4.8,  bezier = "easeOutQuint" })
    hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.5,  bezier = "almostLinear", style = "popin 87%" })
    hl.animation({ leaf = "border",     enabled = true, speed = 5.4,  bezier = "easeOutQuint" })
    hl.animation({ leaf = "fade",       enabled = true, speed = 3.0,  bezier = "quick" })
    hl.animation({ leaf = "layers",     enabled = true, speed = 3.8,  bezier = "easeOutQuint" })
    hl.animation({ leaf = "workspaces", enabled = true, speed = 1.9,  bezier = "almostLinear", style = "fade" })
end

-- Keybinds
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + E",      hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + B",      hl.dsp.exec_cmd(browser))
hl.bind(mainMod .. " + F",      hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + Q",      hl.dsp.window.close())
hl.bind(mainMod .. " + SHIFT + M", hl.dsp.exit())
hl.bind(mainMod .. " + V",      hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + P",      hl.dsp.window.pseudo())
hl.bind(mainMod .. " + J",      hl.dsp.layout("togglesplit"))
hl.bind(mainMod .. " + W",      hl.dsp.window.fullscreen())

-- Screenshots (region -> clipboard, full -> clipboard)
hl.bind("Print",         hl.dsp.exec_cmd([[grim -g "$(slurp)" - | wl-copy]]))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("grim - | wl-copy"))

-- Move focus
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Workspaces 1-9: switch / move window
for i = 1, 9 do
    hl.bind(mainMod .. " + " .. i,           hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. i,   hl.dsp.window.move({ workspace = i }))
end

-- Mouse: SUPER + drag to move, SUPER + right-drag to resize
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Media / brightness keys
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),      { locked = true, repeating = true })
hl.bind("XF86AudioMute",        hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     { locked = true })
hl.bind("XF86MonBrightnessUp",  hl.dsp.exec_cmd("brightnessctl set 5%+"),                          { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown",hl.dsp.exec_cmd("brightnessctl set 5%-"),                          { locked = true, repeating = true })
hl.bind("XF86AudioPlay",        hl.dsp.exec_cmd("playerctl play-pause"),                           { locked = true })
hl.bind("XF86AudioNext",        hl.dsp.exec_cmd("playerctl next"),                                 { locked = true })
hl.bind("XF86AudioPrev",        hl.dsp.exec_cmd("playerctl previous"),                             { locked = true })

-- Ignore maximize requests from apps
hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})
