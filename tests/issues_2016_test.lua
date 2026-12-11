-- GitHub issues fixed for 2.0.16: the Targets list never stays stuck to the
-- mouse (#218), Vimes's Report left out (#213), Call of Fire from Xanis
-- Flameweaver skipped when you already carry another trainer's (#210), the
-- Bronze Tube's chain walk goes to the Auction House (#209), the Ursera
-- Scavengers' spot inside their den (#214).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues2016")

local function newGame(opts)
    local game = FakeWoW.New(ROOT, opts)
    local OXP = game:LoadAddon()
    game:Login()
    return game, OXP
end

local function load(OXP, name, only)
    for _, g in ipairs(OXP.Registry.All()) do
        if g.name == name and (not only or g.only == only) then OXP.Engine.Load(g.key) return g end
    end
end

local function stepWith(OXP, kind, quest)
    for p, st in ipairs(OXP.Engine.GetSteps()) do
        for i, x in ipairs(st.goals) do
            if x[1] == kind and x.quest == quest then return p, x, st, i end
        end
    end
end

print("-- #218: a drag of the Targets list ends even with no OnDragStop")
do
    local game, OXP = newGame({ level = 30 })
    local B = OXP.ActionButtons
    local box = B.box
    local moves, stops = 0, 0
    box.StartMoving = function() moves = moves + 1 end
    box.StopMovingOrSizing = function() stops = stops + 1 end
    box.GetPoint = function() return "CENTER", UIParent, "CENTER", 12, 34 end
    box:Show()
    game.mouseDown = true
    box.scripts.OnDragStart(box)
    t.eq(moves, 1, "the drag starts")
    t.ok(B.IsMoving(box), "and is in progress")
    -- the row under the mouse was hidden: no OnDragStop; the button comes up
    game:Advance(0.1)
    t.ok(B.IsMoving(box), "still moving while the button is held")
    game.mouseDown = false
    game:Advance(0.1)
    t.eq(stops, 1, "stopped once the mouse button is up")
    t.ok(not B.IsMoving(box), "no drag left")
    t.eq(OXP.settings.targetsPos and OXP.settings.targetsPos[3], 12, "the spot is kept")

    game.mouseDown = true
    box.scripts.OnDragStart(box)
    game:Fire("PLAYER_REGEN_DISABLED")
    t.eq(stops, 2, "a guard pulls: the drag stops before combat locks the frame")

    box.scripts.OnDragStart(box)
    box:Hide()
    t.eq(stops, 3, "the list hides mid-drag: stopped")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #213: Vimes's Report is not on Forever")
do
    local game, OXP = newGame({ faction = "Alliance", race = "NightElf", class = "ROGUE", level = 43 })
    load(OXP, "43-43 Badlands & The Hinterlands", "Alliance")
    t.ok(stepWith(OXP, "turnin", 1287) ~= nil, "The Deserters is still turned in")
    t.ok(stepWith(OXP, "accept", 1288) == nil and stepWith(OXP, "turnin", 1288) == nil, "no Vimes's Report")
    load(OXP, "40-43 Stranglethorn Vale, Dustwallow Marsh & Swamp of Sorrows", "Alliance")
    t.ok(stepWith(OXP, "accept", 1288) == nil, "nor in 40-43")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #210: a Tauren Shaman with Narm Skychaser's Call of Fire skips Xanis Flameweaver's")
do
    local game, OXP = newGame({ faction = "Horde", race = "Tauren", class = "SHAMAN", level = 12 })
    load(OXP, "1-12 Mulgore", "Tauren")
    local pos, xanis = stepWith(OXP, "accept", 1523)
    t.ok(pos ~= nil, "the Spirit Rise step")
    t.eq(OXP.Engine.GoalState(pos, xanis), "todo", "without one: pick it up")
    game:Accept(2984, 0)
    t.eq(OXP.Engine.GoalState(pos, xanis), "skip", "with Narm's letter: passed")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #209: walking the Look to the Stars chain, the Bronze Tube is bought, not looted in Thousand Needles")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "PALADIN", level = 30 })
    local info = OXP.QuestDB.Info(174)
    local o = info and info.o and info.o[1]
    t.ok(o ~= nil, "a spot for the tube")
    t.eq(o and o[2], 1453, "in Stormwind (the Auction House)")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #214: the Ursera Scavengers' spot is inside the den, past its mouth")
for _, side in ipairs({ { "Alliance", "Alliance Skyborne" }, { "Horde", "Horde Skyborne" } }) do
    local game, OXP = newGame({ faction = side[1], race = "Skyborne", class = "HUNTER", level = 5 })
    local g
    for _, x in ipairs(OXP.Registry.All()) do
        if x.name == "1-14 Zephras Isle" and x.only == side[2] then g = x end
    end
    t.ok(g ~= nil, side[1] .. ": the Zephras Isle guide")
    if g then OXP.Engine.Load(g.key) end
    local _, _, st, i = stepWith(OXP, "complete", 92470)
    local spot = st and st.goals[i - 1]
    t.ok(spot and spot[1] == "goto" and spot.x < 39, side[1] .. ": the den: " .. tostring(spot and spot.x))
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
