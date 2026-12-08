-- More weapon sway: while you hold a gun your aim slowly drifts (breathing + a slow figure-8 + a tiny tremor), so you
-- have to keep correcting it. It moves the real aim (view angles), not just the picture.
--
--   hg_sway_mul   1 = default amount, 2 = twice as much, 0 = off      (saved, client side)
--
-- It is steadier when: holding your breath, resting the gun on something, crouching, standing still.
-- It is worse when: running / moving, low stamina, injured arms, aiming down sights (the drift is bigger zoomed).

local hg_sway_mul = CreateClientConVar("hg_sway_mul", "1", true, false, "Weapon sway amount (1 = default, 0 = off)", 0, 10)

local AMP_HIP = 0.30   -- degrees of drift at the hip
local AMP_ADS = 0.50   -- degrees of drift while aiming down sights

local TAU = math.pi * 2
local lastOffset = Angle(0, 0, 0)
local amp = 0          -- smoothed amplitude (fades in / out so the sway never snaps)

local function Offset(t, a)
    -- slow breathing (pitch) + a lazy figure-8, two frequencies per axis so it never looks like a loop
    local pitch = math.sin(t * TAU * 0.21) * 0.80 + math.sin(t * TAU * 0.53 + 1.3) * 0.35 + math.sin(t * TAU * 7.1) * 0.04
    local yaw   = math.sin(t * TAU * 0.17 + 0.7) * 0.70 + math.sin(t * TAU * 0.41 + 2.1) * 0.30 + math.sin(t * TAU * 6.3 + 0.4) * 0.04
    return Angle(pitch * a, yaw * a, 0)
end

hook.Add("CreateMove", "Static_WeaponSway", function(cmd)
    local ply = LocalPlayer()
    local target = 0

    if IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll) and not vgui.CursorVisible() and hg_sway_mul:GetFloat() > 0 then
        local wep = ply:GetActiveWeapon()
        -- only guns (weapons that shoot), not hands / tools
        if IsValid(wep) and isfunction(wep.PrimarySpread) then
            local zoomed = isfunction(wep.IsZoom) and wep:IsZoom()
            target = (zoomed and AMP_ADS or AMP_HIP) * hg_sway_mul:GetFloat()

            local org = ply.organism or {}
            -- steadier
            if org.holdingbreath then target = target * 0.15 end
            if isfunction(wep.IsResting) and wep:IsResting() then target = target * 0.2 end
            if ply:Crouching() then target = target * 0.7 end
            -- worse
            target = target * (1 + math.Clamp(ply:GetVelocity():Length2D() / 200, 0, 1) * 0.8)
            local stamina = istable(org.stamina) and tonumber(org.stamina[1]) or 180
            target = target * (1 + (1 - math.Clamp(stamina / 180, 0, 1)) * 1.2)
            target = target * (1 + math.Clamp((tonumber(org.larm) or 0) + (tonumber(org.rarm) or 0), 0, 2) * 0.5)
        end
    end

    amp = Lerp(math.Clamp(FrameTime() * 4, 0, 1), amp, target)

    -- (only the change since the last frame is added, so the drift never piles up and your own aim stays yours)
    local offset = Offset(RealTime(), amp)
    local delta = offset - lastOffset
    lastOffset = offset

    if amp > 0.0001 or math.abs(delta.p) > 0.0001 or math.abs(delta.y) > 0.0001 then
        local ang = cmd:GetViewAngles()
        ang:Add(delta)
        ang.p = math.Clamp(ang.p, -89, 89)
        cmd:SetViewAngles(ang)
    end
end)
