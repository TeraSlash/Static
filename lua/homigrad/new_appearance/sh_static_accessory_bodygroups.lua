-- Accessory bodygroups.
-- An accessory whose model has real bodygroups (more than one option) gets its own rows in the appearance menu's
-- Bodygroups popup. Accessories without bodygroups add nothing there. The choices are stored in
-- appearance.ABodygroups under "acc|<accessory>|<bodygroup>" = <submodel name>, so they are saved with the appearance,
-- and the player's own bodygroup code (which looks bodygroups up by name) ignores them.
hg = hg or {}

local PREFIX = "acc|"

function hg.AccessoryBodygroupKey(accessory, bodygroup)
	return PREFIX .. tostring(accessory) .. "|" .. tostring(bodygroup)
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
			if count >= 16 then break end
			if isstring(key) and isstring(value) and #key <= 128 and #value <= 64 and string.sub(key, 1, #PREFIX) == PREFIX then
				local accessory = string.Split(key, "|")[2]
				if accessory and worn[accessory] then
					out[key] = value
					count = count + 1
				end
			end
		end
		return out
	end
end

if CLIENT then
	local cache = {}

	-- the bodygroups of an accessory model that offer a choice: { {name = , options = {}, idx = {}} ... }
	-- (empty table for every accessory without any - nothing is shown for those)
	function hg.GetAccessoryBodygroups(accessory)
		if cache[accessory] then return cache[accessory] end

		local data = hg.Accessories and hg.Accessories[accessory]
		local groups = {}
		if data and data.model then
			local probe = ClientsideModel(data.model, RENDERGROUP_OTHER)
			if IsValid(probe) then
				probe:SetNoDraw(true)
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
		return groups
	end

	-- puts the chosen bodygroups on an accessory model. owner: the player (or preview model) the accessory hangs on;
	-- the choices are read from owner.StaticAccBG (the appearance menu preview) or from the networked "AccBodygroups"
	function hg.ApplyAccessoryBodygroups(model, accessory, owner, ent)
		if not IsValid(model) then return end

		local map = owner and owner.StaticAccBG
		if not istable(map) then
			local source = owner
			if IsValid(source) and source.GetNetVar then map = source:GetNetVar("AccBodygroups") end
			if not istable(map) and IsValid(ent) and ent.GetNetVar then map = ent:GetNetVar("AccBodygroups") end
		end
		if not istable(map) or next(map) == nil then return end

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
