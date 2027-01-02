-- Saved variables. 2.0 uses new names (OpenXPDB per account, OpenXPCharDB
-- per character) so it never reads or breaks 1.x data; the 1.x importer
-- (phase 5) copies what it needs across.
local _, OXP = ...

local SCHEMA = 1

local ACCOUNT_DEFAULTS = {
    schema = SCHEMA,
    settings = {
        autoNextGuide = true,
        groupQuests = true,        -- show group (elite) quests when you're in a group (GitHub #101)      -- load a guide's #next when it is finished
        smartStartOnLogin = true,  -- at login far past your section: say how to find the right one (you stay on your step)
        debug = false,
        language = "auto",         -- Settings > Language: "auto" (the game's) or a locale code (Core/Locale.lua)
        -- guide card
        cardShown = true,
        cardCollapsed = false,
        cardScale = 1,
        cardAnimations = true,     -- a short fade and slide when the step changes
        -- cardWidth, cardHeight: the size you dragged the card to (nil: default)
        fontSize = 12,
        font = "default",
        fontOutline = "",
        skin = "midnight",         -- Settings > Guide card > Skin (UI/Style.lua)
        cardOpacity = 1,           -- the card's background: 0 (none) to 1 (the skin's own)
        lockFrames = false,
        -- arrow
        arrowShown = true,
        arrowDocked = false,       -- Settings > Arrow: the arrow in the guide card instead of on its own
        arrowScale = 1,
        arrowText = 12,
        arrowStyle = "chevron",    -- Nav/ArrowView.lua STYLES
        arrowShowRing = true,      -- the circle around the pointer
        arrowShowDistance = true,  -- "123 yd" under it
        arrowShowLabel = true,     -- what to do there, under that
        arrowColor = "skin",       -- "skin" (the skin's accent), "distance" (red far, green close), "white"
        arrowAlpha = 1,
        distanceUnit = "yards",    -- "yards" or "meters" under the arrow (GitHub #85)
        arrowStraight = false,
        corpseArrow = true,        -- as a ghost, the arrow points at your corpse (GitHub #10)     -- point straight at the spot, not along the walking path (GitHub #88)
        mapQuestIcons = "auto",    -- whose ! ? and objective icons: "auto" (Questie's where Questie shows them, else ours), "openxp", "questie", "off"
        mapIconScale = 1,
        -- maps
        mapRoute = true,           -- the route line on the world map and minimap
        routeNextOnly = false,     -- the route line only to the next stop, not the steps after it (GitHub #211)
        mapAreas = true,           -- kill/loot areas
        mapPins = true,            -- pins for the step's waypoints
        routeStyle = "roads",      -- "roads": keep to roads; "direct": the shortest way
        mapMobs = true,            -- a mark on every spawn of the mobs you need
        routeColor = { 0.72, 0.42, 1.0 },
        routeWidth = 1.5,          -- the route line's width (Nav/MapDraw.lua ROUTE_WIDTH)
        mapStepNumbers = true,     -- step numbers on the step pins
        mapNextStep = true,        -- a pin for the next step too, not only the current one
        -- Questie's map look (Nav/Pins.lua, docs/questie-map-parity.md)
        mapMinimapIcons = true,    -- quest and objective icons on the minimap too
        mapContinentIcons = true,  -- and on continent and world maps (smaller)
        mapObjectiveGlow = true,   -- a glow in the objective's colour behind its icons
        mapObjectiveColors = false, -- tint the objective icons themselves in that colour
        minimapIconScale = 1,      -- minimap icon size (x Questie's)
        minimapFadeLevel = 20,     -- minimap icons fade out past this many tens of yards
        minimapFadeOverPlayer = true, -- and fade to half right under you
        mapHideBlizzardPOI = true, -- hide the game's own round ? and ... quest markers while ours show
        travel = true,             -- plan trips to other zones
        autoSkip = true,           -- pass quests it thinks you can't or needn't take (off: GitHub #225)
        -- automation (hold Shift to pause it)
        autoAccept = true,         -- accept the quests the guide picks up
        autoTurnIn = true,         -- turn in the guide's quests once complete
        autoTurnInAny = true,      -- and any other completed quest in your log
        autoReward = true,         -- take the reward when there is no real choice
        autoBestReward = false,    -- with a choice, take the one that sells for most
        skipGossip = true,         -- pick the guide's quest, or the only option, in gossip
        autoDiscardJunk = false,   -- bags full: the next click deletes the cheapest grey item
        autoSellJunk = true,       -- at a vendor, sell grey items (never quest items or ones the guide needs)
        autoFlight = false,        -- take the step's flight when the flight master's map opens
        -- buttons and timers
        itemButton = true,
        targetButton = true,
        raidMarkers = true,        -- the targets list's clicks also set a raid marker (GitHub #113)
        raidMarkersPeople = true,  -- ... on people as well as mobs (off: GitHub #141)
        flightTimer = true,
        shareFlightTimes = true,   -- send your flight times to group and guild, use theirs (GitHub #208)
        flightTimerDocked = true,  -- the flight timer sits under the card; Shift-drag moves it
        hearthReminder = true,
        -- extras
        tooltips = true,
        nameplates = true,
        nameplateGivers = false,      -- OpenXP's ! ? over quest givers (the game shows its own)
        nameplateStepNumbers = false, -- "#12" beside nameplate markers
        autoLoot = false,
        maxCamera = false,
        showQuestTracker = true,   -- off: Blizzard's and Questie's quest trackers are hidden (UI/QuestTracker.lua)
        minimap = { hide = false, angle = 200 },
    },
    paths = { areas = {}, passes = {}, off = false }, -- learned and recorded arrow paths (Nav/PathHints.lua)
}

local CHAR_DEFAULTS = {
    schema = SCHEMA,
    currentGuide = nil,   -- registry key of the guide in use
    notOffered = {},      -- [quest id] = true: its giver didn't offer it (an earlier quest is missing)
    guides = {},          -- [guide key] = { step = n, skipped = { [n] = true }, status = { [n] = "chain" } }
    flightPaths = {},     -- [Util.PlaceKey(name)] = true, learned flight masters
    trainers = {},        -- [npc name or id] = level when last visited
    -- what raid, attunement, profession, gearing and gold guides look at
    -- (Engine/Progress.lua)
    bossKills = {},       -- [encounter id] = time() the lockout ends
    bossNpcKills = {},    -- [npc id] = time() the lockout ends
    bossNameKills = {},   -- [boss name] = time() the lockout ends (the game's saved lockouts)
    skills = {},          -- [English skill name] = rank last seen
    skillMax = {},        -- [English skill name] = maximum rank last seen (75, 150, 225, 300)
    recipes = {},         -- [spell id] = true: a recipe seen learned or in a profession window
    recipeNames = {},     -- [recipe name] = true, as the profession window shows it
    rep = {},             -- [faction id] = standing last seen
    bankItems = {},       -- [item id] = count, from the last bank visit
}

-- The look a brand-new install starts with (never applied over settings
-- someone already has).
local FIRST_LOAD = {
    skin = "midnight",
    cardOpacity = 0.9,
    arrowStyle = "chevron",
    arrowShowRing = true,
    cardWidth = 340,
    cardHeight = 310,
}
OXP.FIRST_LOAD = FIRST_LOAD
OXP.DEFAULT_SETTINGS = ACCOUNT_DEFAULTS.settings

--- Every OpenXP setting back to how a new install starts (Settings >
--- Reset to defaults): the look, positions and sizes, automation, all of
--- it. Guide progress, learned flight paths and recorded paths are not
--- settings and stay. The table is emptied and filled in place, so
--- everything holding OXP.settings sees the new values.
function OXP.ResetSettings()
    local s = OXP.settings
    if not s then return end
    for k in pairs(s) do s[k] = nil end
    OXP.Util.ApplyDefaults(s, ACCOUNT_DEFAULTS.settings) -- copies the tables (minimap, routeColor)
    for k, v in pairs(FIRST_LOAD) do s[k] = v end
end

OXP.OnLoaded(function()
    local fresh = type(OpenXPDB) ~= "table" or next(OpenXPDB) == nil
    OpenXPDB = OXP.Util.ApplyDefaults(type(OpenXPDB) == "table" and OpenXPDB or {}, ACCOUNT_DEFAULTS)
    OpenXPCharDB = OXP.Util.ApplyDefaults(type(OpenXPCharDB) == "table" and OpenXPCharDB or {}, CHAR_DEFAULTS)
    OXP.db = OpenXPDB
    OXP.char = OpenXPCharDB
    OXP.settings = OpenXPDB.settings
    if fresh then
        for k, v in pairs(FIRST_LOAD) do OXP.settings[k] = v end
        OpenXPDB.firstLook = 1
    end
    -- Test builds up to 2.0.0-dev could start with the card hidden and
    -- locked (1.x's "lock frames" and "hide the guide window" were copied
    -- over). Once: shown and unlocked; your own choices after that stay.
    -- 2.0.0 and 2.0.1 hid the quest trackers (Blizzard's and Questie's) by
    -- default, and players took it for a Questie conflict (GitHub #83, #92
    -- to #95). Once: shown again; hiding it is a choice in Settings > Extras.
    if (OpenXPDB.trackerFixed or 0) < 1 then
        OpenXPDB.trackerFixed = 1
        OXP.settings.showQuestTracker = true
    end
    -- 2.0.0 and 2.0.1 had auto-flight on by default, and players got
    -- flown off the route. 2.0.2 defaults it off; once, it goes off for
    -- players who already had 2.0 too. Turning it on again is their choice.
    if (OpenXPDB.autoFlightFixed or 0) < 1 then
        OpenXPDB.autoFlightFixed = 1
        OXP.settings.autoFlight = false
    end
    -- 2.0.5: Settings > Maps > Quest icons "Always" ("on") is now "OpenXP"
    if OXP.settings.mapQuestIcons == "on" then OXP.settings.mapQuestIcons = "openxp" end
    if (OpenXPDB.uiFixed or 0) < 1 then
        OpenXPDB.uiFixed = 1
        OXP.settings.lockFrames = false
        OXP.settings.cardShown = true
    end
end)
