-- Animation finder (for tracking down a kick / any animation by name):
--   static_anims [filter]   lists every sequence of your current model (all of them with no filter,
--                           otherwise only names containing the filter), e.g.  static_anims kick
--   static_anim_log 1       prints the name of every custom animation (hg_CustomAnim) and every
--                           kick / stomp / foot sequence the moment it starts playing - do the tilted
--                           kick with this on and read the name from the console. 0 = off.
-- Play a name you found with:  wwe_taunt <sequence name>   (admins)

concommand.Add("static_anims", function(_, _, args)
    local ply = LocalPlayer()
    if not IsValid(ply) then return end

    local filter = string.lower(args[1] or "")
    local found = 0
    print(string.format("[static_anims] model %s, %d sequences%s", ply:GetModel(), ply:GetSequenceCount(),
        filter ~= "" and (", filter '" .. filter .. "'") or ""))

    for i = 0, ply:GetSequenceCount() - 1 do
        local name = ply:GetSequenceName(i)
        if filter == "" or string.find(string.lower(name), filter, 1, true) then
            found = found + 1
            print(string.format("  %4d  %s  (%.2fs)", i, name, ply:SequenceDuration(i)))
        end
    end

    print("[static_anims] " .. found .. " listed")
end)

local cv_log = CreateClientConVar("static_anim_log", "0", false, false, "Print custom and kick animations as they start", 0, 1)
local lastCustom, lastSeq = "", -1

hook.Add("Think", "Static_AnimLog", function()
    if not cv_log:GetBool() then return end
    local ply = LocalPlayer()
    if not IsValid(ply) then return end

    local custom = ply:GetNWString("hg_CustomAnim", "")
    if custom ~= lastCustom then
        lastCustom = custom
        if custom ~= "" then print("[static_anim_log] custom animation: " .. custom) end
    end

    local seq = ply:GetSequence()
    if seq ~= lastSeq then
        lastSeq = seq
        local name = string.lower(ply:GetSequenceName(seq) or "")
        if string.find(name, "kick", 1, true) or string.find(name, "stomp", 1, true) or string.find(name, "foot", 1, true) then
            print("[static_anim_log] sequence: " .. ply:GetSequenceName(seq))
        end
    end
end)
