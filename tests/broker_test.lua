-- The LibDataBroker feed (UI/Broker.lua): nothing without a broker display;
-- with one, an "OpenXP" data source whose clicks are the minimap button's.
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("broker")

--- A game; `display` true registers LibDataBroker-1.1 before login, the way
--- a broker display addon's embedded copy does.
local function newGame(display)
    local game = FakeWoW.New(ROOT, { faction = "Alliance", race = "Human", class = "WARRIOR", level = 12, map = 1436, x = 56, y = 47 })
    local OXP = game:LoadAddon()
    local objects = {}
    if display then
        local ldb = LibStub:NewLibrary("LibDataBroker-1.1", 4)
        function ldb:NewDataObject(name, obj)
            objects[name] = obj
            return obj
        end
    end
    game:Login()
    return game, OXP, objects
end

local function load(OXP, name)
    for _, g in ipairs(OXP.Registry.All()) do
        if g.name == name then OXP.Engine.Load(g.key) return g end
    end
end

local function tooltip(obj)
    local lines = {}
    obj.OnTooltipShow({ AddLine = function(_, text) lines[#lines + 1] = text end })
    return table.concat(lines, "\n")
end

print("-- no broker display: no feed, no errors")
do
    local game, OXP = newGame(false)
    OXP.RunCommand("pause")
    game:Advance(1)
    t.ok(OXP.Paused(), "/oxp pause still works")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- a broker display: the feed's clicks are the minimap button's")
do
    local game, OXP, objects = newGame(true)
    local obj = objects.OpenXP
    t.ok(obj ~= nil, "an OpenXP data object is registered")
    t.eq(obj.type, "data source", "it is a data source")
    load(OXP, "11-17 Westfall")
    game:Advance(1)
    OXP.settings.cardShown = true

    obj.OnClick(nil, "LeftButton")
    t.ok(not OXP.settings.cardShown, "left-click hides the card")
    t.ok(not OXP.Paused(), "left-click doesn't pause")
    obj.OnClick(nil, "LeftButton")
    t.ok(OXP.settings.cardShown, "left-click again shows it")
    t.ok(tooltip(obj):find("Shift%-click: pause OpenXP"), "the tooltip lists the clicks")

    game.shift = true
    obj.OnClick(nil, "LeftButton")
    game.shift = false
    game:Advance(1)
    t.ok(OXP.Paused(), "Shift-click pauses")
    t.eq(obj.text, "Paused", "the label says so")
    t.ok(tooltip(obj):find("Paused. Click to resume."), "and so does the tooltip")

    obj.OnClick(nil, "RightButton")
    game:Advance(1)
    t.ok(not OXP.Paused(), "any click resumes")
    t.eq(obj.text, "OpenXP", "the label is back")

    OXP.RunCommand("pause")
    t.eq(obj.text, "Paused", "the label follows /oxp pause too")
    OXP.RunCommand("pause")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
