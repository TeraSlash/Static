-- Toggle HUD: one bindable command that hides ALL of the HUD (the default one, Static's own, the weapon
-- HUDs, notifications, pickup and death notices ...) and brings it back with the next press.
--   static_togglehud   toggle           (bind it in the keybind menu: "Toggle HUD", or  bind <key> static_togglehud)
--   static_hud 0 / 1   hide / show      (1 = HUD visible, the default)
--   static_hud_debug   prints the lean values (for tracking down problems)
-- Menus (derma panels such as the esc menu, the appearance menu or the autopsy report) are not part of the HUD
-- and stay as they are. The HUD is back after every map change / reconnect.
--
-- Nothing is switched off and NO game function is replaced: every HUD hook keeps running exactly as before
-- (leaning, tilting while ragdolled, the wound prompt and other game logic live inside HUD hooks), the drawing is
-- only clipped away: from just before the HUD is drawn (PreDrawHUD) to just after it (PostDrawHUD) nothing can be
-- painted. The default HUD elements are switched off through HUDShouldDraw - except CHudGMod, the element that makes
-- the game run the HUDPaint hooks at all.

hg = hg or {}

-- (an older version of this file replaced hook.Call, and that old wrapper can still be in the hook chain after a lua
-- refresh - ULib wraps hook.Call as well. It only does something while hg.HudHidden is true and passes everything
-- straight through while it is false, so hg.HudHidden now stays false for good and the real state is kept here.)
hg.HudHidden = false
local hudHidden = false
function hg.IsHudHidden() return hudHidden end

local clipped = false

local function Unclip()
    render.SetScissorRect(0, 0, 0, 0, false)
end

local function SetHudHidden(hidden)
    hudHidden = hidden and true or false
    if not hudHidden then
        clipped = false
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
    local left = 16
    timer.Create("Static_HudDebug", 0.5, 16, function()
        local ply = LocalPlayer()
        left = left - 1
        print(("[HUD] hidden=%s  ply.lean=%.3f  lean_lerp=%.3f  KeyDown(ALT1)=%s  KeyDown(ALT2)=%s"):format(
            tostring(hudHidden), tonumber(ply.lean) or 0, tonumber(lean_lerp) or 0,
            tostring(ply:KeyDown(IN_ALT1)), tostring(ply:KeyDown(IN_ALT2))))
    end)
    print("[HUD] debug started: hold a lean key now")
end)

-- ---------------------------------------------------------------------------------------------
-- the hooks (set up last and guarded: the commands above must exist whatever happens here)
-- ---------------------------------------------------------------------------------------------
local ok, err = pcall(function()
    local function Clip()
        render.SetScissorRect(0, 0, 0, 0, true)
    end

    -- the notices the game draws by itself unless a hook says no
    local HIDDEN_NOTICES = {
        DrawDeathNotice = true,
        HUDDrawPickupHistory = true,
        HUDDrawTargetID = true,
        HUDWeaponPickedUp = true,
        HUDItemPickedUp = true,
        HUDAmmoPickedUp = true,
    }

    local function StartClip()
        if not hudHidden then return end
        clipped = true
        Clip()
    end

    local function EndClip()
        if not clipped then return end
        clipped = false
        Unclip()
    end

    -- the clip starts right before the HUD is painted ...
    hook.Add("PreDrawHUD", "Static_HideHud_Start", StartClip)

    -- ... and ends right after it: the game's own PostDrawHUD runs after every PostDrawHUD hook
    -- (derma panels - menus - are painted afterwards and stay visible)
    local function WrapGamemode()
        local gm = GAMEMODE or (gmod and gmod.GetGamemode and gmod.GetGamemode())
        if not gm or gm.StaticHudWrapped then return end
        gm.StaticHudWrapped = true

        local original = gm.PostDrawHUD
        gm.PostDrawHUD = function(self, ...)
            EndClip()
            if original then return original(self, ...) end
        end
    end
    WrapGamemode()
    hook.Add("InitPostEntity", "Static_HideHud_WrapGamemode", WrapGamemode)
    hook.Add("OnReloaded", "Static_HideHud_WrapGamemode", WrapGamemode)

    -- safety nets: the clip can never survive into the 3D rendering or the next frame
    hook.Add("PreRender", "Static_HideHud_Safety", EndClip)
    hook.Add("DrawOverlay", "Static_HideHud_Safety", EndClip)
    hook.Add("Think", "Static_HideHud_Safety", EndClip)

    -- the default HUD elements
    hook.Add("HUDShouldDraw", "Static_HideHud_Elements", function(name)
        if not hudHidden then return end
        -- (CHudGMod is what makes the game run HUDPaint / HUDPaintBackground / PostDrawHUD - it must stay on)
        if name == "CHudGMod" then return end
        return false
    end)

    for name in pairs(HIDDEN_NOTICES) do
        hook.Add(name, "Static_HideHud_Notices", function()
            if hudHidden then return false end
        end)
    end

end)
if not ok then
    MsgC(Color(255, 120, 120), "[HUD] setup error: " .. tostring(err) .. "\n")
end
