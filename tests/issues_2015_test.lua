-- GitHub issues fixed for 2.0.15: other races' class quests in a starting
-- guide only for the races that get them (follow-up to #195: Hunters,
-- Shamans, Warlocks); either acolyte's quest counts for the Orb of Orahil
-- (#202) and either city's trainer for Knowledge of the Orb (#200).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues2015")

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

-- quests in the shown steps (whose `when` holds)
local function shownQuests(OXP)
    local seen = {}
    for _, st in ipairs(OXP.Engine.GetSteps()) do
        if OXP.Goals.WhenHolds(st.when) then
            for _, x in ipairs(st.goals) do if x.quest then seen[x.quest] = true end end
        end
    end
    return seen
end

-- position of the built step holding goal `kind` for `quest`
local function stepWith(OXP, kind, quest)
    for p, st in ipairs(OXP.Engine.GetSteps()) do
        for _, x in ipairs(st.goals) do
            if x[1] == kind and x.quest == quest then return p, x end
        end
    end
end

print("-- #195 follow-up: a Tauren Hunter in Durotar gets the Tauren pet quests, not the Orc and Troll ones")
do
    local game, OXP = newGame({ faction = "Horde", race = "Tauren", class = "HUNTER", level = 10 })
    load(OXP, "1-12 Durotar", "Orc")
    local q = shownQuests(OXP)
    t.ok(not q[6062] and not q[6083], "no Orc and Troll pet quests")
    t.ok(q[6061] ~= nil, "the Tauren one (Taming the Beast from Yaw Sharpmane)")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
do
    local game, OXP = newGame({ faction = "Horde", race = "Orc", class = "HUNTER", level = 10 })
    load(OXP, "1-12 Mulgore", "Tauren")
    local q = shownQuests(OXP)
    t.ok(q[6062] ~= nil and not q[6061], "and an Orc Hunter in Mulgore the other way round")
    local _, O2 = newGame({ faction = "Neutral" })
    t.eq(#O2.Registry.Problems(), 0, "no guide data problems")
end

print("-- #202: a Warlock takes one acolyte's quest and the other is passed")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARLOCK", level = 38 })
    load(OXP, "35-36 Desolace", "Alliance")
    local pos, felhound = stepWith(OXP, "accept", 4962)
    local _, infernal = stepWith(OXP, "accept", 4963)
    t.ok(pos ~= nil, "the acolytes' step")
    game:Accept(4963, 1)
    t.eq(OXP.Engine.GoalState(pos, felhound), "skip", "Shard of a Felhound is passed after taking Shard of an Infernal")
    t.eq(OXP.Engine.GoalState(pos, infernal), "done", "and Shard of an Infernal is done")
    local kp, kill = stepWith(OXP, "complete", 4962)
    t.eq(OXP.Engine.GoalState(kp, kill), "skip", "the felhound spirit too")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #200: a Gnome Warlock with Knowledge of the Orb of Orahil from Stormwind")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Gnome", class = "WARLOCK", level = 35 })
    load(OXP, "35-36 Desolace", "Alliance")
    local pos, ironforge = stepWith(OXP, "accept", 4965)
    t.ok(pos ~= nil, "the Ironforge step")
    game:Accept(4968, 1)
    t.eq(OXP.Engine.GoalState(pos, ironforge), "skip", "Briarthorn's copy is passed")
    local tp, hand = stepWith(OXP, "turnin", 4968)
    t.ok(tp ~= nil and OXP.Engine.GoalState(tp, hand) == "todo", "and the Stormwind copy is handed in at Ratchet")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #201: a line passed by hand, and Distracting Jarven once Bitter Rivals is done")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Dwarf", class = "WARRIOR", level = 7 })
    load(OXP, "1-14 Dun Morogh", "Dwarf")
    local pos, jarven = stepWith(OXP, "turnin", 308)
    t.ok(pos ~= nil, "the Kharanos step")
    game:Accept(310, 1)
    t.eq(OXP.Engine.GoalState(pos, jarven), "todo", "Distracting Jarven waits while Bitter Rivals is open")
    game:FinishObjective(310, 1)
    game:TurnIn(310)
    t.eq(OXP.Engine.GoalState(pos, jarven), "skip", "and is passed once Bitter Rivals is turned in")
    local _, report = stepWith(OXP, "turnin", 287)
    t.eq(OXP.Engine.GoalState(pos, report), "todo", "Frostmane Hold still to hand in")
    t.ok(OXP.Engine.PassGoal(pos, report), "shift-right-click passes it")
    t.eq(OXP.Engine.GoalState(pos, report), "skip", "it's passed")
    OXP.Engine.Load(OXP.Engine.GetGuide().key)
    local p2, again = stepWith(OXP, "turnin", 287)
    t.eq(OXP.Engine.GoalState(p2, again), "skip", "and stays passed after a reload")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- #204: Partial Mystical Notes from the Skullsplitter Mystics, handed in at Booty Bay")
do
    local game, OXP = newGame({ faction = "Horde", race = "Orc", class = "WARRIOR", level = 41 })
    load(OXP, "39-43 Stranglethorn Vale & Swamp of Sorrows", "Horde")
    local ap, acc = stepWith(OXP, "accept", 95384)
    local tp, hand = stepWith(OXP, "turnin", 95384)
    t.ok(ap and tp and tp > ap, "picked up on the Skullsplitters, handed in later")
    t.ok(acc.optional and hand.optional, "both optional (it's a drop)")
    t.eq(OXP.Engine.GoalState(tp, hand), "skip", "nothing to hand in without the drop")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
