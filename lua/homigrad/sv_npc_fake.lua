-- NPCs that go down as active ragdolls and get back up (the "fake" of NPCs, like the fake of players).
--
-- Based on "Z-City NPC Integration" (ToasterPanic), which is based on Kazarei's Euphoria / Fedhoria (Rama); rebuilt here so it
-- needs no addon at all (the force limits of "Clamp-a-Force" are in the controller entity) and works with this fork's NPC
-- organisms, armor, loot and behaviour (sv_npcstuff.lua, sv_npc_behaviour.lua).
--
-- How it works:
--   * hg.NPCFake.Down(npc, opts) makes an NPC fall. The NPC is killed in a way that hides it from everything that looks at
--     kills (no organism damage, no weapon drops), the ragdoll the engine makes for it takes over its organism, armor, loot and
--     name, and a hg_npcfake_controller entity drives the ragdoll (flailing, twitching, force limits, getting up).
--   * The body is a normal organism ragdoll while it is down: it bleeds, can be shot, bandaged, looted and killed.
--   * When the organism allows it (awake, enough blood, pain low enough, no stun ...) a new NPC of the same kind is
--     created with the old organism, health, weapon and armor, and the body is blended into it. No timer forces it up.
--   * A body that can never get up again (leg gone, broken spine, bleeding out while unconscious ...) dies after
--     hg_npcfake_death_time seconds, like a player in that state does.
--
-- What makes NPCs go down (all of it can be switched off with hg_npc_knockdown 0):
--   * the organism: needfake (blood loss, broken spine, stun, choking ...), pain, low consciousness, amputated legs
--   * being hit hard (see sv_npc_behaviour.lua, the thresholds are the hg_npcfake_*_dmg settings)
--   * stuns (taser, stunstick), fire, and kicks
--
-- Settings (hg_npcfake_*) are listed right below, they also show up in the settings menu (Serverside > NPCs).

if CLIENT then return end

hg.NPCFake = hg.NPCFake or {}
local Fake = hg.NPCFake
Fake.bodies = Fake.bodies or {}   -- [ragdoll] = true, the bodies that are down right now

-- the bones the controller drives (all of them have to exist on a model that can go down)
Fake.Bones = {
	"ValveBiped.Bip01_Pelvis",
	"ValveBiped.Bip01_Spine2",
	"ValveBiped.Bip01_Head1",
	"ValveBiped.Bip01_R_Thigh",
	"ValveBiped.Bip01_L_Thigh",
	"ValveBiped.Bip01_L_Calf",
	"ValveBiped.Bip01_R_Calf",
	"ValveBiped.Bip01_R_Foot",
	"ValveBiped.Bip01_L_Foot",
	"ValveBiped.Bip01_R_Upperarm",
	"ValveBiped.Bip01_L_Upperarm",
	"ValveBiped.Bip01_R_Forearm",
	"ValveBiped.Bip01_L_Forearm",
	"ValveBiped.Bip01_R_Hand",
	"ValveBiped.Bip01_L_Hand",
}

-- the numbers sv_euphoria.lua gives the bones of a ragdoll (the same as the player ragdolls use), and what they are on an NPC
Fake.EuphoriaBones = {
	[0] = "ValveBiped.Bip01_Pelvis",
	[1] = "ValveBiped.Bip01_Spine2",
	[2] = "ValveBiped.Bip01_R_Upperarm",
	[3] = "ValveBiped.Bip01_L_Upperarm",
	[4] = "ValveBiped.Bip01_L_Forearm",
	[5] = "ValveBiped.Bip01_L_Hand",
	[6] = "ValveBiped.Bip01_R_Forearm",
	[7] = "ValveBiped.Bip01_R_Hand",
	[8] = "ValveBiped.Bip01_R_Thigh",
	[9] = "ValveBiped.Bip01_R_Calf",
	[10] = "ValveBiped.Bip01_Head1",
	[11] = "ValveBiped.Bip01_L_Thigh",
	[12] = "ValveBiped.Bip01_L_Calf",
	[13] = "ValveBiped.Bip01_L_Foot",
	[14] = "ValveBiped.Bip01_R_Foot",
}

-- finds the bones of the euphoria reflexes on this body by name (rag.euPhys, read by sv_euphoria.lua)
function Fake.MapBones(rag)
	if rag.euPhys then return rag.euPhys end

	local map = {}

	for index, name in pairs(Fake.EuphoriaBones) do
		local bone = rag:LookupBone(name)
		local physBone = bone and bone >= 0 and rag:TranslateBoneToPhysBone(bone) or -1
		local phys = physBone >= 0 and rag:GetPhysicsObjectNum(physBone) or nil

		if IsValid(phys) then map[index] = phys end
	end

	rag.euPhys = map

	return map
end

---------------------------------------------------------------------------------------------------------------------
-- settings
---------------------------------------------------------------------------------------------------------------------

local FLAGS = bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY)

