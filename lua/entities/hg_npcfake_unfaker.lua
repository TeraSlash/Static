AddCSLuaFile()

-- The get-up animation of a downed NPC (hg_npcfake_*, see lua/homigrad/sv_npc_fake.lua).
--
-- While the NPC gets up, the real body and the new NPC are both hidden; every player sees a clientside copy of the body here
-- whose bones are pulled to the bones of the new NPC, so it smoothly turns into the standing NPC.

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.AutomaticFrameAdvance = true

local bones_to_animate = {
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

local function PhysOf(ragdoll, name)
	local bone = ragdoll:LookupBone(name)
	if not bone or bone < 0 then return end

	local physBone = ragdoll:TranslateBoneToPhysBone(bone)
	if not physBone or physBone < 0 then return end

	local phys = ragdoll:GetPhysicsObjectNum(physBone)
	if IsValid(phys) then return phys end
end

local function MoveRagdollTo(ragdoll, pos)
	for i = 0, ragdoll:GetPhysicsObjectCount() - 1 do
		local phys = ragdoll:GetPhysicsObjectNum(i)

		if IsValid(phys) then
			phys:SetPos(pos + ragdoll:WorldToLocal(phys:GetPos()))
		end
	end
end

function ENT:Initialize()
	if SERVER then
		self:SetModel("models/dav0r/hoverball.mdl")
	else
		self:SetNoDraw(true)
	end
end

function ENT:Think()
	local oldRagdoll = self:GetNWEntity("parent")
	local npc = self:GetNWEntity("parent_npc")

	if SERVER then
		if not (IsValid(oldRagdoll) and IsValid(npc)) then
			self:Remove()

			return
		end

		self:NextThink(CurTime() + 0.1)

		return true
	end

	-- clientside from here
	if IsValid(oldRagdoll) and IsValid(npc) then
		local ragdoll = self.ragdoll

		if not self.ready then
			ragdoll = ClientsideRagdoll(oldRagdoll:GetModel())

			if not IsValid(ragdoll) then
				self:NextThink(CurTime() + 0.1)

				return true
			end

			self.ragdoll = ragdoll

			ragdoll:SetMaterial(oldRagdoll:GetMaterial())
			ragdoll:SetSkin(oldRagdoll:GetSkin())
			ragdoll.citizentype = self:GetNWInt("citizentype")

			for i = 0, oldRagdoll:GetNumBodyGroups() - 1 do
				ragdoll:SetBodygroup(i, oldRagdoll:GetBodygroup(i))
			end

			-- (mods that use sub materials, like citizen clothing overhauls)
			for i = 0, 31 do
				local material = oldRagdoll:GetSubMaterial(i)

				if material ~= "" then ragdoll:SetSubMaterial(i, material) end
			end

			ragdoll:SetNoDraw(false)
			ragdoll:DrawShadow(true)

			MoveRagdollTo(ragdoll, oldRagdoll:GetPos())

			-- start in the pose the real body had
			for _, name in ipairs(bones_to_animate) do
				local phys = PhysOf(ragdoll, name)
				local bone = oldRagdoll:LookupBone(name)
				local matrix = phys and bone and bone >= 0 and oldRagdoll:GetBoneMatrix(bone) or nil

				if matrix then
					phys:SetPos(matrix:GetTranslation())
					phys:SetAngles(matrix:GetAngles())
				end
			end

			self.ready = true
		end

		local start, finish = self:GetNWFloat("fake_start"), self:GetNWFloat("fake_end")
		local progress = math.Clamp((CurTime() - start) / math.max(finish - start, 0.01), 0, 1)

		for _, name in ipairs(bones_to_animate) do
			local phys = PhysOf(ragdoll, name)
			local bone = npc:LookupBone(name)

			if IsValid(phys) and bone and bone >= 0 then
				local pos, ang
				local matrix = npc:GetBoneMatrix(bone)

				if matrix then
					pos, ang = matrix:GetTranslation(), matrix:GetAngles()
				else
					pos, ang = npc:GetBonePosition(bone)
				end

				if pos then
					-- (a shadow for the bone to follow: positions cannot be set inside the physics tick)
					phys:ComputeShadowControl({
						secondstoarrive = 0.01,
						pos = LerpVector(progress, phys:GetPos(), pos),
						angle = LerpAngle(progress, phys:GetAngles(), ang),
						maxspeed = 1600,
						maxangular = 8000,
						maxspeeddamp = 480,
						maxangularspeeddamp = 2400,
					})

					phys:Wake()
				end
			end
		end
	elseif self.ragdoll then
		self.ragdoll:Remove()
		self.ragdoll = nil
	end

	self:NextThink(CurTime())

	return true
end

function ENT:OnRemove()
	if CLIENT and IsValid(self.ragdoll) then
		self.ragdoll:Remove()
	end
end
