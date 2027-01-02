-- OpenXP 2.0 guide data: the Cozy Sleeping Bag, an optional one-time quest
-- chain (GitHub #196). Hand-written; it is not part of the leveling route and
-- smart start never picks it (only the Leveling group is scanned).
--
-- Quests, objects and spots: forever-db (PoleStar, GPL-3.0), as in
-- Data/QuestDB.lua. The Barrens spots are forever-db's, moved from the
-- Dustwallow Marsh map frame it files them under onto The Barrens' map. The
-- cart climb at Thoradin's Wall is from Method.gg's guide (not in forever-db).
--
-- Chain: ... and that note you found (79008 Alliance / 79007 Horde),
-- Stepping Stones (79192), Scramble (79980), Wet Job (79974), Eagle's Fist
-- (79975), This Must Be The Place (79976). Every start and end is an object.
-- Reward: Cozy Sleeping Bag (item 211527).
local _, OXP = ...

local WESTFALL, BARRENS, STONETALON, LOCH, HILLSBRAD = "1436", "1413", "1442", "1432", "1424"

-- The steps both factions share, from Stepping Stones on.
local function sharedSteps()
    return {
        {
            { "text", text = "Follow the path past |cOXP_WARN_Sun Rock Retreat|r up to a small camp and search the |cOXP_WARN_Pocket Litter|r. The campfire next to it has an optional quest, Rekindle" },
            { "goto", zone = STONETALON, x = 40.8, y = 52.6 },
            { "turnin", quest = 79192, text = "Turn in Stepping Stones" },
            { "accept", quest = 79980, text = "Accept Scramble" },
        },
        {
            { "text", text = "Go up the hill to the |cOXP_WARN_Mound of Dirt|r" },
            { "goto", zone = STONETALON, x = 39.6, y = 49.9 },
            { "turnin", quest = 79980, text = "Turn in Scramble" },
            { "accept", quest = 79974, text = "Accept Wet Job" },
        },
        {
            { "text", text = "Walk out along |cOXP_WARN_Stonewrought Dam|r to about the middle and drop down to the ledge on the lake side. Click the |cOXP_WARN_Carved Figurine|r" },
            { "goto", zone = LOCH, x = 49.4, y = 12.9 },
            { "turnin", quest = 79974, text = "Turn in Wet Job" },
            { "accept", quest = 79975, text = "Accept Eagle's Fist" },
        },
        {
            { "text", text = "Go to |cOXP_WARN_Thoradin's Wall|r by the Arathi Highlands border. Find the broken cart leaning on the wall and jump up it onto the top of the wall" },
            { "reach", zone = HILLSBRAD, x = 87.36, y = 49.62, radius = 15 },
        },
        {
            { "text", text = "Walk along the wall to the |cOXP_WARN_Messenger Bag|r, then click the |cOXP_WARN_Hastily Rolled-Up Satchel|r under it for the |cOXP_WARN_Cozy Sleeping Bag|r. Place it outside towns and inns and lie on it: each minute adds 1% more experience for 2 hours, up to 3%. It counts as a rested area, and your party can use it too" },
            { "goto", zone = HILLSBRAD, x = 85.7, y = 52.2 },
            { "turnin", quest = 79975, text = "Turn in Eagle's Fist" },
            { "accept", quest = 79976, text = "Accept This Must Be The Place" },
            { "turnin", quest = 79976, text = "Turn in This Must Be The Place" },
            { "item", item = 211527 },
        },
    }
end

local function guide(faction, first)
    local steps = {}
    for _, s in ipairs(first) do steps[#steps + 1] = s end
    for _, s in ipairs(sharedSteps()) do steps[#steps + 1] = s end
    return {
        name = "14-60 Cozy Sleeping Bag",
        group = "OpenXP Extras",
        subgroup = "One-time quests",
        version = 1,
        faction = faction,
        only = faction,
        tags = { "forever" },
        steps = steps,
    }
end

OXP.AddGuides({
    file = "Extras-CozySleepingBag",
    guide("Alliance", {
        {
            { "text", text = "No fighting needed, but it's a long trip across both continents. Look for the |cOXP_WARN_Burned-Out Remains|r in the broken cart at Alexston Farmstead" },
            { "goto", zone = WESTFALL, x = 37.3, y = 50.6 },
            { "accept", quest = 79008, text = "Accept ... and that note you found" },
        },
        {
            { "text", text = "Go to the burned tower south of |cOXP_WARN_Camp Taurajo|r (the Booty Bay boat to Ratchet is one way). Click the |cOXP_WARN_Nailed Plank|r" },
            { "goto", zone = BARRENS, x = 46.4, y = 73.8 },
            { "turnin", quest = 79008, text = "Turn in ... and that note you found" },
            { "accept", quest = 79192, text = "Accept Stepping Stones" },
        },
    }),
    guide("Horde", {
        {
            { "text", text = "No fighting needed, but it's a long trip across both continents, with high-level guards near Loch Modan's dam. Level 30 or more is easier. Look for the |cOXP_WARN_Burned-Out Remains|r in the burned tower south of |cOXP_WARN_Camp Taurajo|r" },
            { "goto", zone = BARRENS, x = 46.3, y = 73.9 },
            { "accept", quest = 79007, text = "Accept ... and that note you found" },
        },
        {
            { "text", text = "Go to Alexston Farmstead (the zeppelin to Grom'gol, then swim up the coast, is one way). Click the |cOXP_WARN_Nailed Plank|r in the broken cart" },
            { "goto", zone = WESTFALL, x = 37.4, y = 50.9 },
            { "turnin", quest = 79007, text = "Turn in ... and that note you found" },
            { "accept", quest = 79192, text = "Accept Stepping Stones" },
        },
    }),
})