local function CV(name, default, help, min, max)
	if ConVarExists(name) then return GetConVar(name) end

	return CreateConVar(name, tostring(default), FLAGS, help, min, max)
end

local cv_knock    = CV("hg_npc_knockdown", 1, "NPCs fall to the ground (active ragdoll) when hit hard, badly hurt or stunned, and get back up", 0, 1)
local cv_getup    = CV("hg_npcfake_getup", 1, "Downed NPCs get back up when they are able to", 0, 1)
local cv_downtime = CV("hg_npcfake_down_time", 3.5, "Least seconds a downed NPC stays on the ground (it starts again whenever it is hit)", 0, 30)
local cv_cooldown = CV("hg_npcfake_cooldown", 4, "Seconds after getting up before a hit can knock the NPC down again (the organism still can)", 0, 60)
local cv_range    = CV("hg_npcfake_range", 32768, "NPCs further away from every player than this are not made to fall (they just fall over as dead if they have to)", 0, 32768)

CV("hg_npcfake_getup_time", 1.5, "Seconds the getting up animation takes", 0, 5)
CV("hg_npcfake_targeting", 1, "Other NPCs shoot at downed NPCs they are hostile to", 0, 1)
CV("hg_npcfake_target_head", 1, "... and aim at the head", 0, 1)
CV("hg_npcfake_untarget_unconscious", 1, "... but leave them alone once they are out cold", 0, 1)
CV("hg_npcfake_writhe", 1, "How hard a downed NPC writhes", 0, 5)
CV("hg_npcfake_flail_rate", 1, "How fast a downed NPC flails", 0, 12)
CV("hg_npcfake_clamp", 1, "Force limits on the bones of a downed NPC (keeps them from spazzing out)", 0, 1)
CV("hg_npcfake_max_speed", 1800, "Fastest a bone of a downed NPC may move (units/s)", 100, 10000)
CV("hg_npcfake_max_spin", 2000, "Fastest a bone of a downed NPC may turn (degrees/s)", 100, 20000)
CV("hg_npcfake_debug_targets", 0, "Show the invisible targets other NPCs shoot at", 0, 1)

local cv_bullet     = CV("hg_npcfake_bullet_dmg", 3, "Bullet / explosion damage above which an NPC is knocked down", 0, 100)
local cv_bullet_leg = CV("hg_npcfake_bullet_dmg_legs", 0.75, "The same for hits on the legs", 0, 100)
local cv_melee      = CV("hg_npcfake_melee_dmg", 7, "Melee damage above which an NPC is knocked down", 0, 100)
local cv_melee_leg  = CV("hg_npcfake_melee_dmg_legs", 5, "The same for hits on the legs", 0, 100)

Fake.cooldown = cv_cooldown

-- (read by the controller entity; 25 is what players get)
CV("hg_npcfake_death_time", 25, "Seconds until a downed NPC that can never get up again dies (0 = it just stays down)", 0, 300)
local cv_debug = CV("hg_npcfake_debug", 0, "Print what keeps downed NPCs from getting up (server console)", 0, 1)

-- the euphoria feel of a downed body: curls up, holds the wound, keeps its head steady (needs lua/homigrad/fake/sv_euphoria.lua)
local cv_euphoria = CV("hg_npcfake_euphoria", 1, "Downed NPCs react like euphoria ragdolls: curl up, hold their wound, steady the head, brace when falling", 0, 1)
local cv_wound_hold = CV("hg_npcfake_wound_hold", 9, "Seconds a downed NPC keeps its hand on a wound after being hit", 0, 60)

-- when the organism lets an NPC fall / get up again (a bit apart, so it does not fall again right after getting up)
local WATCH_CONSCIOUSNESS = 0.45
local WATCH_PAIN          = 90
local GETUP_CONSCIOUSNESS = 0.5
local GETUP_BLOOD         = 2900 -- (the same as players; the organism makes everybody fall below 2700)
local GETUP_PAIN          = 50
local GETUP_SHOCK         = 40

-- spawn flags that keep the NPC from dropping weapons / grenades when it is "killed" to become a ragdoll
local SF_NO_WEAPON_DROP     = 8192
local SF_COMBINE_NO_GRENADE = 131072
local SF_COMBINE_NO_AR2     = 262144

local ARMOR_FIELDS = { "armors", "armors_shots", "armors_health", "armors_broken", "armors_broken_mul" }

---------------------------------------------------------------------------------------------------------------------
-- can it fall?
---------------------------------------------------------------------------------------------------------------------

local function PlayerInRange(pos)
	local range = cv_range:GetFloat()
	if range <= 0 then range = 32768 end
	local rangeSqr = range * range

	for _, ply in ipairs(player.GetAll()) do
		if ply:GetPos():DistToSqr(pos) <= rangeSqr then return true end
	end

	return false
end

