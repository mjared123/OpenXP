-- Quest automation, each part its own setting; hold Shift to pause it:
--   auto accept    quests the loaded guide picks up
--   auto turn in   quests the loaded guide turns in, once they're complete,
--                  and (on by default) any other completed quest in your log
--   auto reward    take the reward when there is no choice (or only one);
--                  with "best reward" on, pick the choice that sells for most
--   skip gossip    pick a quest-giver's guide quest in the gossip window, or
--                  the only option when there is just one (never the
--                  innkeeper's "make this inn your home")
--   auto flight    on a "fly to" step, take that flight when the flight
--                  master's map opens
local _, OXP = ...
local L = OXP.L

local Auto = {}
OXP.Automation = Auto

local Engine = OXP.Engine
local LOOKAHEAD = 60

local function On(key)
    if IsShiftKeyDown and IsShiftKeyDown() then return false end
    if OXP.Paused() then return false end -- /oxp pause (GitHub #224)
    return OXP.settings[key] ~= false
end

-- Quests the loaded guide accepts / turns in, from the current step on (and
-- the steps just before it, in case you're a little ahead).
local function GuideQuests(kind)
    local out = {}
    local steps = Engine.GetSteps()
    local cur = Engine.GetPosition() or 1
    for pos = math.max(1, cur - 5), math.min(#steps, cur + LOOKAHEAD) do
        for _, g in ipairs(steps[pos].goals) do
            if g[1] == kind and g.quest then out[g.quest] = true end
        end
    end
    return out
end
Auto.GuideQuests = GuideQuests

-- Turn in this quest? The guide's own, and (setting "any completed quest",
-- on by default) any other quest in your log: quests the guide picked up
-- somewhere it doesn't turn them in, quests you took yourself.
-- Quests outside the guide are only turned in when that is safe to do
-- without asking: not a daily or weekly, and nothing to pay (gold or
-- currency). The guide's own quests are turned in as the route says.
local function Call(name, ...)
    local fn = _G[name]
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    return ok and v or nil
end

local function WindowAsksToPay()
    if (Call("QuestIsDaily") or Call("QuestIsWeekly")) then return true end
    if (tonumber(Call("GetQuestMoneyToGet")) or 0) > 0 then return true end
    if (tonumber(Call("GetNumQuestCurrencies")) or 0) > 0 then return true end
    return false
end

local function TurnInOK(id, inWindow)
    if not id then return false end
    if GuideQuests("turnin")[id] then return true end
    if not On("autoTurnIn") or OXP.settings.autoTurnInAny == false then return false end
    if not OXP.Quests.IsOnQuest(id) then return false end
    return not (inWindow and WindowAsksToPay())
end
Auto.TurnInOK = TurnInOK

local function QuestIdHere()
    return GetQuestID and GetQuestID() or nil
end

-- The quest window: offered, asking for items, or the reward
local pendingAcceptID

local function AcceptOfferedQuest(questID)
    AcceptQuest()
    Auto.last = "accept " .. questID
end

OXP.On("QUEST_DETAIL", function()
    pendingAcceptID = nil
    if not On("autoAccept") then return end
    local id = QuestIdHere()
    if not id or not GuideQuests("accept")[id] then return end
    if OXP.settings.autoAcceptWaitForSpoken ~= true then
        AcceptOfferedQuest(id)
        return
    end

    -- Let Spoken capture the offer before AcceptQuest closes it.
    pendingAcceptID = id
    OXP.Soon("AUTO_ACCEPT_QUEST", function()
        local questID = pendingAcceptID
        pendingAcceptID = nil
        if not questID or not On("autoAccept") or QuestIdHere() ~= questID then return end
        if OXP.Quests.IsOnQuest(questID) or not GuideQuests("accept")[questID] then return end
        AcceptOfferedQuest(questID)
    end)
end)

OXP.On("QUEST_FINISHED", function()
    pendingAcceptID = nil
end)

OXP.On("QUEST_PROGRESS", function()
    if not On("autoTurnIn") then return end
    local id = QuestIdHere()
    if TurnInOK(id, true) and IsQuestCompletable and IsQuestCompletable() then
        CompleteQuest()
        Auto.last = "complete " .. id
    end
end)

--- Which reward to take: 1 (or nil with no choice) when there is no real
--- choice, the best-selling choice when "best reward" is on, else false.
function Auto.RewardChoice()
    local n = GetNumQuestChoices and GetNumQuestChoices() or 0
    if n <= 1 then return n == 1 and 1 or nil end
    if OXP.settings.autoBestReward ~= true then return false end
    local best, bestPrice
    for i = 1, n do
        local link = GetQuestItemLink and GetQuestItemLink("choice", i)
        if not link then return false end -- item info not loaded yet: let the player choose
        local price = select(11, ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(link))
        if price == nil then return false end
        if not bestPrice or price > bestPrice then best, bestPrice = i, price end
    end
    return best
end

OXP.On("QUEST_COMPLETE", function()
    if not On("autoTurnIn") or not On("autoReward") then return end
    local id = QuestIdHere()
    if not TurnInOK(id, true) then return end
    local choice = Auto.RewardChoice()
    if choice == false then
        -- a real choice: the window stays open for you
        if Auto.noted ~= id then
            Auto.noted = id
            OXP.Print(OXP.L("Pick your reward to turn in this quest."))
        end
        Auto.last = "choose " .. id
        return
    end
    GetQuestReward(choice or 1)
    Auto.last = "reward " .. id .. " " .. tostring(choice)
end)

------------------------------------------------------------------------
-- Gossip: the quest-giver's options
------------------------------------------------------------------------

local function Gossip() return C_GossipInfo end

local function Lists()
    local G = Gossip()
    local active, available = {}, {}
    if G and G.GetActiveQuests then
        for _, q in ipairs(G.GetActiveQuests() or {}) do active[#active + 1] = q end
        for _, q in ipairs(G.GetAvailableQuests() or {}) do available[#available + 1] = q end
    end
    return active, available
end

local function Options()
    local G = Gossip()
    if G and G.GetOptions then return G.GetOptions() or {} end
    return {}
end

OXP.On("GOSSIP_SHOW", function()
    if not On("skipGossip") then return end
    local G = Gossip()
    local active, available = Lists()
    local turnins, accepts = GuideQuests("turnin"), GuideQuests("accept")
    -- With several quests at one NPC: the guide's finished quests first,
    -- then the guide's next quest to take, and only then any other finished
    -- quest, so a quest that won't be turned in (a daily, one that costs
    -- money) never hides the next one to take. Auto turn in off: finished
    -- quests are left for you.
    local turnIn = On("autoTurnIn")
    for _, q in ipairs(active) do
        if turnIn and q.isComplete and turnins[q.questID] then
            G.SelectActiveQuest(q.questID)
            Auto.last = "gossip turnin " .. q.questID
            return
        end
    end
    for _, q in ipairs(available) do
        if accepts[q.questID] then
            G.SelectAvailableQuest(q.questID)
            Auto.last = "gossip accept " .. q.questID
            return
        end
    end
    for _, q in ipairs(active) do
        local repeats = q.repeatable or (q.frequency and q.frequency ~= 0)
        if turnIn and q.isComplete and not repeats and TurnInOK(q.questID) then
            G.SelectActiveQuest(q.questID)
            Auto.last = "gossip turnin " .. q.questID
            return
        end
    end
    if #active == 0 and #available == 0 then
        local opts = Options()
        if #opts == 1 and opts[1].type ~= "binder" and G.SelectOption then
            G.SelectOption(opts[1].gossipOptionID or 1)
            Auto.last = "gossip option"
        end
    end
end)

-- A quest-giver with only quests to offer (no gossip): the old greeting window
OXP.On("QUEST_GREETING", function()
    if not On("skipGossip") then return end
    local turnins, accepts = GuideQuests("turnin"), GuideQuests("accept")
    -- the window only gives titles; the game's and our data's can differ in
    -- case and punctuation ("The Excavation Team" / "the Excavation Team")
    local function key(s) return s and s:lower():gsub("[%p%s]+", " "):gsub("^ ", ""):gsub(" $", "") end
    local function same(id, title)
        local k = key(title)
        return k ~= nil and (key(OXP.QuestDB.QuestName(id)) == k or key(OXP.Quests.GetTitle(id)) == k)
    end
    local function idOf(title)
        for id in pairs(turnins) do if same(id, title) then return id end end
        for id in pairs(accepts) do if same(id, title) then return id end end
    end
    -- same order as the gossip window: the guide's finished quests, the
    -- guide's next quest to take, then any other finished quest. Never one
    -- still in progress: that opened its "not done yet" page every time and
    -- the next quest was never offered (Matt, 2026-11-25).
    local turnIn = On("autoTurnIn")
    local any = turnIn and OXP.settings.autoTurnInAny ~= false
    local nActive = GetNumActiveQuests and GetNumActiveQuests() or 0
    local function ready(i)
        local title, isComplete = GetActiveTitle(i)
        local id = idOf(title)
        return isComplete == true or isComplete == 1 or (id ~= nil and OXP.Quests.IsComplete(id)), id
    end
    for i = 1, nActive do
        local ok, id = ready(i)
        if turnIn and ok and id and turnins[id] then
            SelectActiveQuest(i)
            return
        end
    end
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local id = idOf(GetAvailableTitle(i))
        if id and accepts[id] then
            SelectAvailableQuest(i)
            return
        end
    end
    for i = 1, nActive do
        local ok, id = ready(i)
        if any and ok and not (id and turnins[id]) then
            SelectActiveQuest(i)
            return
        end
    end
end)

------------------------------------------------------------------------
-- A quest the giver doesn't offer: when our data says an earlier quest in
-- its chain is missing, the guide passes over its steps quietly instead of
-- asking you to do a chain you've never heard of (CurseForge 2026-11-25,
-- Matt's pick). Only the giver's own window counts as proof: our data is
-- wrong for some quests. Works with the automation settings off too.
------------------------------------------------------------------------

--- The quests the current steps want you to pick up and don't have yet.
local function WantedHere()
    local out = {}
    local steps = Engine.GetSteps()
    for _, pos in ipairs(Engine.GetActive() or {}) do
        for _, g in ipairs(steps[pos] and steps[pos].goals or {}) do
            if g[1] == "accept" and g.quest and not OXP.Quests.IsOnQuest(g.quest)
                and not OXP.Quests.IsTurnedIn(g.quest) then
                out[#out + 1] = g.quest
            end
        end
    end
    return out
end

-- Does NPC `npcId` give quest `id` (by our data)?
local function GivesQuest(npcId, id)
    local q = npcId and OXP.QuestDB.Get("Quest", id)
    for _, n in ipairs(q and type(q.startedBy) == "table" and q.startedBy[1] or {}) do
        if n == npcId then return true end
    end
    return false
end

--- Talking to `npcId`, which offers the quests in `offered` (id -> true)
--- and the titles in `titles` (lower case -> true): note the guide's quests
--- it gives but didn't offer while an earlier quest is missing. Returns how
--- many were noted.
function Auto.NoteNotOffered(npcId, offered, titles)
    if not npcId then return 0 end
    local DB = OXP.QuestDB
    local noted = 0
    for _, id in ipairs(WantedHere()) do
        local name = DB.QuestName(id)
        local shown = offered[id] or (name and titles[name:lower()])
        local missing = not shown and GivesQuest(npcId, id) and DB.Blocked(id)
        -- an earlier quest you carry, about to be handed in here, isn't missing
        -- (Investigate Echo Ridge before Skirmish at Echo Ridge: GitHub #227)
        if missing and not OXP.Quests.IsOnQuest(missing) then
            OXP.char.notOffered = OXP.char.notOffered or {}
            OXP.char.notOffered[id] = true
            noted = noted + 1
        end
    end
    if noted > 0 then
        OXP.Send("QUESTS_CHANGED")
    end
    return noted
end

local function TalkingTo()
    local guid = OXP.Util.UnitGUID("npc")
    return guid and OXP.Tooltips and OXP.Tooltips.NpcIdOf(guid)
end

OXP.On("GOSSIP_SHOW", function()
    local offered, titles = {}, {}
    local _, available = Lists()
    for _, q in ipairs(available) do
        if q.questID then offered[q.questID] = true end
        if q.title then titles[q.title:lower()] = true end
    end
    pcall(Auto.NoteNotOffered, TalkingTo(), offered, titles)
end)
OXP.On("QUEST_GREETING", function()
    local titles = {}
    for i = 1, (GetNumAvailableQuests and GetNumAvailableQuests() or 0) do
        local t = GetAvailableTitle(i)
        if t then titles[t:lower()] = true end
    end
    pcall(Auto.NoteNotOffered, TalkingTo(), {}, titles)
end)

------------------------------------------------------------------------
-- Auto-flight: the flight master's map opens while the step says "fly to"
-- somewhere: take that flight (Settings > Automation > Fly to the step's
-- flight master; hold Shift while talking to choose yourself).
------------------------------------------------------------------------

--- The flight the shown steps want: the fly goal still to do, or nil.
function Auto.WantedFlight()
    local steps = Engine.GetSteps()
    for _, pos in ipairs(Engine.GetActive()) do
        local step = steps[pos]
        for _, g in ipairs(step and step.goals or {}) do
            if g[1] == "fly" and g.name and OXP.Goals.State(g, step.marks) == "todo" then return g end
        end
    end
end

--- The first flight of the card's "Getting there" (the way to a step in
--- another zone): { name = "Stormwind", travel = true }, or nil.
function Auto.TravelFlight()
    local T = OXP.Travel
    local fly = T and T.lastFly
    local now = GetTime and GetTime() or 0
    if fly and now - (fly.at or 0) < 60 then return { name = fly.name, travel = true } end
end

--- The taxi map node for the wanted flight: index, name; nil when the
--- step has no flight, the node isn't on this map or can't be flown to.
function Auto.FlightNode(orTravel)
    local g = Auto.WantedFlight() or (orTravel and Auto.TravelFlight())
    if not g then return nil end
    for i = 1, (NumTaxiNodes and NumTaxiNodes() or 0) do
        local name = TaxiNodeName(i)
        local kind = TaxiNodeGetType and TaxiNodeGetType(i)
        if kind == "REACHABLE" and OXP.World.SameFlightPoint(name, g.name) then return i, name end
    end
    return nil, nil, g
end

function Auto.TakeFlight()
    if not On("autoFlight") or not Engine.GetGuide() then return false end
    local i, name, wanted = Auto.FlightNode()
    if not i then
        -- not on this flight master's map (not learned yet): you pick
        if wanted then OXP.Debug("auto flight: %s isn't on this map", tostring(wanted.name)) end
        return false
    end
    Auto.last = "fly " .. tostring(name)
    OXP.Print(OXP.L("Flying to %s (hold Shift when you talk to the flight master to choose yourself)."),
        (name:match("^([^,]+)") or name))
    TakeTaxiNode(i)
    return true
end

-- The step's flight circled on the flight master's map (GitHub #87), with
-- auto-flight off or on hold (Shift) too.
local mark
function Auto.MarkFlight()
    if mark then mark:Hide() end
    if not Engine.GetGuide() then return nil end
    -- the step's own flight, else the first flight of "Getting there"
    local i = Auto.FlightNode(true)
    local button = i and _G["TaxiButton" .. i]
    if not (button and CreateFrame) then return nil end
    if not mark then
        mark = CreateFrame("Frame", nil, button)
        -- a round ring with a soft glow (the arrow's own textures)
        local media = "Interface\\AddOns\\" .. OXP.name .. "\\Media\\Card\\"
        mark.glow = mark:CreateTexture(nil, "ARTWORK")
        mark.glow:SetAllPoints()
        mark.glow:SetTexture(media .. "arrive_glow")
        mark.glow:SetBlendMode("ADD")
        mark.glow:SetVertexColor(0.35, 0.72, 1, 0.8)
        mark.tex = mark:CreateTexture(nil, "OVERLAY")
        mark.tex:SetPoint("CENTER")
        mark.tex:SetSize(30, 30)
        mark.tex:SetTexture(media .. "ring")
        mark.tex:SetVertexColor(0.35, 0.72, 1)
    end
    mark:SetParent(button)
    mark:ClearAllPoints()
    mark:SetPoint("CENTER", button, "CENTER", 0, 0)
    -- the button can still be 0 wide right as the map opens: never smaller than 40
    local w, h = button:GetWidth() or 0, button:GetHeight() or 0
    mark:SetSize(math.max(44, w * 2.6), math.max(44, h * 2.6))
    mark:SetFrameStrata("DIALOG")
    mark:SetFrameLevel(button:GetFrameLevel() + 5)
    mark:Show()
    Auto.marked = i
    return i
end
OXP.On("TAXIMAP_CLOSED", function()
    if mark then mark:Hide() end
    Auto.marked = nil
end)

OXP.On("TAXIMAP_OPENED", function()
    local fly = On("autoFlight")
    local took = false
    -- the map's nodes are there when it opens; if not yet, a moment later
    if (NumTaxiNodes and NumTaxiNodes() or 0) > 0 then
        took = fly and Auto.TakeFlight()
        if took then return end
    end
    -- the circle waits a moment: the game lays out the map's buttons after
    -- this event, and a mark made before that sits on a 0-size button
    if C_Timer and C_Timer.After then
        local tries = 0
        local function Try()
            if TaxiFrame and TaxiFrame.IsShown and not TaxiFrame:IsShown() then return end
            tries = tries + 1
            if tries == 1 and fly and not took and Auto.TakeFlight() then return end
            local ok, marked = pcall(Auto.MarkFlight)
            -- the way there may still be being worked out: keep looking a few seconds
            if not (ok and marked) and tries < 16 then C_Timer.After(0.5, Try) end
        end
        C_Timer.After(0.2, Try)
    else
        pcall(Auto.MarkFlight)
    end
end)

------------------------------------------------------------------------
-- Sell junk (2.0.4; 1.x did this and 2.0 had lost it, CurseForge
-- 2026-11-24): at a vendor, sell the grey items in your bags. Never a quest
-- item, an item with no sell price, or one the guide still needs.
------------------------------------------------------------------------

local SELL_GAP = 0.2   -- seconds between items (the vendor drops sales sent faster)
local SELL_MAX = 80    -- items per visit, at most
local SELL_WAIT = 0.3  -- seconds after the vendor opens before the first sale

-- C_Item first: the global GetItemInfo may not exist on newer clients
local function ItemInfo(id)
    local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
    if f then return f(id) end
end

-- Items the loaded guide still wants you to have, from the current step on.
local function GuideItems()
    local out = {}
    local steps = Engine.GetSteps and Engine.GetSteps() or {}
    local cur = Engine.GetPosition and Engine.GetPosition() or 1
    for pos = math.max(1, cur), #steps do
        for _, g in ipairs(steps[pos].goals or {}) do
            if g.item then out[g.item] = true end
        end
    end
    return out
end

--- The grey items in your bags you can sell: { {bag, slot, id, price}, ... }.
function Auto.JunkInBags()
    local C = C_Container
    local slots = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots
    local idAt = (C and C.GetContainerItemID) or _G.GetContainerItemID
    local infoAt = (C and C.GetContainerItemInfo) or _G.GetContainerItemInfo
    local questAt = (C and C.GetContainerItemQuestInfo) or _G.GetContainerItemQuestInfo
    if not (slots and idAt and infoAt and ((C_Item and C_Item.GetItemInfo) or _G.GetItemInfo)) then return {} end
    local keep = GuideItems()
    local out = {}
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, (slots(bag) or 0) do
            local id = idAt(bag, slot)
            if id and not keep[id] then
                local quality, count, noValue
                local a, b, _, d, _, _, _, _, i = infoAt(bag, slot)
                if type(a) == "table" then
                    quality, count, noValue = a.quality, a.stackCount, a.hasNoValue
                else
                    count, quality, noValue = b, d, i
                end
                local q1, q2 = nil, nil
                if questAt then q1, q2 = questAt(bag, slot) end
                local isQuest = (type(q1) == "table" and (q1.isQuestItem or q1.questID)) or (type(q1) ~= "table" and (q1 or q2))
                local price = select(11, ItemInfo(id))
                if quality == 0 and not noValue and not isQuest and type(price) == "number" and price > 0 then
                    out[#out + 1] = { bag = bag, slot = slot, id = id, price = price * (count or 1) }
                end
            end
        end
    end
    return out
end

local selling = false
local atVendor = false
OXP.On("MERCHANT_CLOSED", function() atVendor = false end)

--- Sell the junk, one item every SELL_GAP seconds while the vendor is open.
function Auto.SellJunk()
    if selling then return end
    local junk = Auto.JunkInBags()
    if #junk == 0 then return end
    local use = (C_Container and C_Container.UseContainerItem) or _G.UseContainerItem
    if not use then return end
    selling = true
    local i, total, sold = 0, 0, 0
    local idAt = (C_Container and C_Container.GetContainerItemID) or _G.GetContainerItemID
    local last, tries = nil, 0
    local function Next()
        -- count the last sale only once the item has left the bag; try it once more if not
        if last then
            if idAt(last.bag, last.slot) == last.id then
                if tries == 0 and atVendor then
                    tries = 1
                    use(last.bag, last.slot)
                    if C_Timer and C_Timer.After then C_Timer.After(SELL_GAP, Next) return end
                end
            else
                total, sold = total + last.price, sold + 1
            end
            last, tries = nil, 0
        end
        i = i + 1
        local e = junk[i]
        if not atVendor or not e or i > SELL_MAX then
            selling = false
            if sold > 0 then
                local coins = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
                local money = coins and coins(total) or (total .. "c")
                print("|cFF5AB8FFOpenXP:|r " .. (sold == 1 and L("sold 1 junk item for %s.") or L("sold %d junk items for %s.")):format(sold == 1 and money or sold, money))
            end
            return
        end
        -- still the same item in that slot (you may have moved things)
        if idAt(e.bag, e.slot) == e.id then
            use(e.bag, e.slot)
            last = e
        end
        if C_Timer and C_Timer.After then C_Timer.After(SELL_GAP, Next) else Next() end
    end
    Next()
end

OXP.On("MERCHANT_SHOW", function()
    atVendor = true
    if not On("autoSellJunk") then return end
    -- give the vendor window a moment to be ready, like 1.x did
    if C_Timer and C_Timer.After then
        C_Timer.After(SELL_WAIT, function() if atVendor then Auto.SellJunk() end end)
    else
        Auto.SellJunk()
    end
end)

------------------------------------------------------------------------
-- Junk when your bags are full (GitHub #117, 1.x had it): delete the
-- cheapest grey item. The game only lets an add-on delete an item on a key
-- press or a click, so it's done by the "Delete cheapest junk" key, or
-- (Settings > Automation > "Make room for loot") on your next click in the
-- world after "Inventory is full".
------------------------------------------------------------------------

--- The grey item worth least (whole stack), as from Auto.JunkInBags.
function Auto.CheapestJunk()
    local best
    for _, e in ipairs(Auto.JunkInBags()) do
        if not best or e.price < best.price then best = e end
    end
    return best
end

--- Delete the cheapest junk item. Call only from a key press or a click.
function Auto.DeleteCheapestJunk(full)
    if GetCursorInfo and GetCursorInfo() then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    local e = Auto.CheapestJunk()
    if not e then
        if not full then print("|cFF5AB8FFOpenXP:|r " .. L("no junk to delete.")) end
        return false
    end
    local pickup = (C_Container and C_Container.PickupContainerItem) or _G.PickupContainerItem
    if not (pickup and DeleteCursorItem) then return false end
    local link = (C_Container and C_Container.GetContainerItemLink or _G.GetContainerItemLink)
    link = link and link(e.bag, e.slot) or ("item " .. e.id)
    pickup(e.bag, e.slot)
    DeleteCursorItem()
    print(("|cFF5AB8FFOpenXP:|r %s %s."):format(full and L("bags full, deleted") or L("deleted"), link))
    Auto.last = "delete " .. e.id
    return true
end

local roomWanted = false
OXP.On("UI_ERROR_MESSAGE", function(_, _, msg)
    if msg == (ERR_INV_FULL or "Inventory is full.") and On("autoDiscardJunk") then roomWanted = true end
end)

--- Your next click in the world after "Inventory is full".
function Auto.WorldClick()
    if not roomWanted then return end
    roomWanted = false
    if On("autoDiscardJunk") then Auto.DeleteCheapestJunk(true) end
end
if WorldFrame and WorldFrame.HookScript then
    WorldFrame:HookScript("OnMouseDown", function() Auto.WorldClick() end)
end
-- the key (Key Bindings > OpenXP > Delete cheapest junk item)
if CreateFrame then
    local key = CreateFrame("Button", "OpenXPDeleteJunkButton", UIParent)
    key:Hide()
    key:SetScript("OnClick", function() Auto.DeleteCheapestJunk(false) end)
end

--- /oxp junk: what "Sell junk" sees in your bags, and why an item is kept.
function Auto.JunkReport()
    local P = function(s) print("|cFF5AB8FFOpenXP:|r " .. s) end
    P((L("Sell junk is %s.")):format(OXP.settings.autoSellJunk == false and L("OFF (Settings > Automation)") or L("on")))
    local C = C_Container
    local slots = (C and C.GetContainerNumSlots) or _G.GetContainerNumSlots
    local idAt = (C and C.GetContainerItemID) or _G.GetContainerItemID
    local infoAt = (C and C.GetContainerItemInfo) or _G.GetContainerItemInfo
    local questAt = (C and C.GetContainerItemQuestInfo) or _G.GetContainerItemQuestInfo
    if not (slots and idAt and infoAt and ((C_Item and C_Item.GetItemInfo) or _G.GetItemInfo)) then
        P(L("can't read your bags on this client.")) return
    end
    local keep = GuideItems()
    local greys = 0
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, (slots(bag) or 0) do
            local id = idAt(bag, slot)
            if id then
                local a, b, _, d, _, _, _, _, i = infoAt(bag, slot)
                local quality, noValue
                if type(a) == "table" then quality, noValue = a.quality, a.hasNoValue
                else quality, noValue = d, i end
                local name, _, q2, _, _, _, _, _, _, _, price = ItemInfo(id)
                if quality == 0 or q2 == 0 then
                    greys = greys + 1
                    local q1, qq = nil, nil
                    if questAt then q1, qq = questAt(bag, slot) end
                    local isQuest = (type(q1) == "table" and (q1.isQuestItem or q1.questID)) or (type(q1) ~= "table" and (q1 or qq))
                    local why = {}
                    if quality ~= 0 then why[#why + 1] = "bag says quality " .. tostring(quality) end
                    if keep[id] then why[#why + 1] = L("the guide needs it") end
                    if noValue then why[#why + 1] = L("no sell value") end
                    if isQuest then why[#why + 1] = L("quest item") end
                    if type(price) ~= "number" then why[#why + 1] = "item info not loaded"
                    elseif price <= 0 then why[#why + 1] = L("price 0") end
                    P(("%s (%d): %s"):format(name or "?", id, #why == 0 and L("would sell") or (L("kept, ") .. table.concat(why, ", "))))
                end
            end
        end
    end
    if greys == 0 then P("no grey items in your bags.") end
end

OXP.AddCommand("junk", "show what Sell junk would sell", function() Auto.JunkReport() end)
