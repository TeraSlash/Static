-- Autopsy Report (server): keeps a short log of what hurt a player and, when they die,
-- compiles a report that is sent to that player. Shown in the main menu as "Autopsy Report".
--
-- Cost: one hook that appends a small table per hit (capped), and one 1 s timer that only
-- compares a few booleans per living player. The report itself is built once, on death.

if CLIENT then return end

util.AddNetworkString("Static_AutopsyReport")

local MAX_HITS = 24
local MAX_EVENTS = 24

local CurTime = CurTime
local floor, ceil, max, min, Clamp = math.floor, math.ceil, math.max, math.min, math.Clamp
local IsValid = IsValid

local function PlayerLabel(ply)
    if not IsValid(ply) then return "Unknown" end
    if ply.GetPlayerName then
        local ok, name = pcall(ply.GetPlayerName, ply)
        if ok and isstring(name) and name ~= "" then return name end
    end
    return ply:Nick()
end

local function ResetLog(ply)
    ply.AutopsyHits = {}
    ply.AutopsyEvents = {}
    ply.AutopsyFlags = {}
    ply.AutopsySpawn = CurTime()
    ply.AutopsyLastDamage = nil
end

local function AddEvent(ply, text)
    local events = ply.AutopsyEvents
    if not events then return end
    if #events >= MAX_EVENTS then table.remove(events, 1) end
    events[#events + 1] = {t = CurTime(), text = text}
end

-- ---------------------------------------------------------------------------
-- Hit log
-- ---------------------------------------------------------------------------
local HITGROUP_NAMES = {
    [HITGROUP_HEAD] = "head",
    [HITGROUP_CHEST] = "chest",
    [HITGROUP_STOMACH] = "stomach",
    [HITGROUP_LEFTARM] = "left arm",
    [HITGROUP_RIGHTARM] = "right arm",
    [HITGROUP_LEFTLEG] = "left leg",
    [HITGROUP_RIGHTLEG] = "right leg",
}

local function DamageKind(dmg)
    if dmg:IsDamageType(DMG_BULLET + DMG_BUCKSHOT) then return "gunshot" end
    if dmg:IsDamageType(DMG_BLAST) then return "explosion" end
    if dmg:IsDamageType(DMG_SLASH) then return "blade" end
    if dmg:IsDamageType(DMG_BURN + DMG_SLOWBURN) then return "burn" end
    if dmg:IsDamageType(DMG_FALL) then return "fall" end
    if dmg:IsDamageType(DMG_CRUSH) then return "crush" end
    if dmg:IsDamageType(DMG_CLUB) then return "blunt force" end
    if dmg:IsDamageType(DMG_POISON + DMG_NERVEGAS + DMG_ACID) then return "poison" end
    if dmg:IsDamageType(DMG_DROWN) then return "drowning" end
    return "trauma"
end

local function WeaponLabel(attacker, inflictor)
    local wep = inflictor
    if IsValid(attacker) and attacker:IsPlayer() and (not IsValid(wep) or wep == attacker) then
        wep = attacker:GetActiveWeapon()
    end
    if not IsValid(wep) then return nil end
    if wep:IsPlayer() then return "Bare hands" end
    local name = wep.PrintName
    if isstring(name) and name ~= "" and name ~= "Scripted Weapon" then return name end
    return wep:GetClass()
end

local function AttackerLabel(attacker)
    if not IsValid(attacker) then return nil end
    if attacker:IsPlayer() then return PlayerLabel(attacker) end
    if attacker:IsNPC() then return attacker.PrintName or attacker:GetClass() end
    if attacker:IsWorld() then return nil end
    return attacker:GetClass()
end

hook.Add("HomigradDamage", "Static_AutopsyHits", function(ply, dmg, hitgroup, ent, harm)
    -- hits taken while ragdolled arrive with the ragdoll as the victim
    if IsValid(ply) and not ply:IsPlayer() and hg.RagdollOwner then ply = hg.RagdollOwner(ply) end
    if not IsValid(ply) or not ply:IsPlayer() or not ply:Alive() then return end
    if not ply.AutopsyHits then ResetLog(ply) end
    local hits = ply.AutopsyHits

    local attacker = dmg:GetAttacker()
    local amount = dmg:GetDamage()
    if amount <= 0 then return end

    local last = {
        t = CurTime(),
        dmg = amount,
        kind = DamageKind(dmg),
        zone = HITGROUP_NAMES[hitgroup] or "body",
        attacker = AttackerLabel(attacker),
        weapon = WeaponLabel(attacker, dmg:GetInflictor()),
        selfInflicted = attacker == ply,
    }

    if #hits >= MAX_HITS then table.remove(hits, 1) end
    hits[#hits + 1] = last
    ply.AutopsyLastDamage = last

    if #hits == 1 then AddEvent(ply, "First injury (" .. last.kind .. ", " .. last.zone .. ")") end
end)

hook.Add("OnAmputateLimb", "Static_AutopsyLimbs", function(org, ent, limb)
    local ply = org and org.owner
    if IsValid(ply) and not ply:IsPlayer() and hg.RagdollOwner then ply = hg.RagdollOwner(ply) end
    if not IsValid(ply) or not ply:IsPlayer() or not ply.AutopsyEvents then return end
    AddEvent(ply, "Lost " .. (limb == "larm" and "left arm" or limb == "rarm" and "right arm" or limb == "lleg" and "left leg" or limb == "rleg" and "right leg" or limb))
end)

hook.Add("PlayerSay", "Static_AutopsyLastWords", function(ply, text)
    if isstring(text) and text ~= "" then ply.AutopsyLastWords = string.sub(text, 1, 120) end
end)

for _, name in ipairs({"PlayerInitialSpawn", "PlayerSpawn"}) do
    hook.Add(name, "Static_AutopsyReset_" .. name, function(ply)
        ResetLog(ply)
        if name == "PlayerSpawn" then ply.AutopsyLastWords = nil end
    end)
end

-- state changes the hit log cannot see (passing out, heart stopping, bleeding out)
timer.Create("Static_AutopsyStates", 1, 0, function()
    for _, ply in ipairs(player.GetAll()) do
        local org = ply.organism
        local flags = ply.AutopsyFlags
        if flags and org and ply:Alive() then
            if org.otrub and not flags.otrub then
                flags.otrub = true
                AddEvent(ply, "Lost consciousness")
            elseif not org.otrub and flags.otrub then
                flags.otrub = false
                AddEvent(ply, "Regained consciousness")
            end

            if org.heartstop and not flags.heart then
                flags.heart = true
                AddEvent(ply, "Heart stopped")
            end

            if (org.blood or 5000) < 3000 and not flags.blood then
                flags.blood = true
                AddEvent(ply, "Severe blood loss")
            end
        end
    end
end)

-- ---------------------------------------------------------------------------
-- Report
-- ---------------------------------------------------------------------------
-- zone = where the client draws the numbered marker, label = text in the findings list
local ZONES = {
    {key = "skull", zone = "head", label = "Skull fracture"},
    {key = "brain", zone = "head", label = "Brain damage"},
    {key = "jaw", zone = "head", label = "Jaw injury"},
    {key = "trachea", zone = "neck", label = "Airway damage"},
    {key = "chest", zone = "chest", label = "Chest trauma"},
    {key = "heart", zone = "chest", label = "Heart damage"},
    {key = "lungsL", zone = "chest", label = "Left lung damage", index = 1},
    {key = "lungsR", zone = "chest", label = "Right lung damage", index = 1},
    {key = "stomach", zone = "stomach", label = "Abdominal trauma"},
    {key = "liver", zone = "stomach", label = "Liver damage"},
    {key = "intestines", zone = "stomach", label = "Intestinal damage"},
    {key = "spine1", zone = "chest", label = "Spinal injury (upper)"},
    {key = "spine2", zone = "chest", label = "Spinal injury (mid)"},
    {key = "spine3", zone = "stomach", label = "Spinal injury (lower)"},
    {key = "pelvis", zone = "pelvis", label = "Pelvis fracture"},
    {key = "larm", zone = "larm", label = "Left arm injury"},
    {key = "rarm", zone = "rarm", label = "Right arm injury"},
    {key = "lleg", zone = "lleg", label = "Left leg injury"},
    {key = "rleg", zone = "rleg", label = "Right leg injury"},
}

local LIMBS = {
    {key = "larm", label = "Left arm"},
    {key = "rarm", label = "Right arm"},
    {key = "lleg", label = "Left leg"},
    {key = "rleg", label = "Right leg"},
}

local function Severity(value)
    if not isnumber(value) then return 0 end
    return Clamp(ceil(value * 5), 0, 5)
end

local function CauseOfDeath(org, last)
    if not org then return "Unknown", "No organism data was available." end

    if org.headamputated then return "Decapitation", "The head was severed from the body." end
    if org.torsoamputated then return "Severe trauma", "The torso was severed." end

    if (org.brain or 0) >= 0.6 or (org.skull or 0) >= 1 then
        return "Brain trauma", "Fatal damage to the brain and skull."
    end
    if (org.heart or 0) >= 1 then
        return "Cardiac rupture", "The heart was destroyed."
    end
    if (org.blood or 5000) < 2500 then
        return "Exsanguination", "Fatal blood loss. Bleeding was not stopped in time."
    end
    local o2 = org.o2 and org.o2[1]
    if isnumber(o2) and o2 <= 1 then
        return "Asphyxia", "The brain was starved of oxygen."
    end
    if last then
        if last.kind == "burn" then return "Burns", "Fatal thermal injury." end
        if last.kind == "explosion" then return "Blast trauma", "Fatal injuries from an explosion." end
        if last.kind == "fall" then return "Fall damage", "Fatal injuries from a fall." end
        if last.kind == "poison" then return "Poisoning", "A toxin proved fatal." end
    end
    if (org.shock or 0) >= 40 or (org.pain or 0) >= 80 then
        return "Traumatic shock", "The body could not cope with the injuries."
    end
    return "Multiple injuries", "No single injury was solely responsible."
end

local function BuildReport(ply)
    local org = ply.organism
    local now = CurTime()
    local last = ply.AutopsyLastDamage

    local findings = {}
    if org then
        for _, z in ipairs(ZONES) do
            local value = org[z.key]
            if z.index and istable(value) then value = value[z.index] end
            local sev = Severity(value)
            if sev >= 1 then
                findings[#findings + 1] = {label = z.label, zone = z.zone, sev = sev}
            end
        end
        table.sort(findings, function(a, b) return a.sev > b.sev end)
        for i = #findings, 9, -1 do findings[i] = nil end
        for i, f in ipairs(findings) do f.n = i end
    end

    local lost = {}
    local dislocated = {}
    if org then
        for _, l in ipairs(LIMBS) do
            if org[l.key .. "amputated"] then lost[#lost + 1] = l.label end
            if org[l.key .. "dislocation"] then dislocated[#dislocated + 1] = l.label end
        end
        if org.headamputated then lost[#lost + 1] = "Head" end
    end

    local timeline = {}
    for _, e in ipairs(ply.AutopsyEvents or {}) do
        timeline[#timeline + 1] = {dt = floor((e.t - now) * 10) / 10, text = e.text}
    end
    timeline[#timeline + 1] = {dt = 0, text = "Death"}

    local cause, detail = CauseOfDeath(org, last)

    local killer = last and last.attacker or nil
    if last and last.selfInflicted then killer = "Self" end

    local roundName
    local okRound, mode = pcall(function() return CurrentRound and CurrentRound() end)
    if okRound and istable(mode) then roundName = mode.PrintName or mode.name end

    local pos = ply:GetPos()

    return {
        subject = PlayerLabel(ply),
        steam = ply:Nick(),
        case = string.format("%04d", tonumber(util.CRC(ply:SteamID64() .. tostring(floor(now)))) % 10000),
        time = os.date("%Y-%m-%d %H:%M"),
        map = game.GetMap(),
        round = roundName,
        pos = string.format("%d, %d, %d", pos.x, pos.y, pos.z),
        survived = max(0, floor(now - (ply.AutopsySpawn or now))),
        cause = cause,
        detail = detail,
        killer = killer,
        weapon = last and last.weapon or nil,
        kind = last and last.kind or nil,
        lastZone = last and last.zone or nil,
        hits = #(ply.AutopsyHits or {}),
        wounds = org and (org.bulletwounds or 0) or 0,
        findings = findings,
        lost = lost,
        dislocated = dislocated,
        words = ply.AutopsyLastWords,
        timeline = timeline,
    }
end

-- PlayerDeath runs before the organism is cleared, so the injuries are still readable here
hook.Add("PlayerDeath", "Static_AutopsyCompile", function(ply)
    if not IsValid(ply) or not ply:IsPlayer() then return end

    local ok, report = pcall(BuildReport, ply)
    if not ok then
        ErrorNoHalt("[Static] autopsy report failed: " .. tostring(report) .. "\n")
        return
    end

    net.Start("Static_AutopsyReport")
    net.WriteString(util.TableToJSON(report))
    net.Send(ply)

    ResetLog(ply)
end)
