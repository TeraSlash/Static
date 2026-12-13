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
--
-- TWO STYLES (settings > Weapons > "Old gun sway & recoil", console: hg_old_gun_sway):
--   0 (default) NEW: the gun trails behind when you turn (aim delay) and catches up with a little overshoot, a slow passive
--               drift, and every shot kicks the gun up / back / rolled in one smooth spring that settles quickly.
--   1  OLD: the earlier version (idle figure-8 drift + a random wobble that "pops" after a shot).

hg = hg or {}

local hg_sway_mul = CreateClientConVar("hg_sway_mul", "1", true, false, "Weapon sway amount (1 = default, 0 = off)", 0, 10)

-- how much of the gun's visual kick you get when NOT aiming down sights (1 = the old amount, 0.5 = half, 0 = none)
local hg_hip_recoil = CreateClientConVar("hg_hip_recoil_mul", "0.55", true, false, "Visual gun kick while hipfiring (1 = default, lower = calmer)", 0, 2)
local function IsPistol(wep)
    return isfunction(wep.IsPistolHoldType) and wep:IsPistolHoldType() or false
end

local hg_old_sway = CreateClientConVar("hg_old_gun_sway", "0", true, false, "Use the old gun sway / recoil instead of the new one (1 = old)", 0, 1)

-- pistols keep their normal hipfire kick (only rifles / SMGs etc. get the calmer one)
function hg.StaticHipRecoilMul(wep)
    if IsValid(wep) and IsPistol(wep) then return 1 end
    -- new style: the spring kick below adds the rotation, so the base's own hip kick is only trimmed a little
    if not hg_old_sway:GetBool() then return 0.8 end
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
local EMPTY = {}
-- the weapon base only reads these (it Add()s them into its own angle / vector), so one pair is reused instead of two new
-- objects every frame
local outAng, outVec = Angle(), Vector()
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

-- how unsteady the gun is right now (1 = normal; lower when steady, higher when running / tired / hurt)
local function SwayFactor(ply, wep)
    local target = 1

    local org = ply.organism or EMPTY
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

