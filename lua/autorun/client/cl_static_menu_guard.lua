-- Keeps the Static esc menu in charge. Runs straight from autorun, independent of the loader, so it still works if
-- another copy of the old menu (old files left in the folder, another addon) loads after the new one.
--
--   static_menu_info   prints which files the menus are currently coming from

if SERVER then return end

local function Guard()
    if not (hg and hg.StaticMenu and hg.StaticMenu.Install) then return end

    local hooks = hook.GetTable().OnPauseMenuShow
    local old = vgui.GetControlTable("ZMainMenu")
    if not hooks or hooks.OpenMainMenu or not hooks.Static_OpenMainMenu or not (old and old.IsStaticMenuPanel) then
        hg.StaticMenu.Install()
    end
end

-- cheap: two table lookups every few seconds
timer.Create("Static_MenuGuard", 3, 0, Guard)
hook.Add("InitPostEntity", "Static_MenuGuard", function()
    timer.Simple(1, Guard)
    timer.Simple(8, Guard)
end)

local function Source(fn)
    if not isfunction(fn) then return "MISSING" end
    local info = debug.getinfo(fn, "S")
    return info and info.short_src or "?"
end

concommand.Add("static_menu_info", function()
    local menu = hg and hg.StaticMenu or {}
    local hooks = hook.GetTable().OnPauseMenuShow or {}

    print("[Static] menu version: " .. tostring(menu.Version or "NOT LOADED"))
    print("[Static] ui kit loaded: " .. tostring(hg and hg.UIKit ~= nil))
    print("[Static] esc hook (new): " .. tostring(hooks.Static_OpenMainMenu ~= nil) .. "   esc hook (old): " .. tostring(hooks.OpenMainMenu ~= nil))
    print("[Static] settings      from " .. Source(menu.DrawSettings))
    print("[Static] keybinds      from " .. Source(menu.DrawKeybinds))
    print("[Static] information   from " .. Source(menu.DrawInformation))
    print("[Static] achievements  from " .. Source(menu.DrawAchievements))
    print("[Static] appearance    from " .. Source(menu.DrawAppearance))
    print("[Static] autopsy       from " .. Source(menu.DrawAutopsy))
    local zmain = vgui.GetControlTable("ZMainMenu")
    print("[Static] panel class ZMainMenu is the new menu: " .. tostring(zmain ~= nil and zmain.IsStaticMenuPanel == true))
    print("[Static] old settings function (hg.DrawSettings) from " .. Source(hg and hg.DrawSettings))
end)
