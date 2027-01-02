-- Goal kinds: what each line of a guide step means and when it is done.
--
-- A goal is { kind, field = value, ... } (see tools/convert_guides.py).
-- Goals.State(goal, marks) returns one of
--   "done"     finished
--   "todo"     still to do; the step waits for it
--   "skip"     doesn't apply to this player right now (an optional quest
--              they don't have); the step doesn't wait for it
--   "info"     a hint (text, waypoint, mob, target); never blocks a step
-- `marks` is the step's memory of one-off events (a flight path learned or
-- the hearthstone set while the step was shown), keyed by the goal table.
local _, OXP = ...

local Goals = {}
OXP.Goals = Goals

local Quests, World = OXP.Quests, OXP.World

local kinds = {}

--- Add or replace a goal kind. def.state(goal, marks) -> state;
--- def.fields lists the fields a goal of this kind must have.
function Goals.Define(kind, def)
    kinds[kind] = def
end

function Goals.IsKnown(kind)
    return kinds[kind] ~= nil
end

function Goals.Kind(goal)
    return goal[1]
end

function Goals.Fields(kind)
    return kinds[kind] and kinds[kind].fields or {}
end

function Goals.State(goal, marks)
    local def = kinds[goal[1]]
    if not def or not def.state then return "info" end
    -- a line you passed by hand (right-click it on the card, GitHub #201)
    if marks and marks.passed and marks.passed[goal] then return "skip" end
    return def.state(goal, marks or {})
end

--- Does this goal kind ever block a step?
function Goals.Blocks(kind)
    return kinds[kind] ~= nil and kinds[kind].state ~= nil
end

local function done(b) return b and "done" or "todo" end

-- A quest the guide marks optional ("-" in 1.x) only counts while the player
-- has it (or has turned it in).
local function haveQuest(q)
    return Quests.IsOnQuest(q) or Quests.IsTurnedIn(q)
end

-- A quest its giver didn't offer you, while our data says an earlier quest
-- you haven't done is missing (UI/Automation.lua notes it when you talk to
-- the giver): its lines don't hold the guide up. Only what the game shows
-- counts, never our data alone: the data is wrong for some quests (it has
-- Durotar's Cutting Teeth needing The New Horde).
-- A breadcrumb is gone too once you have (or have done) the quest it leads
-- to: Eagan Peltskinner after taking Wolves Across the Border straight from
-- Eagan (GitHub #165), Trollbane once Hints of a New Plague? is done (#167).
local function breadcrumbGone(q)
    local DB = OXP.QuestDB
    local to = DB and DB.BreadcrumbFor and DB.BreadcrumbFor(q)
    if not to or to == q then return false end
    if Quests.IsOnQuest(q) or Quests.IsTurnedIn(q) then return false end
    return Quests.IsOnQuest(to) or Quests.IsTurnedIn(to)
end

-- Settings > Guides > "Skip quests it thinks I can't or needn't take" off
-- (GitHub #225): nothing is passed over on a guess (a giver that didn't
-- offer it, a breadcrumb past, another quest taken instead). The step waits
-- until you take the quest or skip it yourself.
local function guessing()
    return not (OXP.settings and OXP.settings.autoSkip == false)
end
Goals.Guessing = guessing

local function outOfReach(q)
    if not guessing() then return false end
    local list = OXP.char and OXP.char.notOffered
    -- only while the earlier quest is still missing: once it's turned in the
    -- giver offers it (Skirmish at Echo Ridge, noted while Investigate Echo
    -- Ridge was still in the log, stayed hidden until you took it: GitHub #227)
    if list ~= nil and list[q] == true then
        local DB = OXP.QuestDB
        if not (DB and DB.Blocked) or DB.Blocked(q) then return true end
        list[q] = nil
    end
    return breadcrumbGone(q)
end
Goals.OutOfReach = outOfReach

-- A quest with others `instead` (one of two acolytes' quests, the same
-- quest from another city's trainer): once you have or did one of those,
-- this one is skipped (GitHub #200 #202).
-- With `doneWith`, once one of those is turned in: Distracting Jarven is
-- only a way to Bitter Rivals' barrel (GitHub #201).
local function tookOther(g)
    -- `untilLevel = n`: a quest only worth taking below level n (it's grey
    -- by then): from n on it's passed unless you already have it. Good
    -- Steel (level 7) on the way through Elwynn at 14 (GitHub #226).
    if g.untilLevel and (OXP.Player.level or 1) >= g.untilLevel and not haveQuest(g.quest) then return true end
    if not (g.instead or g.doneWith) or haveQuest(g.quest) then return false end
    if not guessing() then return false end
    for _, q in ipairs(g.instead or {}) do
        if haveQuest(q) then return true end
    end
    for _, q in ipairs(g.doneWith or {}) do
        if Quests.IsTurnedIn(q) then return true end
    end
    return false
end
Goals.TookOther = tookOther

Goals.Define("accept", {
    fields = { "quest" },
    state = function(g)
        if haveQuest(g.quest) then return "done" end
        -- a dungeon guide's pickup whose earlier part you haven't done (our
        -- data's chain: Test of Lore part 5 needs part 4) isn't offered yet
        if g.afterChain and guessing() then
            local DB = OXP.QuestDB
            if DB and DB.Blocked and DB.Blocked(g.quest) then return "skip" end
        end
        return (outOfReach(g.quest) or tookOther(g)) and "skip" or "todo"
    end,
})

Goals.Define("complete", {
    fields = { "quest", "obj" },
    state = function(g)
        if Quests.IsTurnedIn(g.quest) then return "done" end
        if not Quests.IsOnQuest(g.quest) then
            return (g.optional or outOfReach(g.quest) or tookOther(g)) and "skip" or "todo"
        end
        return done(Quests.IsObjectiveDone(g.quest, g.obj))
    end,
})

Goals.Define("turnin", {
    fields = { "quest" },
    state = function(g)
        if Quests.IsTurnedIn(g.quest) then return "done" end
        if not Quests.IsOnQuest(g.quest) and (g.optional or outOfReach(g.quest) or tookOther(g)) then return "skip" end
        return "todo"
    end,
})

Goals.Define("collect", {
    fields = { "item", "count" },
    state = function(g)
        return done(World.ItemCount(g.item) >= (g.count or 1))
    end,
})

Goals.Define("xp", {
    fields = { "level" },
    state = function(g)
        return done((OXP.Player.level or 1) >= g.level)
    end,
})

Goals.Define("zone", {
    fields = { "name" },
    state = function(g)
        return done(World.InZone(g.name))
    end,
})

Goals.Define("fp", {
    fields = { "name" },
    state = function(g, marks)
        return done(marks[g] or World.KnowsFlightPath(g.name))
    end,
})

--- The town a "home" goal sets the hearthstone to: its name, or the end of
--- "Set your Hearthstone to Astranaar".
function Goals.HearthTarget(g)
    return g.name or ((g.textEn or g.text) and (g.textEn or g.text):match("[Hh]earthstone to (.-)%.?$"))
end

Goals.Define("home", {
    fields = {},
    state = function(g, marks)
        local town = Goals.HearthTarget(g)
        if marks[g] or World.IsHearthAt(town) then return "done" end
        -- a mage who can teleport to this city doesn't need the Hearthstone
        -- there (GitHub #181)
        if OXP.Travel and OXP.Travel.TeleportsTo and OXP.Travel.TeleportsTo(town) then return "skip" end
        return "todo"
    end,
})

-- The whole quest ready to turn in (all objectives).
Goals.Define("finish", {
    fields = { "quest" },
    state = function(g)
        if Quests.IsTurnedIn(g.quest) then return "done" end
        if not Quests.IsOnQuest(g.quest) then return (g.optional or outOfReach(g.quest) or tookOther(g)) and "skip" or "todo" end
        return done(Quests.IsComplete(g.quest))
    end,
})

-- Being at a spot (within `radius` yards, default 15). Once reached, it
-- stays done for the step.
local function near(g, yards)
    local s = OXP.Places.Spot(g)
    if not s then return false end
    local px, py, inst = OXP.Places.Player()
    return px ~= nil and inst == s.instance and OXP.Places.Distance(px, py, s.wx, s.wy) <= yards
end

-- A "reach" is a checkpoint on the way. Besides standing within `radius`
-- yards of it (default 25), it counts as passed when you're in the sub-zone
-- it's named after ("Windshear Crag"), or, for one that leads into another
-- zone (the step before is in a different zone: `entry`, set when the guide
-- is loaded, Engine/Runner.lua), once you're out in that zone. Coming out of
-- a tunnel a few dozen yards from the spot no longer leaves the guide
-- waiting at the tunnel.
local function InSubZoneNamed(name)
    if not name or name == "" or not GetSubZoneText then return false end
    local key = OXP.Util.PlaceKey(name)
    if not key or key == "" then return false end
    local here = OXP.Util.PlaceKey(GetSubZoneText() or "")
    if here == "" then return false end
    -- "At Sen'jin Village", "Crossroads flight master": the place is in the name
    return here == key or here == key:gsub("^at ", "") or key:find("^" .. here:gsub("%p", "%%%0") .. " ") ~= nil
end

-- the text in your language first (the game names the subzone in it), then the English
local function InSubZone(g)
    return InSubZoneNamed(g.text and OXP.Text.Strip(g.text))
        or (g.textEn ~= nil and InSubZoneNamed(OXP.Text.Strip(g.textEn)))
end

local function OutInZone(g)
    if not (g.entry or g.past) then return false end
    local _, _, map = OXP.Places.PlayerZone()
    if map == nil then return false end
    if g.past and map == g.past then return true end -- already where it leads
    if IsIndoors and IsIndoors() then return false end -- still in the tunnel
    return g.entry and map == OXP.Places.MapID(g.zone) or false
end

--- A "fly to" goal whose flight path you don't have (once OpenXP knows
--- your flight paths: any flight master's map opened), not taken yet.
function Goals.FlightUnknown(g, marks)
    if not (g and g[1] == "fly" and g.name) or (marks and marks[g]) then return false end
    local known = OXP.char and OXP.char.flightPaths
    if not (known and next(known)) then return false end
    return not World.KnowsFlightPath(g.name)
end

Goals.Define("reach", {
    fields = { "zone", "x", "y" },
    position = true,
    state = function(g, marks)
        if marks[g] then return "done" end
        -- the way to a flight master for a flight you can't take yet: the
        -- arrow goes to where the flight lands instead (GitHub #171)
        if g.toFly and Goals.FlightUnknown(g.toFly, marks) then return "skip" end
        if near(g, g.radius or 25) or InSubZone(g) or OutInZone(g) then
            marks[g] = true
            return "done"
        end
        return "todo"
    end,
})

-- Training at your class trainer: done once you open a trainer's window at
-- your current level (while the step is shown, or before it at this level).
-- level = n: skipped below level n (a spell that opens at n, e.g. a mage's
-- Polymorph at 8). class = true: only a class trainer's window counts, not a
-- profession trainer's (for a line in a step that also visits one).
Goals.Define("train", {
    fields = {},
    state = function(g, marks)
        local lvl = OXP.Player.level or 1
        if g.level and lvl < g.level then return "skip" end
        local at
        if OXP.char then
            if g.class then at = OXP.char.classTrainedAt else at = OXP.char.trainedAt end
        end
        return done(marks[g] or (at ~= nil and at >= lvl))
    end,
})

-- A flight to a flight master: done as soon as you take off towards it
-- (or once you're near it: you got there another way). wx, wy, inst are
-- its world spot.
Goals.Define("fly", {
    fields = { "name" },
    position = true,
    state = function(g, marks)
        if marks[g] then return "done" end
        if g.name and World.FlyingTo(g.name) then
            marks[g] = true
            return "done"
        end
        if not g.wx then return "todo" end
        local px, py, inst = OXP.Places.Player()
        if px and inst == g.inst and OXP.Places.Distance(px, py, g.wx, g.wy) <= 250 then
            marks[g] = true
            return "done"
        end
        return "todo"
    end,
})

--- The mobs of a step you still need: { { name = n, goal = g }, ... } in
--- the guide's order. A "mob" line belongs to the objective line just
--- before it ("Kill Venture Co. Logger: 10" then "mob Venture Co. Logger"):
--- once that objective is done its mobs are dropped. A mob line with no
--- objective before it counts while any objective of the step is open.
function Goals.NeededMobs(step)
    local out, seen = {}, {}
    if not step then return out end
    local owner, anyOpen, spot, spotOf = nil, false, nil, {}
    for _, g in ipairs(step.goals or {}) do
        local k = g[1]
        if k == "complete" or k == "collect" or k == "finish" then
            if Goals.State(g, step.marks) == "todo" then anyOpen = true end
        end
    end
    for _, g in ipairs(step.goals or {}) do
        local k = g[1]
        if k == "goto" or k == "reach" then
            spot = g
        elseif k == "complete" or k == "collect" or k == "finish" then
            owner = g
            spotOf[g] = spot
        elseif k == "mob" and g.name and not seen[g.name] then
            local open
            if owner then
                -- only for a quest you have: killing for one you haven't
                -- picked up yet counts for nothing
                open = Goals.State(owner, step.marks) == "todo"
                    and (not owner.quest or Quests.IsOnQuest(owner.quest))
            else
                open = anyOpen
            end
            if open then
                seen[g.name] = true
                out[#out + 1] = { name = g.name, goal = owner, spot = owner and spotOf[owner] or spot }
            end
        end
    end
    return out
end

--- The people a step still needs you to talk to: { { name = n, goal = g,
--- spot = goto goal }, ... }. A "target" line belongs to the goal line
--- just before it ("Accept A Threat Within" then "target Deputy Willem"):
--- only while that goal is still to do. One before any goal counts while
--- the step has anything left to do.
function Goals.TalkTargets(step)
    local out, seen = {}, {}
    if not step then return out end
    local anyOpen = false
    for _, g in ipairs(step.goals or {}) do
        if Goals.Blocks(g[1]) and Goals.State(g, step.marks) == "todo" then anyOpen = true end
    end
    local owner, spot
    for _, g in ipairs(step.goals or {}) do
        local k = g[1]
        if k == "goto" or k == "reach" then
            spot = g
        elseif k == "target" then
            if g.name and not seen[g.name] then
                local open
                if owner then open = Goals.State(owner, step.marks) == "todo" else open = anyOpen end
                if open then
                    seen[g.name] = true
                    out[#out + 1] = { name = g.name, goal = owner, spot = spot }
                end
            end
        elseif Goals.Blocks(k) then
            owner = g
        end
    end
    return out
end

--- Does any goal of these kinds depend on where you stand (so the engine
--- has to look again as you move)?
function Goals.IsPositional(kind)
    return kinds[kind] ~= nil and kinds[kind].position == true
end

------------------------------------------------------------------------
-- Step conditions ("when"): a step whose conditions don't hold is passed
-- over. Each condition is { kind, field = value, neg = true to invert }.
------------------------------------------------------------------------

-- The skill (English name, the client's own name also matches) at rank n
-- or higher; without n, at rank 1 or higher: the character has it.
-- Engine/Progress.lua maps the name to the client's language and keeps the
-- rank last seen for a profession under a collapsed heading.
local function HasSkill(name, n)
    local P = OXP.Progress
    if P then return P.HasSkill(P.EnglishSkill(name) or name, n) end
    if not (GetNumSkillLines and GetSkillLineInfo) then return false end
    for i = 1, GetNumSkillLines() do
        local skill, _, _, rank = GetSkillLineInfo(i)
        if skill == name then return (tonumber(rank) or 0) >= (n or 1) end
    end
    return false
end
Goals.HasSkill = HasSkill

-- Group (elite) quests: the quests of every "group" condition in the loaded
-- guides, worked out once. With Settings > Guides > "Group quests" off
-- (GitHub #101) they're never shown, not even once you have one.
local groupQuests
function Goals.IsGroupQuest(id)
    if not groupQuests then
        groupQuests = {}
        for _, g in ipairs(OXP.Registry and OXP.Registry.All() or {}) do
            for _, step in ipairs(g.steps or {}) do
                for _, c in ipairs(step.when or {}) do
                    if c[1] == "group" and c.quest then groupQuests[c.quest] = true end
                end
            end
        end
    end
    return groupQuests[id] == true
end
function Goals.ResetGroupQuests() groupQuests = nil end

local function GroupOff() return OXP.settings and OXP.settings.groupQuests == false end

local CONDITIONS = {
    turnedin = function(c) return Quests.IsTurnedIn(c.quest) end,
    onquest = function(c)
        for _, q in ipairs(c.quests or { c.quest }) do
            if Quests.IsOnQuest(q) then return true end
        end
        return false
    end,
    complete = function(c) return Quests.IsComplete(c.quest) or Quests.IsTurnedIn(c.quest) end,
    money = function(c) return (GetMoney and GetMoney() or 0) >= (c.n or 0) end,
    skill = function(c) return HasSkill(c.name, c.n) end,
    -- standing with a faction (by id) at n or higher: 4 Neutral ... 8 Exalted
    rep = function(c)
        local s = OXP.Progress and OXP.Progress.Standing(c.faction)
        return s ~= nil and s >= (c.n or 4)
    end,
    zone = function(c) return World.InZone(c.name) end,
    -- a group (elite) quest: only when you're in a group, or already on it
    group = function(c)
        if GroupOff() then return false end
        return (IsInGroup and IsInGroup()) or Quests.IsOnQuest(c.quest) or Quests.IsTurnedIn(c.quest)
    end,
    level = function(c) return (OXP.Player.level or 1) >= (c.n or 0) end,
    has = function(c) return World.ItemCount(c.item) >= (c.n or 1) end,
    -- a spell the character has learned (IsPlayerSpell too: weapon skills)
    knows = function(c)
        return (IsSpellKnown and IsSpellKnown(c.spell)) or (IsPlayerSpell and IsPlayerSpell(c.spell)) or false
    end,
    -- the Hearthstone is set to this inn
    bound = function(c) return (GetBindLocation and GetBindLocation()) == c.name end,
    -- a flight path OpenXP has seen you learn (taxi map or "New flight path")
    flightpath = function(c) return World.KnowsFlightPath(c.name) end,
    -- a quest the character can take now: not taken or done, level reached,
    -- and none of the quests that close it (closedBy) taken or done
    -- a step taken out of a guide, kept in place so saved step numbers
    -- don't move (2.0.13: quests Forever doesn't offer): never holds
    removed = function() return false end,
    available = function(c)
        if Quests.IsOnQuest(c.quest) or Quests.IsTurnedIn(c.quest) then return false end
        if c.n and (OXP.Player.level or 1) < c.n then return false end
        for _, q in ipairs(c.closedBy or {}) do
            if Quests.IsOnQuest(q) or Quests.IsTurnedIn(q) then return false end
        end
        return true
    end,
}
Goals.CONDITIONS = CONDITIONS

--- True when every condition of a step's `when` list holds (or it has none).
function Goals.WhenHolds(when)
    if not when then return true end
    for _, c in ipairs(when) do
        -- group quests off: a step only for while you're on one is skipped too
        if c[1] == "onquest" and not c.neg and GroupOff() then
            local all = true
            for _, q in ipairs(c.quests or { c.quest }) do
                if not Goals.IsGroupQuest(q) then all = false break end
            end
            if all then return false end
        end
        local test = CONDITIONS[c[1]]
        local ok = test and test(c) or false
        if c.neg then ok = not ok end
        if not ok then return false end
    end
    return true
end

------------------------------------------------------------------------
-- Raids, attunements, professions, gearing and gold farming
-- (Engine/Progress.lua reads the game for these)
------------------------------------------------------------------------

-- A boss dead in the current lockout. encounter: its DungeonEncounter id
-- (ENCOUNTER_END's first value); npc: its NPC id, for bosses the client has
-- no encounter id for. A guide's goal has at least one (Registry checks).
Goals.Define("boss", {
    fields = { "name" },
    state = function(g, marks)
        return done(marks[g] or OXP.Progress.BossDead(g))
    end,
})

-- A profession (or weapon) skill at `level` or higher. Crafting uses up
-- the materials of the step before, so this never looks at the bags.
Goals.Define("skill", {
    fields = { "skill", "level" },
    state = function(g)
        local rank = OXP.Progress.SkillRank(g.skill)
        return done(rank ~= nil and rank >= g.level)
    end,
})

-- A spell or recipe known. A profession rank ("Learn Journeyman Tailoring",
-- `cap = 150, skill = "Tailoring"`) is also done once the skill's maximum
-- is at least `cap`: the client may not report a rank's spell as known.
Goals.Define("learn", {
    fields = { "spell", "name" },
    state = function(g, marks)
        if marks[g] or OXP.Progress.KnowsSpell(g.spell, g.nameEn or g.name) then return "done" end
        if g.cap and g.skill then
            local max = OXP.Progress.SkillMax(g.skill)
            if max and max >= g.cap then return "done" end
        end
        return "todo"
    end,
})

-- Standing with a faction (id): 4 Neutral, 5 Friendly, 6 Honored,
-- 7 Revered, 8 Exalted.
Goals.Define("rep", {
    fields = { "faction", "standing" },
    state = function(g)
        local s = OXP.Progress.Standing(g.faction)
        return done(s ~= nil and s >= g.standing)
    end,
})

-- One gear slot: items is a list of item ids, best first; done once the
-- character owns any of them (worn, in the bags or in the bank).
Goals.GEAR_SLOTS = { HEAD = true, NECK = true, SHOULDER = true, BACK = true, CHEST = true, WRIST = true,
    HANDS = true, WAIST = true, LEGS = true, FEET = true, FINGER = true, TRINKET = true, MAINHAND = true,
    OFFHAND = true, TWOHAND = true, RANGED = true, RELIC = true }
Goals.Define("gear", {
    fields = { "slot", "items" },
    state = function(g)
        return done(OXP.Progress.OwnedOf(g.items) ~= nil)
    end,
})

-- Something the game can't tell: done once the player ticks the line on
-- the card (marks[goal] = true; kept per character, Engine.Confirm).
Goals.Define("confirm", {
    fields = { "text" },
    state = function(g, marks)
        return done(marks[g])
    end,
})

-- Hints: shown, never block (no state function).
Goals.Define("text", { fields = { "text" } })
Goals.Define("goto", { fields = { "zone", "x", "y" } })
Goals.Define("area", { fields = { "zone", "points" } })
Goals.Define("target", { fields = { "name" } })
Goals.Define("mob", { fields = { "name" } })
Goals.Define("item", { fields = { "item" } }) -- an item to use or keep (shown with its name)

OXP.On("TRAINER_SHOW", function()
    local profession = IsTradeskillTrainer and IsTradeskillTrainer() and true or false
    if OXP.char then
        OXP.char.trainedAt = OXP.Player.level or 1
        if not profession then OXP.char.classTrainedAt = OXP.char.trainedAt end
    end
    OXP.Send("TRAINED", profession)
end)
