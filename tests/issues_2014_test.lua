-- GitHub issues fixed for 2.0.14: a Tauren druid in Durotar was sent on the
-- Skyborne skyboat to Zephras Isle for Bear Form (#195).
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("issues2014")

local function druidSteps(side, race, raceId, name, only)
    local game = FakeWoW.New(ROOT, { faction = side, race = race, class = "DRUID", level = 10 })
    local OXP = game:LoadAddon()
    game:Login()
    if raceId then _G.UnitRace = function() return race, race, raceId end end
    for _, g in ipairs(OXP.Registry.All()) do
        if g.name == name and (not only or g.only == only) then OXP.Engine.Load(g.key) break end
    end
    local titles = {}
    for _, st in ipairs(OXP.Engine.GetSteps()) do
        local text = st.data[1] and st.data[1].text or ""
        titles[#titles + 1] = text
    end
    return table.concat(titles, "\n"), game
end

------------------------------------------------------------------------
print("-- #195: each race's druid gets only its own Bear Form quests")
for _, c in ipairs({
    { "Horde", "Tauren", nil, "1-12 Durotar", "Orc" },
    { "Horde", "Tauren", nil, "1-12 Durotar", "Troll" },
    { "Horde", "Tauren", nil, "1-13 Tirisfal Glades" },
}) do
    local all, game = druidSteps(c[1], c[2], c[3], c[4], c[5])
    local where = c[2] .. " in " .. c[4] .. (c[5] and (" (" .. c[5] .. ")") or "")
    t.ok(not all:find("Skyboat", 1, true), where .. ": no skyboat to Zephras Isle")
    t.ok(not all:find("Lotheluum", 1, true), where .. ": no Skyborne Bear Form quest")
    t.ok(not all:find("Back to Darnassus", 1, true), where .. ": no Night Elf Bear Form steps")
    t.ok(all:find("Back to Thunder Bluff", 1, true) ~= nil, where .. ": the Moonglade quests are there")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
for _, c in ipairs({
    { "Alliance", "NightElf", nil, "1-11 Elwynn Forest" },
    { "Alliance", "NightElf", nil, "1-14 Dun Morogh" },
}) do
    local all, game = druidSteps(c[1], c[2], c[3], c[4], c[5])
    local where = c[2] .. " in " .. c[4]
    t.ok(not all:find("Skyboat", 1, true), where .. ": no skyboat to Zephras Isle")
    t.ok(not all:find("Back to Thunder Bluff", 1, true), where .. ": no Tauren Bear Form steps")
    t.ok(all:find("Back to Darnassus", 1, true) ~= nil, where .. ": the Moonglade quests are there")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end
for _, c in ipairs({
    { "Horde", "Skyborne", 40, "1-12 Durotar", "Orc" },
    { "Alliance", "Skyborne", 40, "1-11 Elwynn Forest" },
}) do
    local all, game = druidSteps(c[1], c[2], c[3], c[4], c[5])
    local where = c[2] .. " in " .. c[4]
    t.ok(all:find("Skyboat", 1, true) ~= nil, where .. ": the skyboat to Zephras Isle is there")
    t.ok(not all:find("Back to Thunder Bluff", 1, true) and not all:find("Back to Darnassus", 1, true),
        where .. ": no Moonglade Bear Form steps")
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
end

return t.fails
