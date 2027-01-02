-- What the raid, attunement, profession, gearing and gold guides look at:
-- bosses killed this lockout, profession and weapon skill ranks, recipes
-- and spells known, reputation, and items owned (worn, in bags or in the
-- bank). Engine/Goals.lua's boss, skill, learn, rep and gear goals and the
-- skill and rep step conditions ask here.
--
-- Every game function is looked up when it's called and may be missing on
-- a client (WoW Forever's API isn't documented): a missing one reads as
-- "not known yet", never as an error. /oxp apicheck lists which are there.
--
-- Sends PROGRESS_CHANGED when anything here changes, so the guide looks
-- again.
local _, OXP = ...

local Progress = {}
OXP.Progress = Progress

local function Char() return OXP.char end
local function Now() return (time and time()) or 0 end
local function Changed() OXP.Soon("PROGRESS_CHANGED", function() OXP.Send("PROGRESS_CHANGED") end) end

------------------------------------------------------------------------
-- Skills
------------------------------------------------------------------------

-- The client lists skills in its own language. A guide names them in
-- English; the game gives the local name of each skill's spell
-- (GetSpellInfo), which is the skill's name for every profession and weapon
-- skill but Herbalism, whose spell is "Herb Gathering": that one is named
-- here for each client language.
local SKILL_SPELLS = {
    Alchemy = 2259, Blacksmithing = 2018, Enchanting = 7411, Engineering = 4036, Herbalism = 2366,
    Leatherworking = 2108, Mining = 2575, Skinning = 8613, Tailoring = 3908,
    Cooking = 2550, ["First Aid"] = 3273, Fishing = 7620,
    Axes = 196, ["Two-Handed Axes"] = 197, Maces = 198, ["Two-Handed Maces"] = 199, Polearms = 200,
    Swords = 201, ["Two-Handed Swords"] = 202, Staves = 227, Bows = 264, Guns = 266, Daggers = 1180,
    Thrown = 2567, Crossbows = 5011, Wands = 5009, ["Fist Weapons"] = 15590,
}
Progress.SKILL_SPELLS = SKILL_SPELLS
local SKILL_NAMES = {
    Herbalism = { deDE = "Kräuterkunde", frFR = "Herboristerie", esES = "Herboristería", esMX = "Herboristería",
                  ptBR = "Herborismo", itIT = "Erbalismo", ruRU = "Травничество", koKR = "약초채집",
                  zhCN = "草药学", zhTW = "草藥學" },
}
Progress.SKILL_NAMES = SKILL_NAMES

local function SpellName(id)
    if not id then return nil end
    local info = C_Spell and C_Spell.GetSpellInfo
    if info then
        local ok, t = pcall(info, id)
        if ok and type(t) == "table" and t.name then return t.name end
    end
    if GetSpellInfo then
        local ok, name = pcall(GetSpellInfo, id)
        if ok and type(name) == "string" then return name end
    end
    return nil
end
Progress.SpellName = SpellName

--- Every name the client may give a skill: { [name] = true }.
function Progress.SkillNames(english)
    local out = { [english] = true }
    local spell = SpellName(SKILL_SPELLS[english])
    if spell then out[spell] = true end
    local loc = GetLocale and GetLocale() or "enUS"
    local own = SKILL_NAMES[english] and SKILL_NAMES[english][loc]
    if own then out[own] = true end
    return out
end

--- The English name of a skill the client names `name`, or nil.
function Progress.EnglishSkill(name)
    if not name then return nil end
    if SKILL_SPELLS[name] then return name end
    for english in pairs(SKILL_SPELLS) do
        if Progress.SkillNames(english)[name] then return english end
    end
    return nil
end

local function Remember(english, rank, max)
    local c = Char()
    if not (c and english) then return end
    c.skills = c.skills or {}
    c.skillMax = c.skillMax or {}
    if c.skills[english] ~= rank or (max ~= false and c.skillMax[english] ~= max) then
        c.skills[english] = rank
        if max ~= false then c.skillMax[english] = max end
        Changed()
    end
end

