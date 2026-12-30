-- The target key's macro: marks each of the step's mobs it finds, ends on the
-- most wanted one that's alive, and stays within a macro's 255 characters.
local ROOT = ...
local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
local t = FakeWoW.Checker("targetmacro")

local counter = 0
local function KeyMacro(goals, accept)
    local game = FakeWoW.New(ROOT, { level = 21 })
    local OXP = game:LoadAddon()
    game:Login()
    if accept then game:Accept(7401, 1) end
    counter = counter + 1
    local g = { name = "1-11 Target macro test " .. counter, group = "Test", steps = { goals } }
    OXP.AddGuides({ file = "test", g })
    OXP.Engine.Load(g.key)
    OXP.ActionButtons.Refresh()
    t.eq(#game.errors, 0, "no Lua errors: " .. table.concat(game.errors, " | "))
    return OXP.ActionButtons.target:GetAttribute("macrotext") or ""
end

-- Plays a macro. world[name] = { alive = bool, enemy = bool }; a name not in it isn't around.
local function Play(macro, world)
    local target, marks = nil, {}
    for line in macro:gmatch("[^\n]+") do
        local cmd, rest = line:match("^(/%a+)%s*(.*)$")
        local cond, arg = rest:match("^%[(.-)%]%s*(.*)$")
        if not cond then cond, arg = "", rest end
        local u, ok = target and world[target], true
        for c in cond:gmatch("[^,]+") do
            if c == "dead" then ok = ok and u and not u.alive
            elseif c == "nodead" then ok = ok and (not u or u.alive)
            elseif c == "harm" then ok = ok and u and u.enemy
            elseif c == "help" then ok = ok and u and not u.enemy
            else error("unknown condition " .. c) end
        end
        if ok then
            if cmd == "/cleartarget" then target = nil
            elseif cmd == "/targetexact" then if world[arg] then target = arg end
            elseif cmd == "/tm" then
                if target then
                    local n = arg:gsub("!", "")
                    for who, m in pairs(marks) do if m == n then marks[who] = nil end end
                    marks[target] = n
                end
            else error("unknown command " .. cmd) end
        end
    end
    return target, marks
end

local function Mobs(...)
    local goals = { { "complete", quest = 7401, obj = 1 } }
    for _, n in ipairs({ ... }) do goals[#goals + 1] = { "mob", name = n } end
    return goals
end

print("-- three mobs, each alive, dead or not around")
do
    local names = { "Defias Trapper", "Riverpaw Gnoll", "Harvest Watcher" }
    local macro = KeyMacro(Mobs(unpack(names)), true)
    local bad
    for s = 0, 26 do
        local world, first, n = {}, nil, s
        for _, name in ipairs(names) do
            local state = n % 3
            n = math.floor(n / 3)
            if state > 0 then world[name] = { alive = state == 1, enemy = true } end
            if state == 1 then first = first or name end
        end
        local target, marks = Play(macro, world)
        if target ~= first then bad = "state " .. s .. ": on " .. tostring(target) .. ", not " .. tostring(first) end
        for _, name in ipairs(names) do
            local alive = world[name] and world[name].alive or false
            if (marks[name] ~= nil) ~= alive then bad = "state " .. s .. ": mark on " .. name end
        end
    end
    t.ok(not bad, "ends on the most wanted living one, marks every living one, no corpse: " .. tostring(bad))
    local _, marks = Play(macro, {
        [names[1]] = { alive = true, enemy = true }, [names[2]] = { alive = true, enemy = true }, [names[3]] = { alive = true, enemy = true },
    })
    t.ok(marks[names[1]] == "8" and marks[names[2]] == "7" and marks[names[3]] == "6", "skull, cross, square")
end

print("-- a mob and someone to talk to")
do
    local goals = Mobs("Defias Trapper")
    goals[#goals + 1] = { "accept", quest = 7402 }
    goals[#goals + 1] = { "target", name = "Scout Riell" }
    local macro = KeyMacro(goals, true)
    local _, marks = Play(macro, { ["Defias Trapper"] = { alive = true, enemy = true }, ["Scout Riell"] = { alive = true, enemy = false } })
    t.ok(marks["Defias Trapper"] == "8" and marks["Scout Riell"] == "1", "a skull and a star")
    _, marks = Play(macro, { ["Scout Riell"] = { alive = true, enemy = false } })
    t.eq(marks["Scout Riell"], "1", "no skull on a person when the mob isn't around")
end

print("-- long names stay within a macro")
do
    local macro = KeyMacro(Mobs("Bloodfeather Sorceress", "Bloodfeather Wind Witch", "Bloodfeather Matriarch",
        "Bloodfeather Harpy", "Bloodfeather Rogue", "Bloodfeather Fury"), true)
    t.ok(#macro <= 255, "255 characters at most: " .. #macro)
    t.ok(macro:find("/targetexact Bloodfeather Sorceress\n/tm [nodead]!8", 1, true), "the first is looked for and marked")
    t.ok(macro:find("/targetexact [dead]Bloodfeather Wind Witch", 1, true), "and has a way out of a corpse")
end

return t.fails
