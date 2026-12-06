-- Toggle HUD: one bindable command that hides ALL of the HUD (the default one, Static's own, the weapon
-- HUDs, notifications, pickup and death notices ...) and brings it back with the next press.
--   static_togglehud   toggle           (bind it in the keybind menu: "Toggle HUD", or  bind <key> static_togglehud)
--   static_hud 0 / 1   hide / show      (1 = HUD visible, the default)
-- Menus (derma panels such as the esc menu, the appearance menu or the autopsy report) are not part of the HUD
-- and stay as they are. The HUD is back after every map change / reconnect.

hg = hg or {}
hg.HudHidden = false

-- the events that draw the HUD: while it is hidden they simply do not run
local HIDDEN_EVENTS = {
    HUDPaint = true,
    HUDPaintBackground = true,
    PostDrawHUD = true,
    DrawDeathNotice = true,
    HUDDrawPickupHistory = true,
    HUDDrawTargetID = true,
    HUDWeaponPickedUp = true,
    HUDItemPickedUp = true,
    HUDAmmoPickedUp = true,
}

-- hook.Call is what the engine runs for all of them (a lua refresh must not wrap it twice)
if not hg.HudHookCallOriginal then
    hg.HudHookCallOriginal = hook.Call

    hook.Call = function(name, gm, ...)
        if hg.HudHidden then
            if name == "HUDShouldDraw" then return false end
            if HIDDEN_EVENTS[name] then return end
        end
        return hg.HudHookCallOriginal(name, gm, ...)
    end
end

local function SetHudHidden(hidden)
    hg.HudHidden = hidden and true or false
    print("[HUD] " .. (hg.HudHidden and "hidden" or "shown") .. " (static_togglehud)")
end

concommand.Add("static_togglehud", function()
    SetHudHidden(not hg.HudHidden)
end)

concommand.Add("static_hud", function(_, _, args)
    local value = tonumber(args[1])
    if value == nil then
        print("[HUD] static_hud 1 = show, 0 = hide (now " .. (hg.HudHidden and "hidden" or "shown") .. ")")
        return
    end
    SetHudHidden(value == 0)
end)
