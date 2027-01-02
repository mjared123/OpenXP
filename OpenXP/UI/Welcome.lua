-- The welcome / what's new window: shown the first time OpenXP loads on an
-- account and once after each update. /oxp welcome opens it again.
local _, OXP = ...

local Welcome = {}
OXP.Welcome = Welcome

local Style, L = OXP.Style, OXP.L
local C = Style.C
local BLUE = "|cFF5AB8FF"

-- Newest first.
Welcome.CHANGELOG = {
    {
        version = "2.2.0", date = "2027-01",
        changes = {
            "Ready for new kinds of guides: raids, attunements, professions, gearing and gold farming. They get their own tabs in Pick a guide (Raids, Attunements, Professions, Gearing, Gold) once they're added.",
            "New kinds of lines: kill a boss (remembered until the raid lockout ends), reach a profession skill level, learn a spell or recipe, reach a reputation standing, own a piece of gear (worn, in your bags or in your bank, shown as icons), and lines you tick yourself.",
            "Profession guides: \"1-300 Tailoring\" is skill, not levels. A step to gather materials is skipped once your skill is already past it.",
            "Lines not confirmed on WoW Forever yet are shown in a quieter colour. Gold farming guides go round in a loop and show about how much gold an hour they give from vendor sales.",
            "Settings > Credits lists the sources these guides are built from, with their licences. /oxp apicheck lists any game function they need that your client lacks.",
        },
    },
    {
        version = "2.1.4", date = "2027-01",
        changes = {
            "Skyborne: class quests of the other faction no longer show up. An Alliance druid isn't sent to Turak Runetotem in Thunder Bluff after Lessons Anew, and Zephras Isle no longer lists the other side's class quests.",
            "Zephras Isle warriors: once Seena Skybreaker has taught you Defensive Stance, the guide no longer sends you off the island to Razor Hill, Brill or Stormwind for the other stance quests.",
            "Horde Azshara: Forever's new Betrayed chain. Betrayed now starts with Ag'tor Bloodfist in Valormok (Belgrom Rockmaul doesn't offer it any more), then Seals of the Sin'dorei, An Explosive Gambit and Revenge Exacted.",
            "Forsaken paladins in Tirisfal Glades: Deathknell comes first. Continue Your Training is handed in on the first visit to Brill, A Second Home at level 8, and the Bandarion Keep lessons after that.",
            "Eastern Plaguelands: the arrow goes to Pamela Redpath in Darrowshire instead of the Hinterlands border. Stormwind waypoints for Jennea Cannon, Gakin the Darkbinder, Demisette Cloyce and Sheldras Moontree are in the right place too.",
            "Boats: the Southshore dock is the pier south of town, not the middle of town, and the Stormwind Harbor dock is on the harbor pier, so the arrow and travel plan take you to the boat.",
            "A quest passed on a guess and taken later: when the guide reaches its turn-in and you haven't done it, it goes back to the step with its objectives, then straight back to the turn-ins.",
        },
    },
    {
        version = "2.1.3", date = "2026-12",
        changes = {
            "Flight times are shared: when you land, OpenXP players in your group and guild get how long the flight took, and you get theirs, so the flight timer knows flights you haven't taken yet. Nothing shows in chat. Settings > Buttons and timers > Share flight times.",
            "For other addons: OpenXP.API now gives the step's targets, tells you when the step changes, and lets another addon add its own guides (they show in Pick a guide under their own group).",
            "Eastern Plaguelands: no more \"Set your Hearthstone to Light's Hope Chapel\": there's no innkeeper there on Forever.",
        },
    },
    {
        version = "2.1.2", date = "2026-12",
        changes = {
            "New: pause OpenXP with /oxp pause, Shift-click on the minimap button, or Settings > Guides > Pause. The card, arrow, buttons, map lines and pins, nameplate markers and quest automation all go away until you resume (click the minimap button), so it's out of the way while you craft. Your progress is still followed.",
            "New setting: Settings > Guides > \"Skip quests it thinks I can't or needn't take\". Turn it off and a step waits for you instead of moving on when the quest giver didn't offer the quest or you took another one instead.",
            "A quest a giver wouldn't offer while you still carried the quest before it now shows up once that one is handed in. This fixes Skirmish at Echo Ridge, The Decrepit Ferry, Return to Quinn and others staying hidden when you talk to the giver before handing in.",
            "Horde 45-47 Dustwallow Marsh: the goblins at the edge of the Wyrmbog (Whelps are the Worst!, Dragon Scales, Post Burnt Tails and Active Ingredient) are picked up and done along with the Dragonmurk kills.",
            "Elwynn Forest for Dwarves and Gnomes: Good Steel is passed from level 13 on, when it's grey.",
            "The quest item button finds a quest's usable item in your bags even when the game can't say which item the quest log hands you, so it no longer stays hidden.",
        },
    },
    {
        version = "2.1.1", date = "2026-12",
        changes = {
            "Stranglethorn, Nesingwary's camp: the Hemet Nesingwary and Hunting in Stranglethorn letters are handed in if you carry them, and no longer hold the guide up if you never took them.",
            "Horde, The Hinterlands: the Highvale report, notes and records are only burned if you have Lines of Communication from the Undercity, so you aren't sent up to the camps for nothing.",
        },
    },
    {
        version = "2.1.0", date = "2026-12",
        changes = {
            "Dungeon guides for all 28 five-player dungeons: the 19 classic ones and Forever's 9 new ones (The Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace). Each one gathers the dungeon's quests, walks you to the entrance and lists the bosses in order with short tips. Quests inside are optional, so you're never held up without them. Pick them from the guide list under SoupEngine Dungeons.",
            "Zone guides for Forever's new zones: Zephras Isle (1-13), Riverglades (36-47), Shen'dralas (41-45) and Mount Hyjal (54-60), under SoupEngine Zones in the guide list.",
            "OpenXP Navigation: walking paths for the new guides and walking maps for Mount Hyjal, Riverglades, Shen'dralas and Zephras Isle, so the arrow can walk you around there too.",
        },
    },
    {
        version = "2.0.17", date = "2026-12",
        changes = {
            "New setting: Settings > Maps > \"Route line to the next stop only\". The line on the world map and minimap then runs only to where the arrow points, and the next part shows once you get there.",
            "No more \"Use your Hearthstone\" when the step's spot is just over a zone border. For example, at the Snapjaws along the river, which counts as Alterac Mountains, the guide no longer sends you to hearth to Southshore.",
        },
    },
    {
        version = "2.0.16", date = "2026-12",
        changes = {
            "Targets list and item button: a drag always ends when you let go of the mouse, when the list redraws or just before combat starts. Before, the list could stay stuck to the mouse and lock up the game.",
            "Theramore: Vimes's Report is left out, since Forever doesn't have it.",
            "Shamans: Call of Fire from Xanis Flameweaver in Thunder Bluff is passed when you already carry the letter from Narm Skychaser, Swart or Searn Firewarder.",
            "Look to the Stars: walking the quest chain, the arrow goes to the Stormwind Auction House for the Bronze Tube instead of to a rare drop in Thousand Needles.",
            "Zephras Isle: the arrow for the Ursera Scavengers goes into their den instead of stopping at its mouth.",
        },
    },
    {
        version = "2.0.15", date = "2026-12",
        changes = {
            "Class quests: starting guides show another race's Hunter, Shaman and Warlock quests only to the races that get them (a Tauren Hunter in Durotar no longer sees the Orc and Troll pet quests).",
            "You can pass a single line of a step: Shift-right-click it on the card. Going back to the step later doesn't bring it back, so use it for lines the guide waits on by mistake.",
            "Kharanos: Distracting Jarven is passed once Bitter Rivals is turned in (someone else may have distracted him for you).",
            "Warlocks, Orb of Orahil: taking one acolyte's quest passes the other's, and Knowledge of the Orb of Orahil counts from either Stormwind or Ironforge.",
            "Stranglethorn: Partial Mystical Notes, a drop from the Skullsplitter Mystics, is picked up if it drops and handed in at Booty Bay.",
            "Gnome mages in Dun Morogh: a stop at the Kharanos mage trainer at level 8 for Polymorph and at 10 for Frost Nova.",
            "Winterspring: Sister Pamela's quest from Everlook is optional, since it needs level 55 on Forever.",
        },
    },
    {
        version = "2.0.14", date = "2026-12",
        changes = {
            "Druids starting outside their home zone (a Tauren in Durotar or Tirisfal, a Night Elf in Elwynn or Dun Morogh): the Bear Form steps now only show your own race's quests. Tauren and Night Elves no longer get the Skyborne skyboat to Zephras Isle, and Skyborne no longer get the Moonglade steps they can't take.",
        },
    },
    {
        version = "2.0.13", date = "2026-12",
        changes = {
            "Skyborne: dungeon guides (Scarlet Monastery and others) no longer show every step as done, because your race is now read correctly.",
            "Targets list: when the card sits at the left edge of the screen, the list shows on its right side, and you can drag it by any row.",
            "No more \"Kill Credit\" as a step title (Darnassus and others) before you have the quest.",
            "Silithus: the scout quests for Rifleman Torrig, Marshal Bluewall, Kirika and the Scouring are left out, since Forever doesn't offer them.",
            "Feralas: the Gordunni Brute marker is now north of the camp, where they are.",
            "Horde 38-39 Alterac: Tarren Mill steps point to the chapel, Baron Vardus waits for Syndicate Personnel, Gol'dir's houses are named right, and Lord Aliden Perenolde is optional (his manor steps only show if you took the quest).",
            "Horde 21-23 Ashenvale: a warning on the walk west from Splintertree Post, where the road passes level 26-28 bears, Stone Movers and Ghostpaw Alphas.",
        },
    },
    {
        version = "2.0.12", date = "2026-12",
        changes = {
            "Map marker: a step with several stops (Theramore's hand-ins) now marks the stop you're on next, not its first one. The Black Shield hand-ins no longer show at the inn.",
            "Alliance 32-33: the James Hyal quest steps say who to talk to (Vincent Hyal in Menethil, Connor Rivers in Stormwind), since the quest is named after a person.",
            "Horde 14-21 Barrens: the Raptor Horns on the way to Echeyakee are picked up as you go instead of a stop you have to finish. Any you still need come from the Raptor Grounds later.",
        },
    },
    {
        version = "2.0.11", date = "2026-12",
        changes = {
            "Mages: your teleports are part of the travel plan. With a Rune of Teleportation, the arrow and card say \"Use Teleport: Stormwind\" when that's the quickest way, and a step to set your Hearthstone in a city you can teleport to is skipped.",
            "Dungeon guides: quests your race can't get are left out (Compendium of the Fallen for Undead), and a quest whose earlier part you haven't done waits until you have (Test of Lore, The Last Element).",
        },
    },
    {
        version = "2.0.10", date = "2026-11",
        changes = {
            "Languages are back: German, French, Spanish (Spain and Latin America), Portuguese (Brazil), Russian, Korean, Chinese (Simplified and Traditional), Italian and Hungarian. OpenXP follows your game's language; Settings > Guide card > Language picks another one (it changes after a reload).",
            "Only the language you use is loaded, so the others take no memory. They come in the same download as language folders next to OpenXP (OpenXP_deDE and so on): keep them together.",
            "Guide steps, menus, settings and messages are translated, and quest, NPC, item and place names are the game's own, so the target button and macros find the right NPC on every client.",
            "Korean and Chinese need those game clients' fonts, so they can only be picked there. Hungarian and Italian have no game client: NPC and quest names stay as your client shows them.",
            "Most guide sentences and the menus were translated by machine and checked for names and numbers. Spot something wrong? Report it with /oxp feedback and we'll fix it.",
            "New Bronze skin, the FlareUI look (thanks to micfre and Malkkav): amber and bronze colours with a framed border. Pick it in Settings > Guide card > Skin. Two condensed fonts came with it, Barlow Condensed and Roboto Condensed (Settings > Guide card > Font).",
            "Arrow inside the guide card: Settings > Arrow and travel can put the arrow in the card instead of on its own on screen.",
            "Flight paths now count on every game language: on a Russian (or any non-English) client, flight paths you learn are recognised again.",
            "A \"Fly to\" step for a flight path you don't have no longer sends you to the flight master: the arrow points where you're going, and the card names the nearest flight path you do have (Southshore for Aerie Peak).",
            "Map and minimap pins for about 330 NPCs near zone borders are in the right zone again (Gwennyth Bly'Leggonde in Auberdine was shown in Felwood, the Darkshire NPCs in Deadwind Pass).",
            "A breadcrumb quest you can no longer get (you took the quest it leads to first) no longer holds up the step, for example Eagan Peltskinner in Northshire.",
            "Targets list: every objective's mob gets a row before any rares, and the list holds 6 (the Redridge Thrashers were pushed off).",
            "Alliance: Night Elves who skipped Washed Ashore in Teldrassil get it in Darkshore. Rogues do their class quests before the boat to Auberdine at the end of Westfall. Tooga's escort in Tanaris is optional. Daily Delivery in the Wetlands is skipped once Young Crocolisk Skins is turned in (the game won't offer it then). No more second Soothing Spices in Southshore. The Feralas History book is on the floor at the back of the room.",
            "Horde: Gadgetzan Water Survey is offered in Gadgetzan in 46-48 Tanaris. Warlocks pick either acolyte's quest in Ratchet. Trollbane in Grom'gol is optional.",
        },
    },
    {
        version = "2.0.9", date = "2026-11",
        changes = {
            "Arrow: no more spinning or turning back at zone borders on trips to another zone. Once you reach a border or flight master on the way, the arrow moves on and no longer points back at it.",
            "Flight paths: OpenXP no longer thinks you have flight paths you've never been to (a Human was told to fly to Thelsamar). Open any flight master's map once and wrong ones are cleared.",
            "A flight path you pick up away from its guide step now counts, so trips use it.",
            "Alliance 17-21: with the Ironforge flight path, Humans and Night Elves fly to Ironforge from Thelsamar instead of walking through Dun Morogh.",
            "Alliance 11-17 Westfall: the Goretusk Snouts are an \"as you go\" step, so you head straight to Sentinel Hill. Molsen Farm no longer waits for all the Golem Isosprings: finish any you're missing by Furlbrow's farm later.",
            "Alliance 43-45 Feralas: the level 47-48 Rage Scar yetis are optional. Grind to 44 on the level 44 bears and Feral Scar Yetis instead, and the Pristine Yeti Hide step only shows if one drops.",
        },
    },
    {
        version = "2.0.8", date = "2026-11",
        changes = {
            "Priests only see their own race's spell quest: a Human priest is no longer sent to Ironforge for the Gnomes' Confounding Flash (and the same for every race's class quests that only one race can take).",
            "Starting in another race's zone no longer costs you class quests: Night Elf and Skyborne druids get Bear Form, hunters their first pet, shamans Call of Earth and Fire, and warlocks their Imp and Voidwalker, at the end of that starting zone.",
            "Human 1-11 Elwynn: the Stonefield Farm step waits for 4 Shiny Red Apples, and their tooltip says to keep them for the Applejack Still.",
            "Horde 50-51: Betrayed from Belgrom Rockmaul in Orgrimmar is optional, so the step moves on when he doesn't offer it.",
            "Nameplate markers on friendly NPCs (name only, no health bar) sit right after the name again, instead of floating off to the side.",
            "\"As you go\" steps you've walked past (Westfall's livers, vulture meat and bandanas) stay open beside the current step until you have the items, instead of showing as done.",
            "Hand-ins of quests the guide only picks up if you get them (Westfall's second Harvesting the Harvesters, Connor Rivers' James Hyal, and others) no longer hold the step when you don't have them.",
            "Event and escort quests (Winterhoof Cleansing, Freed from the Hive) count as done when the game says they're complete, even if their objective line never ticks.",
            "Non-English game clients: setting your hearthstone counts on \"Set your Hearthstone\" steps (the inn names never matched).",
            "Darkshore 15-19: the Rabid Thistle Bears to capture for Plagued Lands are highlighted.",
            "/oxp lock locks or unlocks the card, arrow, buttons and timers. Settings > Buttons and timers > Raid markers on people too: off puts markers on mobs only.",
        },
    },
    {
        version = "2.0.7", date = "2026-11",
        changes = {
            "No more \"You don't have this quest yet\" on steps that tell you to pick the quest up, or on bounties you hand in straight away.",
            "No more asking you to do quest chains the guide never sends you on. If the quest giver doesn't offer the quest, the guide quietly moves on (/oxp catchup lists what was passed over).",
            "Flight timer: back under the guide card, and Shift-drag moves it (Settings > Buttons and timers puts it back). Flights with stops on the way now add up each leg, and all flight times are closer to WoW Forever's real ones.",
            "Find my place no longer jumps to a section above your level just because a few of its quests are in your log (a level 19 could end up in 22-25).",
            "\"Train your new spells\" steps lead the arrow to your own class trainer and name them (a priest's arrow stayed on Deputy Willem).",
            "A \"Fly to\" step for a flight path you don't have yet says so, so you go there another way and pick it up.",
            "Human 1-11 Elwynn: Rest and Relaxation is picked up on the way to Goldshire instead of before going back behind the Abbey.",
        },
    },
    {
        version = "2.0.6", date = "2026-11",
        changes = {
            "No more stutter in Undercity (and other cities with their own map) when the step is out in the zone: the arrow no longer searches for a way there every second.",
            "Picking a guide you haven't started puts you past the quests you've already done, like Find my place does.",
            "Group quest steps say GROUP QUEST in their title, so you can see at a glance that you can skip them alone.",
            "New: Make room for loot (Settings > Automation, off by default). When your bags are full, your next click deletes your cheapest grey item. There's also a key for it in Key Bindings > OpenXP.",
            "Horde Stranglethorn: the Some Assembly Required turn-in says where the Snapjaw Crocolisks are if you don't have the skins yet.",
        },
    },
    {
        version = "2.0.5", date = "2026-11",
        changes = {
            "The arrow no longer spins in circles near the spot: it keeps pointing the way along the walk.",
            "Quest icons (Settings > Maps): Auto now shows Questie's icons only where Questie is actually showing them (map, minimap, each icon type) and OpenXP's everywhere else, so hiding Questie no longer leaves no icons. New choices: OpenXP, Questie, Off.",
            "Long steps show every line again: the card cut off everything after the 8th line (a quest pickup could be hidden).",
            "A \"take it if you find it\" pickup (like a quest from a rare's drop) no longer holds a step once the rest of the step is done.",
            "Closing the world map with the mouse on an icon no longer leaves the icon and its tooltip in the middle of the screen.",
            "Malin's Request in Stormwind is optional now.",
            "New: pick another race's starting zone. Pick a guide > Leveling > Other races' starting zones.",
            "Raid markers are back: clicking a name in the targets list also marks it (star for people, skull for mobs). Settings > Buttons and timers > Raid markers.",
            "The sword and loot icons on nameplates now sit to the right of the health bar, so raid markers never cover them.",
            "Talking to a quest giver with several quests: a quest you have but haven't finished is no longer opened, so the quests to take next show up.",
        },
    },
    {
        version = "2.0.4", date = "2026-11",
        changes = {
            "Sell junk is back: at a vendor, OpenXP sells your grey items (never quest items or items the guide still needs). Settings > Automation > Sell junk.",
            "Hiding the guide with the minimap button (or /oxp card) now hides the arrow and the targets list too.",
            "New setting: Group quests (Settings > Guides). Off: elite group quests are never shown, even once you have one.",
            "New: distance under the arrow in meters (Settings > Arrow and travel > Distance in).",
            "New: Point straight at the spot (Settings > Arrow and travel): a straight line instead of following the walking path.",
            "The flight you need is circled on the flight master's map, including the first flight of Getting there.",
            "As a ghost, the arrow now leads you back to your corpse (Settings > Arrow and travel > Point at my corpse).",
            "Fixed item lookups on WoW Forever's client: the quest item button finds quest items in all your bags again (including a fifth bag).",
            "New: /oxp junk shows which grey items Sell junk would sell, and why it keeps the others.",
        },
    },
    {
        version = "2.0.3", date = "2026-11",
        changes = {
            "Fixed high CPU use and stutter in busy places like cities (from 2.0.2): the quest item button no longer refreshes every time the game loads another player's gear.",
        },
    },
    {
        version = "2.0.2", date = "2026-11",
        changes = {
            "/ginvite and other protected slash commands work again with OpenXP on.",
            "The quest tracker (Blizzard's and Questie's) is shown again by default, and Questie's tracker stays the way you set it. Hide them in Settings > Extras.",
            "Your 1.x quest, gossip, flight timer, targets and minimap button settings now come over too. Auto-flight is off by default (turn it on in Settings > Automation).",
            "Class quests now sit in the guide where you reach their level, instead of all at the start of the chain (no more level 36 quests in Hillsbrad at 29).",
            "The arrow plans trips again (flights, boats, hearth) when no walking path leads to the next zone.",
            "The quest item button finds quest items in your bags, updates as soon as the game knows the item, and keeps your 1.x key binding.",
            "Stormwind's flight master is marked in the right place. Horde Stranglethorn: the Bloodsail fight is on the second Booty Bay stop. Alliance Wetlands: no early Fiora Longears pickup.",
            "Settings: 'Target button' is now 'Targets list'. Quest chains pick the quest meant for your class. No more errors from units whose names the game hides.",
        },
    },
    {
        version = "2.0.1", date = "2026-11",
        changes = {
            "Map icons for Forever's new quests: loot piles, objects and mobs for about 220 quest objectives that had no icons before (Spoils of War's timber and iron in Menethil Harbor, for one).",
            "The route line no longer takes a long detour where no walking path was made for a leg (Whelgar's Excavation Site in the Wetlands went round by Thelgen Rock): it joins the walking path to that spot instead.",
            "The card's icons (the step list button, the buttons along the bottom and the step marks) now grow with Settings > Text size, and the step list button is as big as the others.",
            "/oxp feedback has a new Support OpenXP section with a link to the Patreon. OpenXP stays free, and every feature is for everyone.",
        },
    },
    {
        version = "2.0.0", date = "2026-11",
        changes = {
            "OpenXP 2.0: a rebuilt addon with a new engine, a new guide card and a new arrow. No RestedXP code or guides are left; OpenXP is now GPL-3.0.",
            "One leveling route from 1 to 60 for every race and both factions, adapted from PoleStar's guides, with your class quests merged in where you reach their level.",
            "Coming from 1.x: your card, font, arrow, map and automation settings, flight paths and dungeon guide progress come with you. The 1.x 21-60 guides are gone, so a character that was leveling is placed on the new route from its quest log (Find my place moves you again any time).",
            "Want to finish a character on the old route? OpenXP 1.3.66 stays under Files on CurseForge. Your 1.x settings and progress are kept, so going back finds them as you left them.",
            "A new guide card that keeps its size, with skins (Midnight, Minimal, Glass, Classic, Ember, Forest), a background slider and a step list to see and jump between steps.",
            "A new arrow (five styles) that follows walking paths when OpenXP Navigation is turned on, and never points back at a waypoint you've passed.",
            "Map and minimap quest icons and objective pins that work like Questie's, a Targets list with portraits, and a quest item button you can bind to a key.",
            "OpenXP has its own quest data, so it works without Questie. With Questie installed it also marks every spawn of the mobs you need.",
            "English only for now: translations come back in a later update.",
        },
    },
}

