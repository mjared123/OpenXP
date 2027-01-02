-- GitHub issues fixed for 2.0.10: flight paths on other languages' clients
-- (#169), a flight you can't take yet (#171), breadcrumbs you can no longer
-- get (#165, #167), the targets list (#161), and guide fixes (#160, #163,
-- #164, #168, #170, #172, #174, #175).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues2010")

local function newGame(opts)
    local game = FakeWoW.New(ROOT, opts)
    local OXP = game:LoadAddon()
    game:Login()
    return game, OXP
end

local function guide(OXP, name, only)
    for _, g in ipairs(OXP.Registry.All()) do
        if g.name == name and (not only or g.only == only) then return g end
    end
end

local function findStep(g, test)
    for i, st in ipairs(g.steps) do
        for _, x in ipairs(st) do
            if test(x, st) then return st, i end
        end
    end
end

------------------------------------------------------------------------
print("-- #169: a Russian client's taxi map names count as the guide's English names")
do
    local game, OXP = newGame({ faction = "Horde", race = "Troll", level = 12 })
    game.taxi = {
        { name = "Оргриммар, Дуротар", type = "CURRENT" },
        { name = "Перекресток, Степи", type = "REACHABLE" },
        { name = "Лагерь Таурахо, Степи", type = "DISTANT" },
    }
    -- node ids as the game's C_TaxiMap gives them (Data/Flights.lua keys)
    _G.GetTaxiMapID = function() return 1414 end
    _G.C_TaxiMap = { GetAllTaxiNodes = function()
        return { { slotIndex = 1, nodeID = 23, name = game.taxi[1].name, position = { x = 0.5, y = 0.5 } },
                 { slotIndex = 2, nodeID = 25, name = game.taxi[2].name, position = { x = 0.5, y = 0.6 } },
                 { slotIndex = 3, nodeID = 77, name = game.taxi[3].name, position = { x = 0.5, y = 0.7 } } }
    end }
    game:Fire("TAXIMAP_OPENED")
    game:Flush()
    local W = OXP.World
    t.ok(W.KnowsFlightPath("Orgrimmar") and W.KnowsFlightPath("Crossroads"), "Orgrimmar and the Crossroads count")
    t.eq(W.TaxiNodeEnglishName(2), "Crossroads, The Barrens", "the node's English name")
    _G.C_TaxiMap, _G.GetTaxiMapID = nil, nil
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

------------------------------------------------------------------------
print("-- #169: a localized taxi node without an ID can still be matched by position")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Dwarf", locale = "deDE" })
    local own = "Eisenschmiede, Dun Morogh"
    game.taxi = { { name = own, type = "CURRENT" } }
    local x, y, inst = OXP.Places.ToWorld(1426, 50, 40)
    OXP.flightData = { nodes = { [6] = { name = "Ironforge, Dun Morogh", wx = x, wy = y, inst = inst } } }
    local oldMap, oldPos = GetTaxiMapID, TaxiNodePosition
    GetTaxiMapID = function() return 1426 end
    TaxiNodePosition = function() return 0.50, 0.40 end
    t.eq(OXP.World.TaxiNodeEnglishName(1), "Ironforge, Dun Morogh", "nearest node on the same continent")
    TaxiNodePosition = function() return 0.50, nil end
    t.eq(OXP.World.TaxiNodeEnglishName(1), own, "incomplete coordinates keep the client's name")
    GetTaxiMapID, TaxiNodePosition = oldMap, oldPos
end

------------------------------------------------------------------------
print("-- #165/#167: a breadcrumb you can't get any more doesn't hold a step")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", level = 2 })
    local G = OXP.Goals
    local accept, turnin = { "accept", quest = 5261 }, { "turnin", quest = 5261 }
    t.eq(G.State(accept), "todo", "Eagan Peltskinner to take")
    game:Accept(33)
    t.eq(G.State(accept), "skip", "Wolves Across the Border taken first: the breadcrumb is gone")
    t.eq(G.State(turnin), "skip", "its hand-in too")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", level = 2 })
    game:Accept(5261)
    game:Accept(33)
    t.eq(OXP.Goals.State({ "turnin", quest = 5261 }), "todo", "a breadcrumb you have still waits for its hand-in")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

------------------------------------------------------------------------
print("-- #171: a flight you don't have: the arrow goes where it lands, the card names your nearest flight path")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Gnome", class = "WARRIOR", level = 49, map = 1424, x = 50, y = 55 })
    local g = guide(OXP, "45-47 Tanaris")
    local _, idx = findStep(g, function(x) return x[1] == "fly" and x.name == "Aerie Peak" end)
    t.ok(idx ~= nil, "the Fly to Aerie Peak step")
    OXP.World.LearnFlightPath("Southshore, Hillsbrad")
    OXP.World.LearnFlightPath("Menethil Harbor, Wetlands")
    OXP.Engine.Load(g.key)
    local pos
    for p, st in ipairs(OXP.Engine.GetSteps()) do if st.index == idx then pos = p end end
    OXP.Engine.GoTo(pos)
    game:Flush()
    local step = OXP.Engine.GetSteps()[pos]
    local reach, fly
    for _, x in ipairs(step.goals) do
        if x[1] == "reach" then reach = x elseif x[1] == "fly" then fly = x end
    end
    t.eq(OXP.Goals.State(reach, step.marks), "skip", "the way to Menethil's flight master is skipped")
    local w = OXP.Target.StepWaypoint(step, true)
    t.ok(w and w.fly == fly, "the arrow's spot is where the flight lands")
    local note = OXP.Card.UnknownFlight(fly, step)
    t.ok(note and note:find("Southshore", 1, true), "the card says to fly to Southshore: " .. tostring(note))
    OXP.World.LearnFlightPath("Aerie Peak, The Hinterlands")
    t.eq(OXP.Goals.State(reach, step.marks), "todo", "with the flight path: to the flight master")
    w = OXP.Target.StepWaypoint(step, true)
    t.ok(w and w.goal == reach, "and the arrow points there")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

------------------------------------------------------------------------
print("-- #161: each objective's main mob gets a row before another's extras")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "PRIEST", level = 20, map = 1433, x = 15, y = 70 })
    local g = guide(OXP, "17-21 Loch Modan, Redridge Mountains & Westfall")
    local _, idx = findStep(g, function(x) return x[1] == "complete" and x.quest == 98407 end)
    game:Accept(98407, 1); game:Accept(246, 2); game:Accept(92, 3)
    OXP.Engine.Load(g.key)
    local pos
    for p, st in ipairs(OXP.Engine.GetSteps()) do if st.index == idx then pos = p end end
    OXP.Engine.GoTo(pos)
    game:Flush()
    local names = {}
    for _, e in ipairs(OXP.ActionButtons.WantedTargets()) do names[e.name] = true end
    t.ok(names["Redridge Thrasher"], "the Thrashers are on the list")
    t.ok(not names["Chatter"] and not names["Bellygrub"], "the rares wait for a free row")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

