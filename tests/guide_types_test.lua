-- Raid, attunement, profession, gearing and gold guides (SoupEngine's new
-- guide types): the boss, skill, learn, rep, gear and confirm goals, the
-- skill condition's level and the rep condition, crafting steps, gold
-- loops, profession names that aren't levels, the picker's tabs and pages,
-- and the credits. Played with the sample guides in tests/data.
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local Samples = dofile(ROOT .. "/tests/data/guide_types_samples.lua")
local t = FakeWoW.Checker("guidetypes")

local function newGame(opts, saved, clock)
    local game = FakeWoW.New(ROOT, opts or { faction = "Alliance", race = "Human", class = "WARRIOR", level = 60 }, saved)
    game.clock = clock
    local OXP = game:LoadAddon()
    Samples(OXP)
    game:Login()
    return game, OXP
end

local function guide(OXP, name)
    for _, g in ipairs(OXP.Registry.All()) do if g.name == name then return g end end
end

-- a goal of the loaded guide's current step
local function stepGoal(OXP, kind)
    local E = OXP.Engine
    local step = E.GetSteps()[E.GetPosition()]
    for _, g in ipairs(step and step.goals or {}) do if g[1] == kind then return g, step end end
end

-- a goal state, freshly worked out
local function state(OXP, goal, marks) return OXP.Goals.State(goal, marks or {}) end