local f

local function Body(mode, lastSeen)
    local lines = {}
    if mode == "welcome" then
        lines[#lines + 1] = BLUE .. L("Welcome, adventurer!") .. "|r"
        lines[#lines + 1] = ""
        lines[#lines + 1] = L("OpenXP is a free, community-made leveling guide for WoW Forever. Follow the arrow and the steps, and it takes you from quest to quest by the fastest route.")
        lines[#lines + 1] = ""
        lines[#lines + 1] = BLUE .. "•|r  " .. L("Already leveling? Find my place works out where you are from your level, zone and quests.")
        lines[#lines + 1] = BLUE .. "•|r  " .. L("Right-click the guide card or the minimap button for the menu.")
        lines[#lines + 1] = BLUE .. "•|r  " .. L("/oxp lists every command.")
        lines[#lines + 1] = ""
    end
    lines[#lines + 1] = BLUE .. L("What's new") .. "|r"
    for _, entry in ipairs(Welcome.CHANGELOG) do
        if lastSeen and entry.version == lastSeen then break end
        lines[#lines + 1] = ""
        lines[#lines + 1] = ("%s%s %s|r  |cFF9EA0B2%s|r"):format(BLUE, L("Version"), entry.version, entry.date)
        for _, change in ipairs(entry.changes) do lines[#lines + 1] = BLUE .. "•|r  " .. change end
    end
    return table.concat(lines, "\n")
end

local function Build()
    f = Style.Window("OpenXPWelcome", 480, 460, "OpenXP " .. tostring(OXP.version))
    f.logo:SetTexture(Style.LOGO_BIG)
    local panel = CreateFrame("Frame", nil, f, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", 16, -50)
    panel:SetPoint("BOTTOMRIGHT", -16, 90)
    Style.Backdrop(panel, C.panel, C.line)
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -10)
    scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(400, 10)
    scroll:SetScrollChild(content)
    f.body = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.body:SetPoint("TOPLEFT")
    f.body:SetWidth(400)
    f.body:SetJustifyH("LEFT")
    f.body:SetJustifyV("TOP")
    f.body:SetSpacing(3)
    Style.TextColor(f.body, C.text)
    f.content = content

    f.questie = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.questie:SetPoint("TOPLEFT", panel, "BOTTOMLEFT", 4, -8)
    f.questie:SetPoint("RIGHT", f, "RIGHT", -16, 0)
    f.questie:SetJustifyH("LEFT")

    -- With no guide loaded (a new install or character) this picks one for
    -- you. With a guide already loaded it only closes the window and shows
    -- the card: an update never moves you off the step you were on (Find my
    -- place / /oxp where still re-place you on purpose).
    local start = Style.DialogButton(f, L("Start leveling"), true)
    start:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -6, 14)
    start:SetScript("OnClick", function()
        f:Hide()
        if OXP.Engine.GetGuide() then
            if not OXP.settings.cardShown then OXP.Card.Toggle() end
        else
            OXP.SmartStart.Run(false)
        end
    end)
    f.start = start
    local later = Style.DialogButton(f, L("Close"), false)
    later:SetPoint("BOTTOMLEFT", f, "BOTTOM", 6, 14)
    later:SetScript("OnClick", function() f:Hide() end)
end

--- mode: "welcome" (first run) or "update"; lastSeen: the version seen last.
function Welcome.Show(mode, lastSeen)
    if not f then Build() end
    f.body:SetText(Body(mode or "welcome", lastSeen))
    f.content:SetHeight(f.body:GetStringHeight() + 10)
    f.start.label:SetText(OXP.Engine.GetGuide() and L("Continue leveling") or L("Start leveling"))
    if _G.QuestieLoader then
        f.questie:SetText(BLUE .. L("Questie is installed.") .. "|r " .. L("OpenXP adds its spawn marks for the mobs you need."))
    else
        f.questie:SetText(BLUE .. L("Questie is optional.") .. "|r " .. L("OpenXP has its own quest data; with Questie it can also mark every spawn of the mobs you need."))
    end
    f:Show()
end

OXP.OnReady(function()
    local seen = OXP.db.welcomeSeen
    if seen == OXP.version then return end
    OXP.db.welcomeSeen = OXP.version
    -- a new version starts with the card on screen
    OXP.settings.cardShown = true
    C_Timer.After(3, function() Welcome.Show(seen and "update" or "welcome", seen) end)
end)

OXP.AddCommand("welcome", "show the welcome and what's new window", function() Welcome.Show("update") end)
