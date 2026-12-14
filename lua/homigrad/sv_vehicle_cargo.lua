-- Vehicle cargo: things that end up inside a vehicle freeze after about a second and travel with it,
-- until somebody picks them up (hands, E, physgun / gravity gun).
--
--   hg_vehicle_freeze           0/1    master switch (default 1)
--   hg_vehicle_freeze_delay     secs   how long something has to be inside before it freezes (default 1)
--   hg_vehicle_freeze_ragdolls  0/1    also freeze bodies / ragdolls (default 0; dead bodies are the least predictable thing to parent)
--
-- "Freezing" = motion off + parented to the vehicle, so the item keeps its place while the vehicle moves.
-- Works for LVS, Glide and simfphys vehicles and for the ordinary drivable prop_vehicle_* ones.

if CLIENT then return end

local function MakeConVar(name, default, help, min, max)
	if ConVarExists(name) then return GetConVar(name) end

	return CreateConVar(name, default, bit.bor(FCVAR_ARCHIVE, FCVAR_REPLICATED, FCVAR_NOTIFY), help, min, max)
end

local cv_on = MakeConVar("hg_vehicle_freeze", "1", "Things inside a vehicle freeze to it after a moment until picked up", 0, 1)
local cv_delay = MakeConVar("hg_vehicle_freeze_delay", "1", "Seconds something must be inside a vehicle before it freezes", 0, 10)
local cv_ragdolls = MakeConVar("hg_vehicle_freeze_ragdolls", "0", "Also freeze ragdolls / bodies inside vehicles", 0, 1)

hg = hg or {}

local SCAN_INTERVAL = 0.25
local MAX_PER_VEHICLE = 60
local MAX_REL_SPEED = 450       -- anything flying through faster than this (relative to the vehicle) is not "put inside"

local vehicles = {}             -- [vehicle] = true
local pending = {}              -- [ent] = { veh = vehicle, since = time }
local frozen = setmetatable({}, { __mode = "k" }) -- [ent] = vehicle

local neverFreeze = {
	prop_dynamic = true, prop_door_rotating = true, prop_physics_override = false,
	worldspawn = true, player = true, predicted_viewmodel = true, physgun_beam = true,
	env_fire = true, entityflame = true, crossbow_bolt = true, npc_grenade_frag = true,
	hg_firework_rocket = true,
}

local function IsVehicleEnt(ent)
	if not IsValid(ent) then return false end
	if ent.LVS or ent.IsGlideVehicle or ent.IsSimfphysCar then return true end

	local class = ent:GetClass()
	if class == "gmod_sent_vehicle_fphysics_base" then return true end

	if ent:IsVehicle() then
		return not hg.isdriveablevehicle or hg.isdriveablevehicle(ent)
	end

	return false
end

local neverCache = {}   -- [class] = true / false (worked out once per class)

local function NeverClassName(class)
	if neverFreeze[class] then return true end
	if class:sub(1, 4) == "lvs_" or class:sub(1, 6) == "glide_" or class:sub(1, 11) == "prop_vehicle" then return true end
	if class:sub(1, 5) == "func_" or class:sub(1, 5) == "info_" or class:sub(1, 3) == "env_" then return true end
	if class:sub(1, 22) == "gmod_sent_vehicle_fphy" then return true end

	return false
end

local function NeverClass(class)
	local v = neverCache[class]
	if v == nil then
		v = NeverClassName(class)
		neverCache[class] = v
	end

	return v
end

---------------------------------------------------------------------------------------------------------------------
-- freeze / release
---------------------------------------------------------------------------------------------------------------------

local function SetMotion(ent, enabled)
	if ent:GetClass() == "prop_ragdoll" then
		for i = 0, ent:GetPhysicsObjectCount() - 1 do
			local phys = ent:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				phys:EnableMotion(enabled)
				if enabled then phys:Wake() end
			end
		end

		return
	end

	local phys = ent:GetPhysicsObject()
	if IsValid(phys) then
		phys:EnableMotion(enabled)
		if enabled then phys:Wake() end
	end
end

local pinned = setmetatable({}, { __mode = "k" }) -- [ragdoll] = { veh = vehicle, lpos = { [bone] = vector }, lang = { [bone] = angle } }

local function Freeze(ent, veh)
	if not IsValid(ent) or not IsValid(veh) or frozen[ent] then return end

	if ent:GetClass() == "prop_ragdoll" then
		-- a ragdoll's bones do not follow a parent (it just hangs in the air while the vehicle drives off), so every bone
		-- is remembered relative to the vehicle and put back in place each tick (see the Think hook further down)
		local data = { veh = veh, lpos = {}, lang = {} }
		local bones = 0

		for i = 0, ent:GetPhysicsObjectCount() - 1 do
			local phys = ent:GetPhysicsObjectNum(i)
			if IsValid(phys) then
				data.lpos[i] = veh:WorldToLocal(phys:GetPos())
				data.lang[i] = veh:WorldToLocalAngles(phys:GetAngles())
				bones = bones + 1
			end
		end

		if bones == 0 then return end

		SetMotion(ent, false)
		pinned[ent] = data
	else
		local pos, ang = ent:GetPos(), ent:GetAngles()
		local lpos, lang = veh:WorldToLocal(pos), veh:WorldToLocalAngles(ang)

		SetMotion(ent, false)

		ent:SetParent(veh)
		ent:SetLocalPos(lpos)
		ent:SetLocalAngles(lang)
	end

	ent.hgVehFrozen = veh
	frozen[ent] = veh

	if not veh.hgVehCargoHooked then
		veh.hgVehCargoHooked = true

		-- if the vehicle goes away, its cargo is dropped instead of being deleted with it
		veh:CallOnRemove("HG_VehicleCargo", function(v)
			for item, owner in pairs(frozen) do
				if owner == v and IsValid(item) then
					hg.ReleaseVehicleItem(item, true)
				end
			end
		end)
	end
