-- The companion addon API (Core/API.lua): the step target Shortest Path
-- Forever plans journeys to, its live quests, and the arrow hold.
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("api")

local function newGame(opts)
    local game = FakeWoW.New(ROOT, opts)
    local OXP = game:LoadAddon()
    game:Login()
    return game, OXP
end

local function addGuide(OXP, steps)
    local g = { name = "API test", group = "Test", steps = steps }
    OXP.AddGuides({ file = "test", g })
    return g
end

print("-- the published API and the current step")
do
    local game, OXP = newGame({ level = 10, map = 1429, x = 50, y = 50 })
    local api = _G.OpenXP and _G.OpenXP.API
    t.ok(type(api) == "table", "the OpenXP.API table is published")
    t.eq(api.version, 1, "contract version")
    t.eq(type(api.GetStep), "function", "GetStep is published")
    t.eq(type(api.SetArrowHidden), "function", "SetArrowHidden is published")
    OXP.Engine.Unload()
    t.eq(api.GetStep(), nil, "no guide: no step")

    local g = addGuide(OXP, {
        {
            { "text", text = "Go to the Abbey" },
            { "goto", zone = "1429", x = 48.17, y = 42.94 },
            { "accept", quest = 783, text = "Accept A Threat Within" },
        },
    })
    t.ok(OXP.Engine.Load(g.key), "guide loaded")
    local step = api.GetStep()
    t.ok(step and step.map == 1429, "map is the step's zone")
    t.ok(step and math.abs(step.x - 48.17) < 0.01 and math.abs(step.y - 42.94) < 0.01,
        "position is the step's target")
    t.eq(step and step.title, "Go to the Abbey", "title is the step's own words, without guide markup")
    t.eq(step and step.step, 1, "position in the guide")
    t.eq(step and step.guide, g.key, "guide key")
    t.eq(step and #step.quests, 1, "one quest goal")
    t.eq(step and step.quests[1].quest, 783, "its quest")
    t.eq(step and step.quests[1].action, "accept", "and what the step does with it")

    -- the caller may keep or change its copy without touching the guide
    step.map, step.quests[1].quest = 1, 1
    local again = api.GetStep()
    t.ok(again.map == 1429 and again.quests[1].quest == 783, "each call answers a fresh copy")

    api.SetArrowHidden(true)
    t.ok(not _G.OpenXPArrow:IsShown(), "the companion's hold hides OpenXP's arrow")
    OXP.Send("GUIDE_LOADED", g)
    t.ok(not _G.OpenXPArrow:IsShown(), "a guide message does not bring it back")
    api.SetArrowHidden(false)
    t.ok(_G.OpenXPArrow:IsShown(), "giving the hold back shows it again")

    OXP.Engine.Unload()
    t.eq(api.GetStep(), nil, "no guide: no step again")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- a step with only turn-in and completion goals")
do
    local game, OXP = newGame({ level = 10, map = 1429, x = 50, y = 50 })
    local g = addGuide(OXP, {
        {
            { "goto", zone = "1429", x = 49, y = 43 },
            { "complete", quest = 783, obj = 1 },
            { "turnin", quest = 783, text = "Turn in A Threat Within" },
        },
    })
    OXP.Engine.Load(g.key)
    local step = _G.OpenXP.API.GetStep()
    t.eq(step and #step.quests, 2, "the objective goal and the hand-in are both kept")
    t.eq(step and step.quests[1].action, nil, "the objective names no action")
    t.eq(step and step.quests[2].action, "turnin", "the hand-in does")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