--- The rank and maximum of a skill (English name): rank, max, or nil when
--- the character doesn't have it or it can't be seen. A profession under a
--- collapsed heading in the skill window isn't listed: then what was last
--- seen counts (the rank also from "Your skill in X has increased to N"),
--- never 0. The maximum (GetSkillLineInfo's 7th value: 75 Apprentice, 150
--- Journeyman, 225 Expert, 300 Artisan) is nil when the game gives none.
function Progress.SkillInfo(english)
    if not english then return nil end
    local c = Char()
    local remembered = c and c.skills and c.skills[english]
    local rememberedMax = c and c.skillMax and c.skillMax[english]
    if not (GetNumSkillLines and GetSkillLineInfo) then return remembered, rememberedMax end
    local n = GetNumSkillLines() or 0
    if n == 0 then return remembered, rememberedMax end -- the list isn't there yet (just logged in)
    local names = Progress.SkillNames(english)
    local collapsed = false
    for i = 1, n do
        local name, header, expanded, rank, _, _, max = GetSkillLineInfo(i)
        if header then
            if not expanded then collapsed = true end
        elseif name and names[name] then
            rank = tonumber(rank) or 0
            max = tonumber(max)
            if max and max <= 0 then max = nil end
            Remember(english, rank, max)
            return rank, max
        end
    end
    if collapsed then return remembered, rememberedMax end
    -- every heading open and it isn't listed: the character hasn't got it
    -- (or unlearned it)
    if remembered ~= nil or rememberedMax ~= nil then Remember(english, nil, nil) end
    return nil
end

--- The rank of a skill (English name), or nil (see SkillInfo).
function Progress.SkillRank(english)
    return (Progress.SkillInfo(english))
end

--- The skill's maximum rank (English name), or nil (see SkillInfo).
function Progress.SkillMax(english)
    return select(2, Progress.SkillInfo(english))
end

--- Has the character got this skill at rank `n` or higher (1 without n)?
function Progress.HasSkill(english, n)
    local rank = Progress.SkillRank(english)
    return rank ~= nil and rank >= (n or 1)
end

-- "Your skill in %s has increased to %d." in the client's language
local function SkillUpPattern()
    local f = SKILL_RANK_UP or "Your skill in %s has increased to %d."
    -- mark the placeholders ("%s", "%d", or numbered "%1$s"), escape the rest
    f = f:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    f = f:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
    f = f:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
    return "^" .. f
end

function Progress.OnSkillMessage(msg)
    if type(msg) ~= "string" then return end
    local name, rank = msg:match(SkillUpPattern())
    if not name then return end
    local english = Progress.EnglishSkill(name)
    if english then Remember(english, tonumber(rank), false) end
    Changed()
end

OXP.On("CHAT_MSG_SKILL", function(_, msg) Progress.OnSkillMessage(msg) end)
OXP.On("SKILL_LINES_CHANGED", function()
    -- read every skill a guide asks about, so a later collapse finds it remembered
    for english in pairs(Progress.watchSkills or {}) do Progress.SkillRank(english) end
    Changed()
end)

------------------------------------------------------------------------
-- Spells and recipes
------------------------------------------------------------------------

local function NoteRecipe(id, name)
    local c = Char()
    if not c then return end
    c.recipes = c.recipes or {}
    c.recipeNames = c.recipeNames or {}
    local changed = false
    if id and not c.recipes[id] then c.recipes[id] = true changed = true end
    if name and name ~= "" and not c.recipeNames[name] then c.recipeNames[name] = true changed = true end
    if changed then Changed() end
end
Progress.NoteRecipe = NoteRecipe

