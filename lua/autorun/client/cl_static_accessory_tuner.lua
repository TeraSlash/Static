-- Placement tuner for accessories (console). Changes show live on your character and in the appearance preview,
-- and the matching Lua line is printed so it can be put into the accessory's definition.
--
--   hg_acc_list [filter]                    accessory names (the key goes in quotes if it has a space)
--   hg_acc_move  "<key>" <up> <forward> <side>      move it (units, negative goes the other way)
--   hg_acc_turn  "<key>" <pitch> <yaw> <roll>       turn it around its own axes (hg_acc_turn "<key>" 0 180 0 = face the other way)
--   hg_acc_scale "<key>" <factor>                   multiply the size (1.1 = 10% bigger)
--   hg_acc_print "<key>"                            print the current values again
-- Both the male and the female placement get the same change.
hg = hg or {}

local function Find(key)
	if not key or key == "" then return end
	if hg.Accessories and hg.Accessories[key] then return key, hg.Accessories[key] end
	-- allow "gta lucha" to be typed as just "lucha" when it is unambiguous
	local found, count
	for k, v in pairs(hg.Accessories or {}) do
		if string.find(string.lower(k), string.lower(key), 1, true) then found, count = k, (count or 0) + 1 end
	end
	if count == 1 then return found, hg.Accessories[found] end
	if count then print("[Static] '" .. key .. "' matches " .. count .. " accessories, be more specific (hg_acc_list " .. key .. ")") end
end

local function Print(key, data)
	for _, field in ipairs({"malepos", "fempos"}) do
		local t = data[field]
		if t then
			print(string.format('  %s = {Vector(%.2f, %.2f, %.2f), Angle(%.1f, %.1f, %.1f), %.3g},', field, t[1].x, t[1].y, t[1].z, t[2].p, t[2].y, t[2].r, t[3] or 1))
		end
	end
end

local function Each(data, fn)
	for _, field in ipairs({"malepos", "fempos"}) do
		if data[field] then fn(data[field]) end
	end
end

concommand.Add("hg_acc_list", function(_, _, args)
	local filter = string.lower(args[1] or "")
	local names = {}
	for k in pairs(hg.Accessories or {}) do
		if k ~= "none" and (filter == "" or string.find(string.lower(k), filter, 1, true)) then names[#names + 1] = k end
	end
	table.sort(names)
	print("[Static] accessories" .. (filter ~= "" and (" matching '" .. filter .. "'") or "") .. ":")
	for _, k in ipairs(names) do print("  " .. k) end
end)

concommand.Add("hg_acc_move", function(_, _, args)
	local key, data = Find(args[1])
	if not data then print('[Static] usage: hg_acc_move "<accessory>" <up> <forward> <side>') return end
	local up, forward, side = tonumber(args[2]) or 0, tonumber(args[3]) or 0, tonumber(args[4]) or 0
	-- head / spine bones: x runs up, forward is -y
	Each(data, function(t) t[1] = t[1] + Vector(up, -forward, side) end)
	print("[Static] " .. key .. ":")
	Print(key, data)
end)

concommand.Add("hg_acc_turn", function(_, _, args)
	local key, data = Find(args[1])
	if not data then print('[Static] usage: hg_acc_turn "<accessory>" <pitch> <yaw> <roll>') return end
	local turn = Angle(tonumber(args[2]) or 0, tonumber(args[3]) or 0, tonumber(args[4]) or 0)
	Each(data, function(t)
		local _, ang = LocalToWorld(vector_origin, turn, vector_origin, t[2])
		t[2] = ang
	end)
	print("[Static] " .. key .. ":")
	Print(key, data)
end)

concommand.Add("hg_acc_scale", function(_, _, args)
	local key, data = Find(args[1])
	if not data then print('[Static] usage: hg_acc_scale "<accessory>" <factor>') return end
	local factor = tonumber(args[2]) or 1
	Each(data, function(t) t[3] = (t[3] or 1) * factor end)
	print("[Static] " .. key .. ":")
	Print(key, data)
end)

concommand.Add("hg_acc_print", function(_, _, args)
	local key, data = Find(args[1])
	if not data then print('[Static] usage: hg_acc_print "<accessory>"') return end
	print("[Static] " .. key .. ":")
	Print(key, data)
end)
