-- The laptop's lid. The shell decides what closing it does (services/Lid.qml) and calls
-- iiLidDark with the screens to turn off. Opening lights them from here, so a shell that is
-- down or busy never leaves a black screen behind.

local kept = nil

-- Turns the named screens off and every other one on. While any is off, a bumped mouse or key
-- must not light a panel nobody sees, so Hyprland's own wake on input is held back.
function iiLidDark(names)
    local dark = {}
    for _, name in ipairs(names) do dark[name] = true end
    if next(dark) then
        kept = kept or {
            mouse_move_enables_dpms = hl.get_config("misc.mouse_move_enables_dpms"),
            key_press_enables_dpms = hl.get_config("misc.key_press_enables_dpms"),
        }
        hl.config({ misc = { mouse_move_enables_dpms = false, key_press_enables_dpms = false } })
    elseif kept then
        hl.config({ misc = kept })
        kept = nil
    end
    for _, monitor in ipairs(hl.get_monitors()) do
        hl.dispatch(hl.dsp.dpms({ action = dark[monitor.name] and "disable" or "enable", monitor = monitor.name }))
    end
end

hl.bind("switch:on:Lid Switch", hl.dsp.global("quickshell:lidClosed"), { locked = true })
hl.bind("switch:off:Lid Switch", function()
    iiLidDark({})
    hl.dispatch(hl.dsp.global("quickshell:lidOpened"))
end, { locked = true })