function Fake.CanFake(npc)
	if not IsValid(npc) or not npc:IsNPC() then return false end
	if npc:Health() <= 0 or npc.hgNoFake then return false end
	if (npc.hgNoFakeUntil or 0) > CurTime() then return false end

	local org = npc.organism
	if not org or not org.alive then return false end

	-- (wave modes keep count of their NPCs; a NPC that is replaced by its own ragdoll would throw that count off)
	if npc.IsDefenseWaveNPC then return false end

	-- (in a vehicle, on a barnacle ...)
	if IsValid(npc:GetParent()) then return false end

	local model = npc:GetModel()
	if not model or model == "" or not util.IsValidRagdoll(model) then return false end

	for _, name in ipairs(Fake.Bones) do
		local bone = npc:LookupBone(name)
		if not bone or bone < 0 then return false end
	end

	return PlayerInRange(npc:GetPos())
end

---------------------------------------------------------------------------------------------------------------------
-- going down
---------------------------------------------------------------------------------------------------------------------

local function Snapshot(npc, opts)
	local st = npc.hgNPCState
	local wep = npc:GetActiveWeapon()
	local weaponLost = st and st.weaponDropped

	local snap = {
		class = npc:GetClass(),
		flags = bit.band(npc:GetFlags(), bit.bor(FL_NOTARGET, FL_GODMODE)),
		spawnFlags = npc:GetSpawnFlags(),
		citizentype = npc:GetInternalVariable("citizentype"),
		health = npc:Health(),
		maxHealth = npc:GetMaxHealth(),
		weapon = (not weaponLost and IsValid(wep)) and wep:GetClass() or nil,
		state = st,
		inventory = npc.hgInventory,
		name = npc:GetNWString("PlayerName", ""),
		nameColor = npc:GetNWVector("PlayerColor", Vector(1, 1, 1)),
		nameFunc = npc.GetPlayerName,
		force = opts.force,
		minDown = opts.minDown,
		attacker = opts.attacker,
	}

	local keyValues = npc:GetKeyValues()
	if keyValues then
		snap.squadname = keyValues.squadname
		snap.targetname = keyValues.targetname
	end

	return snap
end

local function Kill(npc)
	if not IsValid(npc) then return end

	npc.hgFakePending = nil
	if npc:Health() <= 0 or not npc.organism then return end

	local opts = npc.hgFakeOpts or {}
	npc.hgFakeOpts = nil

	npc.hgFakeSnapshot = Snapshot(npc, opts)
	npc.hgFakeKilling = true

	local flags = SF_NO_WEAPON_DROP
	if npc:GetClass() == "npc_combine_s" then flags = flags + SF_COMBINE_NO_GRENADE + SF_COMBINE_NO_AR2 end
	npc:AddSpawnFlags(flags)

	local dmg = DamageInfo()
	dmg:SetDamage(999999)
	dmg:SetAttacker(npc)
	dmg:SetInflictor(npc)
	dmg:SetDamageForce(vector_origin)
	dmg:SetDamagePosition(npc:GetPos())
	npc:TakeDamageInfo(dmg)

	-- (the ragdoll is made right inside the call above; if the NPC did not die - god mode, a script - it carries on as before)
	if IsValid(npc) and npc:Health() > 0 then
		npc.hgFakeKilling = nil
		npc.hgFakeSnapshot = nil
		npc.hgNoFakeUntil = CurTime() + 10

		return
	end

	timer.Simple(0.5, function()
		if IsValid(npc) then npc.hgFakeKilling = nil end
	end)
end

-- Makes the NPC fall. opts: force (Vector, how hard it is thrown), minDown (secs it has to stay down at least), attacker.
-- Returns true when the NPC is going down (or already is), false when it cannot - the caller then does what it did before.
function Fake.Down(npc, opts)
	if not cv_knock:GetBool() then return false end
	if not IsValid(npc) then return false end

	if npc.hgFakePending or npc.hgFakeKilling then return true end

	if not Fake.CanFake(npc) then return false end

	npc.hgFakePending = true
	npc.hgFakeOpts = opts or {}

	-- (not right now: this may be called from inside the damage hooks / the organism think, which cannot take it)
	timer.Simple(0, function() Kill(npc) end)

	return true
end

local function BuildInventory(rag, snap)
	local loot = hg.NPCLootTable and hg.NPCLootTable[snap.class]

	if snap.inventory then
		rag.inventory = snap.inventory
	else
		rag.inventory = { Weapons = {} }

		if loot then
			for _, wep in pairs(loot) do
				local weapon = weapons.Get(wep)
				rag.inventory.Weapons[wep] = weapon and weapon.GetInfo and weapon:GetInfo() or true
			end
		end
	end

	if loot or snap.inventory then
		rag:SetNetVar("Inventory", rag.inventory)
	end
end

