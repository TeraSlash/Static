-- Tells the server when this player uses the keyboard or mouse - in the game AND in menus (esc menu, appearance,
-- settings, console ...), where the game itself sends no input. Used by sv_afk_limbs_off_autoheal.lua.
-- Only input counts: standing still, moving or the position in the world are never looked at.

local nextReport = 0

local function Report()
    if CurTime() < nextReport then return end
    nextReport = CurTime() + 5 -- the server only needs to hear it now and then
    net.Start("Static_AfkActive")
    net.SendToServer()
end

-- a key or mouse button went down (immediate)
hook.Add("PlayerButtonDown", "Static_AfkInputReportButton", Report)

-- the mouse moved in the game
hook.Add("CreateMove", "Static_AfkInputReportMove", function(cmd)
    if cmd:GetMouseX() ~= 0 or cmd:GetMouseY() ~= 0 then Report() end
end)

-- menus: the mouse cursor moved, or any key / button is held
local lastX, lastY = 0, 0
timer.Create("Static_AfkInputReportPoll", 0.25, 0, function()
    if not IsValid(LocalPlayer()) then return end

    local x, y = gui.MouseX(), gui.MouseY()
    local active = x ~= lastX or y ~= lastY
    lastX, lastY = x, y

    if not active then
        for button = 1, BUTTON_CODE_LAST do
            if input.IsButtonDown(button) then
                active = true
                break
            end
        end
    end

    if active then Report() end
end)
