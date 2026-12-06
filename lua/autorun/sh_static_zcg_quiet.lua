-- CS:GO gloves addon: stops the "Couldn't include file ... sh_shared1.lua - File not found" spam.
--
-- The gloves addon keeps a list (ZCGloves.Bound) of the clothing packs it was built with and, every
-- ten seconds, tries to run the Lua of any pack whose clothes are missing from the appearance menu.
-- A pack that is not installed here (ZCITY Clothing+, drill clothes, armbands, ...) cannot be run, so
-- it fails again and again. This removes those packs from the list; installed packs are left alone.
-- Nothing changes for the gloves themselves.

local function PrunePacks()
    local bound = ZCGloves and ZCGloves.Bound
    if not istable(bound) then return end
    for path in pairs(bound) do
        if isstring(path) and not file.Exists(path, "LUA") then
            bound[path] = nil
        end
    end
end

hook.Add("InitPostEntity", "Static_ZCGPrunePacks", PrunePacks)
-- (also right away, in case the gloves addon was loaded before this file)
timer.Simple(0, PrunePacks)
