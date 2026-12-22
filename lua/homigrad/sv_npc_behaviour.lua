-- NPCs that react to what their organism says.
--
-- The HL2 NPCs listed in sv_npcstuff.lua (metrocops, Combine soldiers, citizens) already get an organism (blood, pain, limbs ...).
-- This file makes them act on it, a few times a second:
--
--   * hurt legs        -> they limp (slower); both legs broken -> they cannot walk any more but keep shooting
--   * hurt right arm   -> they drop their weapon; a hurt left arm / lots of pain / low consciousness -> worse aim
--   * morale           -> pain, blood loss, low consciousness or low health make them run from their enemy,
--                         and when it gets really bad they drop the weapon and give up
--   * getting hit      -> they flinch and get pushed by the shot; hits over the hg_npcfake_*_dmg limits knock them to the ground
--                         (sv_npc_fake.lua: an active ragdoll with their organism, they get up again afterwards)
--   * bleeding out     -> there is no shock for these NPCs (org.noShock), blood loss shows as weakness first
--                         (slower, worse aim, scared) and the normal organism still takes them down when they pass out
--
--   hg_npc_behaviour   0/1   master switch (default 1)
--   hg_npc_surrender   0/1   NPCs may give up (default 1)
--   hg_npc_reactions   0/1   flinching / being pushed by hits (default 1)
--   hg_npc_knockdown   0/1   falling to the ground (default 1, see sv_npc_fake.lua for all the settings of that)
--   hg_npc_state             (super admin) prints the organism and behaviour of the NPC you look at
--   hg_npc_test <what>       (super admin) hurts the NPC you look at: rarm larm lleg rleg pain blood, or "down" / "flinch"
--
-- Every number that decides something is in the "tuning" block, so it can be changed in one place.

if CLIENT then return end

local cv_on = ConVarExists("hg_npc_behaviour") and GetConVar("hg_npc_behaviour") or CreateConVar("hg_npc_behaviour", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), "NPC reactions to their organism (limping, dropping weapons, fleeing, surrendering)", 0, 1)
local cv_surrender = ConVarExists("hg_npc_surrender") and GetConVar("hg_npc_surrender") or CreateConVar("hg_npc_surrender", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), "NPCs may give up when they are badly hurt", 0, 1)

local cv_react = ConVarExists("hg_npc_reactions") and GetConVar("hg_npc_reactions") or CreateConVar("hg_npc_reactions", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), "NPCs flinch and get pushed when they are shot", 0, 1)
local cv_knock = ConVarExists("hg_npc_knockdown") and GetConVar("hg_npc_knockdown") or CreateConVar("hg_npc_knockdown", "1", bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), "NPCs fall to the ground (ragdoll) when they are hit hard", 0, 1)

local cv_tough = GetConVar("hg_toughnpcs")  -- (made in sv_npcstuff.lua, may not exist yet when this file loads: looked up when needed)

---------------------------------------------------------------------------------------------------------------------
-- tuning
---------------------------------------------------------------------------------------------------------------------

-- courage: how much hurt it takes before they break (1 = normal, higher = tougher)
local classes = {
	npc_combine_s   = { courage = 1.4 },
	npc_metropolice = { courage = 1.0 },
	npc_citizen     = { courage = 0.6 },
	npc_barney      = { courage = 1.2 },
	npc_alyx        = { courage = 1.3 },
	npc_monk        = { courage = 1.0 },
}

-- the other humanoid NPCs that have an organism (sv_npcstuff.lua, hg_npc_extended / hg_npc_extra_classes)
local defaultConfig = { courage = 0.5 }

local function ConfigOf(class)
	local cfg = classes[class]
	if cfg then return cfg end

	if hg.IsExtendedNPC and hg.IsExtendedNPC(class) then return defaultConfig end
end

local PAIN_SCARED       = 0.35  -- pain as a fraction of the pain limit (org.pain_turn) at which an NPC gets scared
local CONSCIOUS_SCARED  = 0.35  -- how much consciousness may be lost
local BLOOD_SCARED      = 0.30  -- how much of the blood may be lost (blood is 5000 when healthy)
local HEALTH_SCARED     = 0.60  -- how much of the health may be lost
local SURRENDER_AT      = 2.0   -- fear (1 = scared) at which an NPC gives up

