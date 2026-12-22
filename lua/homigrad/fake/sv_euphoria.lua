-- "Euphoria" ragdolls (server option): ragdolls that react to what happens to them instead of just going limp.
--
--   hg_euphoria           0/1   master switch (default 0 = off, the normal ragdolls)
--   hg_euphoria_strength  0.1-3 how strong the reactions are (default 1)
--   hg_euphoria_corpses   0/1   also let freshly dead bodies twitch / flinch when shot (default 1)
--
-- What it does (all of it is just small velocity nudges on the ragdoll's physics bones, nothing is networked):
--   * flinch     - when you are hit, you curl up (knees to chest, chin down) and a hand goes to the wound
--   * brace      - when falling towards something, the hands reach out to it; if you are about to land head first
--                  the hands go to the head instead
--   * steady head - the head is kept from whipping around while you are conscious
--   * death throes - for a few seconds after death, the limbs spasm and the body jerks when it is hit again
--
-- It only touches ragdolls that nothing else is driving (the normal fake-ragdoll controller marks the ones it is moving
-- with ragdoll.hgDriven), so it does not fight your own ragdoll controls, fall cover, leg kicks, etc.

if CLIENT then return end

local function MakeConVar(name, default, help, min, max)
	if ConVarExists(name) then return GetConVar(name) end

	return CreateConVar(name, default, bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), help, min, max)
end

local cv_on = MakeConVar("hg_euphoria", "0", "Euphoria ragdolls: ragdolls react to hits, falls and death (0 = off)", 0, 1)
local cv_strength = MakeConVar("hg_euphoria_strength", "1", "Euphoria ragdolls: how strong the reactions are", 0.1, 3)
local cv_corpses = MakeConVar("hg_euphoria_corpses", "1", "Euphoria ragdolls: freshly dead bodies also twitch and flinch", 0, 1)

hg = hg or {}

local TICK = 1 / 30
local THROES_TIME = 4         -- seconds after death that a body keeps twitching
local MAX_CORPSES = 24
local DRIVEN_GRACE = 0.2      -- seconds after the normal controller last moved a ragdoll before we may touch it

-- physics bone numbers as used by the fake ragdoll code (hg.realPhysNum translates them for the model in use)
local PELVIS, SPINE, R_ARM, L_ARM, L_FOREARM, L_HAND, R_FOREARM, R_HAND = 0, 1, 2, 3, 4, 5, 6, 7
local R_THIGH, R_CALF, HEAD, L_THIGH, L_CALF, L_FOOT, R_FOOT = 8, 9, 10, 11, 12, 13, 14
local SPASM_BONES = { L_HAND, R_HAND, L_FOREARM, R_FOREARM, L_CALF, R_CALF, L_FOOT, R_FOOT, HEAD, L_ARM, R_ARM }

local corpses = {}            -- [ragdoll] = time of death
local corpseCount = 0

local function Enabled()
	return cv_on:GetBool()
end

local function GetPhys(rag, index)
	-- (ragdolls that bring their own bone list, like the downed NPCs of sv_npc_fake.lua)
	local own = rag.euPhys
	if own then
		local phys = own[index]
		if IsValid(phys) then return phys end

		return
	end

	if not hg.realPhysNum then return end

	local phys = rag:GetPhysicsObjectNum(hg.realPhysNum(rag, index) or 0)
	if IsValid(phys) then return phys end
end

-- pull a bone's velocity towards "toward" (a world point) with the given top speed; k is the blend this tick (0-1)
local function Reach(phys, toward, speed, k)
	if not IsValid(phys) then return end

	local delta = toward - phys:GetPos()
	local dist = delta:Length()
	if dist < 1 then return end

	delta:Mul(math.min(dist * 9, speed) / dist)
	local want = delta
	phys:SetVelocity(LerpVector(k, phys:GetVelocity(), want))
end

local function Flinch(rag, dmg, pos, dir)
	if not IsValid(rag) then return end

	local now = CurTime()
	rag.euFlinchUntil = math.max(rag.euFlinchUntil or 0, now + 0.35 + math.Clamp((dmg or 10) / 60, 0, 0.7))
	rag.euFlinchPos = pos
	rag.euFlinchDir = dir
	rag.euFlinchHit = now
end

-- every hit on a player's body (or on a ragdoll) goes through this hook
hook.Add("HomigradDamage", "HG_Euphoria_Hit", function(victim, dmgInfo, hitgroup, ent)
	if not Enabled() then return end

	local rag
	if IsValid(ent) and ent:GetClass() == "prop_ragdoll" then
		rag = ent
	elseif IsValid(victim) and victim:IsPlayer() then
		rag = IsValid(victim.FakeRagdoll) and victim.FakeRagdoll or (not victim:Alive() and victim.RagdollDeath or nil)
	end

	if not IsValid(rag) then return end

	local dmg = dmgInfo and dmgInfo:GetDamage() or 10
	if dmg < 2 then return end

	local force = dmgInfo:GetDamageForce()
	local dir = force:LengthSqr() > 0 and force:GetNormalized() or nil

	Flinch(rag, dmg, dmgInfo:GetDamagePosition(), dir)
end)

