-- Quest facts (who gives a quest, what comes before it, where its mobs are)
-- read from Questie while the game runs, when it is installed. OpenXP ships
-- no quest database of its own and copies nothing of Questie's: every answer
-- is asked for at run time and only kept in memory.
--
-- On top of that: quest chains and what is wrong with a step (a quest you
-- don't have, a chain you missed, a quest something else locked out).
local _, OXP = ...

local DB = {}
OXP.QuestDB = DB

local Quests = OXP.Quests

-- Tests (and anyone without Questie) can fill these instead:
--   DB.data.prereqs[id] = { any = {..}, all = {..}, excl = {..} }
--   DB.data.info[id] = { n = name, l = level, r = required level, s = start spot, f = finish spot, o = {spots} }
--   DB.data.chains[id] = { earlier quest ids in order }
--   DB.data.breadcrumbs[id] = quest it leads to
-- A spot is { name, uiMapId, x, y }.
DB.data = {}

------------------------------------------------------------------------
-- Questie
------------------------------------------------------------------------

local questie, zoneDB
local function Questie()
    if not questie then
        local loader = _G.QuestieLoader
        if loader and loader.ImportModule then
            local ok, db = pcall(loader.ImportModule, loader, "QuestieDB")
            if ok and db and type(db.GetQuest) == "function" then questie = db end
            local okZ, z = pcall(loader.ImportModule, loader, "ZoneDB")
            if okZ then zoneDB = z end
        end
    end
    return questie
end
DB.Questie = Questie

function DB.Available()
    return OXP.ForeverDB.Available() or Questie() ~= nil or DB.data.prereqs ~= nil
end

-- Questie builds a new table on every lookup and the card, map and tooltips
-- ask for the same few things many times a second, so keep the answers.
local cache, cached = {}, 0
local CACHE_MAX = 3000

--- A row for kind ("Quest", "NPC", "Object", "Item") and id, or nil: OpenXP's
--- own data (Engine/ForeverDB.lua) first, then Questie's when it's installed.
function DB.Get(kind, id)
    local own = OXP.ForeverDB.Get(kind, id)
    if own then return own end
    local db = Questie()
    if not (db and id) then return nil end
    local key = kind .. ":" .. tostring(id)
    local hit = cache[key]
    if hit then return hit end
    local fn = db["Get" .. kind]
    if type(fn) ~= "function" then return nil end
    if cached >= CACHE_MAX then cache, cached = {}, 0 end
    -- Questie defines some of these as db.GetX(id) and others as db:GetX(id)
    local ok, obj = pcall(fn, id)
    if not (ok and type(obj) == "table") then ok, obj = pcall(fn, db, id) end
    if ok and type(obj) == "table" then
        cache[key] = obj
        cached = cached + 1
        return obj
    end
end

local function UiMap(areaId)
    if zoneDB and zoneDB.GetUiMapIdByAreaId then
        local ok, m = pcall(zoneDB.GetUiMapIdByAreaId, zoneDB, areaId)
        if ok and m and m > 0 then return m end
    end
end
DB.UiMap = UiMap

-- The densest spawn area of an NPC or object, and the spawn nearest its middle.
local function SpotOf(obj, preferArea)
    local spawns = obj and obj.spawns
    if type(spawns) ~= "table" then return nil end
    local bestArea, bestPts, bestScore
    -- our own data keys spawns by map, Questie's by area
    local mapOf = obj.spawnsByMap and function(m) return m end or UiMap
    for area, pts in pairs(spawns) do
        if type(pts) == "table" and #pts > 0 and mapOf(area) then
            local score = #pts + (area == preferArea and 10000 or 0)
            if not bestScore or score > bestScore then bestArea, bestPts, bestScore = area, pts, score end
        end
    end
    if not bestArea then return nil end
    local sx, sy, n = 0, 0, 0
    for _, p in ipairs(bestPts) do
        if p[1] and p[1] >= 0 then sx, sy, n = sx + p[1], sy + p[2], n + 1 end
    end
    if n == 0 then return nil end
    sx, sy = sx / n, sy / n
    local best, bestD
    for _, p in ipairs(bestPts) do
        if p[1] and p[1] >= 0 then
            local d = (p[1] - sx) ^ 2 + (p[2] - sy) ^ 2
            if not bestD or d < bestD then best, bestD = p, d end
        end
    end
    return { obj.name or "?", mapOf(bestArea), best[1], best[2] }
end

local function Ender(ref, zone)
    if type(ref) ~= "table" then return nil end
    for _, id in ipairs(ref[1] or {}) do
        local s = SpotOf(DB.Get("NPC", id), zone)
        if s then return s end
    end
    for _, id in ipairs(ref[2] or {}) do
        local s = SpotOf(DB.Get("Object", id), zone)
        if s then return s end
    end
    for _, id in ipairs(ref[3] or {}) do
        local item = DB.Get("Item", id)
        if item then return { item.name or "?", 0, 0, 0 } end
    end
end

-- The player's race id as our quest data counts it. Skyborne are 33
-- (Alliance) and 34 (Horde) there, whatever id the client gives them: with
-- the client's id every race-only quest looked like another race's, and a
-- Skyborne's dungeon guides came up empty, all done (GitHub #190). A
-- Skyborne who hasn't picked a side yet: nil (no race check).
local SKYBORNE_ID = { Alliance = 33, Horde = 34 }
local function PlayerRaceId()
    if not UnitRace then return nil end
    local _, file, id = UnitRace("player")
    if file == "Skyborne" then
        local side = UnitFactionGroup and UnitFactionGroup("player")
        return SKYBORNE_ID[side]
    end
    return id
end
DB.PlayerRaceId = PlayerRaceId

local raceBit
local function ForRace(q)
    if q and q.requiredRaceIds then
        local id = PlayerRaceId()
        if not id then return true end
        for _, r in ipairs(q.requiredRaceIds) do
            if r == id then return true end
        end
        return false
    end
    local races = q and (q.requiredRaces or 0) or 0
    if races == 0 then return true end
    if not raceBit then
        local id = PlayerRaceId()
        raceBit = id and 2 ^ (id - 1) or 0
    end
    if raceBit == 0 or not bit then return true end
    return bit.band(races, raceBit) ~= 0
end

-- Class-only quests (OpenXP's data: requiredClassIds, Questie: a
-- requiredClasses bit mask). Without this a quest that follows "one of"
-- several class versions (Burning Blade Medallion after Vile Familiars)
-- could point you at another class's version.
local classBit
local function ForClass(q)
    local id = UnitClass and select(3, UnitClass("player"))
    if q and q.requiredClassIds then
        if not id then return true end
        for _, c in ipairs(q.requiredClassIds) do
            if c == id then return true end
        end
        return false
    end
    local classes = q and (q.requiredClasses or 0) or 0
    if classes == 0 then return true end
    if not classBit then classBit = id and 2 ^ (id - 1) or 0 end
    if classBit == 0 or not bit then return true end
    return bit.band(classes, classBit) ~= 0
end

local function ForPlayer(q) return ForRace(q) and ForClass(q) end

-- Is quest id one this character can do (unknown quests count as yes)?
local function MineToDo(id)
    local info = DB.Info(id)
    return not info or ForPlayer(info.q)
end

--- Can this character do quest `id` (race and class; unknown counts as yes)?
DB.ForYou = MineToDo

local prereqCache, infoCache = {}, {}

--- What a quest needs first: { any = {...}, all = {...}, excl = {...} } or nil.
function DB.Prereqs(id)
    if DB.data.prereqs then return DB.data.prereqs[id] end
    if prereqCache[id] ~= nil then return prereqCache[id] or nil end
    local q = DB.Get("Quest", id)
    if not q then return nil end -- unknown, or Questie still loading: ask again later
    local pre = false
    if q.preQuestSingle or q.preQuestGroup or q.exclusiveTo then
        local function abs(list)
            if type(list) ~= "table" or #list == 0 then return nil end
            local out = {}
            for i, v in ipairs(list) do out[i] = math.abs(v) end
            return out
        end
        pre = { any = abs(q.preQuestSingle), all = abs(q.preQuestGroup), excl = abs(q.exclusiveTo) }
        if not (pre.any or pre.all or pre.excl) then pre = false end
    end
    prereqCache[id] = pre
    return pre or nil
end

-- Quest items you buy rather than loot: the quest chain walk's arrow goes
-- to where they're sold, not to the rare drop the data lists first (the
-- Bronze Tube for Look to the Stars sent players to Thousand Needles: GitHub
-- #209). { title, map, x, y } like SpotOf's.
DB.BOUGHT = {
    [4371] = { "Auction House (Bronze Tube)", 1453, 61.2, 71.3 },
}

local function objectiveSpot(kind, id, zone)
    if kind == "kill" or kind == "talk" then return SpotOf(DB.Get("NPC", id), zone) end
    if kind == "object" then return SpotOf(DB.Get("Object", id), zone) end
    if kind == "item" then
        if DB.BOUGHT[id] then return DB.BOUGHT[id] end
        local item = DB.Get("Item", id)
        if item then return Ender({ item.npcDrops, item.objectDrops }, zone) end
    end
end

--- { n = name, l = level, r = required level, s = start spot, f = finish spot, o = objective spots, q = row }
function DB.Info(id)
    if DB.data.info then return DB.data.info[id] end
    if infoCache[id] ~= nil then return infoCache[id] or nil end
    local q = DB.Get("Quest", id)
    if not q then return nil end
    local zone = q.zoneOrSort
    local objs = {}
    -- Match the log's objective numbers, including gaps without a known
    -- spot. Grouping by creature/object/item changes the order in Forever.
    if q.objectiveList then
        for i, e in ipairs(q.objectiveList) do
            objs[i] = objectiveSpot(e.kind, e.target, zone)
        end
    elseif type(q.objectives) == "table" then
        local i = 0
        for k, kind in ipairs({ "kill", "object", "item" }) do
            for _, e in ipairs(q.objectives[k] or {}) do
                i = i + 1
                objs[i] = objectiveSpot(kind, e[1], zone)
            end
        end
    end
    local info = { n = q.name, l = q.level or q.questLevel or 0, r = q.requiredLevel or 0,
                   s = Ender(q.startedBy, zone), f = Ender(q.finishedBy, zone), o = objs, q = q }
    infoCache[id] = info
    return info
end

-- A few quests have no spawn in either database. Only fall back to an
-- explicit waypoint for this exact quest action on the player's route.
local spotGuide, routeSpots
local function collectSpots(list, guide, id, kind, obj)
    for _, step in ipairs(guide.steps) do
        for i, g in ipairs(step) do
            if g.quest == id and g[1] == kind and g.obj == obj and OXP.Filters.Matches(step.only)
                and OXP.Filters.Matches(g.only) then
                local point, person = step[i - 1], step[i + 1]
                local map = point and point[1] == "goto" and OXP.Places.MapID(point.zone)
                if map and point.x and point.y and OXP.Filters.Matches(point.only) then
                    local name = person and person[1] == "target" and OXP.Filters.Matches(person.only) and person.name
                    list[#list + 1] = { when = step.when, spot = { name or nil, map, point.x, point.y } }
                end
            end
        end
    end
end

function DB.QuestSpot(id, kind, obj)
    local info = DB.Info(id)
    if info then
        local spot = (kind == "accept" and info.s) or (kind == "turnin" and info.f)
            or (kind == "complete" and info.o and info.o[obj])
        if spot then return spot end -- including quests started by using an item
    end
    local guide = OXP.Engine.GetGuide()
    if not guide then return nil end
    if guide ~= spotGuide then spotGuide, routeSpots = guide, {} end
    local key = kind .. ":" .. id .. ":" .. (obj or 0)
    local list = routeSpots[key]
    if not list then
        list = {}
        collectSpots(list, guide, id, kind, obj)
        for _, g in ipairs(OXP.Registry.ForPlayer(nil, guide.group)) do
            if g ~= guide then collectSpots(list, g, id, kind, obj) end
        end
        routeSpots[key] = list
    end
    -- The previous quest in this very walk can unlock a different step.
    for _, entry in ipairs(list) do
        if OXP.Goals.WhenHolds(entry.when) then return entry.spot end
    end
end

--- For a quest in a chain of quests with the same name (Call of Earth
--- 94373, 94374, 94375): which part it is, 1-based, or nil when the quest
--- before it has another name. Follows the "needs one of" quests back.
--- Is `later` a later part of `id`'s same-name chain (its prereqs of the
--- same name lead back to id)?
function DB.IsLaterPart(id, later)
    local name = DB.QuestName(id)
    -- every same-name quest before `later` (one can need any of several:
    -- Call of Earth 1517 follows 1516 or 1519)
    local todo, seen = { later }, { [later] = true }
    while #todo > 0 and #todo < 50 do
        local cur = table.remove(todo)
        local pre = DB.Prereqs(cur)
        for _, p in ipairs(pre and (pre.any or pre.all) or {}) do
            if p == id then return true end
            if not seen[p] and DB.QuestName(p) == name then
                seen[p] = true
                todo[#todo + 1] = p
            end
        end
    end
    return false
end

function DB.ChainPart(id)
    local name = DB.QuestName(id)
    local part, cur, guard = 1, id, 0
    while guard < 20 do
        guard = guard + 1
        local pre = DB.Prereqs(cur)
        local prev
        for _, p in ipairs(pre and (pre.any or pre.all) or {}) do
            if DB.QuestName(p) == name then prev = p break end
        end
        if not prev then break end
        part, cur = part + 1, prev
    end
    return part
end

function DB.QuestName(id)
    local info = DB.Info(id)
    local Locale = OXP.Locale
    if Locale and Locale.Active() then
        -- the game's title in your language: the language folder's, or the
        -- one the game itself has seen (only when it is the client's language)
        local t = Locale.Quest(id) or (Locale.MatchesClient() and Quests.GetTitle(id))
        if t then return t end
    end
    return (info and info.n) or Quests.GetTitle(id) or ("#" .. id)
end

local function TurnedIn(id) return Quests.IsTurnedIn(math.abs(id)) end
local function OnQuest(id) return Quests.IsOnQuest(id) end

--- Earlier quests in the chain, in the order you do them.
function DB.Chain(id)
    if DB.data.chains then return DB.data.chains[id] or {} end
    local order, seen = {}, {}
    local function visit(x, depth)
        if seen[x] or depth > 25 then return end
        seen[x] = true
        local pre = DB.Prereqs(x)
        if pre then
            if pre.any then
                local pick
                for _, p in ipairs(pre.any) do
                    if TurnedIn(p) then pick = nil break end
                    local info = DB.Info(p)
                    if not pick and (not info or ForPlayer(info.q)) then pick = p end
                end
                if pick then visit(pick, depth + 1) end
            end
            for _, p in ipairs(pre.all or {}) do
                local info = DB.Info(p)
                if not info or ForPlayer(info.q) then visit(p, depth + 1) end
            end
        end
        order[#order + 1] = x
    end
    visit(id, 0)
    table.remove(order)
    return order
end

--- Earlier chain quests not turned in yet.
function DB.MissingChain(id)
    local out = {}
    for _, q in ipairs(DB.Chain(id)) do
        if not TurnedIn(q) then out[#out + 1] = q end
    end
    return out
end

--- The quest a breadcrumb sends you to, or nil.
function DB.BreadcrumbFor(id)
    if DB.data.breadcrumbs then return DB.data.breadcrumbs[id] end
    local q = DB.Get("Quest", id)
    local to = q and tonumber(q.breadcrumbForQuestId)
    if to and to ~= 0 then return math.abs(to) end
end

--- The quest that has to be done first, or nil when this one can be picked up.
function DB.Blocked(id)
    local pre = DB.Prereqs(id)
    if not pre then return nil end
    if OnQuest(id) or TurnedIn(id) then return nil end
    if pre.any then
        local ok = false
        for _, q in ipairs(pre.any) do
            if TurnedIn(q) then ok = true break end
        end
        if not ok then
            -- the one meant for you, when the others are for other classes
            for _, q in ipairs(pre.any) do
                if MineToDo(q) then return q end
            end
            return pre.any[1]
        end
    end
    for _, q in ipairs(pre.all or {}) do
        if not TurnedIn(q) then return q end
    end
    for _, q in ipairs(pre.excl or {}) do
        q = math.abs(q)
        if TurnedIn(q) or OnQuest(q) then return q end
    end
end

------------------------------------------------------------------------
-- What's wrong with a step
------------------------------------------------------------------------

local QUEST_KINDS = { accept = true, turnin = true, complete = true }

-- Only ask about a chain when part of it is really missed: an earlier quest
-- that's neither done nor in your log, and that this step doesn't handle
-- itself. A turn-in or kill step needs the quest itself, so an earlier part
-- that is only in your log still has to be done first.
local function chainMissed(step, id, blocker, chain, needAccept)
    local here = {}
    for _, g in ipairs(step.goals) do
        if QUEST_KINDS[g[1]] then here[g.quest] = true end
    end
    local function missed(q)
        if not q or q == id or here[q] or TurnedIn(q) then return false end
        if needAccept then return true end
        return not OnQuest(q)
    end
    for _, q in ipairs(chain or {}) do
        if missed(q) then return true end
    end
    return #(chain or {}) == 0 and missed(blocker)
end

--- True when the step has objective goals of its own for quest `id` still to
--- do (it is the step that finishes the quest).
function DB.StepDoesObjectives(step, id)
    for _, g in ipairs(step.goals) do
        if g[1] == "complete" and g.quest == id and OXP.Goals.State(g, step.marks) == "todo" then return true end
    end
    return false
end

--- What's wrong with a step (an Engine step: { goals = {...} }), if anything:
---   { kind = "unfinished", quest }        turn in a quest whose objectives aren't done
---   { kind = "missing", quest }           turn in / kill for a quest not in the log
---   { kind = "chain", quest, chain, needAccept }  earlier chain quests aren't done
---   { kind = "locked", quest, by }        a quest you did locks this one out
function DB.StepProblem(step)
    if not (step and step.goals) then return nil end
    -- quests this very step picks up: its turn-in or kill lines for them
    -- aren't "missing" while the accept line is still to do (2.0.6 warned
    -- "You don't have X yet" on every accept-then-turn-in step)
    local acceptsHere, turnsInHere = {}, {}
    for _, g in ipairs(step.goals) do
        if g[1] == "accept" and g.quest then acceptsHere[g.quest] = true end
        if g[1] == "turnin" and g.quest then turnsInHere[g.quest] = true end
    end
    -- a pickup this step's own turn-ins open up (turn in A, then take B
    -- from the same giver): nothing to warn about while A is still to do
    local function openedHere(id)
        local pre = DB.Prereqs(id)
        if not pre then return false end
        local function ok(q) q = math.abs(q) return TurnedIn(q) or turnsInHere[q] end
        local here = false
        for _, q in ipairs(pre.any or {}) do
            if turnsInHere[math.abs(q)] then here = true end
        end
        if pre.any and not here then
            local anyOk = false
            for _, q in ipairs(pre.any) do if TurnedIn(q) then anyOk = true end end
            if not anyOk then return false end
        end
        for _, q in ipairs(pre.all or {}) do
            if not ok(q) then return false end
            if turnsInHere[math.abs(q)] then here = true end
        end
        return here
    end
    for _, g in ipairs(step.goals) do
        local kind, id = g[1], g.quest
        if QUEST_KINDS[kind] and id and not (kind ~= "accept" and acceptsHere[id])
            and not (kind == "accept" and openedHere(id))
            and OXP.Goals.State(g, step.marks) == "todo" then
            -- (not when this very step does the objectives first: then the
            -- turn-in is just the step's last line, nothing to warn about)
            if kind == "turnin" and OnQuest(id) and not Quests.IsComplete(id) and not DB.StepDoesObjectives(step, id) then
                return { kind = "unfinished", quest = id }
            end
            local needAccept
            if kind == "accept" then
                needAccept = false
            elseif not g.optional and not OnQuest(id) and not TurnedIn(id) then
                needAccept = true
            end
            if needAccept ~= nil then
                local blocker = DB.Blocked(id)
                if blocker and kind == "accept" and (g.optional or DB.OutOfReach(id)) then
                    blocker = nil -- no prompt: optional, or see DB.OutOfReach
                elseif blocker then
                    local pre = DB.Prereqs(id)
                    for _, q in ipairs(pre and pre.excl or {}) do
                        if math.abs(q) == blocker then
                            return { kind = "locked", quest = id, by = blocker }
                        end
                    end
                    local chain = DB.MissingChain(id)
                    if chainMissed(step, id, blocker, chain, needAccept) then
                        return { kind = "chain", quest = id, chain = chain, needAccept = needAccept }
                    end
                elseif needAccept then
                    -- a quest the route never picks up is taken and handed
                    -- in at once (bounties, Argent Dawn turn-ins): no warning
                    local route = DB.RouteAccepts()
                    if not route or route[id] then
                        return { kind = "missing", quest = id }
                    end
                end
            end
        end
    end
end

------------------------------------------------------------------------
-- Quests the route can't get you
------------------------------------------------------------------------

-- Every quest the loaded guide's group (the whole leveling route) picks up.
local routeAccepts, routeGroup
local function RouteAccepts()
    local guide = OXP.Engine and OXP.Engine.GetGuide and OXP.Engine.GetGuide()
    if not guide then return nil end
    if routeGroup ~= guide.group then
        routeGroup, routeAccepts = guide.group, {}
        for _, g in ipairs(OXP.Registry.All()) do
            if g.group == guide.group then
                for _, data in ipairs(g.steps or {}) do
                    for _, goal in ipairs(data) do
                        if goal[1] == "accept" and goal.quest then routeAccepts[goal.quest] = true end
                    end
                end
            end
        end
    end
    return routeAccepts
end
DB.RouteAccepts = RouteAccepts

--- True when, by our data, you can't get quest `id` and the route won't
--- get you there: a quest you did locked it out, or it needs earlier quests
--- the route never picks up. The card doesn't ask you to do a chain you've
--- never heard of then (CurseForge, 2026-11-25); the step is passed over
--- quietly once the giver doesn't offer the quest (Goals.OutOfReach).
function DB.OutOfReach(id)
    if not id or OnQuest(id) or TurnedIn(id) then return false end
    local blocker = DB.Blocked(id)
    if not blocker then return false end
    local pre = DB.Prereqs(id)
    for _, q in ipairs(pre and pre.excl or {}) do
        if math.abs(q) == blocker then return true end
    end
    local route = RouteAccepts()
    if not route then return false end
    -- can the route get you each earlier quest it needs? One that's turned
    -- in or in your log counts; one the route picks up counts when its own
    -- earlier quests can be had too. "Needs one of" wants one such quest,
    -- "needs all" every one.
    local memo = {}
    local function canGet(q, depth)
        q = math.abs(q)
        if TurnedIn(q) or OnQuest(q) then return true end
        if memo[q] ~= nil then return memo[q] end
        if depth > 25 or not route[q] then memo[q] = false return false end
        memo[q] = true -- a loop in the data: don't hold it against the quest
        local ok = true
        local p = DB.Prereqs(q)
        if p then
            if p.any then
                ok = false
                for _, a in ipairs(p.any) do
                    if canGet(a, depth + 1) then ok = true break end
                end
            end
            for _, a in ipairs(p.all or {}) do
                if ok and not canGet(a, depth + 1) then ok = false end
            end
        end
        memo[q] = ok
        return ok
    end
    if pre.any then
        local ok = false
        for _, a in ipairs(pre.any) do
            if canGet(a, 1) then ok = true break end
        end
        if not ok then return true end
    end
    for _, a in ipairs(pre.all or {}) do
        if not canGet(a, 1) then return true end
    end
    return false
end

--- The quest id and name when a step needs a quest you don't have, else nil.
function DB.MissingQuest(step)
    for _, g in ipairs(step and step.goals or {}) do
        if (g[1] == "turnin" or g[1] == "complete") and not g.optional and g.quest
            and not OnQuest(g.quest) and not TurnedIn(g.quest) then
            return g.quest, DB.QuestName(g.quest)
        end
    end
end

--- What counts for a quest objective: a list of { kind = "NPC" | "Object",
--- id, name, item = item name when it drops or is looted }, the objective's
--- own kind ("kill", "item", "object", ...), or nil while no data is ready.
local sourceCache = {}
function DB.ObjectiveSources(questId, objIndex)
    local key = questId .. ":" .. objIndex
    if sourceCache[key] then return sourceCache[key].list, sourceCache[key].kind end
    local q = DB.Get("Quest", questId)
    if not q then return nil end
    local list, kind = {}, nil
    local function add(k, id, item)
        local obj = DB.Get(k, id)
        list[#list + 1] = { kind = k, id = id, name = obj and obj.name, item = item, obj = obj }
    end
    local function fromItem(itemId)
        local item = DB.Get("Item", itemId)
        local name = item and item.name
        for _, id in ipairs(item and item.npcDrops or {}) do add("NPC", id, name) end
        for _, id in ipairs(item and item.objectDrops or {}) do add("Object", id, name) end
    end
    local entry = q.objectiveList and q.objectiveList[objIndex]
    if entry then
        -- our own data: the objective by its number
        kind = entry.kind
        if entry.kind == "kill" or entry.kind == "talk" then add("NPC", entry.target)
        elseif entry.kind == "object" then add("Object", entry.target)
        elseif entry.kind == "item" then fromItem(entry.target) end
    else
        local o = type(q.objectives) == "table" and q.objectives or {}
        local i = 0
        for _, e in ipairs(o[1] or {}) do
            i = i + 1
            if i == objIndex then kind = "kill" add("NPC", e[1]) end
        end
        for _, e in ipairs(o[2] or {}) do
            i = i + 1
            if i == objIndex then kind = "object" add("Object", e[1]) end
        end
        for _, e in ipairs(o[3] or {}) do
            i = i + 1
            if i == objIndex then kind = "item" fromItem(e[1]) end
        end
    end
    sourceCache[key] = { list = list, kind = kind }
    return list, kind
end

--- What to do for an objective, in words: "Kill Gobbler for Gobbler's Head",
--- "Kill Bluegill Murloc", "Loot Gobbler's Head from ...", or nil.
function DB.ObjectiveAction(questId, objIndex)
    local list, kind = DB.ObjectiveSources(questId, objIndex)
    if not list or #list == 0 then return nil end
    local npcs, objects = {}, {}
    for _, s in ipairs(list) do
        -- the game's hidden "kill credit" NPCs ("Credit", "[DNT] Kill
        -- Credit: ...") are no name to show: Darnassus said "Kill Credit"
        -- for Eyes of the Sentinels (GitHub #189)
        if s.name and not (s.name:find("Credit", 1, true) or s.name:find("[DNT]", 1, true)) then
            if s.kind == "NPC" then npcs[#npcs + 1] = s.name else objects[#objects + 1] = s.name end
        end
    end
    local L = OXP.L
    local function names(t)
        if #t > 2 then return t[1] .. ", " .. t[2] .. " " .. L("and others") end
        return table.concat(t, " " .. L("or") .. " ")
    end
    local item = list[1].item
    if kind == "item" and item then
        if #npcs > 0 then return (L("Kill %s for %s")):format(names(npcs), item) end
        if #objects > 0 then return (L("Loot %s from %s")):format(item, names(objects)) end
    elseif kind == "kill" and #npcs > 0 then
        return (L("Kill %s")):format(names(npcs))
    elseif kind == "talk" and #npcs > 0 then
        return (L("Talk to %s")):format(names(npcs))
    elseif kind == "object" and #objects > 0 then
        return (L("Use %s")):format(names(objects))
    end
end

--- Spawn points (0-100 on `map`) of whatever counts for a quest objective
--- in a zone (`map` its map id, `area` its Questie area id): {} when none,
--- nil while no quest data is ready.
local spawnCache = {}
function DB.ObjectiveSpawns(questId, objIndex, map, area)
    local key = questId .. ":" .. objIndex .. ":" .. tostring(map) .. ":" .. tostring(area)
    if spawnCache[key] ~= nil then return spawnCache[key] end
    local list = DB.ObjectiveSources(questId, objIndex)
    if not list then return nil end
    local pts = {}
    for _, src in ipairs(list) do
        local obj = src.obj
        local spots = obj and type(obj.spawns) == "table" and obj.spawns[obj.spawnsByMap and map or area]
        for _, p in ipairs(spots or {}) do
            if p[1] and p[1] >= 0 then pts[#pts + 1] = { p[1], p[2], src = src } end
        end
    end
    spawnCache[key] = pts
    return pts
end

--- Every spawn of an objective's mobs/objects on every map:
--- { { map, x, y, src }, ... } (only our own data and Questie's keyed by area).
function DB.ObjectiveSpawnsAll(questId, objIndex)
    local list = DB.ObjectiveSources(questId, objIndex)
    if not list then return nil end
    local out = {}
    for _, src in ipairs(list) do
        local obj = src.obj
        for k, pts in pairs(obj and type(obj.spawns) == "table" and obj.spawns or {}) do
            local map = obj.spawnsByMap and k or DB.UiMap(k)
            if map and type(pts) == "table" then
                for _, p in ipairs(pts) do
                    if p[1] and p[1] >= 0 then out[#out + 1] = { map, p[1], p[2], src } end
                end
            end
        end
    end
    return out
end