local LEG_LIMP          = 0.5   -- leg damage at which they limp
local LEG_BROKEN        = 1.0   -- leg damage at which that leg is no use at all
local ARM_DROP          = 0.8   -- right arm damage at which the weapon is dropped
local ARM_WEAK          = 0.5   -- left arm damage at which the aim gets worse

local LIMP_RATE         = 0.75
local BAD_LIMP_RATE     = 0.6
local WEAK_RATE_MUL     = 0.85  -- low blood / consciousness

local THINK_STEP        = 0.2   -- secs between two looks at an NPC (the organism ticks every 0.1)
local FLEE_STEP         = 1.5   -- secs between two "run away" orders

-- hits
local FLINCH_BIG_DAMAGE  = 20    -- damage from which the flinch is the big one
local FLINCH_STEP        = 0.9   -- secs between two flinches
local PUSH_MIN, PUSH_MAX = 90, 380 -- how hard a shot pushes (units/s), grows with the damage

local NORMAL_BLOOD = 5000

local function Toughness()
	cv_tough = cv_tough or GetConVar("hg_toughnpcs")

	return cv_tough and cv_tough:GetBool()
end

---------------------------------------------------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------------------------------------------------

local function Clamp01(x) return math.Clamp(x, 0, 1) end

local function LegValue(org, side)
	if org[side .. "legamputated"] then return 1 end

	local v = org[side .. "leg"] or 0
	if org[side .. "legdislocation"] then v = math.max(v, LEG_LIMP) end

	return v
end

local function ArmValue(org, side)
	if org[side .. "armamputated"] then return 1 end

	local v = org[side .. "arm"] or 0
	if org[side .. "armdislocation"] then v = math.max(v, ARM_WEAK) end

	return v
end

local function DropWeapon(npc)
	local wep = npc:GetActiveWeapon()
	if IsValid(wep) then
		npc:DropWeapon(wep)
	end

	-- no picking another one up
	npc:CapabilitiesRemove(CAP_USE_WEAPONS)
end

local function Enemy(npc)
	local enemy = npc:GetEnemy()
	if IsValid(enemy) then return enemy end
end

-- afraid of everything that was hostile to it
local function FearEnemies(npc)
	for _, ply in ipairs(player.GetAll()) do
		npc:AddEntityRelationship(ply, D_FR, 99)
	end

	local enemy = Enemy(npc)
	if enemy then npc:AddEntityRelationship(enemy, D_FR, 99) end
end

local function StateOf(npc)
	local st = npc.hgNPCState
	if not st then
		st = {
			nextThink = 0,
			nextFlee = 0,
			nextFlinch = 0,
			nextKnock = 0,
			proficiency = npc:GetCurrentWeaponProficiency(),
			rate = nil,
		}
		npc.hgNPCState = st
	end

	return st
end

---------------------------------------------------------------------------------------------------------------------
-- the think
---------------------------------------------------------------------------------------------------------------------

