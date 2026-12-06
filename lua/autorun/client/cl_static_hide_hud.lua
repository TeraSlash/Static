-- Toggle HUD: one bindable command that hides ALL of the HUD (the default one, Static's own, the weapon
-- HUDs, notifications, pickup and death notices ...) and brings it back with the next press.
--   static_togglehud   toggle           (bind it in the keybind menu: "Toggle HUD", or  bind <key> static_togglehud)
--   static_hud 0 / 1   hide / show      (1 = HUD visible, the default)
--   static_hud_debug   prints the lean values (for tracking down problems)
--
-- NOT hidden: menus and panels - the radial menu (and the Gear / equipment / ammo menus inside it), the esc menu and
-- everything in it, the appearance menu, the autopsy report ... They are Derma panels, not HUD.
--
-- Nothing is switched off and NO game function is replaced: every HUD hook keeps running exactly as before (leaning,
-- tilting while ragdolled, the wound prompt and other game logic live inside HUD hooks). While the HUD is hidden each
-- HUD hook (HUDPaint / HUDPaintBackground / PreDrawHUD / PostDrawHUD) is run inside its own empty clip rectangle, so
-- what it draws lands nowhere - and the clip ends again right after that hook, so panels are never clipped.
-- The default HUD elements are switched off through HUDShouldDraw - except CHudGMod, the element that makes the
-- game run the HUDPaint hooks at all.

hg = hg or {}

-- (an older version of this file replaced hook.Call, and that old wrapper can still be in the hook chain after a lua
-- refresh - ULib wraps hook.Call as well. It only does something while hg.HudHidden is true and passes everything
-- straight through while it is false, so hg.HudHidden stays false for good and the real state is kept here.)
hg.HudHidden = false
local hudHidden = false
function hg.IsHudHidden() return hudHidden end

local function Unclip()
    render.SetScissorRect(0, 0, 0, 0, false)
end

-- the events that draw the HUD
local EVENTS = { "HUDPaint", "HUDPaintBackground", "PreDrawHUD", "PostDrawHUD" }

-- [event][id] = { original = fn, wrapper = fn }
local wrapped = {}

local function WrapAll()
    local all = hook.GetTable()
    for _, event in ipairs(EVENTS) do
        local list = all[event]
        if list then
            wrapped[event] = wrapped[event] or {}
            for id, fn in pairs(list) do
                local info = wrapped[event][id]
                -- (a hook that registered itself again under the same id replaced our wrapper: wrap the new one)
                if isstring(id) and isfunction(fn) and not (info and info.wrapper == fn) then
                    local original = fn
                    local wrapper = function(...)
                        if not hudHidden then return original(...) end
                        render.SetScissorRect(0, 0, 0, 0, true)
                        local ok, a, b, c, d = pcall(original, ...)
                        render.SetScissorRect(0, 0, 0, 0, false)
                        if not ok then error(a, 0) end
                        return a, b, c, d
                    end
                    wrapped[event][id] = { original = original, wrapper = wrapper }
                    hook.Add(event, id, wrapper)
                end
            end
        end
    end
end

local function UnwrapAll()
    local all = hook.GetTable()
    for event, ids in pairs(wrapped) do
        for id, info in pairs(ids) do
            -- (only if nothing replaced the wrapper in the meantime)
            if all[event] and all[event][id] == info.wrapper then
                hook.Add(event, id, info.original)
            end
        end
    end
    wrapped = {}
end

local function SetHudHidden(hidden)
    hudHidden = hidden and true or false
    if hudHidden then
        WrapAll()
        -- hooks that are added while the HUD is hidden get wrapped as well
        timer.Create("Static_HideHud_Rescan", 1, 0, function()
            if hudHidden then WrapAll() end
        end)
    else
        timer.Remove("Static_HideHud_Rescan")
        UnwrapAll()
        Unclip()
    end
    print("[HUD] " .. (hudHidden and "hidden" or "shown") .. " (static_togglehud)")
end

concommand.Add("static_togglehud", function()
    SetHudHidden(not hudHidden)
end)

concommand.Add("static_hud", function(_, _, args)
    local value = tonumber(args[1])
    if value == nil then
        print("[HUD] static_hud 1 = show, 0 = hide (now " .. (hudHidden and "hidden" or "shown") .. ")")
        return
    end
    SetHudHidden(value == 0)
end)

-- prints the lean values twice a second for 8 seconds: run it, then HOLD a lean key (and try it with the HUD shown
-- and again with it hidden)
concommand.Add("static_hud_debug", function()
    timer.Remove("Static_HudDebug")
    timer.Create("Static_HudDebug", 0.5, 16, function()
        local ply = LocalPlayer()
        print(("[HUD] hidden=%s  ply.lean=%.3f  lean_lerp=%.3f  KeyDown(ALT1)=%s  KeyDown(ALT2)=%s"):format(
            tostring(hudHidden), tonumber(ply.lean) or 0, tonumber(lean_lerp) or 0,
            tostring(ply:KeyDown(IN_ALT1)), tostring(ply:KeyDown(IN_ALT2))))
    end)
    print("[HUD] debug started: hold a lean key now")
end)

-- ---------------------------------------------------------------------------------------------
-- the rest (set up last and guarded: the commands above must exist whatever happens here)
-- ---------------------------------------------------------------------------------------------
local ok, err = pcall(function()
    -- the default HUD elements (CHudGMod is what makes the game run the HUDPaint hooks - it must stay on)
    hook.Add("HUDShouldDraw", "Static_HideHud_Elements", function(name)
        if not hudHidden then return end
        if name == "CHudGMod" then return end
        return false
    end)

    -- the notices the game draws by itself unless a hook says no
    for _, name in ipairs({ "DrawDeathNotice", "HUDDrawPickupHistory", "HUDDrawTargetID",
                            "HUDWeaponPickedUp", "HUDItemPickedUp", "HUDAmmoPickedUp" }) do
        hook.Add(name, "Static_HideHud_Notices", function()
            if hudHidden then return false end
        end)
    end

    -- safety net: a clip rectangle can never survive into the 3D rendering or the next frame
    hook.Add("PreRender", "Static_HideHud_Safety", function()
        if hudHidden then Unclip() end
    end)
end)
if not ok then
    MsgC(Color(255, 120, 120), "[HUD] setup error: " .. tostring(err) .. "\n")
end