-- the ragdoll the engine made for the NPC that was just "killed"
local function MakeBody(npc, rag)
	local snap = npc.hgFakeSnapshot
	local oldOrg = npc.organism
	if not snap or not oldOrg then return end

	rag.hgFakeData = snap
	Fake.bodies[rag] = true
	Fake.MapBones(rag)

	local lastHit = npc.hgLastHit
	if lastHit and CurTime() - lastHit.time < 8 and Fake.NoteWound then
		Fake.NoteWound(rag, lastHit.pos)

		if hg.Euphoria and cv_euphoria:GetBool() then
			hg.Euphoria.Flinch(rag, lastHit.dmg, lastHit.pos, lastHit.dir)
		end
	end

	-- what the NPC wore / looked like
	for i = 0, 31 do
		local material = npc:GetSubMaterial(i)
		if material ~= "" then rag:SetSubMaterial(i, material) end
	end

	rag:SetRenderMode(RENDERMODE_NORMAL)
	rag:SetCollisionGroup(COLLISION_GROUP_WEAPON)
	rag.citizentype = snap.citizentype

	-- the organism moves to the body
	local newOrg = hg.organism.Add(rag)
	table.Merge(newOrg, oldOrg)

	hook.Run("RagdollDeath", npc, rag)

	local netList = zb and zb.net and zb.net.list
	if netList and netList[rag] and netList[npc] then
		table.Merge(netList[rag], netList[npc])
	end

	newOrg.owner = rag
	newOrg.alive = true
	rag:CallOnRemove("organism", hg.organism.Remove, rag)
	rag.fullsend = true
	hg.send_bareinfo(newOrg)

	npc.organism = nil
	hg.organism.Remove(npc)

	-- (the things that run when a body is made can switch this off; it is on while the body is down)
	timer.Simple(0, function()
		timer.Simple(0, function()
			if IsValid(rag) and rag.organism and rag.hgFakeData then rag.organism.alive = true end
		end)
	end)

	-- armor, loot, name
	for _, field in ipairs(ARMOR_FIELDS) do
		if npc[field] then rag[field] = npc[field] end
	end
	if rag.armors then rag:SetNetVar("Armor", rag.armors) end

	BuildInventory(rag, snap)

	if snap.name ~= "" then
		rag:SetNWString("PlayerName", snap.name)
		rag:SetNWVector("PlayerColor", snap.nameColor)
		rag.GetPlayerName = snap.nameFunc
	end

	-- thrown by the hit (and kept in check by the force limits)
	if snap.force and snap.force:LengthSqr() > 1 then
		local maxSpeed = GetConVar("hg_npcfake_max_speed")
		local push = snap.force
		local limit = maxSpeed and maxSpeed:GetFloat() or 1800

		if push:Length() > limit then push = push:GetNormalized() * limit end

		for i = 0, rag:GetPhysicsObjectCount() - 1 do
			local phys = rag:GetPhysicsObjectNum(i)
			if IsValid(phys) then phys:AddVelocity(push) end
		end
	end

	-- the body feels collisions (falling, being hit by props) like any other body with an organism
	rag:AddCallback("PhysicsCollide", function(_, data)
		hook.Run("Ragdoll Collide", rag, data)
	end)

	-- the brain of the body
	timer.Simple(0, function()
		if not IsValid(rag) or not rag.organism or not rag.hgFakeData then return end

		local controller = ents.Create("hg_npcfake_controller")
		if not IsValid(controller) then return end

		controller.target = rag
		controller:Spawn()
		controller:Activate()
	end)
end

