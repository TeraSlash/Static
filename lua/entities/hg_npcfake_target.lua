AddCSLuaFile()

-- An invisible "bullseye" that follows a downed NPC's head, so other NPCs that hate that kind of NPC keep shooting at it
-- (hg_npcfake_*, see lua/homigrad/sv_npc_fake.lua). It goes away when the body gets up, dies or is removed.

ENT.Type = "ai"
ENT.Base = "base_ai"
ENT.AutomaticFrameAdvance = true

function ENT:Classify()
	return CLASS_NONE
end

if not SERVER then return end

local OFFSET_HEAD = Vector(0, 0, 8)
local OFFSET_TORSO = Vector(0, 0, 12)

local function Bool(name, fallback)
	local cv = GetConVar(name)
	if not cv then return fallback end

	return cv:GetBool()
end

-- (the NPC "me" is hated by -> hates the body too)
local function UpdateRelationship(npc, me)
	if not IsValid(npc) or not npc:IsNPC() or npc:GetClass() == "hg_npcfake_target" then return end

	if IsValid(me.dummy) and npc:Disposition(me.dummy) == D_HT then
		npc:AddEntityRelationship(me, D_HT, -1)
	else
		npc:AddEntityRelationship(me, D_NU, -1)
	end
end

local function RemoveRelationship(npc, me)
	if not IsValid(npc) or not npc:IsNPC() or npc:GetClass() == "hg_npcfake_target" then return end

	npc:AddEntityRelationship(me, D_NU, -1)
	npc:ClearEnemyMemory(me)

	if npc:GetEnemy() == me then
		npc:SetEnemy(NULL)
		npc:ClearSchedule()
	end
end

function ENT:Initialize()
	local ragdoll = self.ragdoll_to_follow
	local data = IsValid(ragdoll) and ragdoll.hgFakeData

	if not data then
		self:Remove()

		return
	end

	self:SetModel("models/maxofs2d/hover_basic.mdl")
	self:SetCollisionGroup(COLLISION_GROUP_NONE)
	self:SetHullType(HULL_TINY_CENTERED)
	self:SetNoDraw(not Bool("hg_npcfake_debug_targets", false))

	-- (an NPC of the same kind that is never spawned: only used to ask "who hates this kind of NPC")
	self.dummy = ents.Create(data.class)
	if IsValid(self.dummy) then self.dummy:SetPos(Vector(0, -32768, 0)) end

	-- (the body must not block the line of sight to its own bullseye)
	ragdoll:SetCollisionGroup(COLLISION_GROUP_DEBRIS)

	self.stopped = nil
	self.hookName = "hgnpcfake-target-" .. self:GetCreationID()

	hook.Add("OnEntityCreated", self.hookName, function(newEnt)
		-- (an entity is not an NPC yet inside OnEntityCreated)
		timer.Simple(0.1, function()
			if IsValid(self) and not self.stopped and IsValid(newEnt) then
				UpdateRelationship(newEnt, self)
			end
		end)
	end)
end

function ENT:Think()
	local ragdoll = self.ragdoll_to_follow

	if not IsValid(ragdoll) then
		self:Remove()

		return
	end

	local head = ragdoll:LookupBone("ValveBiped.Bip01_Head1")
	local headPhys = Bool("hg_npcfake_target_head", true) and head and head >= 0 and ragdoll:GetPhysicsObjectNum(ragdoll:TranslateBoneToPhysBone(head)) or nil

	if IsValid(headPhys) then
		self:SetPos(headPhys:GetPos() + OFFSET_HEAD)
	else
		self:SetPos(ragdoll:GetPos() + OFFSET_TORSO)
	end

	self:SetNoDraw(not Bool("hg_npcfake_debug_targets", false))

	self:NextThink(CurTime())

	local org = ragdoll.organism

	if not org then return true end

	if not org.alive then
		self:Remove()

		return
	end

	-- nobody shoots at a body that is out cold
	local stop = Bool("hg_npcfake_untarget_unconscious", true) and ((org.consciousness or 1) <= 0.4 or org.critical) or false

	if stop ~= self.stopped then
		self.stopped = stop

		if stop then
			self:SetColor(Color(255, 0, 0))

			for _, npc in ipairs(ents.GetAll()) do
				RemoveRelationship(npc, self)
			end
		else
			self:SetColor(Color(0, 255, 0))

			for _, npc in ipairs(ents.GetAll()) do
				UpdateRelationship(npc, self)
			end
		end
	end

	return true
end

function ENT:OnRemove()
	if self.hookName then hook.Remove("OnEntityCreated", self.hookName) end

	for _, npc in ipairs(ents.GetAll()) do
		RemoveRelationship(npc, self)
	end

	if IsValid(self.dummy) then self.dummy:Remove() end
end