local function noErrors(game, what)
    t.eq(#game.errors, 0, what .. ": no Lua errors: " .. table.concat(game.errors, " | "))
end

print("-- the sample guides load with no data problems")
do
    local game, OXP = newGame()
    local problems = {}
    for _, p in ipairs(OXP.Registry.Problems()) do
        if p:find("Sample", 1, true) or p:find("Soup", 1, true) then problems[#problems + 1] = p end
    end
    t.eq(#problems, 0, "no problems: " .. table.concat(problems, " | "))
    noErrors(game, "loading")
end

print("-- boss: a wipe, a kill by encounter id, a kill by NPC id only, a new lockout, a /reload")
do
    local game, OXP = newGame()
    game.clock = 1000000
    local lucifron = { "boss", name = "Lucifron", encounter = 663 }
    t.eq(state(OXP, lucifron), "todo", "alive at first")
    game:Fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 0)
    game:Flush()
    t.eq(state(OXP, lucifron), "todo", "a wipe doesn't count")
    game.instance = { name = "Molten Core", type = "raid", id = 409 }
    game.saved = { { name = "Molten Core", id = 409, reset = 5 * 86400 } }
    game:Fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
    game:Flush()
    t.eq(state(OXP, lucifron), "done", "a kill counts")
    t.eq(OXP.char.bossKills[663], 1000000 + 5 * 86400, "kept with the time the saved lockout ends")

    local archimonde = { "boss", name = "Archimonde", npc = 17968 }
    t.eq(state(OXP, archimonde), "todo", "NPC-only boss alive")
    OXP.Progress.Watch({ [17968] = true })
    game:UnitDied(12345)
    t.eq(state(OXP, archimonde), "todo", "another NPC dying doesn't count")
    game:UnitDied(17968)
    t.eq(state(OXP, archimonde), "done", "killed by NPC id (combat log)")

    -- a /reload keeps the kills
    local saved = game:SavedVariables()
    local game2, OXP2 = newGame(nil, saved, 1000000 + 3600)
    t.eq(state(OXP2, lucifron), "done", "still dead after a /reload")
    t.eq(state(OXP2, archimonde), "done", "NPC kill still counted after a /reload")
    -- the lockout ends: forgotten
    game2.clock = 1000000 + 6 * 86400
    t.eq(state(OXP2, lucifron), "todo", "alive again in a new lockout")
    game2:Fire("PLAYER_ENTERING_WORLD", false, false)
    game2:Flush()
    t.eq(OXP2.char.bossKills[663], nil, "the old kill is forgotten")
    noErrors(game, "boss")
    noErrors(game2, "boss reload")
end

print("-- boss: the game's saved lockout says who's dead (by name, or C_RaidLocks)")
do
    local game, OXP = newGame()
    game.clock = 2000000
    game.saved = { { name = "Molten Core", id = 409, reset = 86400, bosses = { { "Lucifron", true }, { "Magmadar", false } } } }
    game:Fire("UPDATE_INSTANCE_INFO")
    game:Flush()
    t.eq(state(OXP, { "boss", name = "Lucifron", encounter = 663 }), "done", "saved lockout: Lucifron dead")
    t.eq(state(OXP, { "boss", name = "Magmadar", encounter = 664 }), "todo", "saved lockout: Magmadar alive")
    C_RaidLocks = { IsEncounterComplete = function(map, enc) return map == 409 and enc == 664 end }
    t.eq(state(OXP, { "boss", name = "Magmadar", encounter = 664, instanceMap = 409 }), "done", "C_RaidLocks says Magmadar's dead")
    C_RaidLocks = nil
    noErrors(game, "lockouts")
end

print("-- boss: a dead boss can be passed by hand")
do
    local game, OXP = newGame()
    OXP.Engine.Load(guide(OXP, "60-60 Molten Core"), 2)
    local g = stepGoal(OXP, "boss")
    t.ok(g, "on the boss step")
    OXP.Engine.PassGoal(OXP.Engine.GetPosition(), g)
    t.ok(OXP.Engine.GetPosition() > #OXP.Engine.GetSteps(), "passed by hand: the raid guide is done")
    noErrors(game, "boss pass")
end

print("-- skill: level, a localised client, a collapsed heading")
do
    local game, OXP = newGame()
    local g = { "skill", skill = "Tailoring", level = 50 }
    t.eq(state(OXP, g), "todo", "no Tailoring yet")
    game:SetSkill("Tailoring", 49)
    t.eq(state(OXP, g), "todo", "49 of 50")
    game:SetSkill("Tailoring", 50)
    t.eq(state(OXP, g), "done", "50 of 50")
    -- the heading collapsed: the line isn't listed, but it isn't skill 0
    game.skillLines[1][3] = false
    game:Fire("SKILL_LINES_CHANGED")
    game:Flush()
    t.eq(state(OXP, g), "done", "collapsed heading: the rank last seen counts")
    -- a skill-up message while collapsed
    game:Fire("CHAT_MSG_SKILL", "Your skill in Tailoring has increased to 51.")
    game:Flush()
    t.eq(OXP.Progress.SkillRank("Tailoring"), 51, "a skill-up message updates the rank")
    -- every heading open and it's gone: unlearned
    game.skillLines = { { "Professions", true, true } }
    t.eq(state(OXP, g), "todo", "unlearned: not done")
    noErrors(game, "skill")
end
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 60, locale = "deDE" })
    game.spellNames[3908] = "Schneiderei"
    game.spellNames[2366] = "Kräutersammeln"
    game:SetSkill("Schneiderei", 75)
    game:SetSkill("Kräuterkunde", 20)
    t.eq(state(OXP, { "skill", skill = "Tailoring", level = 50 }), "done", "German client: Schneiderei is Tailoring")
    t.eq(OXP.Progress.SkillRank("Herbalism"), 20, "German client: Kräuterkunde is Herbalism")
    t.ok(OXP.Goals.WhenHolds({ { "skill", name = "Tailoring", n = 75 } }), "German client: the condition finds it too")
    noErrors(game, "skill deDE")
end

print("-- the skill condition looks at n; without n it's as before")
do
    local game, OXP = newGame()
    local below50 = { { "skill", name = "Tailoring", n = 50, neg = true } }
    local has = { { "skill", name = "Tailoring" } }
    local hasNot = { { "skill", name = "Staves", neg = true } }
    t.ok(OXP.Goals.WhenHolds(below50), "no Tailoring: the materials step shows")
    t.ok(not OXP.Goals.WhenHolds(has), "without n, no Tailoring: false, as before")
    t.ok(OXP.Goals.WhenHolds(hasNot), "without n, neg, no Staves: true, as before")
    game:SetSkill("Tailoring", 49)
    t.ok(OXP.Goals.WhenHolds(below50), "at 49 the step shows")
    t.ok(OXP.Goals.WhenHolds(has), "without n, at 49: true, as before")
    game:SetSkill("Tailoring", 50)
    t.ok(not OXP.Goals.WhenHolds(below50), "at 50 the step is skipped")
    game:SetSkill("Staves", 1)
    t.ok(not OXP.Goals.WhenHolds(hasNot), "without n, neg, Staves 1: false, as before")
    noErrors(game, "skill condition")
end

print("-- the rep condition and goal")
do
    local game, OXP = newGame()
    local honored = { "rep", faction = 529, standing = 6 }
    t.eq(state(OXP, honored), "todo", "unknown faction: not done")
    t.ok(not OXP.Goals.WhenHolds({ { "rep", faction = 529, n = 6 } }), "condition false when unknown")
    game.factions[529] = 5
    game:Fire("UPDATE_FACTION")
    game:Flush()
    t.eq(state(OXP, honored), "todo", "friendly: not done")
    game.factions[529] = 6
    t.eq(state(OXP, honored), "done", "honored: done")
    t.ok(OXP.Goals.WhenHolds({ { "rep", faction = 529, n = 6 } }), "condition true at honored")
    t.ok(not OXP.Goals.WhenHolds({ { "rep", faction = 529, n = 6, neg = true } }), "neg condition false at honored")
    -- the client not saying (no function): the standing last seen counts
    local f = GetFactionInfoByID
    GetFactionInfoByID = nil
    t.eq(state(OXP, honored), "done", "standing last seen kept")
    GetFactionInfoByID = f
    noErrors(game, "rep")
end

print("-- learn: a spell known, a recipe seen learned, one seen in the profession window, a /reload")
do
    local game, OXP = newGame()
    local g = { "learn", spell = 3908, name = "Tailoring" }
    t.eq(state(OXP, g), "todo", "not known")
    game.spells[3908] = true
    t.eq(state(OXP, g), "done", "IsSpellKnown knows it")
    game.spells[3908] = nil
    local recipe = { "learn", spell = 2386, name = "Linen Robe" }
    t.eq(state(OXP, recipe), "todo", "recipe not known")
    game:Fire("LEARNED_SPELL_IN_TAB", 2386)
    game:Flush()
    t.eq(state(OXP, recipe), "done", "recipe learned (event)")
    local other = { "learn", spell = 7630, name = "Blue Linen Vest" }
    GetNumTradeSkills = function() return 2 end
    GetTradeSkillInfo = function(i) if i == 1 then return "Cloth", "header" end return "Blue Linen Vest", "easy" end
    GetTradeSkillRecipeLink = function(i) if i == 2 then return "|cffffffff|Henchant:7630|h[Tailoring: Blue Linen Vest]|h|r" end end
    game:Fire("TRADE_SKILL_SHOW")
    game:Flush()
    t.eq(state(OXP, other), "done", "recipe seen in the profession window")
    GetNumTradeSkills, GetTradeSkillInfo, GetTradeSkillRecipeLink = nil, nil, nil
    local game2, OXP2 = newGame(nil, game:SavedVariables())
    t.eq(state(OXP2, recipe), "done", "still known after a /reload")
    noErrors(game, "learn")
end

print("-- learn a profession rank: done when the skill's maximum reaches cap, even if the spell isn't reported known")
do
    local game, OXP = newGame()
    local g = { "learn", spell = 3909, name = "Journeyman Tailoring", cap = 150, skill = "Tailoring" }
    game:SetSkill("Tailoring", 60, 75)
    t.eq(state(OXP, g), "todo", "60 of 75, spell not known: not done")
    t.eq(state(OXP, { "learn", spell = 3909, name = "Journeyman Tailoring" }), "todo", "without cap: not done")
    OXP.Progress.Watch(nil, { Tailoring = true })
    game:SetSkill("Tailoring", 60, 150) -- trained: SKILL_LINES_CHANGED
    t.eq(OXP.char.skillMax.Tailoring, 150, "the new maximum is read on SKILL_LINES_CHANGED")
    t.eq(state(OXP, g), "done", "60 of 150, spell still not known: done")
    t.eq(state(OXP, { "learn", spell = 3909, name = "Journeyman Tailoring" }), "todo", "without cap: nothing changes")
    game.skillLines[1][3] = false
    t.eq(state(OXP, g), "done", "heading collapsed: the maximum last seen counts")
    local game2, OXP2 = newGame(nil, game:SavedVariables())
    game2.skillLines = { { "Professions", true, false }, { "Tailoring", false, false, 60, 150 } }
    t.eq(state(OXP2, g), "done", "after a /reload, heading collapsed: done")
    game2.skillLines = { { "Professions", true, true }, { "Tailoring", false, false, 60, 150 } }
    t.eq(state(OXP2, g), "done", "after a /reload: done")
    game2.skillLines = { { "Professions", true, true } }
    t.eq(state(OXP2, g), "todo", "unlearned: the maximum is forgotten")
    t.eq(OXP2.char.skillMax.Tailoring, nil, "no maximum kept for an unlearned skill")
    game:SetSkill("Tailoring", 210, 225)
    game.skillLines[1][3] = true
    t.eq(state(OXP, { "learn", spell = 12180, name = "Artisan Tailoring", cap = 300, skill = "Tailoring" }), "todo",
        "cap 300 at 210 of 225: not done")
    -- the spell known, no maximum from the game: done
    local game3, OXP3 = newGame()
    game3:SetSkill("Tailoring", 60, false)
    game3.spells[3909] = true
    t.eq(state(OXP3, g), "done", "spell known, no maximum: done")
    game3.spells[3909] = nil
    t.eq(state(OXP3, g), "todo", "no maximum, spell not known: not done")
    noErrors(game, "learn cap")
    noErrors(game2, "learn cap reload")
end
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 60, locale = "deDE" })
    game.spellNames[3908] = "Schneiderei"
    game:SetSkill("Schneiderei", 80, 150)
    t.eq(state(OXP, { "learn", spell = 3909, name = "Journeyman Tailoring", cap = 150, skill = "Tailoring" }), "done",
        "German client: Schneiderei's maximum 150 counts for Tailoring")
    noErrors(game, "learn cap deDE")
