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
    ply.AutopsyAdmin = nil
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
-- Context menu actions (admin tools): a death right after a harmful one is credited to whoever used it
-- ---------------------------------------------------------------------------
local ADMIN_WINDOW = 8 -- seconds between the action and the death

-- context menu actions that are written on the timeline (%s = who used it); "harmful" ones also take the blame for a death
local WATCHED = {
    killsilent = {text = "Killed with the context menu by %s", harmful = true},
    removeply = {text = "Removed by %s", harmful = true},
    lobotomize = {text = "Lobotomized by %s", harmful = true},
    break_limb = {text = "Limb broken by %s", harmful = true},
    amputate_limb = {text = "Limb amputated by %s", harmful = true},
    nuggify = {text = "Nuggified by %s", harmful = true},
    slit_throat = {text = "Throat slit by %s", harmful = true},
    heal_basic_wounds = {text = "Basic wounds healed by %s"},
    reset_org = {text = "Organism reset by %s"},
    vomit = {text = "Forced to vomit by %s"},
    freeze = {text = "Frozen by %s"},
    ragdollize = {text = "Ragdolled by %s"},
}

local function WatchInfo(name, prop)
    local info = WATCHED[name]
    if info then return info end
    local label = string.lower(tostring(prop and prop.MenuLabel or name))
    for _, word in ipairs({"kill", "slay", "gib", "explod", "ignite", "dissolve"}) do
        if string.find(label, word, 1, true) then
            return {text = tostring(prop.MenuLabel or name) .. " used by %s", harmful = true}
        end
    end
end

local function MarkAdminAction(target, admin, label, info)
    if not IsValid(target) or not IsValid(admin) then return end
    local victim = target
    if not victim:IsPlayer() and hg and hg.RagdollOwner then victim = hg.RagdollOwner(victim) or victim end
    if not IsValid(victim) or not victim:IsPlayer() then return end -- (using it on yourself counts too)

    local who = PlayerLabel(admin)
    if not victim.AutopsyEvents then ResetLog(victim) end
    if info.harmful then
        victim.AutopsyAdmin = {admin = admin, who = who, what = label, t = CurTime()}
    end
    AddEvent(victim, string.format(info.text, who))
end

-- the property code reads the target out of the net message itself, so the read is watched while it runs
local function WrapProperty(name, prop)
    if prop.AutopsyWrapped or not isfunction(prop.Receive) then return false end
    local info = WatchInfo(name, prop)
    if not info then return false end
    prop.AutopsyWrapped = true
    local original = prop.Receive
    local label = tostring(prop.MenuLabel or name)

    prop.Receive = function(self, length, ply)
        local realRead = net.ReadEntity
        local seen = false
        net.ReadEntity = function(...)
            local ent = realRead(...)
            if not seen then
                seen = true
                MarkAdminAction(ent, ply, label, info)
            end
            return ent
        end
        local ok, err = pcall(original, self, length, ply)
        net.ReadEntity = realRead
        if not ok then error(err, 0) end
    end
    return true
end

local watchedCount = 0
local function WrapProperties()
    if not properties or not istable(properties.List) then return end
    for name, prop in pairs(properties.List) do
        if WrapProperty(name, prop) then watchedCount = watchedCount + 1 end
    end
end
hook.Add("InitPostEntity", "Static_AutopsyWrapProperties", function()
    WrapProperties()
    timer.Simple(10, WrapProperties)
end)
timer.Simple(0, WrapProperties)
timer.Create("Static_AutopsyRewrap", 30, 0, WrapProperties) -- anything added later by another addon