local function Think(owner, org, timeValue)
	if not cv_on:GetBool() then return end
	if not owner:IsNPC() or not org.fakePlayer or not org.alive then return end

	local cfg = ConfigOf(owner:GetClass())
	if not cfg then return end

	-- the organism of these NPCs does not use shock (see sv_pain.lua)
	org.noShock = true

	local now = CurTime()
	local st = StateOf(owner)

	if st.nextThink > now then return end
	st.nextThink = now + THINK_STEP

	local health = owner:Health()
	if health <= 0 then return end

	---------------------------------------------------------------------------------------------------- how bad is it
	local courage = cfg.courage

	local painLimit = math.max(org.pain_turn or 120, 1)
	local pain = (org.pain or 0) / painLimit
	local consciousnessLoss = 1 - Clamp01(org.consciousness or 1)
	local bloodLoss = 1 - Clamp01((org.blood or NORMAL_BLOOD) / NORMAL_BLOOD)
	local healthLoss = 1 - Clamp01(health / math.max(owner:GetMaxHealth(), 1))

	local fear = math.max(
		pain / (PAIN_SCARED * courage),
		consciousnessLoss / (CONSCIOUS_SCARED * courage),
		bloodLoss / (BLOOD_SCARED * courage),
		healthLoss / (HEALTH_SCARED * courage)
	)

	local lleg, rleg = LegValue(org, "l"), LegValue(org, "r")
	local larm, rarm = ArmValue(org, "l"), ArmValue(org, "r")

	local legWorst = math.max(lleg, rleg)
	local crippled = lleg >= LEG_BROKEN and rleg >= LEG_BROKEN
	local weak = consciousnessLoss > 0.3 or bloodLoss > 0.25

	---------------------------------------------------------------------------------------------------- legs
	local base = Toughness() and 2 or 1
	local rate = base

	if legWorst >= LEG_LIMP then
		rate = base * ((legWorst >= LEG_BROKEN) and BAD_LIMP_RATE or LIMP_RATE)
	end

	if weak then rate = rate * WEAK_RATE_MUL end

	-- (set again every look: an animation change can bring the old speed back)
	if rate ~= base or (st.rate and st.rate ~= base) then
		owner:SetPlaybackRate(rate)
		st.rate = rate
	end

	if crippled and not st.crippled then
		st.crippled = true
		owner:CapabilitiesRemove(CAP_MOVE_GROUND)
		owner:SetSchedule(SCHED_COMBAT_STAND)
	elseif not crippled and st.crippled then
		-- (the leg healed up again)
		st.crippled = false
		owner:CapabilitiesAdd(CAP_MOVE_GROUND)
	end

	---------------------------------------------------------------------------------------------------- arms
	local weaponLost = st.weaponDropped

	if not weaponLost and rarm >= ARM_DROP then
		st.weaponDropped = true
		weaponLost = true
		DropWeapon(owner)
	end

	---------------------------------------------------------------------------------------------------- aim
	local proficiency = st.proficiency
	if pain > PAIN_SCARED * 0.6 or larm >= ARM_WEAK or weak or rarm >= ARM_WEAK then
		proficiency = math.max(proficiency - 1, 0)
	end
	if fear >= 1 then proficiency = 0 end

	if st.appliedProficiency ~= proficiency then
		st.appliedProficiency = proficiency
		owner:SetCurrentWeaponProficiency(proficiency)
	end

	---------------------------------------------------------------------------------------------------- morale
	if st.surrendered then return end

	local scared = fear >= 1 or weaponLost

	if scared and cv_surrender:GetBool() and (fear >= SURRENDER_AT or (fear >= 1 and (crippled or weaponLost))) then
		st.surrendered = true

		if not weaponLost then
			st.weaponDropped = true
			DropWeapon(owner)
		end

		FearEnemies(owner)
		owner:SetEnemy(NULL)
		owner:ClearEnemyMemory()
		owner:SetSchedule(owner:GetClass() == "npc_citizen" and SCHED_COWER or SCHED_ALERT_STAND)

		return
	end

	if scared and not st.crippled and st.nextFlee <= now then
		st.nextFlee = now + FLEE_STEP

		if Enemy(owner) then
			owner:SetSchedule(SCHED_RUN_FROM_ENEMY)
		end
	end
end

hook.Add("Org Think", "Static_NPCBehaviour", Think)

---------------------------------------------------------------------------------------------------------------------
-- coming back from the ground
---------------------------------------------------------------------------------------------------------------------

-- A knocked down NPC is a body with its organism; the NPC that gets up is a new one (sv_npc_fake.lua). It takes over what this
-- file knew about the old one.
hg.NPCBehaviour = hg.NPCBehaviour or {}
hg.NPCBehaviour.version = 3 -- (sv_npc_fake.lua checks that the two files belong together)

function hg.NPCBehaviour.Restore(npc, old)
	local st = StateOf(npc)
	local cooldown = GetConVar("hg_npcfake_cooldown")

	-- no knock down for a while after getting up (organism reasons still can)
	st.nextKnock = CurTime() + (cooldown and cooldown:GetFloat() or 4)

	-- (tough NPCs are faster, the new NPC has to be as well)
	if Toughness() then
		npc:SetPlaybackRate(2)
		npc:SetKeyValue("m_flPlaybackSpeed", 2)
	end

	if not old then return end

	st.surrendered = old.surrendered
	st.weaponDropped = old.weaponDropped
	st.proficiency = old.proficiency or st.proficiency

	-- (these are decided again at the next look: the new NPC has the default speed / abilities)
	st.rate = nil
	st.crippled = nil
	st.appliedProficiency = nil

	if st.weaponDropped or st.surrendered then
		npc:CapabilitiesRemove(CAP_USE_WEAPONS)
	end

	if st.surrendered then
		FearEnemies(npc)
	end
end

