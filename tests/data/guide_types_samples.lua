-- The sample guides from SoupEngine's prompt for the raid, attunement,
-- profession, gearing and gold guides (reports/openxp-prompts/guide-types.md),
-- plus made-up attunement and gearing ones. Test data only: never shipped.
-- Load with: dofile(ROOT .. "/tests/data/guide_types_samples.lua")(OXP)
return function(OXP)
OXP.AddGuides({ file = "SoupTrade-Alliance-Tailoring", faction = "Alliance", {
  name = "1-50 Tailoring", group = "SoupEngine Professions (Alliance)", only = "Alliance", type = "profession",
  asOf = "2027-01-01", unconfirmed = 1, skill = "Tailoring", credits = { "client", "cmangos" },
  steps = {
    { { "goto", zone = "1453", x = 43.2, y = 73.7 },
      { "train", text = "Learn Apprentice Tailoring (10c) (unconfirmed)", unconfirmed = true },
      { "target", name = "Georgio Bolero" } },
    { when = { { "skill", name = "Tailoring", n = 50, neg = true } },
      { "collect", item = 2589, count = 100, text = "Linen Cloth: 100" } },
    { { "text", text = "1 to 50: Bolt of Linen Cloth" },
      { "skill", skill = "Tailoring", level = 50, text = "Tailoring 50" } },
  } } })

OXP.AddGuides({ file = "SoupRaid-Alliance-409", faction = "Alliance", {
  name = "60-60 Molten Core", group = "SoupEngine Raids (Alliance)", only = "Alliance", type = "raid",
  asOf = "2027-01-01", unconfirmed = 0, instance = 409, size = 40, release = "unknown", credits = { "client" },
  steps = {
    { { "reach", zone = "1427", x = 32.1, y = 94.7, text = "Molten Core entrance" } },
    { { "boss", name = "Lucifron", encounter = 663, text = "Kill |cOXP_ENEMY_Lucifron|r" } },
  } } })

-- test data only: made-up content for the other kinds
OXP.AddGuides({ file = "Sample-Kinds", faction = "Alliance", {
  name = "60-60 Sample loop", group = "SoupEngine Gold (Alliance)", only = "Alliance", type = "gold",
  asOf = "2027-01-01", unconfirmed = 0, loop = true, income = { vendor = 120000, auction = true }, credits = { "soupengine" },
  steps = {
    { { "reach", zone = "1453", x = 50, y = 50, text = "First corner" } },
    { { "confirm", text = "Sold everything" } },
    { { "rep", faction = 529, standing = 6, text = "Honored with the Argent Dawn" } },
    { { "learn", spell = 3908, name = "Tailoring", text = "Learn Tailoring" } },
    { { "gear", slot = "HEAD", items = { 12640, 16963 }, text = "A helmet for your head" } },
  } } })

OXP.AddGuides({ file = "Sample-Attune", faction = "Alliance", {
  name = "55-60 Sample attunement", group = "SoupEngine Attunements (Alliance)", only = "Alliance", type = "attunement",
  asOf = "2027-01-01", unconfirmed = 1, release = "open", credits = { "client", "nosuchsource" },
  steps = {
    { when = { { "rep", faction = 529, n = 6, neg = true } },
      { "rep", faction = 529, standing = 6, text = "Honored with the Argent Dawn" } },
    { { "boss", name = "Archimonde", npc = 17968, text = "Kill Archimonde (unconfirmed)", unconfirmed = true } },
  } } })

for i, spec in ipairs({ "Fury", "Arms", "Fury" }) do
  OXP.AddGuides({ file = "Sample-Gear-" .. spec, faction = "Alliance", {
    name = "60-60 " .. spec .. " set " .. i, group = "SoupEngine Gearing (Alliance)", only = "Alliance Warrior",
    type = "gearing", class = "Warrior", spec = spec, order = spec == "Arms" and "scores" or "recorded",
    asOf = "2027-01-01", unconfirmed = 0, credits = { "client" },
    steps = {
      { { "gear", slot = "TRINKET", items = { 11815, 13965 }, text = "Hand of Justice" } },
    } } })
end
end