hook.Add("CreateEntityRagdoll", "Static_NPCFake", function(npc, rag)
	if not IsValid(npc) or not npc.hgFakeKilling or npc.hgFakeHandled then return end

	npc.hgFakeHandled = true
	if not IsValid(rag) then return end

	local ok, err = pcall(MakeBody, npc, rag)

	if not ok then
		print("[Static] NPC fake: making the body failed: " .. tostring(err))

		-- (it stays a normal body, a dead one)
		if rag.organism then rag.organism.alive = false end
		rag.hgFakeData = nil
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- getting up
---------------------------------------------------------------------------------------------------------------------

-- Will this body never get up again by itself? Returns the reason, or nil while it can still recover.
-- (org.incapacitated: unconscious and bleeding out, no pulse, no oxygen, too much brain damage ... - see sv_blood.lua. It goes
-- away again when somebody treats the body in time.)
function Fake.CannotRecover(org)
	if org.llegamputated or org.rlegamputated then return "a leg is gone" end

	local limits = hg.organism
	if (org.spine1 or 0) >= limits.fake_spine1 or (org.spine2 or 0) >= limits.fake_spine2 or (org.spine3 or 0) >= limits.fake_spine3 then
		return "broken spine"
	end

	if org.incapacitated then return "will not wake up again" end
end

-- the body dies where it lies (the controller sees that it is dead and lets go of it)
function Fake.Die(rag, org)
	org.alive = false
	rag.fullsend = true
	hg.send_bareinfo(org)
end

-- may the body get up (the controller asks all the time)
-- Returns true when the body may get up, or false and the reason it may not. Only the organism decides, there is no time limit.
function Fake.CanGetUp(rag, org)
	if not rag.hgFakeData then return false, "no npc data" end
	if not org then return false, "no organism" end

	local never = Fake.CannotRecover(org)
	if never then return false, never end

	if org.otrub then return false, "unconscious (otrub)" end
	if (org.blood or 5000) < GETUP_BLOOD then return false, string.format("too little blood (%.0f < %d)", org.blood, GETUP_BLOOD) end

	local now = CurTime()
	local stun, lightstun = tonumber(org.stun), tonumber(org.lightstun)
	if stun and stun > now then return false, string.format("stunned for %.1f more s", stun - now) end
	if lightstun and lightstun > now then return false, string.format("light stun for %.1f more s", lightstun - now) end

	if rag:IsOnFire() then return false, "on fire" end

	if (org.pain or 0) > GETUP_PAIN then return false, string.format("pain %.0f > %d", org.pain, GETUP_PAIN) end
	if (org.shock or 0) > GETUP_SHOCK then return false, string.format("shock %.0f > %d", org.shock, GETUP_SHOCK) end
	if (org.consciousness or 1) < GETUP_CONSCIOUSNESS then return false, string.format("consciousness %.2f < %.2f", org.consciousness, GETUP_CONSCIOUSNESS) end

	-- (whatever else makes the organism fall - no oxygen, choking ... - it would drop again right away)
	if org.fake then return false, "the organism cannot stand (needfake)" end

	return true
end

-- the NPC is made again, hidden, standing where the body lies; the body is blended into it by the controller + unfaker.
-- Returns the NPC and true, or nil and false.
local function RespawnInner(rag, state)
	local data = rag.hgFakeData
	local oldOrg = rag.organism
	if not data then return nil, false, "the body has no NPC data" end
	if not oldOrg then return nil, false, "the body has no organism" end

	local npc = ents.Create(data.class)
	if not IsValid(npc) then return nil, false, "ents.Create(" .. tostring(data.class) .. ") failed" end
	state.npc = npc

	-- on the ground below the body
	local pos = rag:GetPos()
	local tr = util.TraceLine({
		start = pos + Vector(0, 0, 16),
		endpos = pos - Vector(0, 0, 128),
		mask = MASK_SOLID_BRUSHONLY,
	})
	if tr.Hit then pos = tr.HitPos + Vector(0, 0, 2) end

	local yaw = 0
	local spine = rag:LookupBone("ValveBiped.Bip01_Spine2")
	local spinePhys = spine and spine >= 0 and rag:GetPhysicsObjectNum(rag:TranslateBoneToPhysBone(spine)) or nil
	if IsValid(spinePhys) then yaw = spinePhys:GetAngles().y end

	npc:SetPos(pos)
	npc:SetAngles(Angle(0, yaw, 0))
	npc:SetModel(rag:GetModel())
	npc:SetMaterial(rag:GetMaterial())
	npc:SetSkin(rag:GetSkin())

	npc:AddFlags(data.flags)
	npc:AddSpawnFlags(data.spawnFlags)

	if data.citizentype then npc:SetKeyValue("citizentype", data.citizentype) end
	if data.weapon then npc:SetKeyValue("additionalequipment", data.weapon) end
	if data.squadname and data.squadname ~= "" then npc:SetKeyValue("squadname", data.squadname) end
	if data.targetname and data.targetname ~= "" then npc:SetKeyValue("targetname", data.targetname) end

	for i = 0, rag:GetNumBodyGroups() - 1 do
		npc:SetBodygroup(i, rag:GetBodygroup(i))
	end

	npc:Spawn()
	npc:Activate()

	if not IsValid(npc) then return nil, false, "the new NPC was removed while spawning" end

	for i = 0, 31 do
		local material = rag:GetSubMaterial(i)
		if material ~= "" then npc:SetSubMaterial(i, material) end
	end

	-- it keeps the health it had (no free heal for being knocked down)
	if data.maxHealth and data.maxHealth > 0 then npc:SetMaxHealth(data.maxHealth) end
	if data.health and data.health > 0 then npc:SetHealth(math.min(data.health, npc:GetMaxHealth())) end

	-- hidden and out of the way until the body has turned into it
	npc:SetNotSolid(true)
	npc:AddFlags(FL_NOTARGET)
	npc:SetNPCState(NPC_STATE_NONE)
	npc:SetRenderMode(RENDERMODE_NONE)
	npc:DrawShadow(false)

	-- the organism, armor, loot and name go back to the NPC
	if hg.AdoptNPCOrganism then
		hg.AdoptNPCOrganism(npc, oldOrg)
	end

	for _, field in ipairs(ARMOR_FIELDS) do
		if rag[field] then npc[field] = rag[field] end
	end
	if npc.armors and npc.SyncArmor then npc:SyncArmor() end

	npc.hgInventory = rag.inventory

	if data.name and data.name ~= "" then
		npc:SetNWString("PlayerName", data.name)
		npc:SetNWVector("PlayerColor", data.nameColor)
		npc.GetPlayerName = data.nameFunc
	end

	if rag.tourniquets then npc.tourniquets = table.Copy(rag.tourniquets) end
	if rag.bandaged_limbs then npc.bandaged_limbs = table.Copy(rag.bandaged_limbs) end

	if hg.NPCBehaviour and hg.NPCBehaviour.Restore then
		hg.NPCBehaviour.Restore(npc, data.state)
	end

	-- the old organism stops thinking, the NPC has taken it over
	hg.organism.Remove(rag)

	npc.hgFakeGetUp = data

	timer.Simple(0, function()
		if IsValid(npc) and npc.organism then
			npc.fullsend = true
			hg.send_bareinfo(npc.organism)
		end
	end)

	return npc, true
end

-- Returns the NPC and true, or nil, false and the reason (nothing is left behind when it fails)
function Fake.Respawn(rag)
	local state = {}
	local ok, npc, good, why = pcall(RespawnInner, rag, state)

	if ok then return npc, good, why end

	print("[Static] NPC fake: getting up failed: " .. tostring(npc))
	if IsValid(state.npc) then state.npc:Remove() end

	return nil, false, "error: " .. tostring(npc)
end

-- the body has turned into the NPC: it shows up for real, the body goes
function Fake.FinishGetUp(npc, rag)
	if IsValid(npc) then
		local data = npc.hgFakeGetUp
		npc.hgFakeGetUp = nil

		npc:SetNotSolid(false)
		npc:RemoveFlags(FL_FROZEN + FL_ATCONTROLS)
		if not (data and bit.band(data.flags, FL_NOTARGET) ~= 0) then npc:RemoveFlags(FL_NOTARGET) end

		npc:SetRenderMode(RENDERMODE_NORMAL)
		npc:DrawShadow(true)
		npc:SetNPCState(NPC_STATE_ALERT)
		npc:DropToFloor()

		-- back into the fight
		local attacker = data and data.attacker
		local st = npc.hgNPCState

		if IsValid(attacker) and not (st and st.surrendered) and (attacker:IsPlayer() and attacker:Alive() or attacker:IsNPC()) then
			npc:UpdateEnemyMemory(attacker, attacker:GetPos())
			npc:SetEnemy(attacker)
		end
	end

	if IsValid(rag) then
		rag.hg_no_fullbody_remove_gib = true -- (it turned into the NPC, it is not "removed": no gibs)
		rag:Remove()
	end
end

---------------------------------------------------------------------------------------------------------------------
-- reasons to fall
---------------------------------------------------------------------------------------------------------------------

-- the organism says so (10 times a second, only NPCs that stand)
hook.Add("Org Think", "Static_NPCFakeWatch", function(owner, org)
	if not owner:IsNPC() or not org.fakePlayer or not org.alive then return end
	if owner.hgFakePending or owner.hgFakeKilling then return end
	if not cv_knock:GetBool() then return end

	local now = CurTime()

	if org.llegamputated or org.rlegamputated
		or (org.consciousness or 1) <= WATCH_CONSCIOUSNESS
		or (org.pain or 0) > WATCH_PAIN
		or (org.stun and org.stun > now)
		or (org.lightstun and org.lightstun > now)
		or owner.neednpcfake
		or owner:IsOnFire() then
		Fake.Down(owner)
	end
end)

-- where on the body the hit landed: the bone and the spot on it (so the hand can follow the wound when the body rolls)
function Fake.NoteWound(rag, pos)
	local best, bestDist

	for i = 0, rag:GetPhysicsObjectCount() - 1 do
		local phys = rag:GetPhysicsObjectNum(i)

		if IsValid(phys) then
			local dist = phys:GetPos():DistToSqr(pos)

			if not bestDist or dist < bestDist then best, bestDist = i, dist end
		end
	end

	local phys = best and rag:GetPhysicsObjectNum(best)
	if not IsValid(phys) then return end

	-- (a hit position that is nowhere near the body is not to be trusted: the hand goes to the chest then)
	if bestDist > 80 * 80 then
		local chest = rag.euPhys and rag.euPhys[1]
		if not IsValid(chest) then return end

		rag.hgWound = { phys = chest, offset = Vector(0, 0, 0), time = CurTime() }

		return
	end

	rag.hgWound = { phys = phys, offset = phys:WorldToLocal(pos), time = CurTime() }
end

-- the last hit on an NPC that stands: the body it turns into holds that wound (the hit that knocks it down is the first one)
hook.Add("HomigradDamage", "Static_NPCFakeLastHit", function(victim, dmgInfo)
	if not IsValid(victim) or not victim:IsNPC() then return end
	if not dmgInfo:IsDamageType(DMG_BULLET + DMG_BLAST + DMG_CLUB + DMG_SLASH + DMG_BUCKSHOT + DMG_SNIPER) then return end

	local force = dmgInfo:GetDamageForce()
	victim.hgLastHit = {
		pos = dmgInfo:GetDamagePosition(),
		dmg = dmgInfo:GetDamage(),
		dir = force:LengthSqr() > 0 and force:GetNormalized() or nil,
		time = CurTime(),
	}
end)

-- the body is hit: it flinches (or flails, when it is not awake enough to), and has to stay down longer
hook.Add("HomigradDamage", "Static_NPCFakeHit", function(victim, dmgInfo, hitgroup, ent)
	local rag = IsValid(victim) and victim.hgFakeController and victim or IsValid(ent) and ent.hgFakeController and ent or nil
	if not rag then return end

	local controller = rag.hgFakeController
	if not IsValid(controller) then return end

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BLAST + DMG_CLUB + DMG_SLASH + DMG_BURN + DMG_BUCKSHOT + DMG_SNIPER) then
		local damage = dmgInfo:GetDamage()

		controller:Hit(damage)

		if damage >= 1 and not dmgInfo:IsDamageType(DMG_BURN) then
			Fake.NoteWound(rag, dmgInfo:GetDamagePosition())

			local E = hg.Euphoria
			if E and cv_euphoria:GetBool() then
				local force = dmgInfo:GetDamageForce()
				E.Flinch(rag, damage, dmgInfo:GetDamagePosition(), force:LengthSqr() > 0 and force:GetNormalized() or nil)
			end
		end
	end
end)