---------------------------------------------------------------------------------------------------------------------
-- getting hit
---------------------------------------------------------------------------------------------------------------------

local function Flinch(npc, st, now, damage)
	if st.nextFlinch > now then return end
	st.nextFlinch = now + FLINCH_STEP

	npc:SetSchedule(damage >= FLINCH_BIG_DAMAGE and SCHED_BIG_FLINCH or SCHED_SMALL_FLINCH)
end

local function HitReaction(npc, dmgInfo, hitgroup)
	if not cv_on:GetBool() or not cv_react:GetBool() then return end
	if not IsValid(npc) or not npc:IsNPC() then return end

	local org = npc.organism
	if not org or not org.fakePlayer or not org.alive then return end

	if not ConfigOf(npc:GetClass()) then return end

	local st = StateOf(npc)
	if npc:Health() <= 0 or npc.hgFakePending or npc.hgFakeKilling then return end

	local now = CurTime()
	local damage = dmgInfo:GetDamage()
	local force = dmgInfo:GetDamageForce()
	local dir = force:GetNormalized()

	-- falling over: hits over the limits (hg_npcfake_*_dmg), kicks
	local fake = hg.NPCFake

	if fake and cv_knock:GetBool() and st.nextKnock <= now then
		local attacker = dmgInfo:GetAttacker()
		local knock = fake.HitKnocksDown(dmgInfo, hitgroup)
		local pushScale = 6

		-- (a leg kick of a player always knocks down, and throws harder)
		if IsValid(attacker) and attacker:IsPlayer() and (attacker.InLegKick or 0) + 0.1 > now and dmgInfo:IsDamageType(DMG_CLUB + DMG_SLASH) then
			knock = true
			pushScale = 135
			dir = attacker:EyeAngles():Forward()
		end

		if knock then
			st.nextKnock = now + 1  -- (no second one while this one is being set up)

			local push = dir * math.Clamp(damage * pushScale, PUSH_MIN, PUSH_MAX * (pushScale > 6 and 4 or 1)) + Vector(0, 0, 60)

			-- (not inside the damage call itself)
			timer.Simple(0, function()
				if IsValid(npc) then fake.Down(npc, { force = push, attacker = attacker }) end
			end)

			return
		end
	end

	-- a flinch and a push
	Flinch(npc, st, now, damage)

	if force:LengthSqr() > 0 then
		npc:SetVelocity(dir * math.Clamp(damage * 5, PUSH_MIN, PUSH_MAX) + Vector(0, 0, 30))
	end
end

hook.Add("HomigradDamage", "Static_NPCHitReaction", function(npc, dmgInfo, hitgroup)
	if IsValid(npc) and npc:IsNPC() then HitReaction(npc, dmgInfo, hitgroup) end
end)

---------------------------------------------------------------------------------------------------------------------
-- test commands
---------------------------------------------------------------------------------------------------------------------

-- returns the NPC and nil, or nil and a text saying what is wrong
local function LookedAtNPC(ply)
	local ent = ply:GetEyeTrace().Entity

	if not IsValid(ent) then return nil, "not looking at anything" end
	if ent:IsRagdoll() and ent.hgFakeData then return ent, nil, true end -- (a knocked down NPC: its body)
	if not ent:IsNPC() then return nil, "not looking at an NPC (it is a " .. ent:GetClass() .. ")" end
	if not ent.organism then
		-- try to give it one right now, and say what happened
		local noOrg = GetConVar("hg_noorganismnpcs")
		local text = "that " .. ent:GetClass() .. " has no organism; hg_noorganismnpcs = " .. tostring(noOrg and noOrg:GetInt()) .. ", SetupNPCOrganism " .. tostring(hg.SetupNPCOrganism ~= nil)

		if hg.SetupNPCOrganism then
			local ok, err = pcall(hg.SetupNPCOrganism, ent)
			if not ok then return nil, text .. ", error while setting it up: " .. tostring(err) end
		end

		if not ent.organism then return nil, text .. " (only metropolice / combine soldiers / citizens get one, and hg_noorganismnpcs has to be 0)" end
	end

	return ent
end

