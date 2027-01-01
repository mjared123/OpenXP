-- GitHub issues fixed for 2.1.4 (January): Skyborne class quests of the
-- other faction (#230 #244), Zephras warriors sent off the island (#251),
-- Forever's new Betrayed chain (#246 #252), Forsaken paladin steps in
-- Deathknell (#243), Pamela Redpath's spot (#241).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues214b")

local function newGame(opts)
    local game = FakeWoW.New(ROOT, opts)
    local OXP = game:LoadAddon()
    game:Login()
    return game, OXP
end

local function guide(OXP, name, faction)
    for _, g in ipairs(OXP.Registry.All()) do
        if g.name == name and g.faction == faction then return g end
    end
end

-- built steps of a guide for this character: { [quest] = { kind = position } }
local function quests(OXP, g)
    OXP.Engine.Load(g, 1)
    local at = {}
    for pos, step in ipairs(OXP.Engine.GetSteps()) do
        for _, goal in ipairs(step.goals) do
            if goal.quest then
                at[goal.quest] = at[goal.quest] or {}
                at[goal.quest][goal[1]] = at[goal.quest][goal[1]] or pos
            end
        end
    end
    return at
end

print("-- #230 #244: an Alliance Skyborne druid gets no Horde druid quests")
do
    local game, OXP = newGame({ faction = "Alliance", race = "Skyborne", class = "DRUID", level = 12 })
    local at = quests(OXP, guide(OXP, "1-14 Zephras Isle", "Alliance"))
    t.ok(not at[94911] and not at[94913], "no Child of Nature / Moonglade for Thunder Bluff on Zephras Isle")
    t.ok(at[94912] and at[94914], "the Alliance Child of Nature and Moonglade stay")
    at = quests(OXP, guide(OXP, "11-17 Westfall", "Alliance"))
    t.ok(not at[6126] and not at[6127] and not at[6130], "no Horde Lessons Anew in Westfall")
    t.ok(at[6121] ~= nil, "the Alliance Lessons Anew stays")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
do
    local game, OXP = newGame({ faction = "Horde", race = "Skyborne", class = "DRUID", level = 12 })
    local at = quests(OXP, guide(OXP, "1-14 Zephras Isle", "Horde"))
    t.ok(at[94911] and not at[94912] and not at[94914], "a Horde Skyborne druid gets only the Horde ones")
end
do
    local game, OXP = newGame({ faction = "Alliance", race = "NightElf", class = "DRUID", level = 12 })
    local at = quests(OXP, guide(OXP, "1-12 Teldrassil", "Alliance"))
    local n = 0
    for _ in pairs(at) do n = n + 1 end
    t.ok(n > 20, "a Night Elf druid's own guide keeps its quests (" .. n .. ")")
end

print("-- #251: a Skyborne warrior with Defensive Stance from Seena isn't sent to Razor Hill or Brill")
do
    local game, OXP = newGame({ faction = "Horde", race = "Skyborne", class = "WARRIOR", level = 12 })
    local at = quests(OXP, guide(OXP, "1-14 Zephras Isle", "Horde"))
    t.ok(at[94003] and at[94003].turnin, "Seena's Skybreaker Bulwark stays")
    t.ok(not at[1505] and not at[1498] and not at[1818], "no Veteran Uzzek or Speak with Dillinger on the island")
    local game2, OXP2 = newGame({ faction = "Alliance", race = "Skyborne", class = "WARRIOR", level = 12 })
    at = quests(OXP2, guide(OXP2, "1-14 Zephras Isle", "Alliance"))
    t.ok(at[94003] and not at[1638] and not at[1639] and not at[1667], "Alliance: no Stormwind warrior road either")
end

print("-- #246 #252: Forever's Betrayed chain")
do
    local game, OXP = newGame({ faction = "Horde", race = "Tauren", class = "SHAMAN", level = 55 })
    local old = {}
    for _, g in ipairs(OXP.Registry.All()) do
        for _, step in ipairs(g.steps) do
            for _, goal in ipairs(step) do
                if goal.quest == 3504 or goal.quest == 3506 or goal.quest == 3507 then old[#old + 1] = g.name end
            end
        end
    end
    t.eq(#old, 0, "no Betrayed from Belgrom and no old parts 3 and 4: " .. table.concat(old, ", "))
    local at = quests(OXP, guide(OXP, "56-56 Azshara & The Barrens", "Horde"))
    local function p(q, k) return at[q] and at[q][k] or 0 end
    t.ok(p(3505, "accept") > 0 and p(3505, "accept") <= p(3505, "turnin"), "Betrayed from Ag'tor, to the Tome")
    t.ok(p(3505, "turnin") <= p(91497, "accept") and p(91497, "accept") <= p(91497, "turnin"), "Seals of the Sin'dorei")
    t.ok(p(91497, "turnin") <= p(91500, "accept") and p(91500, "accept") < p(91500, "turnin"), "An Explosive Gambit, back to Ag'tor")
    t.ok(p(91500, "turnin") <= p(91531, "accept") and p(91531, "accept") < p(91531, "turnin"), "Revenge Exacted to Belgrom")
end

print("-- #243: a Forsaken paladin finishes Deathknell before going to Brill")
do
    local game, OXP = newGame({ faction = "Horde", race = "Scourge", class = "PALADIN", level = 4 })
    local at = quests(OXP, guide(OXP, "1-13 Tirisfal Glades", "Horde"))
    t.ok(at[91208] and at[91209].turnin > at[380].turnin, "Continue Your Training is handed in after Night Web's Hollow")
    t.ok(at[91209].turnin > at[6395].turnin, "and after Marla's Last Wish")
    t.ok(at[91282].accept > at[91209].turnin, "A Second Home (level 8) comes later still")
    t.ok(at[94427] and at[94427].accept > at[91282].accept, "the level 12 lessons after that")
end

print("-- #241: the Pamela Redpath waypoints are in Darrowshire, not the Hinterlands")
do
    local game, OXP = newGame({ faction = "Alliance", race = "NightElf", class = "ROGUE", level = 55 })
    local g = guide(OXP, "53-56 Winterspring & Eastern Plaguelands", "Alliance")
    local far = 0
    for _, step in ipairs(g.steps) do
        for _, goal in ipairs(step) do
            if goal[1] == "reach" and goal.zone == "1423" and goal.y and goal.y > 85 then far = far + 1 end
        end
    end
    t.eq(far, 0, "no Eastern Plaguelands waypoint at the south edge")
end

return t.fails
