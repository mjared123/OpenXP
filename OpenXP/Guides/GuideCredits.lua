-- The sources the guides credit, by id (shown in Settings > Credits and on
-- a guide's page in Pick a guide). SoupEngine writes this file with its
-- guide packs, next to CREDITS-GUIDES.md:
--   OXP.guideCredits[id] = { name = ..., url = ..., licence = ..., use = ..., credit = ... }
-- Loaded before Guides.xml. An id a guide names that isn't here is left out.
local _, OXP = ...
OXP.guideCredits = OXP.guideCredits or {}
