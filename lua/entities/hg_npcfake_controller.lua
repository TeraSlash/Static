AddCSLuaFile()

-- The brain of a downed NPC (hg_npcfake_*, see lua/homigrad/sv_npc_fake.lua).
--
-- The NPC itself is gone while it is down: its body is the ragdoll (which carries the NPC's organism) and this invisible entity
-- drives that ragdoll - it flails when hurt / burning / in water, twitches when it is out, keeps the bones from spazzing out
-- (force limits, see ClampBones) and, when the organism says the NPC can get up, spawns the NPC again and blends the ragdoll into it.
--
-- Based on "Z-City NPC Integration" (ToasterPanic) which is based on Kazarei's Euphoria / Fedhoria (Rama). The force limits are
-- built in here, so the "Clamp-a-Force" workshop addon is not needed any more.

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.AutomaticFrameAdvance = true

if not SERVER then return end

local hide_pos = Vector(0, -32768, 0)
local twitch_multiplier = Vector(1.0, 1.0, 0.65)

local FLAIL_SEQUENCE = "idleonfire"
local CHOKE_SEQUENCE = "Choked_Barnacle"

local function Fake() return hg.NPCFake end

local function Num(name, fallback)
	local cv = GetConVar(name)

	return cv and cv:GetFloat() or fallback
end

local function Bool(name, fallback)
	local cv = GetConVar(name)
	if not cv then return fallback end

	return cv:GetBool()
end

-- an awake body (with the euphoria reflexes on) curls up and holds its wound instead of flailing
local function EuphoriaBody(target)
	if not Bool("hg_npcfake_euphoria", true) or not hg.Euphoria then return false end

	local org = IsValid(target) and target.organism

	return org and not org.otrub and (org.consciousness or 1) > 0.4 or false
end

-- which way / how fast the bone has to turn to get to the wanted angle
function ENT:PhysAlignAngles(phys, ang)
	local avel = Vector(0, 0, 0)

	local ang1 = phys:GetAngles()

	local forward1 = ang1:Forward()
	local right1 = ang1:Right()

	local up2 = ang:Up()
	local right2 = ang:Right()

	avel.y = avel.y + math.asin(math.Clamp(forward1:Dot(up2), -1, 1)) * 180 / math.pi
	avel.z = avel.z + math.asin(math.Clamp(forward1:Dot(right2), -1, 1)) * 180 / math.pi
	avel.x = avel.x + math.asin(math.Clamp(right1:Dot(up2), -1, 1)) * 180 / math.pi

	return avel
end

function ENT:Initialize()
	local target = self.target or self:GetVar("target")

	if not IsValid(target) or not target.organism then
		self:Remove()

		return
	end

	self.target = target
	target.hgFakeController = self

	self:SetModel("models/police.mdl")
	self:SetPos(hide_pos)
	self:StartMotionController()

	local seq = self:LookupSequence(FLAIL_SEQUENCE)
	if seq and seq >= 0 then self:ResetSequence(seq) end

	if not GetConVar("developer"):GetBool() then
		self:SetRenderMode(RENDERMODE_NONE)
		self:DrawShadow(false)
	end

	self:AddFlags(FL_NOTARGET)
	self:SetPlaybackRate(0.8 * Num("hg_npcfake_flail_rate", 1))

	self.downTime = 0
	self.updates = 0
	self.flailLeft = EuphoriaBody(target) and 0 or 0.35
	self.twitchLeft = 0
	self.lastThink = CurTime()
	self.tickNo = 0
	self.fakingUp = false

	-- the bones that get driven
	local names = Fake().Bones
	self.physBones = {}
	for _, name in ipairs(names) do
		local bone = target:LookupBone(name)
		local physBone = bone and bone >= 0 and target:TranslateBoneToPhysBone(bone) or -1
		local phys = physBone >= 0 and target:GetPhysicsObjectNum(physBone) or nil

		if IsValid(phys) then
			self.physBones[#self.physBones + 1] = { name = name, phys = phys }
			self:AddToMotionController(phys)
		end
	end

	local spine = target:LookupBone("ValveBiped.Bip01_Spine2")
	local spinePhys = spine and spine >= 0 and target:GetPhysicsObjectNum(target:TranslateBoneToPhysBone(spine)) or nil
	self.spine = IsValid(spinePhys) and spinePhys or target:GetPhysicsObject()

	Fake().MapBones(target)

	self.lidL = target:GetFlexIDByName("left_lid_closer")
	self.lidR = target:GetFlexIDByName("right_lid_closer")

	-- other NPCs may shoot at the body
	if Bool("hg_npcfake_targeting", true) then
		local bullseye = ents.Create("hg_npcfake_target")

		if IsValid(bullseye) then
			bullseye:SetPos(target:GetPos())
			bullseye.ragdoll_to_follow = target
			bullseye:Spawn()
			bullseye:Activate()
			self.bullseye = bullseye
		end
	end
end

-- called when the body gets hurt: the flailing / the time on the ground start again
function ENT:Hit(damage)
	if self.fakingUp then return end

	self.downTime = 0
	self.twitchLeft = 0

	-- awake and euphoria on: it curls up around the wound (sv_npc_fake.lua) instead of flailing; only a hard hit throws it about
	if EuphoriaBody(self.target) then
		if damage >= 45 then self.flailLeft = math.max(self.flailLeft or 0, 0.5) end

		return
	end

	self.flailLeft = math.Clamp(damage / 50, self.flailLeft or 0, 2)
end

-- (an error in one part is kept for hg_npcfake_status and printed the first few times; the rest carries on)
function ENT:Report(part, err)
	self.lastError = part .. ": " .. tostring(err)
	self.errorCount = (self.errorCount or 0) + 1

	if self.errorCount <= 3 then print("[Static] NPC fake: error in " .. self.lastError) end
end

function ENT:Think()
	local target = self.target

	if not IsValid(target) then
		self:Remove()

		return
	end

	self:FrameAdvance()

	local now = CurTime()
	local dt = math.Clamp(now - (self.lastThink or now), 0, 0.2)
	self.lastThink = now
	self.tickNo = self.tickNo + 1

	if not self.fakingUp then
		local org = target.organism

		-- (a body that died is just a body from now on)
		if not org or not org.alive then
			self:Remove()

			return
		end

		local ok, err = pcall(self.Update, self, target, org, dt)
		if not ok then self:Report("flailing / twitching", err) end

		ok, err = pcall(self.CheckGetUp, self, target, org, dt)
		if not ok then
			self.getUpBlock = "ERROR: " .. tostring(err)
			self:Report("getting up", err)
		end

		if self.tickNo % 2 == 0 then
			ok, err = pcall(self.ClampBones, self, target)
			if not ok then self:Report("force limits", err) end
		end
	end

	self:NextThink(now)

	return true
end

-- the flailing / twitching / getting up
function ENT:Update(target, org, dt)
	local consciousness = org.consciousness or 1
	local strength = consciousness < 0.4 and 0 or consciousness

	if self.lidL and self.lidL >= 0 then
		target:SetFlexWeight(self.lidL, 1 - consciousness)
		target:SetFlexWeight(self.lidR, 1 - consciousness)
	end

	if strength > 0 and IsValid(self.spine) then self.spine:Wake() end

	self.downTime = self.downTime + dt
	self.twitchLeft = self.twitchLeft - dt
	self.updates = (self.updates or 0) + 1

	local euphoria = EuphoriaBody(target)
	local holding = euphoria and (target.euFlinchUntil or 0) > CurTime()

	local spineSpeedSqr = IsValid(self.spine) and self.spine:GetVelocity():LengthSqr() or 0
	local water = target:WaterLevel()

	local flail, choke = false, false
	if water == 2 then flail = true end            -- partly under water
	if water >= 3 then choke = true end            -- all under water
	if spineSpeedSqr > 29584 and not euphoria then flail = true end -- flying / falling fast (172 units/s; an awake body braces itself instead)
	if target:IsOnFire() then flail = true end

	if self.flailLeft > 0 then
		flail = true
		self.flailLeft = self.flailLeft - dt
	end

	self.shouldFlail = flail
	self.shouldChoke = choke
	self.strength = strength

	if choke then
		if self:GetSequence() ~= self:LookupSequence(CHOKE_SEQUENCE) then
			self:ResetSequence(CHOKE_SEQUENCE)
			self:SetPlaybackRate(0.8 * Num("hg_npcfake_flail_rate", 1))
		end
	elseif flail then
		if self:GetSequence() ~= self:LookupSequence(FLAIL_SEQUENCE) then
			self:ResetSequence(FLAIL_SEQUENCE)
			self:SetPlaybackRate(0.8 * Num("hg_npcfake_flail_rate", 1))
		end
	elseif self.twitchLeft <= 0 and strength > 0 and #self.physBones > 0 and not holding then
		-- a random twitch somewhere
		self.twitchLeft = math.Rand(0.23, 0.5)

		local phys = self.physBones[math.random(#self.physBones)].phys

		if IsValid(phys) then
			local move = Vector(0, 0, 0)
			move:Random(-1.0, 1.0)
			move:Normalize()
			move:Mul(math.random(256, 768) * strength)
			move:Mul(twitch_multiplier) -- (less up / down, that can gib the body)

			local rotate = Vector(0, 0, 0)
			rotate:Random(-40.0, 40.0)
			rotate:Mul(strength)

			phys:ApplyForceCenter(move)
			phys:ApplyTorqueCenter(rotate)
		end
	end
end

-- getting up (its own function, so that nothing that goes wrong with the flailing / twitching can keep the body down)
function ENT:CheckGetUp(target, org, dt)
	local spineSpeedSqr = IsValid(self.spine) and self.spine:GetVelocity():LengthSqr() or 0
	local water = target:WaterLevel()

	-- a body that can never get up again dies after a while (the time runs back when it is treated and can recover after all)
	local deathTime = Num("hg_npcfake_death_time", 25)
	local doomed = deathTime > 0 and Fake().CannotRecover(org)
	self.dyingTime = math.max((self.dyingTime or 0) + (doomed and dt or -dt), 0)

	if doomed and self.dyingTime >= deathTime then
		self.getUpBlock = "died: " .. doomed
		Fake().Die(target, org)

		return
	end

	-- (downTime only starts over when the body is hit; what keeps it down is asked every time)
	self.getUpBlock = nil

	if Bool("hg_npcfake_getup", true) then
		local ok, why = Fake().CanGetUp(target, org)

		if not ok then
			self.getUpBlock = doomed and string.format("%s, dies in %.1f s", why, deathTime - self.dyingTime) or why
		elseif spineSpeedSqr >= 2500 or water >= 2 then
			self.getUpBlock = "still moving / in water"
		else
			local needed = math.max(Num("hg_npcfake_down_time", 3.5), target.hgFakeData and target.hgFakeData.minDown or 0)

			if self.downTime >= needed then
				self:StandUp(target)

				return
			end

			self.getUpBlock = string.format("waiting (%.1f / %.1f s)", self.downTime, needed)
		end
	else
		self.getUpBlock = "getting up is off (hg_npcfake_getup)"
	end

	if Bool("hg_npcfake_debug", false) and CurTime() >= (self.nextDebug or 0) then
		self.nextDebug = CurTime() + 2
		print(string.format("[Static] downed %s #%d: %s (down %.1f s)", target.hgFakeData and target.hgFakeData.class or "?", target:EntIndex(), tostring(self.getUpBlock), self.downTime))
	end
end

-- Force limits ("Clamp-a-Force"): no bone of the body goes faster than this, however hard it was hit or however much the flailing
-- piled up. (the numbers are the hg_npcfake_max_speed / hg_npcfake_max_spin settings)
function ENT:ClampBones(target)
	if not Bool("hg_npcfake_clamp", true) then return end

	local maxSpeed = Num("hg_npcfake_max_speed", 1800)
	local maxSpin = Num("hg_npcfake_max_spin", 2000)
	local maxSpeedSqr, maxSpinSqr = maxSpeed * maxSpeed, maxSpin * maxSpin

	for i = 0, target:GetPhysicsObjectCount() - 1 do
		local phys = target:GetPhysicsObjectNum(i)

		if IsValid(phys) then
			local velocity = phys:GetVelocity()
			if velocity:LengthSqr() > maxSpeedSqr then
				phys:SetVelocity(velocity:GetNormalized() * maxSpeed)
			end

			local spin = phys:GetAngleVelocity()
			if spin:LengthSqr() > maxSpinSqr then
				phys:SetAngleVelocity(spin:GetNormalized() * maxSpin)
			end
		end
	end
end

-- the NPC gets up: it is created again (hidden) and the body is blended into it (see the unfaker entity), then the body goes
function ENT:StandUp(target)
	local npc, ok, why = Fake().Respawn(target)

	if not ok or not IsValid(npc) then
		-- (could not do it: try again a bit later)
		self.downTime = -2
		self.getUpBlock = "the NPC could not be made again: " .. tostring(why)
		self.failedGetUps = (self.failedGetUps or 0) + 1

		if self.failedGetUps <= 3 then print("[Static] NPC fake: " .. self.getUpBlock) end

		return
	end

	local time = Num("hg_npcfake_getup_time", 1.5)

	self.fakingUp = true
	self.fakeParent = npc
	self.fakeUpStart = CurTime()
	self.fakeUpEnd = CurTime() + time

	-- (the NPC took over the organism)
	target.organism = nil
	target.hgFakeData = nil

	-- the body is only removed because it turned into the NPC again: no gibs (headgib/init_sv.lua blows up every ragdoll that is removed)
	target.hg_no_fullbody_remove_gib = true

	if IsValid(self.bullseye) then self.bullseye:Remove() end

	-- the body blends into the NPC, only the clientside copy (unfaker) is seen
	local phys = target:GetPhysicsObject()
	if IsValid(phys) then phys:EnableGravity(false) end

	target:SetNotSolid(true)
	target:SetMoveType(MOVETYPE_NONE)
	target:SetRenderMode(RENDERMODE_NONE)
	target:DrawShadow(false)

	local unfaker = ents.Create("hg_npcfake_unfaker")

	if IsValid(unfaker) then
		unfaker:SetPos(target:GetPos())
		unfaker:SetNWEntity("parent", target)
		unfaker:SetNWEntity("parent_npc", npc)
		unfaker:SetNWFloat("fake_start", self.fakeUpStart)
		unfaker:SetNWFloat("fake_end", self.fakeUpEnd)
		unfaker:SetNWInt("citizentype", target.citizentype or 0)
		unfaker:Spawn()
		unfaker:Activate()
		self.unfaker = unfaker
	end

	timer.Simple(time, function()
		Fake().FinishGetUp(npc, target)

		if IsValid(self) then self:Remove() end
	end)
end

-- (per physics tick; the first call of a tick does everything for all bones)
function ENT:PhysicsSimulate(phys, delta)
	local tick = engine.TickCount()
	if self.lastSimTick == tick then return end
	self.lastSimTick = tick

	local target = self.target
	if not IsValid(target) then return end

	if self.fakingUp then
		self:BlendIntoNPC(target)
	elseif self.shouldFlail or self.shouldChoke then
		self:Flail(target)
	end
end

-- (flailing: the bones try to copy the pose of the flailing animation of the invisible police model)
function ENT:Flail(target)
	local strength = self.strength or 0
	if strength <= 0 then return end

	local writhe = Num("hg_npcfake_writhe", 1)
	local maxSpin = Num("hg_npcfake_max_spin", 2000) * 0.25
	local maxSpinSqr = maxSpin * maxSpin

	self.flailMap = self.flailMap or {}

	for i = 1, target:GetPhysicsObjectCount() - 1 do
		local phys = target:GetPhysicsObjectNum(i)
		local map = self.flailMap[i]

		if map == nil then
			-- (bones are looked up by name, the police model and the NPC do not need the same bone order)
			map = false
			local bone = target:TranslatePhysBoneToBone(i)
			local parent = bone and bone >= 0 and target:GetBoneParent(bone) or -1

			if parent and parent >= 0 then
				local selfBone = self:LookupBone(target:GetBoneName(bone))
				local selfParent = self:LookupBone(target:GetBoneName(parent))

				if selfBone and selfBone >= 0 and selfParent and selfParent >= 0 then
					map = { selfBone, selfParent, parent }
				end
			end

			self.flailMap[i] = map
		end

		if map and IsValid(phys) then
			local _, boneAng = self:GetBonePosition(map[1])
			local _, parentAng = self:GetBonePosition(map[2])
			local _, localAng = WorldToLocal(vector_origin, boneAng, vector_origin, parentAng)
			local parentPos, parentWorldAng = target:GetBonePosition(map[3])
			local _, wantedAng = LocalToWorld(vector_origin, localAng, parentPos, parentWorldAng)

			local spin = self:PhysAlignAngles(phys, wantedAng)
			spin:Mul(2 * strength * writhe)

			if spin:LengthSqr() > maxSpinSqr then
				spin:Normalize()
				spin:Mul(maxSpin)
			end

			phys:AddAngleVelocity(spin)
		end
	end
end

-- (getting up: the bones are pulled to where the new NPC's bones are)
function ENT:BlendIntoNPC(target)
	local npc = self.fakeParent

	if not IsValid(npc) then
		self:Remove()

		return
	end

	local progress = math.Clamp((CurTime() - self.fakeUpStart) / math.max(self.fakeUpEnd - self.fakeUpStart, 0.01), 0, 1)

	for _, bone in ipairs(self.physBones) do
		local phys = bone.phys
		local npcBone = npc:LookupBone(bone.name)
		local matrix = IsValid(phys) and npcBone and npcBone >= 0 and npc:GetBoneMatrix(npcBone) or nil

		if matrix then
			-- (a shadow for the bone to follow: positions cannot be set inside the physics tick)
			phys:ComputeShadowControl({
				secondstoarrive = 0.01,
				pos = LerpVector(progress, phys:GetPos(), matrix:GetTranslation()),
				angle = LerpAngle(progress, phys:GetAngles(), matrix:GetAngles()),
				maxspeed = 400,
				maxangular = 2000,
				maxspeeddamp = 60,
				maxangularspeeddamp = 600,
			})

			phys:Wake()
		end
	end
end

function ENT:OnRemove()
	local target = self.target

	if IsValid(target) and target.hgFakeController == self then
		target.hgFakeController = nil
	end

	if IsValid(self.bullseye) then self.bullseye:Remove() end
end

function ENT:GetRelationship()
	return D_FR
end
