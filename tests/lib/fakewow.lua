-- A headless stand-in for the WoW client, enough to run OpenXP 2.0's engine
-- outside the game: frames and events, timers, the player, a quest log,
-- zones, flight masters, the hearthstone and bags.
--
--   local FakeWoW = dofile(ROOT .. "/tests/lib/fakewow.lua")
--   local game = FakeWoW.New(ROOT, { faction = "Alliance", race = "Human", class = "WARRIOR", level = 21 })
--   game:LoadAddon()          -- loads OpenXP/OpenXP.toc, files in order
--   game:Login()              -- ADDON_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD
--   game:Accept(123, 2) ; game:FinishObjective(123, 1) ; game:TurnIn(123)
--   local OXP = game.ns
--
-- Each New() replaces the WoW globals, so make one game per test case.
-- Saved variables survive a "reload" when passed in: FakeWoW.New(ROOT, opts, game:SavedVariables()).
local FakeWoW = {}

local Game = {}
Game.__index = Game

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

function FakeWoW.New(root, opts, saved)
    opts = opts or {}
    local game = setmetatable({
        root = root,
        ns = {},
        player = {
            name = opts.name or "Tester",
            faction = opts.faction or "Alliance",
            race = opts.race or "Human",
            class = opts.class or "WARRIOR",
            level = opts.level or 1,
        },
        log = {},          -- ordered quest log: { id=, title=, objectives = { {done=, text=} } }
        completed = {},    -- [questID] = true
        zone = opts.zone or "Elwynn Forest",
        subzone = opts.subzone or "",
        bind = opts.bind or "Goldshire",
        items = {},
        taxi = {},         -- nodes shown on the open taxi map: { {name=, type=} }
        frames = {},
        timers = {},
        delayed = {},
        tickers = {},
        now = 0,
        errors = {},
        -- where the player stands: a fake world (see FakeHBD below)
        pos = { map = opts.map or 1429, x = opts.x or 50, y = opts.y or 50 },
        noObjectiveAPI = opts.noObjectiveAPI,
        locale = opts.locale,  -- GetLocale(); nil: enUS
        collapsed = {},    -- [questID] = true: hidden under a collapsed header
        unloaded = {},     -- [questID] = true: in the log, details not loaded by the client yet
        specialItems = {}, -- [questID] = itemID: the quest log's usable quest item (GetQuestLogSpecialItemInfo)
        -- console variables (GetCVar/SetCVar); unknown ones read "0" and
        -- false makes one missing (nil), like a client that hasn't got it.
        -- questPOI: Blizzard's quest markers on the map, on by default.
        cvars = { questPOI = (not opts.noQuestPOI) and "1" },
        shift = false, ctrl = false, -- modifier keys held (IsShiftKeyDown, IsControlKeyDown)
        mapInfo = {},      -- [uiMapID] = { mapType = Enum.UIMapType } for C_Map.GetMapInfo
        bank = {}, worn = {}, skillLines = {}, spells = {}, spellNames = {}, factions = {}, saved = {},
    }, Game)
    game:InstallGlobals()
    saved = saved or {}
    OpenXPDB = saved.OpenXPDB
    OpenXPCharDB = saved.OpenXPCharDB
    return game
end

------------------------------------------------------------------------
-- Globals
------------------------------------------------------------------------

