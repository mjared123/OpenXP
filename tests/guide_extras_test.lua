-- German translations for guide lines outside the generated language data.
local root = ...
local Fake = dofile(root .. "/tests/lib/fakewow.lua")
local t = Fake.Checker("guide_extras")
for _, side in ipairs({ "Horde", "Alliance" }) do
    local game = Fake.New(root, { locale = "deDE", faction = side,
        race = side == "Horde" and "Orc" or "Human", level = 45 })
    local oxp = game:LoadAddon()
    game:Login()
    local zones, dungeons, bosses = 0, 0, 0
    for _, guide in ipairs(oxp.Registry.All()) do
        if guide.group:match("^SoupEngine ") then
            if guide.group:match("Zones") then zones = zones + 1 end
            if guide.group:match("Dungeons") then dungeons = dungeons + 1 end
            for _, step in ipairs(guide.steps) do
                for _, goal in ipairs(step) do
                    local en = goal.textEn or goal.text
                    if en and en:match("^Talk to ") then
                        t.ok(goal.textEn and goal.text ~= en, "German conversation prompt for " .. en)
                    elseif en and en:match("^Watch out:") then
                        bosses = bosses + 1
                        t.ok(goal.textEn and goal.text ~= en, "translated dungeon warning")
                    elseif en and en:match(" entrance$") then
                        t.ok(goal.text:find("Eingang", 1, true), "entrance label for " .. en)
                    end
                end
            end
        end
    end
    t.ok(zones > 0 and dungeons > 0 and bosses > 0, "loaded both SoupEngine guide types for " .. side)
    t.eq(oxp.Locale.Text("Blackrock Depths entrance"), "Eingang · Schwarzfelstiefen", "dungeon name")
    t.eq(oxp.Locale.Text("Class quest: Imp (Horde)"), "Klassenquest: Wichtel (Horde)", "class heading")
    t.eq(oxp.Locale.Show("Class quest: {npc:13936}"), "Klassenquest: Ravenholdt", "name fallback")
    local accept = oxp.Locale.Show("Accept Saltwater Savages")
    t.ok(accept:match("^Nimm .+ an$") and not accept:find("{", 1, true), "resolved quest name")
    t.eq(#game.errors, 0, table.concat(game.errors, " / "))
end
return t.fails