end

-- give an item back to the world (picked up, or its vehicle is gone)
function hg.ReleaseVehicleItem(ent, vehicleGone)
	if not IsValid(ent) or not frozen[ent] then return end

	local veh = frozen[ent]
	frozen[ent] = nil
	ent.hgVehFrozen = nil
	pending[ent] = nil

	if pinned[ent] then
		-- (a ragdoll was never parented, its bones are simply let go where they are)
		pinned[ent] = nil
	else
		local pos, ang = ent:GetPos(), ent:GetAngles()

		ent:SetParent(NULL)
		ent:SetPos(pos)
		ent:SetAngles(ang)
	end

	SetMotion(ent, true)

	-- carry on with the vehicle's speed, so it isn't left behind
	if IsValid(veh) then
		local vel = veh:GetVelocity()

		if ent:GetClass() == "prop_ragdoll" then
			for i = 0, ent:GetPhysicsObjectCount() - 1 do
				local phys = ent:GetPhysicsObjectNum(i)
				if IsValid(phys) then phys:SetVelocity(vel) end
			end
		else
			local phys = ent:GetPhysicsObject()
			if IsValid(phys) then phys:SetVelocity(vel) end
		end
	end

	-- do not instantly re-freeze while it is being picked up
	ent.hgVehNoFreezeUntil = CurTime() + 2
end

-- keeps frozen ragdolls with their vehicle
hook.Add("Think", "HG_VehicleCargo_PinRagdolls", function()
	if next(pinned) == nil then return end

	for ent, data in pairs(pinned) do
		local veh = data.veh

		if not IsValid(ent) then
			pinned[ent] = nil
		elseif not IsValid(veh) then
			hg.ReleaseVehicleItem(ent, true)
		else
			local lang = data.lang

			for i, lpos in pairs(data.lpos) do
				local phys = ent:GetPhysicsObjectNum(i)
				if IsValid(phys) then
					phys:SetPos(veh:LocalToWorld(lpos), true)
					phys:SetAngles(veh:LocalToWorldAngles(lang[i]))
				end
			end
		end
	end
end)

local function Release(ent)
	if IsValid(ent) and ent.hgVehFrozen then
		hg.ReleaseVehicleItem(ent)
	end
end

-- E on it (weapons, items, props)
hook.Add("PlayerUse", "HG_VehicleCargo_Use", function(ply, ent)
	Release(ent)
end)

hook.Add("AllowPlayerPickup", "HG_VehicleCargo_Carry", function(ply, ent)
	Release(ent)
end)

hook.Add("OnPlayerPhysicsPickup", "HG_VehicleCargo_PhysPickup", function(ply, ent)
	Release(ent)
end)

-- physgun / gravity gun
hook.Add("PhysgunPickup", "HG_VehicleCargo_Physgun", function(ply, ent)
	Release(ent)
end)

hook.Add("GravGunPickupAllowed", "HG_VehicleCargo_Gravgun", function(ply, ent)
	Release(ent)
end)

hook.Add("GravGunPunt", "HG_VehicleCargo_Punt", function(ply, ent)
	Release(ent)
end)

---------------------------------------------------------------------------------------------------------------------
-- finding what is inside a vehicle
---------------------------------------------------------------------------------------------------------------------

local function RegisterVehicle(ent)
	if IsVehicleEnt(ent) then vehicles[ent] = true end
end

-- new entities wait in a list and are looked at by the next scans once they have existed for a moment (their vehicle fields
-- are not set yet when they are created) - cheaper than one timer per entity
local newEnts, newTimes, newCount = {}, {}, 0

hook.Add("OnEntityCreated", "HG_VehicleCargo_Track", function(ent)
	newCount = newCount + 1
	newEnts[newCount] = ent
	newTimes[newCount] = CurTime()
end)

-- (entities are in creation order, so the old enough ones are always at the front)
local function FlushNewEnts(now)
	if newCount == 0 then return end

	local i = 1
	while i <= newCount and now - newTimes[i] >= 0.2 do
		local ent = newEnts[i]
		if IsValid(ent) then RegisterVehicle(ent) end
		i = i + 1
	end

	if i == 1 then return end

	local n = 0
	for j = i, newCount do
		n = n + 1
		newEnts[n], newTimes[n] = newEnts[j], newTimes[j]
	end
	for j = n + 1, newCount do
		newEnts[j], newTimes[j] = nil, nil
	end
	newCount = n