function Game:InstallGlobals()
    local game = self
    unpack = unpack or table.unpack
    tinsert, tremove = table.insert, table.remove
    LibStub = nil -- a fresh LibStub per game, so the fake libraries can register again
    wipe = function(t) for k in pairs(t) do t[k] = nil end return t end

    geterrorhandler = function()
        return function(err)
            game.errors[#game.errors + 1] = tostring(err)
        end
    end

    -- Every frame, texture and font string is a widget that remembers what
    -- it was told (text, size, shown, scripts) and answers the rest with a
    -- do-nothing function, so UI code runs without drawing anything.
    local widgetMT
    local function Widget(kind, name)
        local w = setmetatable({ kind = kind, events = {}, scripts = {}, shown = kind ~= "Frame" and kind ~= "Button",
                                 w = 100, h = 20, points = {} }, widgetMT)
        if name then _G[name] = w end
        return w
    end
    game.Widget = Widget
    local methods = {
        RegisterEvent = function(self, e) self.events[e] = true end,
        UnregisterEvent = function(self, e) self.events[e] = nil end,
        UnregisterAllEvents = function(self) self.events = {} end,
        SetScript = function(self, name, fn) self.scripts[name] = fn end,
        GetScript = function(self, name) return self.scripts[name] end,
        HookScript = function(self, name, fn)
            local old = self.scripts[name]
            self.scripts[name] = function(...) if old then old(...) end return fn(...) end
        end,
        -- like the game: OnShow / OnHide run when a frame's own shown state
        -- changes (a parent's isn't followed here)
        Show = function(self)
            if self.shown then return end
            self.shown = true
            if self.scripts.OnShow then self.scripts.OnShow(self) end
        end,
        Hide = function(self)
            if not self.shown then return end
            self.shown = false
            if self.scripts.OnHide then self.scripts.OnHide(self) end
        end,
        SetShown = function(self, v)
            if v then self:Show() else self:Hide() end
        end,
        IsShown = function(self) return self.shown end,
        IsVisible = function(self) return self.shown end,
        SetText = function(self, t)
            -- like the game: a font string with no font can't take text
            if self.kind == "FontString" and not self.fontSet and t and t ~= "" then
                error("FontString:SetText(): Font not set", 2)
            end
            self.text = t
        end,
        SetFontObject = function(self) self.fontSet = true end,
        GetText = function(self) return self.text end,
        SetFormattedText = function(self, f, ...) self.text = f:format(...) end,
        -- like the game: a frame whose size changes gets OnSizeChanged
        SetSize = function(self, w, h)
            local changed = w ~= self.w or h ~= self.h
            self.w, self.h, self.wSet = w, h, true
            if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, h) end
        end,
        SetWidth = function(self, w)
            local changed = w ~= self.w
            self.w, self.wSet = w, true
            if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, w, self.h) end
        end,
        SetHeight = function(self, h)
            local changed = h ~= self.h
            self.h = h
            if changed and self.scripts.OnSizeChanged then self.scripts.OnSizeChanged(self, self.w, h) end
        end,
        SetClipsChildren = function(self, v) self.clips = v and true or false end,
        DoesClipChildren = function(self) return self.clips or false end,
        GetWidth = function(self) return self.w end,
        GetHeight = function(self) return self.h end,
        GetSize = function(self) return self.w, self.h end,
        GetStringWidth = function(self) return #(self.text or "") * 6 end,
        -- a font string given a width wraps: 6 px a letter, 14 px a line
        GetStringHeight = function(self)
            if self.kind ~= "FontString" or not self.wSet or self.wrap == false or (self.w or 0) <= 0 then return 14 end
            local plain = tostring(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            return 14 * math.max(1, math.ceil(#plain * 6 / self.w))
        end,
        SetAlpha = function(self, a) self.alpha = a end,
        GetAlpha = function(self) return self.alpha or 1 end,
        SetWordWrap = function(self, v) self.wrap = v and true or false end,
        SetVerticalScroll = function(self, v) self.scroll = v end,
        GetVerticalScroll = function(self) return self.scroll or 0 end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
        ClearAllPoints = function(self) self.points = {} end,
        GetPoint = function(self) local p = self.points[1] if p then return p[1], p[2], p[3], p[4], p[5] end end,
        GetCenter = function() return 500, 400 end,
        GetLeft = function() return 400 end,
        GetScale = function(self) return self.scale or 1 end,
        SetScale = function(self, s) self.scale = s end,
        GetEffectiveScale = function() return 1 end,
        -- like the game: SetFrameLevel sticks (1 until set)
        GetFrameLevel = function(self) return self.level or 1 end,
        SetFrameLevel = function(self, l) self.level = l end,
        SetFixedFrameLevel = function(self, v) self.fixedLevel = v and true or false end,
        EnableMouse = function(self, v) self.mouse = v and true or false end,
        IsMouseEnabled = function(self) return self.mouse or false end,
        GetID = function(self) return self.id or 0 end,
        GetName = function(self) return self.name end,
        GetParent = function(self) return self.parent end,
        SetParent = function(self, p) self.parent = p end,
        GetFont = function() return "Fonts\\ARIALN.TTF", 12, "" end,
        SetFont = function(self, path, size, flags)
            self.fontSet, self.font = true, { path, size, flags or "" }
            return true
        end,
        -- textures, colours and backdrops keep what they were given, so
        -- tests can see what a skin or the arrow really painted
        SetTexture = function(self, t) self.texture = t end,
        GetTexture = function(self) return self.texture end,
        SetVertexColor = function(self, r, g, b, a) self.vertex = { r, g, b, a or 1 } end,
        GetVertexColor = function(self) local c = self.vertex or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end,
        SetColorTexture = function(self, r, g, b, a) self.texture, self.fill = "color", { r, g, b, a or 1 } end,
        SetTextColor = function(self, r, g, b, a) self.textColor = { r, g, b, a or 1 } end,
        GetTextColor = function(self) local c = self.textColor or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end,
        SetBackdrop = function(self, b) self.backdrop = b end,
        SetBackdropColor = function(self, r, g, b, a) self.bdColor = { r, g, b, a or 1 } end,
        GetBackdropColor = function(self) local c = self.bdColor or { 1, 1, 1, 1 } return c[1], c[2], c[3], c[4] end,
        SetBackdropBorderColor = function(self, r, g, b, a) self.bdBorder = { r, g, b, a or 1 } end,
        SetRotation = function(self, r) self.rotation = r end,
        GetRotation = function(self) return self.rotation or 0 end,
        SetShadowColor = function(self, r, g, b, a) self.shadow = { r, g, b, a or 1 } end,
        -- animation groups: Play/Stop/IsPlaying like the game's (no time passes)
        Play = function(self) self.playing = true end,
        Stop = function(self) self.playing = false end,
        IsPlaying = function(self) return self.playing or false end,
        IsMouseOver = function() return false end,
        GetChecked = function(self) return self.checked end,
        SetChecked = function(self, v) self.checked = v end,
        GetObjectType = function(self) return self.kind end,
        SetAttribute = function(self, k, v) self.attrs = self.attrs or {}; self.attrs[k] = v end,
        GetAttribute = function(self, k) return self.attrs and self.attrs[k] end,
        -- cooldown frames and icons keep what they were told
        SetCooldown = function(self, start, duration) self.cd = { start, duration } end,
        Clear = function(self) self.cd = nil end,
        SetDesaturated = function(self, v) self.desaturated = v and true or false end,
        IsDesaturated = function(self) return self.desaturated or false end,
    }
    local function Creator(kind)
        return function(self, name)
            local w = Widget(kind, name)
            w.parent = self
            return w
        end
    end
    methods.CreateTexture = Creator("Texture")
    methods.CreateFontString = function(self, name, layer, template)
        local w = Widget("FontString", name)
        w.parent, w.fontSet = self, template ~= nil
        return w
    end
    methods.CreateLine = Creator("Line")
    methods.CreateAnimationGroup = Creator("AnimationGroup")
    methods.CreateAnimation = Creator("Animation")
    widgetMT = {
        __index = function(_, k)
            if methods[k] then return methods[k] end
            if type(k) == "string" and k:match("^%u") then return function() end end
            return nil
        end,
    }

    CreateFrame = function(kind, name, parent)
        local frame = Widget(kind or "Frame", name)
        frame.name, frame.parent = name, parent
        game.frames[#game.frames + 1] = frame
        return frame
    end
    UIParent = Widget("Frame")
    Minimap = Widget("Frame")
    Minimap.shown = true
    GameTooltip = Widget("Frame")
    UISpecialFrames = {}
    SlashCmdList = {}
    -- like the game's: runs fn after the global function `name`
    hooksecurefunc = function(a, b, c)
        local tbl, name, fn = _G, a, b
        if type(a) == "table" then tbl, name, fn = a, b, c end
        local orig = tbl[name]
        if type(orig) ~= "function" then return end
        tbl[name] = function(...)
            local r = { orig(...) }
            fn(...)
            return unpack(r)
        end
    end
    strsplit = function(sep, s)
        local out = {}
        for piece in (s .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
        return unpack(out)
    end
    GetLocale = function() return game.locale or "enUS" end
    GetCVar = function(name)
        local v = game.cvars[name]
        if v == false then return nil end
        return v or "0"
    end
    SetCVar = function(name, v)
        if game.cvars[name] == false then return end
        game.cvars[name] = tostring(v)
    end
    HideUIPanel = function(f) f:Hide() end
    GetPlayerFacing = function() return 0 end
    UnitXP = function() return 0 end
    UnitXPMax = function() return 1000 end
    GetXPExhaustion = function() return 0 end
    UnitExists = function() return false end
    UnitOnTaxi = function() return game.onTaxi == true end
    IsMouseButtonDown = function() return game.mouseDown == true end
    IsIndoors = function() return false end
    IsResting = function() return false end
    IsInInstance = function() return false end
    UnitIsDeadOrGhost = function() return false end
    IsShiftKeyDown = function() return game.shift == true end
    IsControlKeyDown = function() return game.ctrl == true end
    IsModifierKeyDown = function() return game.shift == true or game.ctrl == true end
    GetCursorPosition = function() return 0, 0 end
    debugprofilestop = function() return 0 end

    C_Timer = {
        After = function(delay, fn)
            -- only "next frame" timers run in Flush; delayed ones (tips,
            -- font reloads) are kept apart and run by RunDelayed
            if (delay or 0) <= 0 then
                game.timers[#game.timers + 1] = fn
            else
                game.delayed[#game.delayed + 1] = fn
            end
        end,
        NewTicker = function(_, fn)
            local t = { Cancel = function(self) self.cancelled = true end }
            game.tickers[#game.tickers + 1] = { fn = fn, t = t }
            return t
        end,
    }
    GetTime = function() return game.now end
    C_AddOns = {
        GetAddOnMetadata = function(_, field) return field == "Version" and "test" or nil end,
        -- a load-on-demand folder next to OpenXP (OpenXP_deDE, ...): its .toc's files, its own namespace
        LoadAddOn = function(name) return game:LoadOtherAddon(name) end,
    }

    UnitName = function() return game.player.name end
    UnitFactionGroup = function() return game.player.faction, game.player.faction end
    UnitRace = function() return game.player.race, game.player.race end
    UnitClass = function()
        local ids = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
        return game.player.class, game.player.class, ids[game.player.class]
    end
    UnitLevel = function() return game.player.level end

    -- Quest log
    local function visible()
        local rows = { { header = true, title = "Quests" } }
        for _, q in ipairs(game.log) do
            if not game.collapsed[q.id] then rows[#rows + 1] = q end
        end
        return rows
    end
    local function find(id)
        for _, q in ipairs(game.log) do
            if q.id == id then return q end
        end
    end
    local function isComplete(q)
        for _, o in ipairs(q.objectives) do
            if not o.done then return false end
        end
        return true
    end
    game.findQuest = find
    GetNumQuestLogEntries = function() return #visible() end
    GetQuestLogTitle = function(i)
        local q = visible()[i]
        if not q then return nil end
        if q.header then return q.title, 0, nil, true, false, nil, 0, 0 end
        -- a quest whose details the client hasn't loaded yet shows no id
        return q.title, 20, nil, false, false, isComplete(q) and 1 or nil, 0, game.unloaded[q.id] and 0 or q.id
    end
    GetNumQuestLeaderBoards = function(i)
        local q = visible()[i]
        return q and q.objectives and #q.objectives or 0
    end
    GetQuestLogLeaderBoard = function(o, i)
        local q = visible()[i]
        local obj = q and q.objectives[o]
        if not obj then return nil end
        return obj.text, "monster", obj.done
    end
    -- like the game: the quest's usable item as a link, its icon, charges,
    -- and whether it stays shown once the quest is complete
    GetQuestLogSpecialItemInfo = function(i)
        local q = visible()[i]
        local id = q and not q.header and game.specialItems[q.id]
        if not id then return nil end
        return "|cffffffff|Hitem:" .. id .. "::::::::20:::::|h[Quest Item " .. id .. "]|h|r", 134400, 1, false
    end
    C_QuestLog = {
        IsOnQuest = function(id) return find(id) ~= nil and not game.unloaded[id] end,
        IsQuestFlaggedCompleted = function(id) return game.completed[id] == true end,
        GetTitleForQuestID = function(id) local q = find(id) return q and q.title end,
    }
    if not game.noObjectiveAPI then
        C_QuestLog.GetQuestObjectives = function(id)
            local q = find(id)
            if not q then return {} end
            local out = {}
            for i, o in ipairs(q.objectives) do
                out[i] = { text = o.text, type = "monster", finished = o.done,
                           numFulfilled = o.done and 1 or 0, numRequired = 1 }
            end
            return out
        end
    end

    -- World
    GetRealZoneText = function() return game.zone end
    GetZoneText = function() return game.zone end
    GetSubZoneText = function() return game.subzone end
    C_Map = {
        GetBestMapForUnit = function() return nil end,
        GetMapInfo = function(id) return game.mapInfo[id] end,
    }
    GetBindLocation = function() return game.bind end
    -- (with includeBank, the bank too: game.bank)
    GetItemCount = function(id, bank) return (game.items[id] or 0) + (bank and game.bank[id] or 0) end
    IsEquippedItem = function(id) return game.worn[id] == true end

    -- Skills, spells, reputation, raid lockouts and the combat log, for the
    -- raid, profession, gearing and gold guides (Engine/Progress.lua).
    --   game.skillLines = { { "Professions", true, true }, { "Tailoring", false, false, 37 } }
    --     (name, isHeader, isExpanded, rank): a collapsed heading hides the lines after it
    --   game.spellNames[id] = "name" (GetSpellInfo), game.spells[id] = true (IsSpellKnown)
    --   game.factions[id] = standing, game.saved = { { name=, reset=, id=, bosses = { {name, killed} } } }
    --   game.instance = { name=, type = "raid", id = 409 }, game.clock = time()
    local function visibleSkills()
        local out, hidden = {}, false
        for _, l in ipairs(game.skillLines) do
            if l[2] then
                out[#out + 1] = l
                hidden = not l[3]
            elseif not hidden then
                out[#out + 1] = l
            end
        end
        return out
    end
    GetNumSkillLines = function() return #visibleSkills() end
    GetSkillLineInfo = function(i)
        local l = visibleSkills()[i]
        if l then return l[1], l[2] or false, l[3] or false, l[4] or 0, 0, 0, l[5] == nil and 300 or l[5] or nil end
    end
    GetSpellInfo = function(id) return game.spellNames[id] end
    IsSpellKnown = function(id) return game.spells[id] == true end
    IsPlayerSpell = function(id) return game.spells[id] == true end
    GetFactionInfoByID = function(id)
        local s = game.factions[id]
        if s then return "Faction " .. id, "", s end
    end
    GetInstanceInfo = function()
        local i = game.instance
        if not i then return game.zone, "none", 0, "", 5, 0, false, 0 end
        return i.name, i.type or "raid", 9, "", i.size or 40, 0, false, i.id
    end
    GetNumSavedInstances = function() return #game.saved end
    GetSavedInstanceInfo = function(n)
        local s = game.saved[n]
        if s then return s.name, n, s.reset, 9, true, false, 0, true, 40, "", #(s.bosses or {}), 0, false, s.id end
    end
    GetSavedInstanceEncounterInfo = function(n, e)
        local b = game.saved[n] and game.saved[n].bosses and game.saved[n].bosses[e]
        if b then return b[1], 0, b[2] end
    end
    RequestRaidInfo = function() game.raidInfoRequested = (game.raidInfoRequested or 0) + 1 end
    CombatLogGetCurrentEventInfo = function() return unpack(game.combatEvent or {}) end
    time = function(...) if select("#", ...) == 0 and game.clock then return game.clock end return os.time(...) end
    NumTaxiNodes = function() return #game.taxi end
    TaxiNodeName = function(i) return game.taxi[i] and game.taxi[i].name end
    TaxiNodeGetType = function(i) return game.taxi[i] and game.taxi[i].type or "NONE" end
    -- the flight starts (UnitOnTaxi true) a moment later: Game:TakeOff
    TakeTaxiNode = function(i)
        game.tookTaxi = i
        game.taxiOpen = false
    end
    ERR_NEWTAXIPATH = "New flight path discovered!"
end

------------------------------------------------------------------------
-- Loading the addon
------------------------------------------------------------------------

function Game:LoadFile(path)
    local src = readFile(path)
    if not src then error("missing file " .. path) end
    local chunk, err = loadstring(src, "@" .. path:sub(#self.root + 2))
    if not chunk then error(err) end
    chunk("OpenXP", self.ns)
end

function Game:LoadOtherAddon(name)
    self.loadedAddons = self.loadedAddons or {}
    if self.loadedAddons[name] ~= nil then return self.loadedAddons[name] end
    -- only the language folders: tests set OpenXP_Nav up themselves
    if not name:match("^OpenXP_%l%l%u%u$") then return false, "DISABLED" end
    local dir = self.root .. "/" .. name
    local toc = readFile(dir .. "/" .. name .. ".toc")
    if not toc then self.loadedAddons[name] = false return false, "MISSING" end
    local ns = {}
    for line in toc:gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and not line:match("^#") then
            local path = dir .. "/" .. line:gsub("\\", "/")
            local chunk, err = loadstring(readFile(path), "@" .. path:sub(#self.root + 2))
            if not chunk then error(err) end
            chunk(name, ns)
        end
    end
    self.loadedAddons[name] = true
    return true
end

function Game:LoadXml(path)
    local src = readFile(path)
    if not src then error("missing file " .. path) end
    local dir = path:match("^(.*)/[^/]*$")
    for tag, file in src:gmatch("<(%a+)%s+file=\"([^\"]+)\"") do
        local full = dir .. "/" .. file:gsub("\\", "/")
        if tag == "Include" then
            self:LoadXml(full)
        elseif tag == "Script" then
            self:LoadFile(full)
        end
    end
end

------------------------------------------------------------------------
-- A fake HereBeDragons: every map is a 1000 x 1000 yard square in its own
-- spot of the world, on Kalimdor (instance 1) or the Eastern Kingdoms (0).
------------------------------------------------------------------------

local KALIMDOR = { [1411] = true, [1412] = true, [1413] = true, [1414] = true, [1454] = true, [1456] = true, [1457] = true }
for m = 1438, 1452 do KALIMDOR[m] = true end
local SIZE = 1000

local function MapRect(map)
    return (map % 1000) * 3 * SIZE, 0, KALIMDOR[map] and 1 or 0
end

function FakeWoW.InstallHBD(game)
    local hbd = LibStub:NewLibrary("HereBeDragons-2.0", 999)
    function hbd:GetWorldCoordinatesFromZone(x, y, map)
        if not (map and x and y) then return nil end
        local ox, oy, inst = MapRect(map)
        return ox + x * SIZE, oy + y * SIZE, inst
    end
    function hbd:GetZoneCoordinatesFromWorld(wx, wy, map, allowOutside)
        local ox, oy = MapRect(map)
        local x, y = (wx - ox) / SIZE, (wy - oy) / SIZE
        if not allowOutside and (x < 0 or x > 1 or y < 0 or y > 1) then return nil end
        return x, y
    end
    function hbd:GetPlayerWorldPosition()
        local p = game.pos
        if p.wx then return p.wx, p.wy, p.inst end
        return self:GetWorldCoordinatesFromZone(p.x / 100, p.y / 100, p.map)
    end
    function hbd:GetPlayerZonePosition()
        local p = game.pos
        return p.x / 100, p.y / 100, p.map
    end
    function hbd:GetPlayerZone() return game.pos.map end
    function hbd:GetWorldVector(_, ax, ay, bx, by)
        local dx, dy = bx - ax, by - ay
        return math.atan2(-dx, dy), math.sqrt(dx * dx + dy * dy)
    end
    function hbd:GetWorldDistance(_, ax, ay, bx, by)
        local dx, dy = bx - ax, by - ay
        return math.sqrt(dx * dx + dy * dy)
    end
    local pins = LibStub:NewLibrary("HereBeDragons-Pins-2.0", 999)
    -- counts, and what each icon was added with (like HBD's calls):
    -- worldIcons[icon] = { inst, x, y, showFlag }, minimapIcons[icon] = { inst, x, y, floatOnEdge }
    game.pins = { world = 0, minimap = 0, worldIcons = {}, minimapIcons = {} }
    function pins:AddWorldMapIconWorld(_, icon, inst, x, y, showFlag)
        game.pins.world = game.pins.world + 1
        game.pins.worldIcons[icon] = { inst, x, y, showFlag or 0 }
    end
    function pins:AddMinimapIconWorld(_, icon, inst, x, y, floatOnEdge)
        game.pins.minimap = game.pins.minimap + 1
        game.pins.minimapIcons[icon] = { inst, x, y, floatOnEdge == true }
    end
    function pins:RemoveAllWorldMapIcons() game.pins.world = 0 game.pins.worldIcons = {} end
    function pins:RemoveAllMinimapIcons() game.pins.minimap = 0 game.pins.minimapIcons = {} end
    -- the world map's data provider: the map refreshes it on every map change
    pins.worldmapProvider = { RefreshAllData = function() end }
end

--- Put the player on a map at x, y (0-100).
function Game:MoveTo(map, x, y)
    self.pos = { map = map, x = x, y = y }
end

--- Put the player at a world spot (real game coordinates, like a flight
--- master's), keeping the map they're on.
function Game:MoveToWorld(wx, wy, inst)
    self.pos = { map = self.pos.map, x = self.pos.x, y = self.pos.y, wx = wx, wy = wy, inst = inst }
end

--- Let `secs` of game time pass: OnUpdate scripts and tickers run once.
function Game:Advance(secs)
    self.now = self.now + (secs or 1)
    for _, frame in ipairs(self.frames) do
        local fn = frame.scripts.OnUpdate
        if fn then fn(frame, secs or 1) end
    end
    for _, tk in ipairs(self.tickers) do
        if not tk.t.cancelled then tk.fn(tk.t) end
    end
    self:Flush()
end

--- Load OpenXP/OpenXP.toc's files in order, the way the client does. The
--- HereBeDragons files are swapped for the fake above.
function Game:LoadAddon()
    local dir = self.root .. "/OpenXP"
    local toc = readFile(dir .. "/OpenXP.toc")
    if not toc then error("missing OpenXP/OpenXP.toc") end
    for line in toc:gmatch("[^\r\n]+") do
        line = line:gsub("^%s+", ""):gsub("%s+$", "")
        if line ~= "" and not line:match("^#") then
            local file = dir .. "/" .. line:gsub("\\", "/")
            if file:find("HereBeDragons", 1, true) then
                if not self.hbdInstalled then
                    self.hbdInstalled = true
                    FakeWoW.InstallHBD(self)
                end
            elseif file:lower():match("%.xml$") then
                self:LoadXml(file)
            else
                self:LoadFile(file)
            end
        end
    end
    return self.ns
end

------------------------------------------------------------------------
-- Events and time
------------------------------------------------------------------------

function Game:Fire(event, ...)
    for _, frame in ipairs(self.frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

--- Run timers until none are left (a few rounds, as timers can add timers).
function Game:Flush()
    for _ = 1, 20 do
        if #self.timers == 0 then return end
        local now = self.timers
        self.timers = {}
        for _, fn in ipairs(now) do fn() end
    end
    error("timers keep adding timers")
end

function Game:Login()
    self:Fire("ADDON_LOADED", "OpenXP")
    self:Fire("PLAYER_LOGIN")
    self:Fire("PLAYER_ENTERING_WORLD", true, false)
    self:Flush()
end

function Game:SavedVariables()
    return { OpenXPDB = OpenXPDB, OpenXPCharDB = OpenXPCharDB }
end

------------------------------------------------------------------------
-- Things the player does
------------------------------------------------------------------------

--- The character's skill at `rank` (added under a "Professions" heading),
--- with maximum `max` (default 300; false: the game gives none).
function Game:SetSkill(name, rank, max)
    if max == nil then max = 300 end
    for _, l in ipairs(self.skillLines) do
        if l[1] == name and not l[2] then
            l[4] = rank
            l[5] = max
            self:Fire("SKILL_LINES_CHANGED")
            self:Flush()
            return
        end
    end
    if not self.skillLines[1] then self.skillLines[1] = { "Professions", true, true } end
    self.skillLines[#self.skillLines + 1] = { name, false, false, rank, max }
    self:Fire("SKILL_LINES_CHANGED")
    self:Flush()
end

--- A unit died, as the combat log says it.
function Game:UnitDied(npc)
    self.combatEvent = { 0, "UNIT_DIED", false, "", "", 0, 0, "Creature-0-1-1-1-" .. npc .. "-0000000001" }
    self:Fire("COMBAT_LOG_EVENT_UNFILTERED")
    self.combatEvent = nil
    self:Flush()
end

function Game:Accept(id, objectives)
    if self.findQuest(id) then return end
    local q = { id = id, title = "Quest " .. id, objectives = {} }
    for i = 1, objectives or 0 do
        q.objectives[i] = { text = "Objective " .. i .. ": 0/1", done = false }
    end
    self.log[#self.log + 1] = q
    self:Fire("QUEST_ACCEPTED", #self.log, id)
    self:Fire("QUEST_LOG_UPDATE")
    self:Flush()
end

function Game:FinishObjective(id, obj)
    local q = self.findQuest(id)
    if not q then error("FinishObjective: not on quest " .. id) end
    for i = #q.objectives + 1, obj do
        q.objectives[i] = { text = "Objective " .. i .. ": 0/1", done = false }
    end
    q.objectives[obj].done = true
    q.objectives[obj].text = "Objective " .. obj .. ": 1/1"
    self:Fire("UNIT_QUEST_LOG_CHANGED", "player")
    self:Fire("QUEST_LOG_UPDATE")
    self:Flush()
end

function Game:TurnIn(id)
    for i, q in ipairs(self.log) do
        if q.id == id then
            table.remove(self.log, i)
            break
        end
    end
    self.completed[id] = true
    self:Fire("QUEST_TURNED_IN", id, 0, 0)
    self:Fire("QUEST_REMOVED", id)
    self:Fire("QUEST_LOG_UPDATE")
    self:Flush()
end

function Game:Abandon(id)
    for i, q in ipairs(self.log) do
        if q.id == id then
            table.remove(self.log, i)
            break
        end
    end
    self:Fire("QUEST_REMOVED", id)
    self:Fire("QUEST_LOG_UPDATE")
    self:Flush()
end

function Game:SetLevel(level)
    if level <= self.player.level then return end
    self.player.level = level
    self:Fire("PLAYER_LEVEL_UP", level)
    self:Flush()
end

function Game:EnterZone(zone, subzone)
    self.zone = zone
    self.subzone = subzone or ""
    self:Fire("ZONE_CHANGED_NEW_AREA")
    self:Flush()
end

--- Talk to a flight master: the taxi map opens showing `nodes`
--- ({ "Name, Zone", ... }; the first is where the player stands).
function Game:OpenTaxi(nodes)
    self.taxi = {}
    for i, name in ipairs(nodes) do
        self.taxi[i] = { name = name, type = i == 1 and "CURRENT" or "REACHABLE" }
    end
    self:Fire("TAXIMAP_OPENED")
    self:Flush()
end

--- The flight actually starting after TakeTaxiNode (yours or OpenXP's):
--- the game takes control away and UnitOnTaxi turns true.
function Game:TakeOff()
    self.onTaxi = true
    self:Fire("PLAYER_CONTROL_LOST")
    self:Flush()
end

--- Click node `i` on the open taxi map, then take off.
function Game:FlyTo(i)
    TakeTaxiNode(i)
    self:Flush()
    self:TakeOff()
end

--- Landing at a world spot.
function Game:Land(wx, wy, inst)
    self.onTaxi = false
    if wx then self:MoveToWorld(wx, wy, inst) end
    self:Fire("PLAYER_CONTROL_GAINED")
    self:Flush()
end

--- The "New flight path discovered!" message, without opening the map.
function Game:DiscoverFlightPath()
    self:Fire("UI_INFO_MESSAGE", 0, ERR_NEWTAXIPATH)
    self:Flush()
end

function Game:Bind(place)
    self.bind = place
    self:Fire("HEARTHSTONE_BOUND")
    self:Flush()
end

function Game:AddItem(id, count)
    self.items[id] = (self.items[id] or 0) + (count or 1)
    self:Fire("BAG_UPDATE_DELAYED")
    self:Flush()
end

------------------------------------------------------------------------
-- Checks
------------------------------------------------------------------------

--- A tiny assertion counter: t.ok(v, msg), t.eq(got, want, msg); t.fails.
function FakeWoW.Checker(prefix)
    local t = { fails = 0 }
    function t.ok(v, msg)
        if not v then
            t.fails = t.fails + 1
            print("  FAIL " .. (prefix and prefix .. ": " or "") .. tostring(msg))
        end
        return v
    end
    function t.eq(got, want, msg)
        return t.ok(got == want, tostring(msg) .. " (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
    return t
end

return FakeWoW
