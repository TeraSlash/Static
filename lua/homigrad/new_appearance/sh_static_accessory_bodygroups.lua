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
	-- ready-made for the renderer (so nothing is built every frame)
	if Vector and Angle then
		out.vec = Vector(out[1], -out[2], out[3])
		out.turn = Angle(out[4], out[5], out[6])
	end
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
	-- the accessory choices of a body: the appearance menu preview (owner.StaticAccBG) or the networked "AccBodygroups".
	-- Looked up ONCE per accessory draw and handed to the functions below.
	function hg.GetAccessoryMap(owner, ent)
		local map = owner and owner.StaticAccBG
		if not istable(map) then
			if IsValid(owner) and owner.GetNetVar then map = owner:GetNetVar("AccBodygroups") end
			if not istable(map) and IsValid(ent) and ent.GetNetVar then map = ent:GetNetVar("AccBodygroups") end
		end
		if not istable(map) or next(map) == nil then return nil end
		return map
	end

	-- key strings are built once per accessory, not every frame
	local keyCache = {}
	local function Keys(accessory)
		local k = keyCache[accessory]
		if not k then
			k = {tune = hg.AccessoryTuneKey(accessory), skin = hg.AccessorySkinKey(accessory), bg = {}}
			keyCache[accessory] = k
		end
		return k
	end

	-- the placement tweak of an accessory (7 numbers + .vec / .turn) or nil when there is none
	function hg.GetAccessoryTune(accessory, map)
		if not map then return nil end
		return hg.ParseAccessoryTune(map[Keys(accessory).tune])
	end

	-- the skin picked in the menu (a number) or nil
	function hg.GetAccessorySkin(accessory, map)
		local value = map and map[Keys(accessory).skin]
		return isstring(value) and tonumber(value) or nil
	end

	-- puts the chosen bodygroups on an accessory model. The model's choosable groups are worked out once (and cached on the
	-- model); after that a frame costs one table read per group, and a model without bodygroups costs one field check.
	function hg.ApplyAccessoryBodygroups(model, accessory, map)
		if model.StaticBGNone then return end

		local groups = model.StaticBGGroups
		if not groups then
			groups = {}
			local keys = Keys(accessory)
			for _, bg in ipairs(model:GetBodyGroups()) do
				if isstring(bg.name) and bg.name ~= "" and #bg.submodels >= 1 then
					local key = keys.bg[bg.name]
					if not key then
						key = hg.AccessoryBodygroupKey(accessory, bg.name)
						keys.bg[bg.name] = key
					end
					groups[#groups + 1] = {id = bg.id, key = key, subs = bg.submodels, default = model:GetBodygroup(bg.id)}
				end
			end
			model.StaticBGGroups = groups
			if #groups == 0 then
				model.StaticBGNone = true
				return
			end
		end
		if not map and not model.StaticBGSet then return end
		model.StaticBGSet = map ~= nil

		for i = 1, #groups do
			local group = groups[i]
			local want = map and map[group.key] or nil
			if want ~= group.want then
				group.want = want
				local index = group.default
				if isstring(want) then
					for n = 0, #group.subs do
						if group.subs[n] == want then index = n break end
					end
				end
				model:SetBodygroup(group.id, index)
			end
		end
	end
end
