-- OpenXP's LibDataBroker-1.1 feed: shows OpenXP on broker displays (Bazooka,
-- Broker_Everything, TitanPanel, ChocolateBar, ...) for people who run a
-- broker bar. It does nothing when no LibDataBroker display is loaded.
--
-- Clicks are the minimap button's: left-click shows or hides the guide card
-- (and loads a guide when there is none), right-click opens the menu,
-- Shift-click pauses (GitHub #224), and any click resumes while paused.
local _, OXP = ...

local L = OXP.L

local broker

local function Update()
    if broker then broker.text = OXP.Paused() and L("Paused") or "OpenXP" end
end

OXP.OnReady(function()
    local MB = OXP.MinimapButton
    local ldb = LibStub and LibStub:GetLibrary("LibDataBroker-1.1", true)
    if not ldb or broker then return end
    broker = ldb:NewDataObject("OpenXP", {
        type = "data source",
        text = "OpenXP",
        icon = "Interface\\AddOns\\OpenXP\\Media\\openxp_logo-64",
        OnClick = function(_, button)
            if button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() then
                MB.SetPaused()
            elseif OXP.Paused() then
                MB.SetPaused(false)
            elseif button == "RightButton" then
                OXP.GuidePicker.Toggle("cursor")
            elseif not OXP.Engine.GetGuide() then
                OXP.SmartStart.Run(false)
                OXP.settings.cardShown = true
                OXP.Card.Refresh(true)
            else
                OXP.Card.Toggle()
            end
        end,
        OnTooltipShow = function(tt)
            tt:AddLine("OpenXP", 1, 1, 1)
            local g = OXP.Engine.GetGuide()
            if g then
                local done, total = OXP.Engine.GetProgress()
                tt:AddLine(("%s  (%d/%d)"):format(g.name, done, total), 0.8, 0.8, 0.8)
            end
            if OXP.Paused() then
                tt:AddLine(L("Paused. Click to resume."), 1, 0.82, 0)
            else
                tt:AddLine(L("Left-click: show or hide the guide"), 0.6, 0.6, 0.6)
                tt:AddLine(L("Right-click: menu"), 0.6, 0.6, 0.6)
                tt:AddLine(L("Shift-click: pause OpenXP"), 0.6, 0.6, 0.6)
            end
        end,
    })
    -- The label follows the pause wherever it is switched (/oxp pause, the
    -- minimap button, the settings).
    hooksecurefunc(MB, "SetPaused", Update)
    Update()
end)
