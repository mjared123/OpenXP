-- Walk a missed chain via the actual warning button and inspect what the
-- card, arrow and map show. No guide flight may take over during a detour.
local root = ...
local Fake = dofile(root .. "/tests/lib/fakewow.lua")
local game = Fake.New(root, { faction = "Horde", race = "Scourge", class = "PRIEST",
    locale = "deDE", level = 48, map = 1437, x = 10, y = 60 })
local a = game:LoadAddon()
game:Login()
local E, C, DB = a.Engine, a.Card, a.QuestDB
local block = C.blocks[1]
local function lines()
    local list = {}
    for _, line in ipairs(block.lines) do
        if line.shown then list[#list + 1] = line.text:GetText() end
    end
    return table.concat(list, " | ")
end
local function contains(want)
    assert(lines():find(want, 1, true), "missing " .. want .. " in " .. lines())
end
local function target(map, x, y)
    local t = a.Target.override
    assert(t and t.detour and t.map == map and t.x == x and t.y == y, "wrong quest destination")
    local aim = a.Target.Update()
    assert(aim and aim.real == t, "arrow disagrees with the card")
    local stops = a.MapDraw.Upcoming()
    assert(#stops == 1 and stops[1][1] == map and math.abs(stops[1][2] - x) < 0.01
        and math.abs(stops[1][3] - y) < 0.01, "map disagrees with the card")
    return t
end
local function route(t)
    local plan = a.Travel.Current()
    assert(plan and plan.target == t, "route is for a different destination")
    contains(a.L("Getting there:"))
    for i, leg in ipairs(plan.legs) do contains(i .. ". " .. leg.text) end
    assert(not a.Travel.lastFly and not a.Automation.FlightNode(), "guide automation leaked into walk")
end
local function refresh()
    game:Flush()
    C.Refresh(true)
end
game.mapInfo[1437] = { name = "Sumpfland" }
game.mapInfo[1457] = { name = "Darnassus" }
game.mapInfo[1453] = { name = "Sturmwind" }
game.mapInfo[1458] = { name = "Unterstadt" }
game.mapInfo[1425] = { name = "Hinterland" }
game.mapInfo[1420] = { name = "Tirisfal" }
game.mapInfo[1421] = { name = "Silberwald" }
local first, last = 910001, 910002
DB.data = {
    prereqs = { [last] = { all = { first } } }, chains = { [last] = { first } },
    info = {
        [first] = { n = "Spuren", s = { "Bob", 1457, 40, 40 }, f = { "Elin", 1453, 60, 35 },
            o = { { "Maus", 1437, 20, 20 }, { "Hund", 1437, 70, 42 } } },
        [last] = { n = "Heimkehr" },
        [910003] = { n = "Brief", s = { "Siegel", 0, 0, 0 } },
    },
}
local intro = { name = "40-49 Anfang", group = "Route Test", steps = { { { "accept", quest = first } } } }
local guide = { name = "50-52 Abschluss", group = "Route Test", steps = {
    { { "goto", zone = "1437", x = 30, y = 50 }, { "accept", quest = last } },
    { { "turnin", quest = last } },
} }
a.AddGuides({intro, guide})
E.Load(guide.key, 1)
refresh()
assert(block.missing and block.missing.quest == last)
block.warn.chain.scripts.OnClick()
contains(a.L("Getting there:")) -- the card can draw before the arrow updates
local giver = target(1457, 40, 40)
contains("Bob")
contains("Darnassus  (40.0 / 40.0)")
route(giver)
assert(E.GetPosition() == 1 and E.GetGuide() == guide, "main guide must stay in place")
local changes = 0
a.Listen("ARROW_CHANGED", function() changes = changes + 1 end)
for _ = 1, 3 do refresh() end
assert(a.Target.override == giver and changes == 0, "redraw did not restart navigation")
a.settings.travel = false
refresh()
assert(not a.Travel.Lines() and not lines():find(a.L("Getting there:"), 1, true))
contains("Darnassus")
a.settings.travel = true
a.settings.arrowShown = false
refresh()
route(giver)
a.settings.arrowShown = true
game:Accept(first, 2)
refresh()
target(1437, 20, 20)
contains("Sumpfland  (20.0 / 20.0)")
assert(not a.Travel.Current(), "short walk, no stale boat trip")
game:FinishObjective(first, 1)
refresh()
target(1437, 70, 42)
contains("70.0 / 42.0")
assert(not lines():find("20.0 / 20.0", 1, true), "old objective removed")
game:FinishObjective(first, 2)
refresh()
target(1453, 60, 35)
contains("Elin")
contains("Sturmwind  (60.0 / 35.0)")
game:TurnIn(first)
game:Advance(0.5)
assert(not C.detour and not a.Target.override and E.GetPosition() == 1)
assert(a.Target.Real().map == 1437, "guide destination restored")

-- An item is not an NPC at (0,0). Never inherit the guide's arrow or plan.
C.StartDetour(910003, { 910003 }, "have")
contains("Siegel")
assert(a.Target.override.none and not a.Target.Update() and not a.Travel.Current())
assert(not lines():find("0.0 / 0.0", 1, true))
C.StopDetour()

-- A missing first spot must not hide a later destination or bring back
-- that destination after its objective was done out of order.
DB.data.info[910007] = { n = "Sparse", o = { [2] = { "Hund", 1437, 70, 42 } } }
game:Accept(910007, 2)
C.StartDetour(910007, {910007}, "complete")
target(1437, 70, 42)
game:FinishObjective(910007, 2)
refresh()
assert(a.Target.override.none and not a.Target.Update() and not a.Travel.Current())
C.StopDetour()

-- The other pickup button jumps within a guide. Keep its original return
-- behavior while also displaying the pickup's location.
local localGuide = { name = "40-49 Local pickup", group = "Local Test", steps = {
    { { "goto", zone = "1457", x = 33, y = 44 }, { "accept", quest = 910004 },
        { "target", name = "Tina" } },
    { { "goto", zone = "1437", x = 60, y = 40 }, { "turnin", quest = 910004 } },
    { when = { { "turnedin", quest = 910004 } }, { "goto", zone = "1437", x = 60, y = 40 },
        { "accept", quest = 910005 }, { "target", name = "Hans" } },
} }
a.AddGuides({localGuide})
E.Load(localGuide.key, 2)
refresh()
assert(block.missing and block.missing.accept == 1)
block.warn.get.scripts.OnClick()
assert(C.returnTo and not C.detour and E.GetPosition() == 1)
contains("Tina – Darnassus  (33.0 / 44.0)")
contains(a.L("Getting there:"))
assert(not lines():find("the way into", 1, true))
game:Accept(910004, 0)
game:Advance(0.5)
assert(not C.returnTo and not a.Target.override and E.GetPosition() == 2, "return to the hand-in")
assert(not DB.QuestSpot(910005, "accept"), "inactive route alternative")
game:TurnIn(910004)
assert(DB.QuestSpot(910005, "accept")[1] == "Hans", "pickup location unlocked by previous turn-in")
DB.data = {}

-- A mix of items and kills retains log order. An unknown first objective
-- must not shift all the spots by one.
local ordered = DB.Info(91317).o
assert(ordered[1][1] == "Rudolph Gelhardt" and ordered[2][1] == "Tarnished Drudge")
local sparse = DB.Info(1960).o
assert(not sparse[1] and sparse[2][1] == "Chest of Containment Coffers")

local key = "OpenXP Leveling (Horde)/48-50 The Hinterlands & Blasted Lands <Horde>"
-- The first part of Ripple Recovery is in Orgrimmar. Undercity's zeppelin
-- leaves from Tirisfal, so show the actual tower and not the city we're in.
game:MoveTo(1458, 63, 48)
E.Load(key, 3)
refresh()
assert(block.missing and block.missing.quest == 650 and block.missing.chain)
block.warn.chain.scripts.OnClick()
local dran = target(1454, 59.5, 36.5)
contains("Dran Droffers")
contains("Tirisfal  (60.7 / 58.8)")
route(dran)
C.StopDetour()
assert(E.GetPosition() == 3 and not a.Target.override)

-- Ringo has a pickup waypoint in this route but no database spawn.
E.Load(key, 1)
game:MoveTo(1424, 60, 18)
C.StartDetour(4491, {4491}, "have")
local ringo = target(1449, 51.9, 49.85)
contains("Ringo")
assert(a.ActionButtons.WantedTarget() == "Ringo", "pickup button follows the guide fallback")
route(ringo)
C.StopDetour()
C.StartDetour(2995, {2995}, "have")
local oran = target(1458, 73, 32.9)
contains("Oran")
contains("Unterstadt  (73.0 / 32.9)")
route(oran)
contains("Silberwald → Tirisfal")
game:Accept(2995, 3)
game:Advance(0.5)
assert(not C.detour and not a.Target.override, "return once the missing quest is in the log")
C.StartDetour(2995, {2995}, "complete")
local spots = DB.Info(2995).o
for i = 1, 3 do
    refresh()
    target(1425, spots[i][3], spots[i][4])
    contains("Hinterland")
    game:FinishObjective(2995, i)
end
game:Advance(0.5)
assert(not C.detour and not a.Target.override, "finish button returns after last objective")

-- While a walk is active, talking to a flight master should not start
-- either the flight of the underlying guide or the quest walk's flight.
local byAir = { name = "45-55 Flight", group = "Route Test", steps = {
    { { "fly", name = "Hammerfall" } },
} }
a.AddGuides({byAir})
E.Load(byAir.key, 1)
a.settings.autoFlight = true
local function master(name, map, x, y)
    local wx, wy, inst = a.Places.ToWorld(map, x, y)
    a.World.LearnFlightPath(name)
    return {name = name, wx = wx, wy = wy, inst = inst, faction = "H"}
end
a.flightData = { nodes = { [13] = master("Tarren Mill, Hillsbrad", 1424, 60, 19),
                            [11] = master("Undercity, Tirisfal", 1458, 70, 32) },
                 times = { [13] = { [11] = 45 } } }
a.Travel.Reset()
DB.data.info = { [910006] = { n = "Flight test", s = { "Alice", 1458, 73, 32.9 } } }
C.StartDetour(910006, {910006}, "have")
local flight = target(1458, 73, 32.9)
route(flight)
contains(a.L("Fly to %s"):format(a.Locale.Show("Undercity")))
game:OpenTaxi({"Tarren Mill", "Hammerfall", "Undercity"})
assert(not game.tookTaxi and not a.Automation.FlightNode(true))
C.StopDetour()
game:Fire("TAXIMAP_CLOSED")
game:OpenTaxi({"Tarren Mill", "Hammerfall"})
assert(game.tookTaxi == 2, "normal flight automation works again")
assert(not C.lastError and #game.errors == 0, tostring(C.lastError) .. table.concat(game.errors, " / "))
print("German quest detours: pickup, travel, live objectives, turn-in and return passed")
return 0
