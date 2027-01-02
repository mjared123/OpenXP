-- Credits for the guides' sources. SoupEngine's guide packs fill
-- OXP.guideCredits (Guides/GuideCredits.lua, loaded before the guides):
--   OXP.guideCredits[id] = { name, url, licence, use, credit }
-- as named fields (name = ..., url = ...) or in that order. Settings >
-- Credits lists every source; a guide's page in Pick a guide lists the
-- ones in its `credits`. An id the table doesn't have is left out.
-- The full list is in CREDITS-GUIDES.md in the add-on folder (NOTICE.md).
local _, OXP = ...

local Credits = {}
OXP.Credits = Credits

local L = OXP.L

local FIELDS = { "name", "url", "licence", "use", "credit" }

--- A source by id: { id, name, url, licence, use, credit } or nil.
function Credits.Get(id)
    local raw = OXP.guideCredits and OXP.guideCredits[id]
    if type(raw) ~= "table" then return nil end
    local e = { id = id }
    for i, f in ipairs(FIELDS) do
        local v = raw[f]
        if v == nil then v = raw[i] end
        if v ~= nil then e[f] = tostring(v) end
    end
    e.licence = e.licence or (raw.license and tostring(raw.license)) or nil
    e.name = e.name or tostring(id)
    return e
end

--- Every source, sorted by name.
function Credits.Entries()
    local out = {}
    for id in pairs(OXP.guideCredits or {}) do
        local e = Credits.Get(id)
        if e then out[#out + 1] = e end
    end
    table.sort(out, function(a, b) return a.name:lower() < b.name:lower() end)
    return out
end

--- The lines shown for a source (everything but its address, which goes
--- in a box the player can copy from).
function Credits.Text(e)
    local lines = {}
    if e.licence then lines[#lines + 1] = L("Licence: ") .. e.licence end
    if e.use then lines[#lines + 1] = L("Used for: ") .. e.use end
    if e.credit then lines[#lines + 1] = e.credit end
    return table.concat(lines, "\n")
end

--- The sources a guide credits, those the table knows.
function Credits.ForGuide(g)
    local out = {}
    for _, id in ipairs(type(g and g.credits) == "table" and g.credits or {}) do
        local e = Credits.Get(id)
        if e then out[#out + 1] = e end
    end
    return out
end