---------------------------------------------------------------------------------------------------------------------
-- euphoria feel: a downed body that is awake curls up and holds its wound (the reflexes of sv_euphoria.lua, used here whether or
-- not hg_euphoria is on, that setting is for players)
---------------------------------------------------------------------------------------------------------------------

local EUPHORIA_TICK = 1 / 30
local euphoriaAcc = 0

hook.Add("Think", "Static_NPCFakeEuphoria", function()
	if not next(Fake.bodies) then return end

	euphoriaAcc = euphoriaAcc + FrameTime()
	if euphoriaAcc < EUPHORIA_TICK then return end
	euphoriaAcc = math.min(euphoriaAcc - EUPHORIA_TICK, EUPHORIA_TICK)

	local E = hg.Euphoria
	local on = cv_euphoria:GetBool() and E ~= nil
	local now = CurTime()
	local base = GetConVar("hg_euphoria_strength")
	base = base and base:GetFloat() or 1
	local k = 1 - math.exp(-9 * EUPHORIA_TICK * math.max(base, 0.5))
	local hold = cv_wound_hold:GetFloat()

	for rag in pairs(Fake.bodies) do
		local controller = IsValid(rag) and rag.hgFakeController

		if not IsValid(rag) or not rag.hgFakeData or not rag.organism then
			Fake.bodies[rag] = nil
		elseif on and controller and IsValid(controller) and not controller.fakingUp and not controller.shouldFlail and not controller.shouldChoke then
			local org = rag.organism
			local consciousness = org.consciousness or 1

			if org.alive and not org.otrub and consciousness > 0.4 then
				local power = base * consciousness
				local wound = rag.hgWound

				-- the hand stays on the wound for a while after the hit (the wound moves with the body)
				if wound and now - wound.time < hold then
					local phys = wound.phys

					if IsValid(phys) then
						rag.euFlinchPos = phys:LocalToWorld(wound.offset)
						rag.euFlinchUntil = math.max(rag.euFlinchUntil or 0, now + 0.3)

						if cv_debug:GetBool() then debugoverlay.Cross(rag.euFlinchPos, 4, 0.1, Color(255, 0, 0), true) end
					end
				end

				if not E.DoFlinch(rag, now, power, k) then
					local pelvis = E.GetPhys(rag, 0)
					if IsValid(pelvis) then E.Brace(rag, nil, pelvis, power, k) end
				end

				E.SteadyHead(rag, base, consciousness)
			end
		end
	end
end)