local function LinkSpell(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
end

--- Does the character know this spell or recipe? `name` (English, from the
--- guide) also matches a profession the character has (Tailoring's spell)
--- and recipes seen in a profession window by name.
function Progress.KnowsSpell(id, name)
    if id then
        if IsSpellKnown then
            local ok, known = pcall(IsSpellKnown, id)
            if ok and known then return true end
        end
        if IsPlayerSpell then
            local ok, known = pcall(IsPlayerSpell, id)
            if ok and known then return true end
        end
    end
    local c = Char()
    if id and c and c.recipes and c.recipes[id] then return true end
    -- learning a profession: its skill shows up
    local english = name and SKILL_SPELLS[name] and name
    if not english and id then
        for en, spell in pairs(SKILL_SPELLS) do if spell == id then english = en end end
    end
    if english and Progress.HasSkill(english, 1) then return true end
    -- a recipe seen in a profession window (names only on some clients)
    if c and c.recipeNames then
        local here = SpellName(id)
        if (here and c.recipeNames[here]) or (name and c.recipeNames[name]) then return true end
    end
    return false
end

-- Read the recipes in the open profession window (TradeSkill: most
-- professions; Craft: Enchanting and hunter pet training on old clients).
function Progress.ScanTradeSkill()
    if GetNumTradeSkills and GetTradeSkillInfo then
        for i = 1, GetNumTradeSkills() or 0 do
            local name, kind = GetTradeSkillInfo(i)
            if name and kind ~= "header" then
                local link = GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)
                NoteRecipe(LinkSpell(link), name)
            end
        end
    end
end

function Progress.ScanCraft()
    if GetNumCrafts and GetCraftInfo then
        for i = 1, GetNumCrafts() or 0 do
            local name, _, kind = GetCraftInfo(i)
            if name and kind ~= "header" then
                local link = (GetCraftRecipeLink and GetCraftRecipeLink(i)) or (GetCraftItemLink and GetCraftItemLink(i))
                NoteRecipe(LinkSpell(link), name)
            end
        end
    end
end

OXP.On("TRADE_SKILL_SHOW", function() Progress.ScanTradeSkill() end)
OXP.On("TRADE_SKILL_UPDATE", function() Progress.ScanTradeSkill() end)
OXP.On("CRAFT_SHOW", function() Progress.ScanCraft() end)
OXP.On("CRAFT_UPDATE", function() Progress.ScanCraft() end)
OXP.On("NEW_RECIPE_LEARNED", function(_, id) NoteRecipe(tonumber(id)) end)
OXP.On("LEARNED_SPELL_IN_TAB", function(_, id) NoteRecipe(tonumber(id)) end)
OXP.On("SPELLS_CHANGED", Changed)

------------------------------------------------------------------------
-- Reputation
------------------------------------------------------------------------

--- The standing with a faction (4 Neutral ... 8 Exalted), by id, so a
--- collapsed heading in the reputation window doesn't matter. The standing
--- last seen when the client doesn't say; nil when never seen.
function Progress.Standing(faction)
    if not faction then return nil end
    local standing
    if GetFactionInfoByID then
        local ok, _, _, s = pcall(GetFactionInfoByID, faction)
        if ok then standing = tonumber(s) end
    end
    if not standing and C_Reputation and C_Reputation.GetFactionDataByID then
        local ok, t = pcall(C_Reputation.GetFactionDataByID, faction)
        if ok and type(t) == "table" then standing = tonumber(t.reaction) end
    end
    local c = Char()
    if standing and standing > 0 then
        if c then
            c.rep = c.rep or {}
            c.rep[faction] = standing
        end
        return standing
    end
    return c and c.rep and c.rep[faction] or nil
end

OXP.On("UPDATE_FACTION", Changed)

------------------------------------------------------------------------
-- Items owned (gear goals): worn, in bags or in the bank
------------------------------------------------------------------------

local function Count(id, bank)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not f then return 0 end
    local ok, n = pcall(f, id, bank)
    return ok and tonumber(n) or 0
end

--- Does the character own this item: worn, in the bags or in the bank
--- (the bank as the game last saw it, or as OpenXP saw it at the last visit)?
function Progress.Owns(id)
    if not id then return false end
    if Count(id, true) > 0 then return true end
    if IsEquippedItem then
        local ok, worn = pcall(IsEquippedItem, id)
        if ok and worn then return true end
    end
    local c = Char()
    return (c and c.bankItems and (c.bankItems[id] or 0) > 0) or false
end

--- The first item of the list the character owns, and its place in it.
function Progress.OwnedOf(items)
    for i, id in ipairs(items or {}) do
        if Progress.Owns(id) then return id, i end
    end
    return nil
end

-- At the bank: what's in it, for when you're away from it
local bankOpen = false
function Progress.ScanBank()
    local c = Char()
    if not (c and bankOpen) then return end
    local C = C_Container
    local slots = (C and C.GetContainerNumSlots) or GetContainerNumSlots
    local idAt = (C and C.GetContainerItemID) or GetContainerItemID
    if not (slots and idAt) then return end
    local out = {}
    local bags = { -1 }
    local first = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) + 1
    for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do bags[#bags + 1] = b end
    for _, bag in ipairs(bags) do
        local ok, n = pcall(slots, bag)
        for slot = 1, (ok and n) or 0 do
            local okId, id = pcall(idAt, bag, slot)
            if okId and id then out[id] = (out[id] or 0) + 1 end
        end
    end
    c.bankItems = out
    Changed()
end
OXP.On("BANKFRAME_OPENED", function() bankOpen = true Progress.ScanBank() end)
OXP.On("BANKFRAME_CLOSED", function() Progress.ScanBank() bankOpen = false end)
OXP.On("PLAYERBANKSLOTS_CHANGED", function() Progress.ScanBank() end)
OXP.On("PLAYER_EQUIPMENT_CHANGED", Changed)

------------------------------------------------------------------------
-- Bosses
------------------------------------------------------------------------

-- How long a kill counts when the game doesn't say when its lockout ends
-- (the shortest raid lockout, 3 days: a boss shown alive too early can be
-- passed by hand; one shown dead after its reset couldn't be done at all).
Progress.DEFAULT_LOCKOUT = 3 * 24 * 3600

local sessionKills = {} -- { { tbl = name, key = k, instance = id } } kills made this session, for their lockout end

local function CurrentInstance()
    if not GetInstanceInfo then return nil end
    local ok, name, kind, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if not ok or (kind ~= "raid" and kind ~= "party") then return nil end
    return id, name
end

-- When the saved lockout for this instance ends (time()), or nil
local function LockoutEnd(instanceID, instanceName)
    if not (GetNumSavedInstances and GetSavedInstanceInfo) then return nil end
    for i = 1, GetNumSavedInstances() or 0 do
        local ok, name, _, reset, _, locked, _, _, _, _, _, _, _, _, id = pcall(GetSavedInstanceInfo, i)
        if ok and (reset or 0) > 0 and locked ~= false
            and ((id and instanceID and id == instanceID) or (name and instanceName and name == instanceName)) then
            return Now() + reset
        end
    end
    return nil
end

local function Record(tbl, key)
    local c = Char()
    if not (c and key) then return end
    c[tbl] = c[tbl] or {}
    local inst, name = CurrentInstance()
    c[tbl][key] = LockoutEnd(inst, name) or (Now() + Progress.DEFAULT_LOCKOUT)
    sessionKills[#sessionKills + 1] = { tbl = tbl, key = key, instance = inst, name = name }
    if RequestRaidInfo then pcall(RequestRaidInfo) end
    Changed()
    OXP.Send("BOSS_KILLED", tbl, key)
end

--- An encounter ended (ENCOUNTER_END): only a kill counts, never a wipe.
function Progress.EncounterEnd(encounter, success)
    encounter = tonumber(encounter)
    if encounter and (success == 1 or success == true) then Record("bossKills", encounter) end
end

--- An NPC died (the combat log's UNIT_DIED): counts when a boss goal waits for it.
function Progress.NpcDied(npc)
    npc = tonumber(npc)
    if npc and Progress.watchNpcs and Progress.watchNpcs[npc] then Record("bossNpcKills", npc) end
end

--- "Creature-0-1-2-3-<npc id>-<spawn>" -> npc id
function Progress.NpcOfGUID(guid)
    if type(guid) ~= "string" then return nil end
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)")
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

-- Forget kills whose lockout has ended.
function Progress.Prune()
    local c = Char()
    if not c then return end
    local t = Now()
    for _, tbl in ipairs({ "bossKills", "bossNpcKills", "bossNameKills" }) do
        for k, v in pairs(c[tbl] or {}) do
            if type(v) == "number" and v <= t then c[tbl][k] = nil end
        end
    end
end

-- The game's saved lockouts: every boss it says is dead, by name (what the
-- old API gives), with when its lockout ends. Kills made this session get
-- the real lockout end once the game knows it.
function Progress.ReadLockouts()
    local c = Char()
    if not (c and GetNumSavedInstances and GetSavedInstanceInfo) then return end
    c.bossNameKills = c.bossNameKills or {}
    for i = 1, GetNumSavedInstances() or 0 do
        local ok, name, _, reset, _, locked, _, _, _, _, _, numEncounters, _, _, id = pcall(GetSavedInstanceInfo, i)
        if ok and (reset or 0) > 0 and locked ~= false then
            local ends = Now() + reset
            if GetSavedInstanceEncounterInfo then
                for e = 1, tonumber(numEncounters) or 0 do
                    local okE, boss, _, killed = pcall(GetSavedInstanceEncounterInfo, i, e)
                    if okE and boss and killed then c.bossNameKills[boss] = ends end
                end
            end
            for _, k in ipairs(sessionKills) do
                if (k.instance and id and k.instance == id) or (k.name and k.name == name) then
                    if c[k.tbl] and c[k.tbl][k.key] then c[k.tbl][k.key] = ends end
                end
            end
        end
    end
    Progress.Prune()
    Changed()
end

--- Is this boss dead in the current lockout? g: a boss goal (encounter,
--- npc, name; instanceMap from its guide's `instance`).
function Progress.BossDead(g)
    local c = Char()
    local t = Now()
    local function live(v) return v == true or (type(v) == "number" and v > t) end
    if c then
        if g.encounter and live(c.bossKills and c.bossKills[g.encounter]) then return true end
        if g.npc and live(c.bossNpcKills and c.bossNpcKills[g.npc]) then return true end
        if c.bossNameKills then
            local name = g.nameEn or g.name
            if (name and live(c.bossNameKills[name])) or (g.name and live(c.bossNameKills[g.name])) then return true end
        end
    end
    if g.encounter and g.instanceMap and C_RaidLocks and C_RaidLocks.IsEncounterComplete then
        local ok, done = pcall(C_RaidLocks.IsEncounterComplete, g.instanceMap, g.encounter)
        if ok and done then return true end
    end
    return false
end

OXP.On("ENCOUNTER_END", function(_, encounter, _, _, _, success) Progress.EncounterEnd(encounter, success) end)
OXP.On("UPDATE_INSTANCE_INFO", function() Progress.ReadLockouts() end)
OXP.On("PLAYER_ENTERING_WORLD", function()
    Progress.Prune()
    if RequestRaidInfo then pcall(RequestRaidInfo) end
end)
OXP.On("GROUP_ROSTER_UPDATE", function()
    if RequestRaidInfo and CurrentInstance() then pcall(RequestRaidInfo) end
end)

-- The combat log is only listened to while the loaded guide has a boss
-- known only by its NPC id (Engine/Runner.lua calls Watch on loading).
local deaths = CreateFrame("Frame")
deaths:SetScript("OnEvent", function()
    if not CombatLogGetCurrentEventInfo then return end
    local _, sub, _, _, _, _, _, guid = CombatLogGetCurrentEventInfo()
    if sub == "UNIT_DIED" or sub == "PARTY_KILL" then Progress.NpcDied(Progress.NpcOfGUID(guid)) end
end)

--- What the loaded guide asks about: npcs (boss goals with an npc id) and
--- skills (English names), so only those are watched.
function Progress.Watch(npcs, skills)
    Progress.watchNpcs = npcs and next(npcs) and npcs or nil
    Progress.watchSkills = skills
    if Progress.watchNpcs then
        pcall(deaths.RegisterEvent, deaths, "COMBAT_LOG_EVENT_UNFILTERED")
    else
        pcall(deaths.UnregisterEvent, deaths, "COMBAT_LOG_EVENT_UNFILTERED")
    end
end

OXP.OnReady(function() Progress.Prune() end)

------------------------------------------------------------------------
-- /oxp apicheck: which of the game functions these guides use the client has
------------------------------------------------------------------------

Progress.API = {
    "GetNumSkillLines", "GetSkillLineInfo", "GetSpellInfo", "C_Spell.GetSpellInfo", "IsSpellKnown", "IsPlayerSpell",
    "GetNumTradeSkills", "GetTradeSkillInfo", "GetTradeSkillRecipeLink", "GetNumCrafts", "GetCraftInfo",
    "GetCraftRecipeLink", "GetCraftItemLink", "GetFactionInfoByID", "C_Reputation.GetFactionDataByID",
    "C_Item.GetItemCount", "GetItemCount", "IsEquippedItem", "C_Container.GetContainerItemID",
    "GetInstanceInfo", "GetNumSavedInstances", "GetSavedInstanceInfo", "GetSavedInstanceEncounterInfo",
    "RequestRaidInfo", "C_RaidLocks.IsEncounterComplete", "CombatLogGetCurrentEventInfo",
}
Progress.EVENTS = {
    "ENCOUNTER_END", "UPDATE_INSTANCE_INFO", "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL", "NEW_RECIPE_LEARNED",
    "LEARNED_SPELL_IN_TAB", "TRADE_SKILL_SHOW", "CRAFT_SHOW", "UPDATE_FACTION", "BANKFRAME_OPENED",
    "COMBAT_LOG_EVENT_UNFILTERED",
}

function Progress.APICheck()
    local have, missing = {}, {}
    for _, path in ipairs(Progress.API) do
        local v = _G
        for part in path:gmatch("[^%.]+") do v = type(v) == "table" and v[part] or nil end
        if type(v) == "function" then have[#have + 1] = path else missing[#missing + 1] = path end
    end
    local probe = CreateFrame("Frame")
    local noEvents = {}
    for _, e in ipairs(Progress.EVENTS) do
        if not pcall(probe.RegisterEvent, probe, e) then noEvents[#noEvents + 1] = e end
    end
    pcall(probe.UnregisterAllEvents, probe)
    return have, missing, noEvents
end

OXP.AddCommand("apicheck", "list the game functions the raid, profession and gear guides need that this client lacks", function()
    local have, missing, noEvents = Progress.APICheck()
    OXP.Print(("%d of %d functions found."):format(#have, #have + #missing))
    OXP.Print("Missing functions: " .. (#missing > 0 and table.concat(missing, ", ") or "none"))
    OXP.Print("Missing events: " .. (#noEvents > 0 and table.concat(noEvents, ", ") or "none"))
end)