------------------------------------------------------------------------
print("-- guide fixes")
do
    local game, OXP = newGame({ faction = "Alliance", race = "NightElf", level = 12 })
    local ne = guide(OXP, "12-14 Darkshore", "NightElf")
    t.ok(findStep(ne, function(x, st) return x[1] == "accept" and x.quest == 3524 and not st.only end),
        "#164: a Night Elf in Darkshore can still take Washed Ashore")
    t.ok(findStep(ne, function(x) return x[1] == "accept" and x.quest == 4681 end), "and its part 2")
    local spices = 0
    local hb = guide(OXP, "30-33 Wetlands & Hillsbrad Foothills")
    for _, st in ipairs(hb.steps) do
        for _, x in ipairs(st) do if x.item == 3713 then spices = spices + 1 end end
    end
    t.eq(spices, 2, "#163: Soothing Spices once at Menethil and once at Southshore, not again after")
    local einar = findStep(guide(OXP, "27-30 Wetlands, Ashenvale, Ironforge & Stormwind City"),
        function(x) return x[1] == "accept" and x.quest == 469 end)
    t.ok(einar and einar.when and einar.when[1][1] == "turnedin" and einar.when[1].quest == 484,
        "#168: Einar's step only while Young Crocolisk Skins isn't handed in")
    local tan = guide(OXP, "45-47 Tanaris")
    local esc = findStep(tan, function(x) return x[1] == "finish" and x.quest == 1560 end)
    t.ok(esc and esc.when and esc.when[1][1] == "onquest", "#170: Tooga's escort only once you have him")
    t.ok(findStep(tan, function(x) return x[1] == "accept" and x.quest == 1560 and x.optional end),
        "and he's an optional pickup")
    t.ok(findStep(guide(OXP, "47-48 The Hinterlands, Blasted Lands & Loch Modan"),
        function(x) return x.quest == 2940 and x[1] == "accept" and x.text:find("floor", 1, true) end),
        "#172: the Feralas History book is on the floor")
    local wf = guide(OXP, "11-17 Westfall")
    local last = wf.steps[#wf.steps]
    t.ok(last.only == "!Druid" and last[3][1] == "reach", "#174: the boat to Auberdine is Westfall's last step")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
do
    local game, OXP = newGame({ faction = "Horde", race = "Orc", class = "WARLOCK", level = 46 })
    t.ok(findStep(guide(OXP, "46-48 Tanaris & Searing Gorge"),
        function(x) return x[1] == "accept" and x.quest == 992 end), "#175: Gadgetzan Water Survey in Gadgetzan")
    local n = 0
    for _, g in ipairs(OXP.Registry.All()) do
        for _, st in ipairs(g.steps) do
            for _, x in ipairs(st) do
                if x[1] == "accept" and (x.quest == 4962 or x.quest == 4963) and x.optional then n = n + 1 end
            end
        end
    end
    t.eq(n, 2, "#160: either acolyte's quest")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