local function Target(ply, wep)
    local mul = hg_sway_mul:GetFloat()
    if mul <= 0 then return 0, 0 end
    if not IsValid(ply) or not ply:Alive() or IsValid(ply.FakeRagdoll) then return 0, 0 end

    local zoomed = isfunction(wep.IsZoom) and wep:IsZoom()
    local target = SwayFactor(ply, wep)
    -- returns (idle amplitude, amplitude of one shot's wobble)
    return target * (zoomed and AMP_ADS or AMP_HIP) * mul, target * (zoomed and POP_ADS or (IsPistol(wep) and POP_HIP_PISTOL or POP_HIP)) * mul
end

-- returns an angle offset (pitch, yaw, in degrees) and a position offset for the gun, or nothing when there is no sway
local function OldGunSway(wep)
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
    outAng:SetUnpacked(p, y, y * 0.25)
    outVec:SetUnpacked(0, y * POS_MUL, p * POS_MUL)
    return outAng, outVec
end


-- ---------------------------------------------------------------------------------------------------------------------
-- NEW STYLE
-- ---------------------------------------------------------------------------------------------------------------------
-- Everything is a little spring (x'' = -w^2 x - 2 z w x'), so the gun eases back instead of snapping, and a hard shove
-- (a shot, a quick turn) overshoots slightly before it settles.
--   lag   the gun trails behind the camera when you turn / look (the "aim delay")
--   kick  one shot's kick: muzzle up, gun back, a little roll and yaw
--   amp   the slow passive drift (stronger while moving, tired or hurt - see Target())

local NEW_AMP_HIP = 0.35       -- degrees of passive drift at the hip
local NEW_AMP_ADS = 0.45       -- ... while aiming down sights
-- (numbers fitted to the reference clip: the gun is a spring that follows the camera)
local LAG_GAIN_HIP, LAG_GAIN_ADS = 0.6, 1.4   -- how much of a camera turn the gun stays behind (degrees per degree)
local LAG_MAX_HIP, LAG_MAX_ADS = 10, 10         -- the most it can trail (degrees)
local LAG_W_HIP, LAG_W_ADS = 13, 12                -- how fast it catches up: hip = quick and clean, aiming = loose
local LAG_Z_HIP, LAG_Z_ADS = 0.9, 0.7            -- how much it overshoots (low = swings past and drifts back)
local KICK_W, KICK_Z = 22, 0.62                  -- how snappy a shot's kick is / how much it bounces
local KICK_PITCH, KICK_ROLL, KICK_YAW, KICK_BACK, KICK_UP = 3.4, 2.4, 0.8, 0.9, 0.45  -- size of one hip shot (degrees / units)
local KICK_ADS_MUL = 0.5                         -- ... while aiming down sights
local KICK_PISTOL_MUL = 1.5                      -- pistols kick harder
local KICK_PITCH_MAX, KICK_ROLL_MAX, KICK_BACK_MAX, KICK_UP_MAX = 10, 8, 3, 1.5
local KICK_IMPULSE = 1 / 0.48                     -- spring speed that gives a shot its full size
local NEW_POS_MUL = 0.12
local LAG_PITCH_MUL = 0.6   -- up/down lag is weaker than left/right lag
local LAG_FILTER = 0.045    -- seconds: smooths mouse steps so the gun doesn't jitter

local ns = {
    amp = 0, lastTime = 0,
    lagP = 0, lagY = 0, lagVP = 0, lagVY = 0, fP = 0, fY = 0,
    kP = 0, kY = 0, kR = 0, kB = 0, kU = 0, kVP = 0, kVY = 0, kVR = 0, kVB = 0, kVU = 0,
    lastWep = nil, lastShot = nil, eyeP = nil, eyeY = nil, zoomed = false, active = false,
}

local function Spring(x, v, w, z, dt)
    v = v + (-w * w * x - 2 * z * w * v) * dt
    return x + v * dt, v
end

local function NewGunSway(wep)
    if not IsValid(wep) then return end
    local ply = wep:GetOwner()
    if not IsValid(ply) or ply ~= LocalPlayer() then return end
    if vgui.CursorVisible() then return end

    local now = RealTime()
    if now ~= ns.lastTime then
        if now - ns.lastTime > 0.25 then ns.eyeP = nil end -- (picked the gun up again: don't count the turn made meanwhile)
        local dt = math.Clamp(now - ns.lastTime, 0, 0.1)
        ns.lastTime = now

        local mul = hg_sway_mul:GetFloat()
        local zoomed = isfunction(wep.IsZoom) and wep:IsZoom()
        ns.zoomed = zoomed
        local alive = IsValid(ply) and ply:Alive() and not IsValid(ply.FakeRagdoll)

        -- a shot was fired (wep.lastShoot changes every time the gun fires)
        if wep ~= ns.lastWep then
            ns.lastWep, ns.lastShot = wep, wep.lastShoot
        elseif wep.lastShoot ~= ns.lastShot then
            ns.lastShot = wep.lastShoot
            if mul > 0 and alive then
                local k = (zoomed and KICK_ADS_MUL or 1) * (IsPistol(wep) and KICK_PISTOL_MUL or 1) * mul
                ns.kVP = ns.kVP - KICK_PITCH * k * KICK_W * KICK_IMPULSE                       -- muzzle up
                ns.kVR = ns.kVR + KICK_ROLL * k * KICK_W * KICK_IMPULSE * math.Rand(0.7, 1.2)   -- rolls the same way each time
                ns.kVY = ns.kVY + KICK_YAW * k * KICK_W * KICK_IMPULSE * math.Rand(-1, 1)
                ns.kVB = ns.kVB - KICK_BACK * k * KICK_W * KICK_IMPULSE                         -- slides back
                ns.kVU = ns.kVU + KICK_UP * k * KICK_W * KICK_IMPULSE                           -- whole gun (stock too) lifts slightly
                -- the camera lifts a little with it (hg_sway_shake, 0 = off)
                local shake = hg_sway_shake:GetFloat() * mul
                if shake > 0 and isfunction(ViewPunch2) then
                    local c = SHAKE_SHOT * shake * (zoomed and 0.6 or 1)
                    ViewPunch2(Angle(-c, math.Rand(-0.4, 0.4) * c, math.Rand(-0.5, 0.5) * c))
                end
            end
        end

        -- aim delay: the gun stays behind when the camera turns
        local eye = ply:EyeAngles()
        if ns.eyeP then
            local dP, dY = math.AngleDifference(eye.p, ns.eyeP), math.AngleDifference(eye.y, ns.eyeY)
            if math.abs(dP) < 45 and math.abs(dY) < 45 and mul > 0 and alive and dt > 0 then
                -- turn speed, smoothed (raw per-frame mouse steps make the gun twitch)
                local a = 1 - math.exp(-dt / LAG_FILTER)
                ns.fP = ns.fP + (dP / dt - ns.fP) * a
                ns.fY = ns.fY + (dY / dt - ns.fY) * a
                local gain = (zoomed and LAG_GAIN_ADS or LAG_GAIN_HIP) * mul
                local max = (zoomed and LAG_MAX_ADS or LAG_MAX_HIP) * math.max(mul, 1)
                ns.lagP = math.Clamp(ns.lagP - ns.fP * dt * gain * (zoomed and 0.85 or LAG_PITCH_MUL), -max * 1.5, max * 1.5)
                ns.lagY = math.Clamp(ns.lagY - ns.fY * dt * gain, -max * 1.5, max * 1.5)
            else
                ns.fP, ns.fY = 0, 0
            end
        end
        ns.eyeP, ns.eyeY = eye.p, eye.y

        -- springs (two small steps when a frame was long, so the spring stays stable)
        local steps = math.min(math.ceil(dt / 0.012), 8)
        if steps < 1 then steps = 1 end
        local h = dt / steps
        local lagW = zoomed and LAG_W_ADS or LAG_W_HIP
        local lagZ = zoomed and LAG_Z_ADS or LAG_Z_HIP
        -- once the camera stops turning, damp harder so the gun settles instead of rocking back and forth
        local still = 1 - math.Clamp((math.abs(ns.fP) + math.abs(ns.fY)) / 8, 0, 1)
        lagZ = lagZ + (1.0 - lagZ) * still
        local lagZP = math.max(lagZ, 0.95) -- up/down never rings
        for _ = 1, steps do
            ns.lagP, ns.lagVP = Spring(ns.lagP, ns.lagVP, lagW, lagZP, h)
            ns.lagY, ns.lagVY = Spring(ns.lagY, ns.lagVY, lagW, lagZ, h)
            ns.kP, ns.kVP = Spring(ns.kP, ns.kVP, KICK_W, KICK_Z, h)
            ns.kY, ns.kVY = Spring(ns.kY, ns.kVY, KICK_W, KICK_Z, h)
            ns.kR, ns.kVR = Spring(ns.kR, ns.kVR, KICK_W, KICK_Z, h)
            ns.kB, ns.kVB = Spring(ns.kB, ns.kVB, KICK_W, KICK_Z, h)
            ns.kU, ns.kVU = Spring(ns.kU, ns.kVU, KICK_W, KICK_Z, h)
        end
        ns.kP = math.Clamp(ns.kP, -KICK_PITCH_MAX, KICK_PITCH_MAX)
        ns.kR = math.Clamp(ns.kR, -KICK_ROLL_MAX, KICK_ROLL_MAX)
        ns.kB = math.Clamp(ns.kB, -KICK_BACK_MAX, KICK_BACK_MAX)
        ns.kU = math.Clamp(ns.kU, -KICK_UP_MAX, KICK_UP_MAX)

        -- passive drift amplitude (fades in / out)
        local idle = 0
        if alive and mul > 0 then
            idle = SwayFactor(ply, wep) * (zoomed and NEW_AMP_ADS or NEW_AMP_HIP) * mul
        end
        ns.amp = Lerp(math.Clamp(dt * 4, 0, 1), ns.amp, idle)

        -- the final offsets are worked out once per frame (the base may ask more than once)
        ns.active = ns.amp >= 0.0001 or math.abs(ns.lagP) + math.abs(ns.lagY) + math.abs(ns.kP) + math.abs(ns.kR) + math.abs(ns.kB) + math.abs(ns.kU) >= 0.002
        if ns.active then
            local p, y = Wave(now)
            p, y = p * ns.amp, y * ns.amp
            -- soft limit (eases into the maximum instead of hitting a wall)
            local lmax = (zoomed and LAG_MAX_ADS or LAG_MAX_HIP) * math.max(mul, 1)
            local lagP = lmax * math.tanh(ns.lagP / lmax)
            local lagY = lmax * math.tanh(ns.lagY / lmax)
            local pitch = p + lagP + ns.kP   -- + = muzzle down, - = muzzle up
            local yaw = y + lagY + ns.kY     -- + = muzzle to the left
            local roll = y * 0.25 - lagY * 0.15 + ns.kR  -- banks a little into a turn
            -- NOTE: the weapon base applies AdditionalAng2 / AdditionalPos2 in a frame that is rolled 90 degrees, so the slots are
            --   Ang2: [1] = sideways (+ = muzzle left), [2] = up/down (+ = muzzle UP), [3] = roll
            --   Pos2: [1] = forward/back, [2] = up/down (+ = up), [3] = sideways (+ = right)
            -- (the base's own recoil and walk bob use them the same way)
            outAng:SetUnpacked(yaw, -pitch, roll)
            outVec:SetUnpacked(ns.kB, -(p + lagP) * NEW_POS_MUL + ns.kU, -(y + lagY) * NEW_POS_MUL)
        end
    end

    if not ns.active then return end
    return outAng, outVec
end

-- the weapon base asks this: returns an angle offset and a position offset for the gun (or nothing)
function hg.StaticGunSway(wep)
    if hg_old_sway:GetBool() then return OldGunSway(wep) end
    return NewGunSway(wep)
end