concommand.Add("hg_npc_state", function(ply)
	if IsValid(ply) and not ply:IsSuperAdmin() then return end

	if not IsValid(ply) then return end

	local npc, problem, isBody = LookedAtNPC(ply)
	if not npc then
		ply:PrintMessage(HUD_PRINTCONSOLE, "[Static] " .. problem)

		return
	end

	local org, st = npc.organism, npc.hgNPCState or {}

	if isBody then
		local data = npc.hgFakeData
		local fake = hg.NPCFake
		local controller = npc.hgFakeController
		local canGetUp, why = false, "no system"
		if fake then canGetUp, why = fake.CanGetUp(npc, org) end

		for _, line in ipairs({
			string.format("[Static] body of a knocked down %s (health when it fell %s)", data.class, tostring(data.health)),
			string.format("  pain %.1f / %.1f   blood %.0f   consciousness %.2f   alive %s   needfake %s   stun %s", org.pain or 0, org.pain_turn or 0, org.blood or 0, org.consciousness or 0, tostring(org.alive), tostring(org.needfake), tostring(org.stun)),
			string.format("  organism allows getting up %s%s   controller %s   time down %.1f s", tostring(canGetUp), canGetUp and "" or (" (" .. tostring(why) .. ")"), tostring(IsValid(controller)), IsValid(controller) and controller.downTime or 0),
			string.format("  controller says: %s", IsValid(controller) and tostring(controller.getUpBlock or "getting up now") or "no controller (the body will stay down)"),
		}) do
			ply:PrintMessage(HUD_PRINTCONSOLE, line)
		end

		return
	end

	local lines = {
		string.format("[Static] %s  health %d/%d", npc:GetClass(), npc:Health(), npc:GetMaxHealth()),
		string.format("  pain %.1f / %.1f   blood %.0f   consciousness %.2f   shock stage %s (noShock %s)", org.pain or 0, org.pain_turn or 0, org.blood or 0, org.consciousness or 0, tostring(org.shockStage), tostring(org.noShock)),
		string.format("  legs L %.2f R %.2f   arms L %.2f R %.2f", LegValue(org, "l"), LegValue(org, "r"), ArmValue(org, "l"), ArmValue(org, "r")),
		string.format("  crippled %s   weapon dropped %s   surrendered %s   rate %s   proficiency %s   next knock down in %.1f s", tostring(st.crippled), tostring(st.weaponDropped), tostring(st.surrendered), tostring(st.rate), tostring(st.appliedProficiency), math.max((st.nextKnock or 0) - CurTime(), 0)),
	}

	for _, line in ipairs(lines) do
		ply:PrintMessage(HUD_PRINTCONSOLE, line)
	end
end)

local tests = {
	rarm = function(org) org.rarm = 1 end,
	larm = function(org) org.larm = 1 end,
	lleg = function(org) org.lleg = 1 end,
	rleg = function(org) org.rleg = 1 end,
	pain = function(org) org.painadd = math.max(org.painadd or 0, 90) end,
	blood = function(org) org.blood = 3600 end,
}

-- (these two act on the NPC itself)
local npcTests = {
	down = function(npc) return hg.NPCFake and hg.NPCFake.Down(npc, { force = Vector(0, 0, 80), attacker = NULL }) end,
	flinch = function(npc) npc:SetSchedule(SCHED_BIG_FLINCH) return true end,
}

concommand.Add("hg_npc_test", function(ply, cmd, args)
	if not IsValid(ply) or not ply:IsSuperAdmin() then return end

	local what = args[1]
	local fn = what and tests[string.lower(what)]
	local npcFn = what and npcTests[string.lower(what)]
	if not fn and not npcFn then
		ply:PrintMessage(HUD_PRINTCONSOLE, "[Static] hg_npc_test <rarm|larm|lleg|rleg|pain|blood|down|flinch>")

		return
	end

	local npc, problem, isBody = LookedAtNPC(ply)
	if not npc or isBody then
		ply:PrintMessage(HUD_PRINTCONSOLE, "[Static] " .. (problem or "that is the body of a knocked down NPC, look at one that stands"))

		return
	end

	if npcFn then
		local ok, result = pcall(npcFn, npc)
		ply:PrintMessage(HUD_PRINTCONSOLE, "[Static] " .. what .. " on " .. npc:GetClass() .. ": " .. (ok and (result and "done" or "did not work") or ("error: " .. tostring(result))))

		return
	end

	fn(npc.organism)
	npc.organism.owner.fullsend = true
	ply:PrintMessage(HUD_PRINTCONSOLE, "[Static] " .. what .. " done on " .. npc:GetClass())
end)