end
do
    -- a skill only a learn goal names is watched
    local game, OXP = newGame()
    OXP.AddGuides({ file = "Sample-Rank", faction = "Alliance", {
        name = "1-150 Rank test", group = "SoupEngine Professions (Alliance)", only = "Alliance", type = "profession",
        steps = { { when = { { "skill", name = "Tailoring", n = 76, neg = true } },
            { "learn", spell = 3909, name = "Journeyman Tailoring", cap = 150, skill = "Leatherworking", text = "Learn" } },
            { { "xp", level = 61 } } } } })
    OXP.Engine.Load(guide(OXP, "1-150 Rank test"), 1)
    t.ok(OXP.Progress.watchSkills and OXP.Progress.watchSkills.Leatherworking, "a learn goal's skill is watched")
    game:SetSkill("Leatherworking", 50, 150)
    game:Advance(1)
    t.eq(OXP.Engine.GetSteps()[OXP.Engine.GetPosition()].index, 2, "trained: the rank step is passed")
    noErrors(game, "learn cap watch")
end

print("-- gear: worn, in bags, in the bank; not owned")
do
    local game, OXP = newGame()
    local g = { "gear", slot = "HEAD", items = { 12640, 16963 } }
    t.eq(state(OXP, g), "todo", "owns none")
    game.bank[16963] = 1
    t.eq(state(OXP, g), "done", "in the bank")
    t.eq(select(2, OXP.Progress.OwnedOf(g.items)), 2, "the owned one is the second best")
    game.bank[16963] = nil
    game.worn[12640] = true
    t.eq(state(OXP, g), "done", "worn")
    t.eq(select(2, OXP.Progress.OwnedOf(g.items)), 1, "worn: the best one")
    game.worn[12640] = nil
    game.items[12640] = 1
    t.eq(state(OXP, g), "done", "in the bags")
    noErrors(game, "gear")
