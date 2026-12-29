hl.config({
    input = {
        kb_options = "compose:caps",

        repeat_rate        = 40,
        repeat_delay       = 600,
        numlock_by_default = true,

        sensitivity   = 0,
        accel_profile = "flat",

        touchpad = {
            natural_scroll       = true,
            scroll_factor        = 0.4,
            clickfinger_behavior = false,
        },
    },
})

-- The global flat profile is for mice; the touchpad keeps libinput's default.
hl.device({ name = "pixa3854:00-093a:0274-touchpad", accel_profile = "adaptive" })

hl.window_rule({
    match           = { class = "kitty" },
    scroll_touchpad = 1.5,
})
