-- More weapon sway: the GUN itself drifts in your hands (breathing + a slow figure-8 + a tiny tremor). Your camera is
-- NOT moved by this; you just have to keep re-aiming the gun.
--
--   hg_sway_mul   1 = default amount, 2 = twice as much, 0 = off      (saved, client side)
--
-- Idle: almost nothing at the hip (so the arms don't look like they're twitching), a real drift while aiming down sights.
-- Hipfire also kicks less (hg_hip_recoil_mul, default 0.55) - except pistols, which keep their normal hipfire.
-- Pistols only: aiming in keeps the wobble a bit longer.
-- After firing: the gun "pops" into a wobble that settles back down over a second or two (more shots in a row = more wobble).
--
-- It is steadier when: holding your breath, resting the gun on something, crouching, standing still.
-- It is worse when: running / moving, low stamina, injured arms.
--
-- Each shot also gives the camera a small shake (hg_sway_shake, 0 = off).
--
-- The weapon base (SWEP:GetAdditionalValues) asks for the current offset through hg.StaticGunSway(wep).

hg = hg or {}

local hg_sway_mul = CreateClientConVar("hg_sway_mul", "1", true, false, "Weapon sway amount (1 = default, 0 = off)", 0, 10)

-- how much of the gun's visual kick you get when NOT aiming down sights (1 = the old amount, 0.5 = half, 0 = none)
local hg_hip_recoil = CreateClientConVar("hg_hip_recoil_mul", "0.55", true, false, "Visual gun kick while hipfiring (1 = default, lower = calmer)", 0, 2)
local function IsPistol(wep)
    return isfunction(wep.IsPistolHoldType) and wep:IsPistolHoldType() or false
end

-- pistols keep their normal hipfire kick (only rifles / SMGs etc. get the calmer one)
function hg.StaticHipRecoilMul(wep)
    if IsValid(wep) and IsPistol(wep) then return 1 end
    return hg_hip_recoil:GetFloat()
end

-- small camera shake that goes with the wobble (the camera only shakes, your aim is not moved). 0 = off
local hg_sway_shake = CreateClientConVar("hg_sway_shake", "1", true, false, "Camera shake after firing (1 = default, 0 = off)", 0, 5)
local SHAKE_SHOT = 0.35   -- camera kick per shot
local nextShake = 0

local AMP_HIP = 0.25   -- degrees of idle drift at the hip (very little)
local AMP_ADS = 0.9    -- degrees of idle drift while aiming down sights
local POP_HIP = 0.8    -- degrees of extra wobble right after a shot at the hip
local POP_HIP_PISTOL = 1.6  -- pistols keep the bigger hip wobble
local POP_ADS = 0.8    -- ... and while aiming down sights
local POP_ADS_PISTOL_DECAY = 0.65  -- pistols only: the wobble lasts longer while aiming in (1 = same as everything else, lower = lasts longer)
local POP_MAX = 2.5    -- how many shots worth of wobble can stack up
local POP_DECAY = 3.5  -- how fast the wobble settles (higher = settles faster)
local POS_MUL = 0.35   -- how much the gun also slides sideways / up and down, in units per degree

local TAU = math.pi * 2
local amp = 0          -- smoothed idle amplitude (fades in / out so the sway never snaps)
local pop = 0          -- wobble left over from recent shots
local lastTime = 0
local lastWep, lastShot

-- the old version moved the camera from here; make sure no leftover copy of it keeps running after a Lua refresh
hook.Remove("CreateMove", "Static_WeaponSway")

local function Wave(t)
    -- slow breathing (pitch) + a lazy figure-8, two frequencies per axis so it never looks like a loop
    local pitch = math.sin(t * TAU * 0.21) * 0.80 + math.sin(t * TAU * 0.53 + 1.3) * 0.35 + math.sin(t * TAU * 7.1) * 0.04
    local yaw   = math.sin(t * TAU * 0.17 + 0.7) * 0.70 + math.sin(t * TAU * 0.41 + 2.1) * 0.30 + math.sin(t * TAU * 6.3 + 0.4) * 0.04
    return pitch, yaw
end

local function PopWave(t)
    -- quicker, bigger wobble than the idle drift; it is multiplied by `pop`, which fades out
    return math.sin(t * TAU * 2.1) * 0.8 + math.sin(t * TAU * 3.4 + 0.9) * 0.4,
           math.sin(t * TAU * 1.7 + 1.9) * 0.8 + math.sin(t * TAU * 2.9 + 0.3) * 0.4
end

local function Target(ply, wep)
    local mul = hg_sway_mul:GetFloat()
    if mul <= 0 then return 0, 0 end
    if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return 0, 0 end

    local zoomed = isfunction(wep.IsZoom) and wep:IsZoom()
    local target = 1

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
    -- returns (idle amplitude, amplitude of one shot's wobble)
    return target * (zoomed and AMP_ADS or AMP_HIP) * mul, target * (zoomed and POP_ADS or (IsPistol(wep) and POP_HIP_PISTOL or POP_HIP)) * mul
end

-- returns an angle offset (pitch, yaw, in degrees) and a position offset for the gun, or nothing when there is no sway
function hg.StaticGunSway(wep)
    if not IsValid(wep) then return end
    local ply = wep:GetOwner()
    if not IsValid(ply) or ply ~= LocalPlayer() then return end
    if vgui.CursorVisible() then return end

    local now = RealTime()

    -- a shot was fired: the wobble pops up (wep.lastShoot is set every time the gun fires)
    if wep ~= lastWep then
        lastWep, lastShot = wep, wep.lastShoot
    elseif wep.lastShoot ~= lastShot then
        lastShot = wep.lastShoot
        pop = math.min(pop + 1, POP_MAX)

        local shake = hg_sway_shake:GetFloat() * hg_sway_mul:GetFloat()
        if shake > 0 and isfunction(ViewPunch2) then
            local k = SHAKE_SHOT * shake * ((isfunction(wep.IsZoom) and wep:IsZoom()) and 0.6 or 1)
            ViewPunch2(Angle(math.Rand(-1, 1) * k, math.Rand(-1, 1) * k, math.Rand(-1, 1) * k * 1.5))
        end
    end

    -- while the wobble lasts the camera trembles a little too (about 20 times a second, fading with the wobble)
    if pop > 0.15 and now >= nextShake and isfunction(ViewPunch2) then
        nextShake = now + 0.05
        local k = pop * 0.1 * hg_sway_shake:GetFloat() * hg_sway_mul:GetFloat()
        if k > 0 then
            ViewPunch2(Angle(math.Rand(-1, 1) * k, math.Rand(-1, 1) * k, math.Rand(-1, 1) * k * 1.5))
        end
    end

    local idle, popAmp = 0, 0
    if now ~= lastTime then
        local dt = math.Clamp(now - lastTime, 0, 0.1)
        lastTime = now
        idle, popAmp = Target(ply, wep)
        amp = Lerp(math.Clamp(dt * 4, 0, 1), amp, idle)
        local decay = POP_DECAY
        if isfunction(wep.IsZoom) and wep:IsZoom() and IsPistol(wep) then decay = decay * POP_ADS_PISTOL_DECAY end
        pop = pop * math.exp(-decay * dt)
        wep.StaticPopAmp = popAmp
    end
    popAmp = wep.StaticPopAmp or 0
    if amp < 0.0001 and pop < 0.001 then return end

    local p, y = Wave(now)
    local pp, py = PopWave(now)
    p = p * amp + pp * pop * popAmp
    y = y * amp + py * pop * popAmp
    return Angle(p, y, y * 0.25), Vector(0, y * POS_MUL, p * POS_MUL)
end