end

print("-- confirm: tick, untick, kept through a /reload")
do
    local game, OXP = newGame()
    local E = OXP.Engine
    E.Load(guide(OXP, "60-60 Sample loop"), 2)
    local g = stepGoal(OXP, "confirm")
    t.ok(g, "on the confirm step")
    t.eq(E.GoalState(E.GetPosition(), g), "todo", "not ticked")
    local pos = E.GetPosition()
    E.Confirm(pos, g)
    t.eq(E.GoalState(pos, g), "done", "ticked")
    t.ok(E.GetPosition() > pos, "the guide moves on")
    -- a /reload on the step keeps the tick
    local game2, OXP2 = newGame(nil, game:SavedVariables())
    local E2 = OXP2.Engine
    E2.Load(guide(OXP2, "60-60 Sample loop"))
    local step2 = E2.GetSteps()[pos]
    t.eq(E2.GoalState(pos, step2.goals[1]), "done", "still ticked after a /reload")
    E2.Confirm(pos, step2.goals[1], true)
    t.eq(E2.GoalState(pos, step2.goals[1]), "todo", "unticked")
    noErrors(game, "confirm")
end

print("-- crafting: collect the materials, craft to one below, the guide stays, also after a /reload")
do
    local game, OXP = newGame()
    local E = OXP.Engine
    E.Load(guide(OXP, "1-50 Tailoring"), 1)
    game:Fire("TRAINER_SHOW")
    game:Flush()
    game:SetSkill("Tailoring", 1)
    t.eq(E.GetSteps()[E.GetPosition()].index, 2, "on the materials step")
    game:AddItem(2589, 100)
    game:Fire("BAG_UPDATE_DELAYED")
    game:Flush()
    t.eq(E.GetSteps()[E.GetPosition()].index, 3, "materials done: on the crafting step")
    -- crafting uses up the cloth, one point short
    game.items = {}
    game:SetSkill("Tailoring", 49)
    game:Fire("BAG_UPDATE_DELAYED")
    game:Advance(3)
    t.eq(E.GetSteps()[E.GetPosition()].index, 3, "the bags are empty but the guide stays on the crafting step")
    local game2, OXP2 = newGame(nil, game:SavedVariables())
    game2:SetSkill("Tailoring", 49)
    game2:Advance(30)
    local E2 = OXP2.Engine
    t.eq(E2.GetGuide() and E2.GetGuide().name, "1-50 Tailoring", "after a /reload: the same guide")
    t.eq(E2.GetSteps()[E2.GetPosition()].index, 3, "after a /reload: still the crafting step, not back to materials")
    game2:SetSkill("Tailoring", 50)
    game2:Advance(1)
    t.ok(E2.GetPosition() > #E2.GetSteps(), "at 50 the guide is done")
    noErrors(game, "crafting")
    noErrors(game2, "crafting reload")
end

print("-- a gold loop goes back to step 1, doesn't finish and doesn't hang")
do
    local game, OXP = newGame()
    local E = OXP.Engine
    local finished = 0
    OXP.Listen("GUIDE_FINISHED", function() finished = finished + 1 end)
    OXP.settings.autoNextGuide = true
    local loop = guide(OXP, "60-60 Sample loop")
    E.Load(loop, 1)
    game.factions[529] = 6
    game.spells[3908] = true
    game.items[12640] = 1
    -- walk the round
    game:MoveTo(1453, 50, 50)
    game:Advance(1)
    t.eq(E.GetSteps()[E.GetPosition()].index, 2, "first corner reached: on the confirm step")
    game:MoveTo(1453, 10, 10) -- walked off, sold everything
    game:Advance(1)
    E.Confirm(E.GetPosition(), (stepGoal(OXP, "confirm")))
    t.eq(E.GetGuide(), loop, "still on the loop guide")
    t.eq(E.GetPosition(), 1, "back at step 1")
    t.eq(finished, 0, "not finished")
    t.eq(E.Rounds(), 1, "one round walked")
    local g = stepGoal(OXP, "reach")
    t.eq(E.GoalState(1, g), "todo", "the corner is to reach again")
    -- again: the tick was cleared
    game:MoveTo(1453, 50, 50)
    game:Advance(1)
    t.eq(E.GetSteps()[E.GetPosition()].index, 2, "second round: on the confirm step")
    t.eq(E.GoalState(E.GetPosition(), stepGoal(OXP, "confirm")), "todo", "the tick was cleared for the new round")
    noErrors(game, "loop")
end
do
    -- every step done straight after going back: stops at step 1, no endless rounds
    local game, OXP = newGame()
    local E = OXP.Engine
    OXP.AddGuides({ file = "Sample-Loop2", faction = "Alliance", {
        name = "60-60 Always done", group = "SoupEngine Gold (Alliance)", only = "Alliance", type = "gold", loop = true,
        steps = { { { "rep", faction = 529, standing = 4 } }, { { "gear", slot = "HEAD", items = { 1 } } } } } })
    game.factions[529] = 8
    game.items[1] = 1
    E.Load(guide(OXP, "60-60 Always done"), 1)
    for _ = 1, 10 do game:Advance(1) end
    t.eq(E.GetPosition(), 1, "stays on step 1")
    t.ok(E.Rounds() <= 1, "no endless rounds (" .. E.Rounds() .. ")")
    noErrors(game, "loop guard")
end

print("-- a profession guide's numbers are skill, not levels")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 20 })
    local g = guide(OXP, "1-50 Tailoring")
    t.eq(g.minLevel, nil, "no minimum level")
    t.eq(g.maxLevel, nil, "no maximum level")
    t.eq(g.minSkill, 1, "skill from 1")
    t.eq(g.maxSkill, 50, "skill to 50")
    local rows = OXP.GuidePicker.ListRows("20")
    for _, r in ipairs(rows) do
        t.ok(not (r.guide and r.guide == g), "a level search for 20 doesn't list the Tailoring guide")
    end
    noErrors(game, "profession levels")
