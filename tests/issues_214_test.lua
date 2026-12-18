-- GitHub issues fixed for 2.1.4: the Southshore and Stormwind Harbor boat
-- docks (#207); a turn-in for a quest you haven't finished, after a guess
-- passed its pickup and objectives, goes back for the objectives (#217).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues214")

local function newGame(opts)
    local game = FakeWoW.New(ROOT, opts)
    local OXP = game:LoadAddon()
    game:Login()
    return game, OXP
end

local function transport(OXP, an, bn)
    for _, tr in ipairs(OXP.travelData.transports) do
        if tr.an == an and tr.bn == bn then return tr end
    end
end

print("-- #207: the boat docks are on the piers")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 29 })
    local toSS = transport(OXP, "Menethil Harbor", "Southshore")
    local fromSS = transport(OXP, "Southshore", "Auberdine")
    t.ok(toSS and fromSS, "both Southshore boats")
    for _, p in ipairs({ toSS.b, fromSS.a }) do
        t.eq(p[1], 1424, "Hillsbrad map")
        t.eq(p[2], 50.55, "dock x")
        t.eq(p[3], 69.87, "dock y")
    end
    -- the Stormwind Harbor dock is where the free guides' boat step stands
    -- (game X -8645.4, Y 1330.1), on the zone frames the client uses
    -- (Nav/WalkGraph.lua: top, bottom, left, right in world yards)
    local function toWorld(map, x, y)
        local f = OXP.WalkGraph.FRAMES[map]
        return f[1] - y / 100 * (f[1] - f[2]), f[3] - x / 100 * (f[3] - f[4])
    end
    local function yards(map, x, y, gx, gy)
        local ax, ay = toWorld(map, x, y)
        return math.sqrt((ax - gx) ^ 2 + (ay - gy) ^ 2)
    end
    local sw = transport(OXP, "Stormwind Harbor", "Auberdine")
    local d = yards(sw.a[1], sw.a[2], sw.a[3], -8645.4, 1330.1)
    t.ok(d < 15, ("Stormwind Harbor dock within 15 yards of the boat (%.0f)"):format(d))
    t.ok(yards(1453, 3.8, 40.9, -8645.4, 1330.1) > 300, "(the old spot was some 370 yards off)")
    t.ok(yards(sw.b[1], sw.b[2], sw.b[3], 6543.6, 929.1) < 15, "Auberdine end matches its boat step")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #207: from Hillsbrad to Ashenvale, the boat leg starts at the Southshore pier")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 29, map = 1424, x = 51, y = 58 })
    local wx, wy, inst = OXP.Places.ToWorld(1440, 36.6, 49.6) -- Astranaar
    local target = { wx = wx, wy = wy, instance = inst, map = 1440, title = "Astranaar" }
    OXP.Travel.Reset()
    local plan = OXP.Travel.PlanFor(target)
    t.ok(plan ~= nil, "a travel plan")
    local boat, kinds = nil, {}
    for _, leg in ipairs(plan and plan.legs or {}) do
        kinds[#kinds + 1] = leg.kind .. ":" .. tostring(leg.from and leg.from.name)
        if leg.kind == "boat" and not boat then boat = leg end
    end
    print("   legs: " .. table.concat(kinds, " > "))
    t.ok(boat ~= nil, "the plan takes the boat")
    local px, py = OXP.Places.ToWorld(1424, 50.55, 69.87)
    if boat then
        local d = OXP.Places.Distance(boat.from.wx, boat.from.wy, px, py)
        t.ok(d < 5, ("the boat leg starts at the Southshore pier (%.0f yards off)"):format(d))
    end
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #217: Hippogryph Harassment passed on a guess, taken later: the guide goes back for it")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Skyborne", class = "DRUID", level = 10, map = 2521, x = 44, y = 45 })
    local key = "OpenXP Leveling (Alliance)/1-14 Zephras Isle <Alliance Skyborne>"
    local E = OXP.Engine
    local HARASS = 92516
    -- its giver didn't offer it (a guess: our data says something before it
    -- is missing)
    local DB = OXP.QuestDB
    local blocked = DB.Blocked
    DB.Blocked = function(id) if id == HARASS then return 1 end return blocked(id) end
    OXP.char.notOffered = OXP.char.notOffered or {}
    OXP.char.notOffered[HARASS] = true
    t.ok(E.Load(key, 59), "the guide at the Shen'dar Highlands step")
    local highlands = E.PositionOf(59)
    -- the other quests of the highlands step done
    for _, q in ipairs({ 93951, 94413 }) do game:Accept(q, 1) game:FinishObjective(q, 1) end
    game:Advance(1)
    t.eq(E.GetSteps()[E.GetPosition()].index, 60, "highlands passed: Shen'dar Village again")
    -- now the giver offers it after all and you take it
    DB.Blocked = blocked
    game:Accept(HARASS, 3)
    game:Advance(1)
    E.Refresh()
    t.eq(E.GetPosition(), highlands, "back to the highlands for its objectives, not its turn-in")
    t.eq(E.StepState(highlands), "current", "that step is current")
    local todo = 0
    for _, g in ipairs(E.GetSteps()[highlands].goals) do
        if g[1] == "complete" and g.quest == HARASS and E.GoalState(highlands, g) == "todo" then todo = todo + 1 end
    end
    t.eq(todo, 3, "its three objectives to do")
    game:FinishObjective(HARASS, 1)
    game:FinishObjective(HARASS, 2)
    game:Advance(1)
    t.eq(E.GetPosition(), highlands, "still there with one objective left")
    game:FinishObjective(HARASS, 3)
    game:Advance(1)
    E.Refresh()
    t.eq(E.GetSteps()[E.GetPosition()].index, 60, "done: straight back to the village turn-ins")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #217: skipping the objectives step by hand goes back to the turn-ins, once")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Skyborne", class = "DRUID", level = 10, map = 2521, x = 44, y = 45 })
    local key = "OpenXP Leveling (Alliance)/1-14 Zephras Isle <Alliance Skyborne>"
    local E = OXP.Engine
    E.Load(key, 60)
    game:Accept(92516, 3)
    game:Advance(1)
    E.Refresh()
    t.eq(E.GetSteps()[E.GetPosition()].index, 59, "gone back for the objectives")
    E.Next()
    game:Advance(1)
    E.Refresh()
    t.eq(E.GetSteps()[E.GetPosition()].index, 60, "skipped by hand: back to the turn-ins")
    E.Refresh()
    t.eq(E.GetSteps()[E.GetPosition()].index, 60, "and it stays there")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #217: a step picked by hand isn't moved")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Skyborne", class = "DRUID", level = 10, map = 2521, x = 44, y = 45 })
    local key = "OpenXP Leveling (Alliance)/1-14 Zephras Isle <Alliance Skyborne>"
    local E = OXP.Engine
    E.Load(key, 1)
    game:Accept(92516, 3)
    E.GoTo(E.PositionOf(60))
    game:Advance(1)
    E.Refresh()
    t.eq(E.GetSteps()[E.GetPosition()].index, 60, "the village step you picked stays shown")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
