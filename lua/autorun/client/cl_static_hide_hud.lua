-- Toggle HUD: one bindable command that hides ALL of the HUD (the default one, Static's own, the weapon
-- HUDs, notifications, pickup and death notices ...) and brings it back with the next press.
--   static_togglehud   toggle           (bind it in the keybind menu: "Toggle HUD", or  bind <key> static_togglehud)
--   static_hud 0 / 1   hide / show      (1 = HUD visible, the default)
-- Menus (derma panels such as the esc menu, the appearance menu or the autopsy report) are not part of the HUD
-- and stay as they are. The HUD is back after every map change / reconnect.
--
-- Nothing is switched off: the HUD hooks keep RUNNING (leaning, tilting while ragdolled, the wound prompt and other
-- game logic live inside HUD hooks), they just cannot draw - everything they paint is clipped away.

hg = hg or {}
hg.HudHidden = false

-- the events that draw the HUD: while it is hidden they run clipped
local CLIPPED_EVENTS = {
    HUDPaint = true,
    HUDPaintBackground = true,
    PostDrawHUD = true,
}

-- the notices the game draws by itself unless a hook says no: after the hooks ran, the answer is "no"
local HIDDEN_NOTICES = {
    DrawDeathNotice = true,
    HUDDrawPickupHistory = true,
    HUDDrawTargetID = true,
    HUDWeaponPickedUp = true,
    HUDItemPickedUp = true,
    HUDAmmoPickedUp = true,
}

local function Unclip()
    render.SetScissorRect(0, 0, 0, 0, false)
end

-- hook.Call is what the engine runs for all of them (a lua refresh must not wrap it twice)
if not hg.HudHookCallOriginal then
    hg.HudHookCallOriginal = hook.Call

    hook.Call = function(name, gm, ...)
        if not hg.HudHidden then return hg.HudHookCallOriginal(name, gm, ...) end

        if CLIPPED_EVENTS[name] then
            -- an empty clip rectangle: every draw call of the hooks lands outside it
            render.SetScissorRect(0, 0, 0, 0, true)
            local ok, a, b, c = pcall(hg.HudHookCallOriginal, name, gm, ...)
            Unclip()
            if not ok then error(a, 0) end
            return a, b, c
        end

        if name == "HUDShouldDraw" then
            local element = ...
            local result = hg.HudHookCallOriginal(name, gm, ...) -- (the hooks still run)
            -- CHudGMod is the element that makes the game run HUDPaint / HUDPaintBackground / PostDrawHUD at all: if it
            -- is switched off those hooks stop running, and with them everything that lives in them (leaning,
            -- tilting while ragdolled ...). Their drawing is clipped away instead (see above).
            if element == "CHudGMod" then return result end
            return false
        end

        if HIDDEN_NOTICES[name] then
            hg.HudHookCallOriginal(name, gm, ...)
            return false
        end

        return hg.HudHookCallOriginal(name, gm, ...)
    end
end

local function SetHudHidden(hidden)
    hg.HudHidden = hidden and true or false
    if not hg.HudHidden then Unclip() end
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