-- remember bodies for a few seconds so they can twitch
hook.Add("PlayerDeath", "HG_Euphoria_Death", function(ply)
	if not Enabled() or not cv_corpses:GetBool() then return end

	timer.Simple(0.05, function()
		if not IsValid(ply) then return end

		local rag = ply.RagdollDeath
		if not IsValid(rag) or corpses[rag] then return end

		if corpseCount >= MAX_CORPSES then
			for r in pairs(corpses) do
				corpses[r] = nil
				corpseCount = corpseCount - 1
				break
			end
		end

		corpses[rag] = CurTime()
		corpseCount = corpseCount + 1
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- the reflexes
---------------------------------------------------------------------------------------------------------------------

local traceData = { mask = MASK_SOLID_BRUSHONLY }
local trace = {}
local traceFilter = {}   -- reused (the trace only needs the two entities to skip)
local EMPTY = {}
local OFF_KNEE, OFF_THIGH, OFF_HEAD, OFF_HAND = Vector(0, 0, 4), Vector(0, 0, -6), Vector(0, 0, 9), Vector(0, 0, 6)
local SIDE_Y = Vector(0, 1, 0)

-- falling towards something: reach out for it, or cover the head when about to land on it
local function Brace(rag, owner, pelvis, strength, k)
	local vel = pelvis:GetVelocity()
	local speed = vel:Length()
	if speed < 140 then return false end

	local pos = pelvis:GetPos()
	traceData.start = pos
	traceData.endpos = pos + vel * 0.3
	traceFilter[1], traceFilter[2] = rag, owner
	traceData.filter = traceFilter
	traceData.output = trace
	util.TraceLine(traceData)
	if not trace.Hit or trace.HitSky then return false end

	local hitPos, normal = trace.HitPos, trace.HitNormal
	local head = GetPhys(rag, HEAD)
	local lHand, rHand = GetPhys(rag, L_HAND), GetPhys(rag, R_HAND)
	local lFore, rFore = GetPhys(rag, L_FOREARM), GetPhys(rag, R_FOREARM)
	local lArm, rArm = GetPhys(rag, L_ARM), GetPhys(rag, R_ARM)
	local top = 260 * strength

	if IsValid(head) and head:GetPos().z < pos.z - 8 and vel.z < -150 then
		-- going in head first: hands over the head
		local target = head:GetPos() + vel:GetNormalized() * 2
		Reach(lHand, target, top, k)
		Reach(rHand, target, top, k)
		Reach(lFore, target, top * 0.7, k)
		Reach(rFore, target, top * 0.7, k)

		return true
	end

	-- otherwise hands out to the surface, one either side
	local side = normal:Cross(vel:GetNormalized())
	if side:LengthSqr() < 0.01 then side = Vector(SIDE_Y) end
	side:Normalize()

	local contact = hitPos + normal * 2
	Reach(lHand, contact - side * 8, top, k)
	Reach(rHand, contact + side * 8, top, k)
	Reach(lFore, contact - side * 7 + normal * 6, top * 0.7, k)
	Reach(rFore, contact + side * 7 + normal * 6, top * 0.7, k)
	Reach(lArm, contact - side * 8 + normal * 12, top * 0.5, k)
	Reach(rArm, contact + side * 8 + normal * 12, top * 0.5, k)

	return true
end

-- a hit: curl up around it
local function DoFlinch(rag, now, strength, k)
	local left = rag.euFlinchUntil and rag.euFlinchUntil - now or 0
	if left <= 0 then return false end

	local fade = math.min(left / 0.25, 1)
	local spine = GetPhys(rag, SPINE)
	local pelvis = GetPhys(rag, PELVIS)
	if not IsValid(spine) or not IsValid(pelvis) then return false end

	local chest = spine:GetPos()
	local power = fade * strength

	-- knees up towards the chest, head down onto it
	local up = chest + (pelvis:GetPos() - chest) * 0.35
	local kneeTo, thighTo = up + OFF_KNEE, chest + OFF_THIGH
	Reach(GetPhys(rag, L_CALF), kneeTo, 190 * power, k)
	Reach(GetPhys(rag, R_CALF), kneeTo, 190 * power, k)
	Reach(GetPhys(rag, L_THIGH), thighTo, 120 * power, k * 0.8)
	Reach(GetPhys(rag, R_THIGH), thighTo, 120 * power, k * 0.8)

	local head = GetPhys(rag, HEAD)
	if IsValid(head) then
		Reach(head, chest + OFF_HEAD, 90 * power, k * 0.6)
	end

	-- hands go to where it hurts (the nearer hand, or both for a hit near the middle of the body)
	local wound = rag.euFlinchPos
	local lHand, rHand = GetPhys(rag, L_HAND), GetPhys(rag, R_HAND)
	if wound and IsValid(lHand) and IsValid(rHand) and wound:DistToSqr(chest) < 90 * 90 then
		local dl, dr = lHand:GetPos():DistToSqr(wound), rHand:GetPos():DistToSqr(wound)
		local near = dl < dr and lHand or rHand
		Reach(near, wound, 230 * power, k)
		if math.abs(dl - dr) < 300 then
			Reach(dl < dr and rHand or lHand, wound, 200 * power, k)
		end
	else
		local handTo = chest + OFF_HAND
		Reach(lHand, handTo, 170 * power, k)
		Reach(rHand, handTo, 170 * power, k)
	end

	-- a small jerk away from the hit
	if rag.euFlinchDir and rag.euFlinchHit and now - rag.euFlinchHit < TICK * 1.5 then
		spine:AddVelocity(rag.euFlinchDir * 40 * strength)
	end

	return true
end

-- keep the head from whipping around
local function SteadyHead(rag, strength, consciousness)
	local head = GetPhys(rag, HEAD)
	if not IsValid(head) then return end

	local av = head:GetAngleVelocity()
	if av:LengthSqr() < 400 then return end

	head:AddAngleVelocity(-av * math.min(0.18 * strength * consciousness, 0.6))
end

-- the body twitches for a while after death, and jerks when it is hit again
local function Throes(rag, deathTime, now, strength, k)
	local age = now - deathTime
	if age > THROES_TIME then return false end

	local decay = 1 - age / THROES_TIME
	local flinching = (rag.euFlinchUntil or 0) > now

	-- random limb spasms (a few per second at first, fewer later)
	if math.random() < 0.45 * decay + (flinching and 0.4 or 0) then
		local phys = GetPhys(rag, SPASM_BONES[math.random(#SPASM_BONES)])
		if IsValid(phys) then
			phys:AddVelocity(VectorRand() * math.Rand(30, 95) * strength * (0.4 + decay * 0.6))
		end
	end

	if flinching then
		DoFlinch(rag, now, strength * 0.8, k)
	end

	return true
end

local acc = 0

hook.Add("Think", "HG_Euphoria", function()
	if not Enabled() then
		if next(corpses) then
			corpses = {}
			corpseCount = 0
		end

		return
	end

	acc = acc + FrameTime()
	if acc < TICK then return end
	acc = math.min(acc - TICK, TICK)

	local now = CurTime()
	local strength = cv_strength:GetFloat()
	local k = 1 - math.exp(-9 * TICK * math.max(strength, 0.5))

	-- conscious players that are on the floor as ragdolls
	for ply, rag in pairs(hg.ragdollFake or EMPTY) do
		if not IsValid(ply) or not IsValid(rag) or ply.FakeRagdoll ~= rag then continue end
		if not ply:Alive() then continue end

		local org = ply.organism
		if not org or not org.alive or org.otrub or (org.consciousness or 1) < 0.35 then continue end
		if now - (rag.hgDriven or 0) < DRIVEN_GRACE then continue end

		local pelvis = GetPhys(rag, PELVIS)
		if not IsValid(pelvis) then continue end

		local power = strength * (org.consciousness or 1)

		if not DoFlinch(rag, now, power, k) then
			Brace(rag, ply, pelvis, power, k)
		end

		SteadyHead(rag, strength, org.consciousness or 1)
	end

	-- bodies of the recently dead
	if cv_corpses:GetBool() then
		for rag, deathTime in pairs(corpses) do
			if not IsValid(rag) or now - deathTime > THROES_TIME + 1 then
				corpses[rag] = nil
				corpseCount = corpseCount - 1
				continue
			end

			Throes(rag, deathTime, now, strength, k)
		end
	end
end)

-- console helper for admins: hg_euphoria_status
concommand.Add("hg_euphoria_status", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local msg = string.format("[Static] Euphoria ragdolls: %s, strength %.2f, corpses %s",
		Enabled() and "ON" or "OFF", cv_strength:GetFloat(), cv_corpses:GetBool() and "on" or "off")

	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)

-- for other systems that want the same reflexes on a ragdoll they drive themselves (sv_npc_fake.lua: downed NPCs)
hg.Euphoria = {
	GetPhys = GetPhys,
	Reach = Reach,
	Flinch = Flinch,
	DoFlinch = DoFlinch,
	Brace = Brace,
	SteadyHead = SteadyHead,
}
