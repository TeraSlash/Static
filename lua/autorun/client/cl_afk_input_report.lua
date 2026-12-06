-- Tells the server when this player uses the keyboard or mouse in a MENU (esc menu, appearance, settings, console ...),
-- where the game itself sends no input. In the game the server sees the input on its own (sv_afk_limbs_off_autoheal.lua).
-- Only input counts: standing still, moving or the position in the world are never looked at.

local REPORT_EVERY = 5   -- the server only needs to hear it now and then (it ignores more than one a second anyway)
local POLL_EVERY = 1     -- how often a menu is looked at

local nextReport = 0

local function Report()
    local now = CurTime()
    if now < nextReport then return end
    nextReport = now + REPORT_EVERY
    net.Start("Static_AfkActive")
    net.SendToServer()
end

-- a key or mouse button went down (event, costs nothing while nothing is pressed)
hook.Add("PlayerButtonDown", "Static_AfkInputReportButton", Report)

-- menus: the mouse cursor moved, or any key / button is held. Only looked at while a menu is actually open and a
-- report is due - in the game itself nothing is polled at all.
local FIRST, LAST = BUTTON_CODE_NONE + 1, BUTTON_CODE_LAST
local lastX, lastY = 0, 0

timer.Create("Static_AfkInputReportPoll", POLL_EVERY, 0, function()
    if CurTime() < nextReport then return end
    if not (gui.IsGameUIVisible() or vgui.CursorVisible()) then return end

    local x, y = gui.MouseX(), gui.MouseY()
    local active = x ~= lastX or y ~= lastY
    lastX, lastY = x, y

    if not active then
        for button = FIRST, LAST do
            if input.IsButtonDown(button) then
                active = true
                break
            end
        end
    end

    if active then Report() end
end)
