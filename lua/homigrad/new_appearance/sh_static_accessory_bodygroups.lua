-- Accessory bodygroups.
-- An accessory whose model has real bodygroups (more than one option) gets its own rows in the appearance menu's
-- Bodygroups popup. Accessories without bodygroups add nothing there. The choices are stored in
-- appearance.ABodygroups under "acc|<accessory>|<bodygroup>" = <submodel name>, so they are saved with the appearance,
-- and the player's own bodygroup code (which looks bodygroups up by name) ignores them.
hg = hg or {}

local PREFIX = "acc|"

local TUNE_PREFIX = "accpos|"
local SKIN_PREFIX = "accskin|"

-- skin picked for an accessory in the Bodygroups popup (only offered for accessories with skinpick = true and more than one skin):
-- "accskin|<accessory>" = "<skin number>"
function hg.AccessorySkinKey(accessory)
	return SKIN_PREFIX .. tostring(accessory)
end

function hg.AccessoryBodygroupKey(accessory, bodygroup)
	return PREFIX .. tostring(accessory) .. "|" .. tostring(bodygroup)
end

-- placement tweaks from the appearance menu's tuner, stored next to the bodygroups as
-- "accpos|<accessory>" = "up,forward,side,pitch,yaw,roll,scale" (changes on top of the accessory's own placement)
function hg.AccessoryTuneKey(accessory)
	return TUNE_PREFIX .. tostring(accessory)
end

local tuneCache = {}

function hg.ParseAccessoryTune(str)
	if not isstring(str) then return nil end
	local cached = tuneCache[str]
	if cached ~= nil then return cached or nil end

	local out = {}
	for part in string.gmatch(str, "[^,]+") do out[#out + 1] = tonumber(part) end
	if #out ~= 7 then tuneCache[str] = false return nil end

	for i = 1, 3 do out[i] = math.Clamp(out[i], -40, 40) end
	for i = 4, 6 do out[i] = math.Clamp(out[i], -360, 360) end
	out[7] = math.Clamp(out[7], 0.25, 4)
	tuneCache[str] = out
	return out
end

function hg.EncodeAccessoryTune(t)
	return string.format("%.2f,%.2f,%.2f,%.1f,%.1f,%.1f,%.3f", t[1], t[2], t[3], t[4], t[5], t[6], t[7])
end

if SERVER then
	-- the ones that belong to accessories this appearance actually wears, as a small table to network
	function hg.CollectAccessoryBodygroups(tbl)
		local out = {}
		if not istable(tbl) or not istable(tbl.ABodygroups) or not istable(tbl.AAttachments) then return out end
		local worn = {}
		for _, name in ipairs(tbl.AAttachments) do
			if isstring(name) and hg.Accessories and hg.Accessories[name] then worn[name] = true end
		end

		local count = 0
		for key, value in pairs(tbl.ABodygroups) do
			if count >= 32 then break end
			if isstring(key) and isstring(value) and #key <= 128 and #value <= 64 then
				local isTune = string.sub(key, 1, #TUNE_PREFIX) == TUNE_PREFIX
				local isSkin = string.sub(key, 1, #SKIN_PREFIX) == SKIN_PREFIX
				if isTune or isSkin or string.sub(key, 1, #PREFIX) == PREFIX then
					local accessory = string.Split(key, "|")[2]
					local valid = (not isTune or hg.ParseAccessoryTune(value)) and (not isSkin or string.match(value, "^%d%d?%d?$"))
					if accessory and worn[accessory] and valid then
						out[key] = value
						count = count + 1
					end
				end
			end
		end
		return out
	end
end

if CLIENT then
	local cache, skinCache = {}, {}

	local function Probe(accessory)
		if cache[accessory] then return end

		local data = hg.Accessories and hg.Accessories[accessory]
		local groups, skins = {}, 1
		if data and data.model then
			local probe = ClientsideModel(data.model, RENDERGROUP_OTHER)
			if IsValid(probe) then
				probe:SetNoDraw(true)
				skins = probe:SkinCount() or 1
				for _, bg in ipairs(probe:GetBodyGroups()) do
					local group = {name = bg.name, options = {}, idx = {}}
					for i = 0, #bg.submodels do
						local sub = bg.submodels[i]
						if isstring(sub) and sub ~= "" then
							group.options[#group.options + 1] = sub
							group.idx[#group.options] = i
						end
					end
					if #group.options > 1 and isstring(bg.name) and bg.name ~= "" then groups[#groups + 1] = group end
				end
				probe:Remove()
			end
		end

		cache[accessory] = groups
		skinCache[accessory] = skins
	end

	-- the bodygroups of an accessory model that offer a choice: { {name = , options = {}, idx = {}} ... }
	-- (empty table for every accessory without any - nothing is shown for those)
	function hg.GetAccessoryBodygroups(accessory)
		Probe(accessory)
		return cache[accessory]
	end

	-- how many skins the accessory's model has
	function hg.GetAccessorySkinCount(accessory)
		Probe(accessory)
		return skinCache[accessory] or 1
	end

	-- puts the chosen bodygroups on an accessory model. owner: the player (or preview model) the accessory hangs on;
	-- the choices are read from owner.StaticAccBG (the appearance menu preview) or from the networked "AccBodygroups"
	local function GetMap(owner, ent)
		local map = owner and owner.StaticAccBG
		if not istable(map) then
			if IsValid(owner) and owner.GetNetVar then map = owner:GetNetVar("AccBodygroups") end
			if not istable(map) and IsValid(ent) and ent.GetNetVar then map = ent:GetNetVar("AccBodygroups") end
		end
		if not istable(map) or next(map) == nil then return nil end
		return map
	end

	-- the placement tweak of an accessory (7 numbers) or nil when there is none
	function hg.GetAccessoryTune(accessory, owner, ent)
		local map = GetMap(owner, ent)
		if not map then return nil end
		return hg.ParseAccessoryTune(map[hg.AccessoryTuneKey(accessory)])
	end

	-- the skin picked in the menu (a number) or nil
	function hg.GetAccessorySkin(accessory, owner, ent)
		local map = GetMap(owner, ent)
		local value = map and map[hg.AccessorySkinKey(accessory)]
		return isstring(value) and tonumber(value) or nil
	end

	function hg.ApplyAccessoryBodygroups(model, accessory, owner, ent)
		if not IsValid(model) then return end

		local map = GetMap(owner, ent)
		if not map then return end

		for _, bg in ipairs(model:GetBodyGroups()) do
			local want = bg.name and map[hg.AccessoryBodygroupKey(accessory, bg.name)]
			if isstring(want) then
				for i = 0, #bg.submodels do
					if bg.submodels[i] == want then
						if model:GetBodygroup(bg.id) ~= i then model:SetBodygroup(bg.id, i) end
						break
					end
				end
			end
		end
	end
end