end

print("-- smart start never picks one of these guides")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Human", class = "WARRIOR", level = 60 })
    for _, c in ipairs(OXP.SmartStart.Candidates()) do
        t.ok(not OXP.Registry.IsTyped(c), "candidate " .. c.name .. " is a leveling guide")
    end
    local cur = OXP.Engine.GetGuide()
    t.ok(cur and not OXP.Registry.IsTyped(cur), "a new level-60 character gets a leveling guide")
    noErrors(game, "smart start")
end

print("-- the picker: tabs, gearing by spec, the guide's page, credits")
do
    local game, OXP = newGame()
    OXP.guideCredits.client = { name = "WoW client data", url = "https://example.org/client", licence = "facts", use = "names", credit = "Blizzard" }
    local P = OXP.GuidePicker
    local labels = {}
    for _, tab in ipairs(P.Tabs()) do labels[#labels + 1] = tab.label end
    local all = table.concat(labels, ",")
    for _, want in ipairs({ "Raids", "Attunements", "Professions", "Gearing", "Gold" }) do
        t.ok(all:find(want, 1, true), "a " .. want .. " tab (" .. all .. ")")
    end
    t.ok(not all:find("SoupEngine Raids", 1, true), "tabs don't say SoupEngine")
    -- gearing: one section per spec, each once
    local rows = P.ListRows("", "Gearing")
    local heads = {}
    for _, r in ipairs(rows) do if r.header then heads[#heads + 1] = r.header end end
    t.eq(table.concat(heads, ","), "Fury,Arms", "gearing guides grouped by spec")
    -- a Mage doesn't see the Warrior's gearing
    local gameM, OXPM = newGame({ faction = "Alliance", race = "Human", class = "MAGE", level = 60 })
    local mageTabs = {}
    for _, tab in ipairs(OXPM.GuidePicker.Tabs()) do mageTabs[#mageTabs + 1] = tab.label end
    t.ok(not table.concat(mageTabs, ","):find("Gearing", 1, true), "a Mage has no Warrior gearing tab")
    -- the guide's page
    local info = P.GuideInfo(guide(OXP, "1-50 Tailoring"))
    t.ok(info:find("Checked on 2027-01-01", 1, true), "page: checked on (" .. info .. ")")
    t.ok(info:find("1 line", 1, true), "page: unconfirmed lines")
    t.ok(P.LevelText(guide(OXP, "1-50 Tailoring")):find("Skill 1-50", 1, true), "page: Skill 1-50")
    local gold = P.GuideInfo(guide(OXP, "60-60 Sample loop"))
    t.ok(gold:find("about 12g an hour", 1, true) and gold:find("vendor value only", 1, true), "gold: income (" .. gold .. ")")
    t.ok(gold:find("auction house", 1, true), "gold: auction line")
    t.ok(not gold:find("%d+g[^%a]*auction"), "gold: no auction price")
    local arms = P.GuideInfo(guide(OXP, "60-60 Arms set 2"))
    t.ok(arms:find("Our estimate", 1, true), "gearing by scores: Our estimate")
    local attune = P.GuideInfo(guide(OXP, "55-60 Sample attunement"))
    t.ok(attune:find("WoW client data", 1, true), "page lists the known source")
    t.ok(not attune:find("nosuchsource", 1, true), "an unknown source id is left out")
    -- the credits page
    local list = OXP.Credits.Entries()
    t.ok(#list >= 1 and list[1].name == "WoW client data", "credits list the sources")
    t.ok(OXP.Credits.Text(list[1]):find("facts", 1, true), "with licence")
    -- eight or more tabs fit the window, also with long (German) labels
    for _, n in ipairs({ 8, 10 }) do
        local layout = P.FitTabs(n, 820 - 32, function(_, font, count) return font * 9, count * 1.5 end)
        local total = 0
        for _, l in ipairs(layout) do total = total + l.width + 2 end
        t.ok(total <= 820 - 32, n .. " tabs fit in the window (" .. total .. ")")
    end
    local roomy = P.FitTabs(3, 820 - 32, function() return 60, 14 end)
    t.ok(not roomy[1].cut and roomy[1].width >= 60 + 14 + 30, "three tabs keep their full size")
    -- building the windows runs without errors
    P.ShowGuides()
    for _, tab in ipairs(P.Tabs()) do P.SelectTab(tab.key) end
    P.Select(guide(OXP, "60-60 Sample loop"))
    OXP.Settings.Show("credits")
    noErrors(game, "picker")
end

print("-- the card: unconfirmed lines, confirm box, gear icons, income line")
do
    local game, OXP = newGame()
    local E, Card = OXP.Engine, OXP.Card
    E.Load(guide(OXP, "1-50 Tailoring"), 1)
    local _, lines = Card.StepContent(E.GetSteps()[1])
    local title = Card.StepContent(E.GetSteps()[1])
    local found
    for _, l in ipairs(lines) do if l.unconfirmed then found = l end end
    found = found or (title and { text = title })
    t.ok(found, "an unconfirmed line")
    local text = found and OXP.Text.Strip(found.text) or ""
    local _, n = text:gsub("%(unconfirmed%)", "")
    t.eq(n, 1, "'(unconfirmed)' shown once: " .. text)
    Card.Refresh(true)
    E.Load(guide(OXP, "60-60 Sample loop"), 5)
    Card.Refresh(true)
    local _, gl = Card.StepContent(E.GetSteps()[E.GetPosition()])
    t.ok(gl[1] and gl[1].goal and gl[1].goal[1] == "gear", "the gear line is on the card")
    t.ok(Card.IncomeText(guide(OXP, "60-60 Sample loop")):find("vendor value only", 1, true), "income line")
    noErrors(game, "card")
end

return t.fails
