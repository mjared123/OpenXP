-- Public read-only integration API for companion addons (Shortest Path Forever
-- plans journeys to the step it names). OpenXP keeps its own guide state; a
-- companion reads it here and never writes OpenXP's tables.
--
--   OpenXP.API.version        contract version
--   OpenXP.API.GetStep()      the step's target, or nil when no guide is loaded
--   OpenXP.API.SetArrowHidden(bool)
--                             keep OpenXP's arrow down while the companion
--                             draws one; setting it false gives it back
local ADDON, OXP = ...

local API = {}
API.version = 1

-- The quest-bearing goals of a step, in the order the step gives them:
-- { { quest = 783, action = "accept"|"turnin" } , ... }; `action` is nil for
-- a goal that only keeps the quest's objectives live.
local QUEST_GOALS = { accept = true, turnin = true, complete = true, finish = true }
local function QuestGoals(step)
    local goals, seen = {}, {}
    for _, goal in ipairs(step.goals or {}) do
        local kind = goal[1]
        if QUEST_GOALS[kind] and type(goal.quest) == "number" then
            local action = kind == "accept" and "accept" or kind == "turnin" and "turnin" or nil
            local key = goal.quest .. ":" .. (action or "")
            if not seen[key] then
                seen[key] = true
                goals[#goals + 1] = { quest = goal.quest, action = action }
            end
        end
    end
    return goals
end

-- The target the guide's arrow would lead to now, copied so the caller may
-- keep or change its copy: zone map id and percent coordinates, a plain-text
-- title with the guide's colour tags removed, its live quest goals, and the
-- step's position in the loaded guide.
function API.GetStep()
    local Engine, Target = OXP.Engine, OXP.Target
    local guide = Engine and Engine.GetGuide and Engine.GetGuide()
    if not guide then return nil end
    local target = Target and Target.Real and Target.Real()
    if not target or type(target.map) ~= "number" then return nil end
    local x, y = target.x, target.y
    if type(x) ~= "number" or type(y) ~= "number" then
        x, y = OXP.Places.ToZone(target.wx, target.wy, target.map)
    end
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    local step = target.step
    local title = target.title
    if type(title) ~= "string" or title == "" then
        title = step and OXP.Target.StepTitle(step) or nil
    end
    title = OXP.Text.Strip(title or guide.name or ADDON)
    if title == "" then title = guide.name or ADDON end
    return {
        map = target.map,
        x = x,
        y = y,
        title = title,
        quests = step and QuestGoals(step) or {},
        step = target.pos,
        guide = guide.key,
    }
end

--- Keep OpenXP's own arrow down while a companion draws one. Idempotent.
function API.SetArrowHidden(hidden)
    OXP.Arrow.SetHeld(hidden == true)
    return true
end

_G.OpenXP = { API = API }