-- is this hit enough to knock an NPC down? (the hit reactions in sv_npc_behaviour.lua ask)
function Fake.HitKnocksDown(dmgInfo, hitgroup)
	local damage = dmgInfo:GetDamage()
	local leg = hitgroup == HITGROUP_LEFTLEG or hitgroup == HITGROUP_RIGHTLEG

	if dmgInfo:IsDamageType(DMG_BULLET + DMG_BUCKSHOT + DMG_BLAST) then
		return damage > (leg and cv_bullet_leg:GetFloat() or cv_bullet:GetFloat())
	end

	if dmgInfo:IsDamageType(DMG_SLASH + DMG_CLUB) then
		return damage > (leg and cv_melee_leg:GetFloat() or cv_melee:GetFloat())
	end

	return false
end

---------------------------------------------------------------------------------------------------------------------
-- the addon this is made from
---------------------------------------------------------------------------------------------------------------------

-- ("Z-City NPC Integration" does the same job with the same hooks; both at once would fight over every NPC. It and Clamp-a-Force
-- are not needed with this.)
hook.Add("InitPostEntity", "Static_NPCFakeOldAddon", function()
	timer.Simple(5, function()
		local hooks = hook.GetTable().CreateEntityRagdoll
		local oldHook = hooks and hooks.zcnpci
		local oldEntity = scripted_ents.Get("zcnpci_ragdoll_controller")

		if oldHook or oldEntity then
			local text = "The addon \"Z-City NPC Integration\" is installed next to the NPC fall system that is built into Static. Remove that addon (and Clamp-a-Force, nothing needs it any more), the two work against each other."

			print("[Static] WARNING: " .. text)
			PrintMessage(HUD_PRINTTALK, "[Static] " .. text)
		end
	end)
end)