concommand.Add("static_autopsy_props", function(ply)
    if IsValid(ply) and not ply:IsSuperAdmin() then return end
    WrapProperties()
    local lines = {"[Static] autopsy is watching " .. watchedCount .. " context menu actions:"}
    for name, prop in pairs(properties and properties.List or {}) do
        if prop.AutopsyWrapped then lines[#lines + 1] = "  " .. name end
    end
    local text = table.concat(lines, "\n")
    if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, text .. "\n") else print(text) end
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

-- ---------------------------------------------------------------------------
-- Examination: a few plain sentences about what the injuries say happened
-- ---------------------------------------------------------------------------
local function ListText(list)
    if #list <= 1 then return list[1] or "" end
    return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

local function BuildExam(ply, org, findings, lost, dislocated, adminKill)
    local notes = {}
    local function say(text) notes[#notes + 1] = text end

    if adminKill then
        say("Not killed by injuries: " .. adminKill.who .. " used the context menu (" .. adminKill.what .. ")")
        if #findings == 0 then say("No wounds consistent with violence") end
        return notes
    end

    local hits = ply.AutopsyHits or {}
    local kinds, zones, sources, nSources = {}, {}, {}, 0
    for _, hit in ipairs(hits) do
        kinds[hit.kind] = (kinds[hit.kind] or 0) + 1
        if hit.kind == "gunshot" then zones[hit.zone] = (zones[hit.zone] or 0) + 1 end
        local who = hit.attacker or "?"
        if not sources[who] then sources[who] = true nSources = nSources + 1 end
    end
    local last = ply.AutopsyLastDamage
    local blast = kinds.explosion or (last and last.kind == "explosion")

    if blast then
        if #lost > 0 or #findings >= 4 then
            say("Heavy damage suggests an explosion occurred")
        else
            say("Blast trauma suggests an explosion nearby")
        end
    end

    if kinds.gunshot then
        local list = {}
        for zone, n in pairs(zones) do list[#list + 1] = {zone = zone, n = n} end
        table.sort(list, function(a, b) return a.n > b.n end)
        local where = {}
        for i = 1, math.min(#list, 3) do where[#where + 1] = list[i].zone end
        local count = kinds.gunshot
        say(count .. (count == 1 and " gunshot wound" or " gunshot wounds") .. (#where > 0 and (" (" .. table.concat(where, ", ") .. ")") or ""))
        if zones.head and org and ((org.brain or 0) >= 0.6 or (org.skull or 0) >= 1) then
            say("Shot to the head: almost certainly fatal")
        end
    end

    if kinds.blade then say("Cuts and punctures: bladed weapon") end
    if kinds["blunt force"] or kinds.crush then say("Blunt force trauma: heavy impacts") end
    if kinds.fall then say("Injuries match a fall from height") end
    if kinds.burn then say("Burns: fire or heat exposure") end
    if kinds.poison then say("A toxin was involved") end
    if kinds.drowning then say("Drowned") end

    if #lost > 0 and not blast then
        say("Torn or cut away: " .. string.lower(table.concat(lost, ", ")))
    end

    if org and (org.blood or 5000) < 3000 then
        local first = hits[1]
        if first then
            say("Severe blood loss, survived about " .. max(1, floor(CurTime() - first.t)) .. " s after the first wound")
        else
            say("Severe blood loss")
        end
    end

    if #dislocated > 0 then
        say("Dislocated: " .. string.lower(table.concat(dislocated, ", ")) .. " (violent impact or twisting)")
    end

    local flags = ply.AutopsyFlags or {}
    if flags.otrub then say("Lost consciousness before dying") end
    if flags.heart then say("Heart stopped before death") end

    if nSources > 1 then say("Wounds from " .. nSources .. " different sources") end
    if last and last.selfInflicted then say("Wounds look self-inflicted") end

    if #notes == 0 then
        if #findings == 0 and #hits == 0 then
            say("No external injuries, cause unclear")
        else
            say("No single clear event, died of the combined damage")
        end
    end

    for i = #notes, 7, -1 do notes[i] = nil end
    return notes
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
    local weapon = last and last.weapon or nil

    -- killed through the context menu (admin tools): the person who used it gets the credit
    local adminKill = ply.AutopsyAdmin
    if adminKill and (now - adminKill.t) > ADMIN_WINDOW then adminKill = nil end
    if adminKill then
        killer = IsValid(adminKill.admin) and PlayerLabel(adminKill.admin) or adminKill.who
        adminKill.who = killer
        weapon = "Admin Abuse"
        cause, detail = "Admin abuse", "Killed with the context menu by " .. killer .. " (" .. adminKill.what .. ")."
    end

    local exam = BuildExam(ply, org, findings, lost, dislocated, adminKill)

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
        weapon = weapon,
        exam = exam,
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