end

local function RescanVehicles()
	for _, ent in ipairs(ents.GetAll()) do
		RegisterVehicle(ent)
	end
end

hook.Add("InitPostEntity", "HG_VehicleCargo_Init", RescanVehicles)
timer.Create("HG_VehicleCargo_Rescan", 10, 0, RescanVehicles)

local function Inside(veh, ent, mins, maxs)
	local lp = veh:WorldToLocal(ent:WorldSpaceCenter())

	return lp.x > mins.x and lp.x < maxs.x and lp.y > mins.y and lp.y < maxs.y and lp.z > mins.z and lp.z < maxs.z
end

local function CanFreeze(ent, veh, vehRadius, mins, maxs, heldSet, vehVel, now, allowRagdolls, fakeRagdolls)
	if ent == veh or not IsValid(ent) then return false end

	local class = ent:GetClass()
	if NeverClass(class) then return false end
	if (ent.hgVehNoFreezeUntil or 0) > now then return false end

	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) or not phys:IsMotionEnabled() then return false end

	-- (cheap checks above, the position test, then the rest)
	if not Inside(veh, ent, mins, maxs) then return false end

	if ent:IsPlayer() or ent:IsNPC() or ent:IsNextBot() or ent:IsVehicle() or ent.LVS then return false end
	if IsValid(ent:GetParent()) then return false end
	if heldSet[ent] or ent:IsPlayerHolding() then return false end
	if ent:IsWeapon() and IsValid(ent:GetOwner()) then return false end

	if class == "prop_ragdoll" and (not allowRagdolls or fakeRagdolls[ent]) then return false end

	-- something big (another vehicle, a trailer) is not cargo
	if ent:BoundingRadius() > vehRadius * 0.6 then return false end

	if (phys:GetVelocity() - vehVel):Length() > MAX_REL_SPEED then return false end

	if constraint.HasConstraints(ent) then return false end

	return true
end

local function Scan()
	local now = CurTime()
	FlushNewEnts(now)   -- (also while the option is off, so the list never grows)

	if not cv_on:GetBool() then
		if next(pending) then pending = {} end

		-- switched off: whatever is still frozen is let go
		for ent in pairs(frozen) do
			if IsValid(ent) then hg.ReleaseVehicleItem(ent) end
		end

		return
	end

	-- no vehicles on the map: nothing to do
	if next(vehicles) == nil then
		if next(pending) then pending = {} end

		return
	end

	local delay = cv_delay:GetFloat()
	local allowRagdolls = cv_ragdolls:GetBool()

	-- things somebody is holding with their hands, and the ragdolls of living players
	local heldSet, fakeRagdolls = {}, {}
	for _, ply in ipairs(player.GetAll()) do
		local wep = ply:GetActiveWeapon()
		if IsValid(wep) and IsValid(wep.CarryEnt) then
			heldSet[wep.CarryEnt] = true
			-- (backup for any hands weapon that does not call the release itself)
			if wep.CarryEnt.hgVehFrozen then hg.ReleaseVehicleItem(wep.CarryEnt) end
		end

		if ply:Alive() and IsValid(ply.FakeRagdoll) then fakeRagdolls[ply.FakeRagdoll] = true end
	end

	local seen = {}

	for veh in pairs(vehicles) do
		if not IsValid(veh) then
			vehicles[veh] = nil
			continue
		end

		local mins, maxs = veh:OBBMins(), veh:OBBMaxs()
		local vehVel = veh:GetVelocity()
		local vehRadius = veh:BoundingRadius()
		local count = 0

		for _, ent in ipairs(ents.FindInSphere(veh:WorldSpaceCenter(), vehRadius + 16)) do
			if count >= MAX_PER_VEHICLE then break end
			if frozen[ent] then continue end
			if not CanFreeze(ent, veh, vehRadius, mins, maxs, heldSet, vehVel, now, allowRagdolls, fakeRagdolls) then continue end

			count = count + 1
			seen[ent] = true

			local p = pending[ent]
			if not p or p.veh ~= veh then
				pending[ent] = { veh = veh, since = now }
			elseif now - p.since >= delay then
				pending[ent] = nil
				Freeze(ent, veh)
			end
		end
	end

	-- anything that left (or was picked up) before the delay ran out starts over
	for ent in pairs(pending) do
		if not seen[ent] or not IsValid(ent) then pending[ent] = nil end
	end
end

timer.Create("HG_VehicleCargo_Scan", SCAN_INTERVAL, 0, Scan)

concommand.Add("hg_vehicle_freeze_release_all", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end

	local n = 0
	for ent in pairs(frozen) do
		if IsValid(ent) then
			hg.ReleaseVehicleItem(ent)
			n = n + 1
		end
	end

	local msg = "[Static] released " .. n .. " item(s) frozen inside vehicles"
	if IsValid(ply) then ply:PrintMessage(HUD_PRINTCONSOLE, msg) else print(msg) end
end)
