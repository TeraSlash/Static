-- More weapon sway: while you hold a gun the GUN itself slowly drifts in your hands (breathing + a slow figure-8 +
-- a tiny tremor). Your camera is NOT moved by this; you just have to keep re-aiming the gun.
--
--   hg_sway_mul   1 = default amount, 2 = twice as much, 0 = off      (saved, client side)
--
-- It is steadier when: holding your breath, resting the gun on something, crouching, standing still.
-- It is worse when: running / moving, low stamina, injured arms, aiming down sights.
--
-- The weapon base (SWEP:GetAdditionalValues) asks for the current offset through hg.StaticGunSway(wep).

hg = hg or {}

local hg_sway_mul = CreateClientConVar("hg_sway_mul", "1", true, false, "Weapon sway amount (1 = default, 0 = off)", 0, 10)

local AMP_HIP = 1.6    -- degrees the gun drifts at the hip
local AMP_ADS = 0.9    -- degrees while aiming down sights (smaller number: the sights are already close to your eye)
local POS_MUL = 0.35   -- how much the gun also slides sideways / up and down, in units per degree

local TAU = math.pi * 2
local amp = 0          -- smoothed amplitude (fades in / out so the sway never snaps)
local lastTime = 0

-- the old version moved the camera from here; make sure no leftover copy of it keeps running after a Lua refresh
hook.Remove("CreateMove", "Static_WeaponSway")

local function Wave(t)
    -- slow breathing (pitch) + a lazy figure-8, two frequencies per axis so it never looks like a loop
    local pitch = math.sin(t * TAU * 0.21) * 0.80 + math.sin(t * TAU * 0.53 + 1.3) * 0.35 + math.sin(t * TAU * 7.1) * 0.04
    local yaw   = math.sin(t * TAU * 0.17 + 0.7) * 0.70 + math.sin(t * TAU * 0.41 + 2.1) * 0.30 + math.sin(t * TAU * 6.3 + 0.4) * 0.04
    return pitch, yaw
end

local function Target(ply, wep)
    local mul = hg_sway_mul:GetFloat()
    if mul <= 0 then return 0 end
    if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return 0 end

    local zoomed = isfunction(wep.IsZoom) and wep:IsZoom()
    local target = (zoomed and AMP_ADS or AMP_HIP) * mul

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
    return target
end

-- returns an angle offset (pitch, yaw, in degrees) and a position offset for the gun, or nothing when there is no sway
function hg.StaticGunSway(wep)
    if not IsValid(wep) then return end
    local ply = wep:GetOwner()
    if not IsValid(ply) or ply ~= LocalPlayer() then return end
    if vgui.CursorVisible() then return end

    local now = RealTime()
    if now ~= lastTime then
        local dt = math.Clamp(now - lastTime, 0, 0.1)
        lastTime = now
        amp = Lerp(math.Clamp(dt * 4, 0, 1), amp, Target(ply, wep))
    end
    if amp < 0.0001 then return end

    local p, y = Wave(now)
    p, y = p * amp, y * amp
    return Angle(p, y, y * 0.25), Vector(0, y * POS_MUL, p * POS_MUL)
end