---------------------------------------------------------------------------------------------------------------------
-- is everything installed that belongs together? (hg_npcfake_status prints it)
---------------------------------------------------------------------------------------------------------------------

Fake.version = 3

local function Status()
	local lines = {}
	local function add(text) lines[#lines + 1] = "[Static] NPC fall system: " .. text end

	local behaviour = hg.NPCBehaviour and hg.NPCBehaviour.version
	add("sv_npc_fake.lua version " .. Fake.version .. ", sv_npc_behaviour.lua version " .. tostring(behaviour or "OLD / missing"))
	if behaviour ~= Fake.version then
		add("PROBLEM: lua/homigrad/sv_npc_behaviour.lua is not the version that belongs to this one (an old copy is still installed). Replace it, hits will not make NPCs fall properly until then.")
	end

	local hooks = hook.GetTable()
	add("fall hook " .. ((hooks.CreateEntityRagdoll and hooks.CreateEntityRagdoll.Static_NPCFake) and "ok" or "MISSING")
		.. ", hit hook " .. ((hooks.HomigradDamage and hooks.HomigradDamage.Static_NPCFakeHit) and "ok" or "MISSING")
		.. ", controller entity " .. (scripted_ents.Get("hg_npcfake_controller") and "ok" or "MISSING")
		.. ", euphoria reflexes " .. (hg.Euphoria and "ok" or "MISSING (lua/homigrad/fake/sv_euphoria.lua is old)"))
	add("hg_npc_knockdown " .. GetConVar("hg_npc_knockdown"):GetInt() .. ", hg_npcfake_getup " .. GetConVar("hg_npcfake_getup"):GetInt() .. ", hg_npcfake_euphoria " .. GetConVar("hg_npcfake_euphoria"):GetInt())

	local bodies = 0
	for rag in pairs(Fake.bodies) do
		if IsValid(rag) then
			bodies = bodies + 1
			local c = rag.hgFakeController
			add(string.format("body #%d (%s): controller %s - %s", rag:EntIndex(), rag.hgFakeData and rag.hgFakeData.class or "?", IsValid(c) and "running" or "MISSING", IsValid(c) and (tostring(c.getUpBlock or "nothing yet") .. string.format(" [updates %s, down %.1f s]", tostring(c.updates), c.downTime or 0)) or "it can never get up"))

			local org = rag.organism
			if org then
				add(string.format("    organism: consciousness %.2f, pain %.0f, blood %.0f, otrub %s, stun %s, canmove %s, alive %s", org.consciousness or -1, org.pain or -1, org.blood or -1, tostring(org.otrub), tostring(org.stun), tostring(org.canmove), tostring(org.alive)))
			end

			local wound = rag.hgWound
			local mapped = 0
			for _ in pairs(rag.euPhys or {}) do mapped = mapped + 1 end
			add(string.format("    euphoria: bones found %d/15, wound %s, holding for %.1f more s, flailing %s", mapped, wound and string.format("noted %.1f s ago", CurTime() - wound.time) or "none", math.max((rag.euFlinchUntil or 0) - CurTime(), 0), tostring(IsValid(c) and c.shouldFlail)))

			if IsValid(c) and c.lastError then add("    LAST ERROR: " .. c.lastError .. " (" .. tostring(c.errorCount) .. " times)") end
		end
	end
	add(bodies .. " downed NPC(s) right now")

	return lines
end

concommand.Add("hg_npcfake_status", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end

	for _, line in ipairs(Status()) do
		if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, line) else print(line) end
	end
end)

hook.Add("InitPostEntity", "Static_NPCFakeCheck", function()
	timer.Simple(6, function()
		if hg.NPCBehaviour and hg.NPCBehaviour.version == Fake.version then return end

		local text = "lua/homigrad/sv_npc_behaviour.lua is an OLD version, it does not belong to the NPC fall system (sv_npc_fake.lua). Replace it with the one from the same zip."
		print("[Static] WARNING: " .. text)
		PrintMessage(HUD_PRINTTALK, "[Static] " .. text)
	end)
end)
