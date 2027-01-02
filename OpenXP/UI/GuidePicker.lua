-- Two things live here:
--   the menu      a small list from the card's menu button (also right-click
--                 on the card, minimap right-click): pick a guide, find your
--                 place, skipped chains, settings, feedback, what's new
--   Pick a guide  a window with every guide your character can use,
--                 grouped and sorted by level, a search box, the guide
--                 you're on highlighted, a details pane and one Start button
local _, OXP = ...

local Picker = {}
OXP.GuidePicker = Picker

local Style, L, Text = OXP.Style, OXP.L, OXP.Text
local C, S = Style.C, Style.S
local fmt = string.format

---------------------------------------------------------------------------
-- The menu
---------------------------------------------------------------------------

local MENU_W, ROW_H = 240, 30
local menu, rows = nil, {}

local function MenuRow(i)
    local row = rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, menu)
    row:SetHeight(ROW_H)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    Style.Fill(row.hl, { 1, 1, 1 }, 0)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(14, 14)
    row.icon:SetPoint("LEFT", 12, 0)
    row.text = Style.Text(row, 13, C.text)
    row.text:SetPoint("LEFT", 34, 0)
    row.text:SetPoint("RIGHT", -12, 0)
    row.text:SetWordWrap(false)
    row.extra = Style.Text(row, 11, C.faint)
    row.extra:SetPoint("RIGHT", -12, 0)
    row.extra:SetJustifyH("RIGHT")
    row.line = Style.Divider(row)
    row.line:SetPoint("BOTTOMLEFT", 10, 0)
    row.line:SetPoint("BOTTOMRIGHT", -10, 0)
    row:SetScript("OnEnter", function(self)
        if self.fn then
            Style.Fill(self.hl, { 1, 1, 1 }, 0.07)
            self.text:SetTextColor(1, 1, 1)
            Style.Tint(self.icon, C.blue)
        end
    end)
    row:SetScript("OnLeave", function(self)
        Style.Fill(self.hl, { 1, 1, 1 }, 0)
        Style.TextColor(self.text, self.header and C.faint or C.text)
        Style.Tint(self.icon, C.dim)
    end)
    row:SetScript("OnClick", function(self)
        if self.fn then
            menu:Hide()
            self.fn()
        end
    end)
    rows[i] = row
    return row
end

local function BuildMenu()
    menu = CreateFrame("Frame", "OpenXPMenu", UIParent, "BackdropTemplate")
    Style.Backdrop(menu, C.bgSolid, C.borderStrong)
    menu:SetFrameStrata("DIALOG")
    menu:SetWidth(MENU_W)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    tinsert(_G.UISpecialFrames, "OpenXPMenu")
    menu.logo = menu:CreateTexture(nil, "ARTWORK")
    menu.logo:SetTexture(Style.LOGO)
    menu.logo:SetSize(18, 18)
    menu.logo:SetPoint("TOPLEFT", 12, -10)
    menu.title = Style.Text(menu, 13, { 1, 1, 1 })
    menu.title:SetPoint("LEFT", menu.logo, "RIGHT", 8, 0)
    menu.title:SetText("OpenXP")
    menu.guide = Style.Text(menu, 11, C.dim)
    menu.guide:SetPoint("TOPLEFT", 12, -34)
    menu.guide:SetPoint("RIGHT", menu, "RIGHT", -12, 0)
    menu.guide:SetWordWrap(false)
    menu.line = Style.Divider(menu)
    menu.line:SetPoint("TOPLEFT", 1, -54)
    menu.line:SetPoint("TOPRIGHT", -1, -54)
    Style.Shadow(menu)
    -- A click anywhere outside the menu closes it (Escape already does,
    -- through UISpecialFrames). The game sends GLOBAL_MOUSE_DOWN for every
    -- mouse button press, wherever it lands (world, other frames); while the
    -- menu is open we also watch the buttons ourselves each frame, in case a
    -- client doesn't send that event. A press over the menu (its rows) is
    -- left alone. The click that opened it was a button release, so it
    -- doesn't count.
    local function OutsideClick()
        if menu:IsShown() and not menu:IsMouseOver() then menu:Hide() end
    end
    Picker.OutsideClick = OutsideClick
    menu:SetScript("OnEvent", function(_, event)
        if event == "GLOBAL_MOUSE_DOWN" then OutsideClick() end
    end)
    local wasDown = false
    local function AnyDown()
        if not IsMouseButtonDown then return false end
        return IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton") or IsMouseButtonDown("MiddleButton")
    end
    menu:SetScript("OnUpdate", function()
        local down = AnyDown() and true or false
        if down and not wasDown then OutsideClick() end
        wasDown = down
    end)
    menu:HookScript("OnShow", function(self) -- Hook: Style.Shadow hooked these too
        wasDown = AnyDown() and true or false
        pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:HookScript("OnHide", function(self)
        pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN")
    end)
    menu:Hide()
end

-- entries: { text, icon, fn, extra }
local function FillMenu(entries)
    local g = OXP.Engine.GetGuide()
    menu.guide:SetText(g and (L("On: ") .. Text.Strip(g.name)) or L("No guide loaded"))
    for i = 1, math.max(#entries, #rows) do
        local e = entries[i]
        local row = e and MenuRow(i) or rows[i]
        if e then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 1, -56 - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", -1, -56 - (i - 1) * ROW_H)
            row.text:SetText(e.text)
            Style.TextColor(row.text, C.text)
            row.icon:SetTexture(Style.TEX .. (e.icon or "next"))
            Style.Tint(row.icon, C.dim)
            row.extra:SetText(e.extra or "")
            row.line:SetShown(i < #entries)
            row.fn = e.fn
            row:Show()
        elseif row then
            row:Hide()
        end
    end
    menu:SetHeight(56 + #entries * ROW_H + 6)
end

function Picker.MenuEntries()
    return {
        { text = L("All steps"), icon = "steps", extra = L("this guide"), fn = function() if OXP.Card then OXP.Card.ToggleStepList() end end },
        { text = L("Pick a guide"), icon = "menu", extra = L("all guides"), fn = function() Picker.ShowGuides() end },
        { text = L("Find my place"), icon = "target", fn = function() OXP.SmartStart.Run(false) end },
        { text = L("Skipped quest chains"), icon = "travel", fn = function() OXP.SmartStart.ShowCatchUp() end },
        { text = L("Settings"), icon = "gear", fn = function() OXP.Settings.Show() end },
        { text = L("Feedback and bugs"), icon = "pointer", fn = function() OXP.Feedback.Show() end },
        { text = L("What's new"), icon = "check", fn = function() OXP.Welcome.Show("update") end },
    }
end

--- Where the menu opens: "cursor" (a right-click: its top-left corner at
--- the mouse, kept on screen), a frame (above it, a button's menu), or
--- where it was last.
function Picker.Show(anchor)
    if not menu then BuildMenu() end
    FillMenu(Picker.MenuEntries())
    if anchor == "cursor" and GetCursorPosition then
        local x, y = GetCursorPosition()
        local scale = menu:GetEffectiveScale() or 1
        x, y = x / scale, y / scale
        local h = menu:GetHeight() or 200
        local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
        -- open down and right from the mouse; flip when that would leave the screen
        local point = (y - h < 0) and "BOTTOM" or "TOP"
        point = point .. ((x + MENU_W > sw) and "RIGHT" or "LEFT")
        menu:ClearAllPoints()
        menu:SetPoint(point, UIParent, "BOTTOMLEFT", x, math.min(y, sh))
    elseif anchor then
        menu:ClearAllPoints()
        menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 4)
    elseif not menu:GetPoint() then
        menu:SetPoint("CENTER")
    end
    Style.Fade(menu, true, 0.12)
end

function Picker.Toggle(anchor)
    if menu and menu:IsShown() then
        menu:Hide()
        return
    end
    Picker.Show(anchor)
end

Picker.menuFrame = function() return menu end

---------------------------------------------------------------------------
-- Pick a guide
---------------------------------------------------------------------------

local WIN_W, WIN_H, LIST_W = 820, 600, 340
local LIST_ROW, LIST_HEAD = 40, 30
local win
local selected        -- the guide shown in the details pane
local query = ""

-- "NightElf" -> "Night Elf" (another race's starting zone, GitHub #106)
local RACE_NAMES = { NightElf = "Night Elf", Scourge = "Undead", Undead = "Undead" }
local function RaceName(race)
    return L(RACE_NAMES[race] or race)
end

local function Zone(g)
    local name = Text.Strip(g.name or "")
    name = name:gsub("^%d+%s*%-%s*%d+%s+", "")
    local race = OXP.Registry.OtherStart(g)
    if race then name = fmt(L("%s (%s start)"), name, RaceName(race)) end
    return name
end

local function Range(g)
    if g.minLevel and g.maxLevel then return fmt("%d–%d", g.minLevel, g.maxLevel) end
    -- a profession guide: skill ("1-300 Tailoring"), shown dim, never a level
    if g.minSkill and g.maxSkill then return fmt("%d–%d", g.minSkill, g.maxSkill) end
    return ""
end

--- The levels line of a guide's page: "Levels 21 to 22", or "Skill 1-300"
--- for a profession guide.
function Picker.LevelText(g)
    if g.minSkill then return fmt(L("Skill %d-%d"), g.minSkill, g.maxSkill or g.minSkill) end
    return g.minLevel and fmt(L("Levels %d to %d"), g.minLevel, g.maxLevel or g.minLevel) or ""
end

--- Copper an hour as "12g" or "45s".
function Picker.Money(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper >= 10000 then return fmt("%dg", math.floor(copper / 10000 + 0.5)) end
    if copper >= 100 then return fmt("%ds", math.floor(copper / 100 + 0.5)) end
    return fmt("%dc", copper)
end

--- A gold guide's income lines (nil when it has none). Only a vendor value
--- is ever shown as money, never an auction price.
function Picker.IncomeText(g)
    local inc = g and g.income
    if type(inc) ~= "table" then return nil end
    local lines = {}
    if tonumber(inc.vendor) and inc.vendor > 0 then
        lines[#lines + 1] = fmt(L("Income: about %s an hour (vendor value only)"), Picker.Money(inc.vendor))
    end
    if inc.auction then lines[#lines + 1] = L("May also give goods worth listing at the auction house") end
    return #lines > 0 and table.concat(lines, "\n") or nil
end

-- the names of a guide's sources (its `credits`), those the table knows
local function SourceNames(g)
    local out = {}
    for _, id in ipairs(type(g.credits) == "table" and g.credits or {}) do
        local c = OXP.Credits and OXP.Credits.Get(id)
        if c then out[#out + 1] = c.name .. (c.licence and (" (" .. c.licence .. ")") or "") end
    end
    return out
end

local RELEASE = { open = "Open on Forever", announced = "Announced, not open yet", unknown = "Not known to be open yet" }
local ORDER = { recorded = "Order from players' recorded play", matt = "Order picked by Matt",
                vote = "Order from a vote", scores = "Our estimate (from item scores)" }

--- What a raid, attunement, profession, gearing or gold guide's page says
--- about it (one line each): checked on, unconfirmed lines, raid size and
--- release, gearing order, income, sources. "" for other guides.
function Picker.GuideInfo(g)
    if not (g and OXP.Registry.IsTyped(g)) then return "" end
    local lines = {}
    local function add(s) if s and s ~= "" then lines[#lines + 1] = s end end
    if g.type == "raid" and tonumber(g.size) then add(fmt(L("%d players"), g.size)) end
    if (g.type == "raid" or g.type == "attunement") and g.release and RELEASE[g.release] then add(L(RELEASE[g.release])) end
    if g.type == "gearing" then
        add(table.concat({ g.spec and L(tostring(g.spec)) or nil, g.class and L(tostring(g.class)) or nil }, " "))
        if g.order and ORDER[g.order] then add(L(ORDER[g.order])) end
    end
    if g.asOf then add(fmt(L("Checked on %s"), tostring(g.asOf))) end
    local n = tonumber(g.unconfirmed) or 0
    if n > 0 then
        add("|cFF9EA3B3" .. (n == 1 and L("1 line not confirmed on Forever yet")
            or fmt(L("%d lines not confirmed on Forever yet"), n)) .. "|r")
    end
    add(Picker.IncomeText(g))
    if g.loop then add(L("A loop: it starts over at step 1 after the last step")) end
    local src = SourceNames(g)
    if #src > 0 then add(L("Sources: ") .. table.concat(src, ", ")) end
    return table.concat(lines, "\n")
end

-- "OpenXP Leveling (Alliance)" -> "OpenXP Leveling"
local function GroupTitle(name)
    return (tostring(name or ""):gsub("%s*%((%a+)%)%s*$", ""))
end

local function Percent(g)
    local done, total = OXP.Engine.GetProgress(g)
    if total <= 0 then return 0, 0, 0 end
    return math.floor(done / total * 100 + 0.5), done, total
end

---------------------------------------------------------------------------
-- Tabs: one per kind of guide (Leveling, Dungeons, ...), sections inside
---------------------------------------------------------------------------

-- "OpenXP Leveling (Alliance)" -> "Leveling"; "SoupEngine Test (Horde)" -> "SoupEngine Test";
-- SoupEngine's raid, attunement, profession, gearing and gold groups -> "Raids", ...
local TYPE_TABS = {
    ["SoupEngine Raids"] = "Raids", ["SoupEngine Attunements"] = "Attunements",
    ["SoupEngine Professions"] = "Professions", ["SoupEngine Gearing"] = "Gearing", ["SoupEngine Gold"] = "Gold",
}
local function TabLabel(group)
    local name = GroupTitle(group)
    if TYPE_TABS[name] then return L(TYPE_TABS[name]) end
    return (name:gsub("^OpenXP%s+", ""))
end

-- a section heading inside a tab: "OpenXP 1-20" -> "LEVELS 1-20"
local function SectionOf(g)
    if OXP.Registry.OtherStart(g) then return L("Other races' starting zones") end
    -- gearing guides: one section per spec
    if g.type == "gearing" and g.spec then return L(tostring(g.spec)) end
    local sub = g.subgroup and tostring(g.subgroup)
    local range = sub and sub:match("^OpenXP%s+(%d+%s*%-%s*%d+)$")
    if range then return fmt(L("Levels %s"), range) end
    return nil
end

--- The tabs for this character: { { key, label, guides = {...} }, ... } in
--- load order (a group of each faction is one tab).
function Picker.Tabs()
    local out, index = {}, {}
    for _, group in ipairs(OXP.Registry.Groups()) do
        local label = TabLabel(group.name)
        local tab = index[label]
        if not tab then
            tab = { key = label, label = label, guides = {} }
            index[label] = tab
            out[#out + 1] = tab
        end
        for _, g in ipairs(group.guides) do tab.guides[#tab.guides + 1] = g end
    end
    -- other races' starting zones, at the end of their tab (GitHub #106)
    for _, g in ipairs(OXP.Registry.All()) do
        local tab = OXP.Registry.OtherStart(g) and index[TabLabel(g.group)]
        if tab then tab.guides[#tab.guides + 1] = g end
    end
    -- gearing: each spec's guides together (in load order, specs in the
    -- order they first come)
    for _, tab in ipairs(out) do
        local first, pos = {}, {}
        for i, g in ipairs(tab.guides) do
            pos[g] = i
            if g.type == "gearing" and g.spec and not first[g.spec] then first[g.spec] = i end
        end
        if next(first) then
            table.sort(tab.guides, function(a, b)
                local ka = a.type == "gearing" and a.spec and first[a.spec] or pos[a]
                local kb = b.type == "gearing" and b.spec and first[b.spec] or pos[b]
                if ka ~= kb then return ka < kb end
                return pos[a] < pos[b]
            end)
        end
    end
    return out
end

local function Matches(g, search, level)
    if search == "" then return true end
    if level and g.minLevel and level >= g.minLevel and level <= (g.maxLevel or g.minLevel) then return true end
    return Zone(g):lower():find(search, 1, true) ~= nil or tostring(g.group):lower():find(search, 1, true) ~= nil
end

local function AddTabRows(out, tab, search, level, withTabName)
    local section, count = nil, 0
    local headerAt
    for _, g in ipairs(tab.guides) do
        if Matches(g, search, level) then
            local sec = SectionOf(g) or (withTabName and tab.label) or tab.label
            if withTabName and SectionOf(g) then sec = tab.label .. "  ·  " .. sec end
            if sec ~= section then
                section = sec
                out[#out + 1] = { header = sec, count = 0 }
                headerAt = #out
            end
            out[headerAt].count = out[headerAt].count + 1
            out[#out + 1] = { guide = g }
            count = count + 1
        end
    end
    return count
end

--- The list as rows: { header = text, count = n } and { guide = g }. With
--- search text (a zone, a group or a level inside the range), every tab is
--- searched; without, the tab `tabKey` (default: the open one).
function Picker.ListRows(search, tabKey)
    search = (search or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local level = tonumber(search)
    local out = {}
    local tabs = Picker.Tabs()
    if search ~= "" then
        for _, tab in ipairs(tabs) do AddTabRows(out, tab, search, level, #tabs > 1) end
        return out
    end
    local want = tabKey or Picker.tab
    local tab = tabs[1]
    for _, t in ipairs(tabs) do if t.key == want then tab = t end end
    if tab then AddTabRows(out, tab, "", nil, false) end
    return out
end

--- The tab a guide is in.
function Picker.TabOf(g)
    if not g then return nil end
    return TabLabel(g.group)
end

local function ForYourLevel(g)
    local lvl = OXP.Player.level or (UnitLevel and UnitLevel("player")) or 1
    return g.minLevel and lvl >= g.minLevel and lvl <= (g.maxLevel or g.minLevel)
end

local listRows = {}

local function ListRow(i)
    local row = listRows[i]
    if row then return row end
    local content = win.list.content
    row = CreateFrame("Button", nil, content)
    row.hl = row:CreateTexture(nil, "BACKGROUND")
    row.hl:SetAllPoints()
    Style.Fill(row.hl, { 1, 1, 1 }, 0)
    row.bar = row:CreateTexture(nil, "ARTWORK")
    row.bar:SetPoint("TOPLEFT", 0, -6)
    row.bar:SetPoint("BOTTOMLEFT", 0, 6)
    row.bar:SetWidth(3)
    Style.Fill(row.bar, C.blue)
    row.range = Style.Pill(row)
    row.range:SetPoint("LEFT", 14, 0)
    row.zone = Style.Text(row, 13, C.text)
    row.zone:SetPoint("LEFT", 74, 0)
    row.zone:SetPoint("RIGHT", -64, 0)
    row.zone:SetWordWrap(false)
    row.right = Style.Text(row, 11, C.faint)
    row.right:SetPoint("RIGHT", -14, 0)
    row.right:SetJustifyH("RIGHT")
    row.head = Style.Text(row, 11, C.faint)
    row.head:SetPoint("BOTTOMLEFT", 14, 7)
    row.headCount = Style.Text(row, 11, C.faint)
    row.headCount:SetPoint("BOTTOMRIGHT", -14, 7)
    row.headCount:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", function(self)
        if self.guide and self.guide ~= selected then Style.Fill(self.hl, { 1, 1, 1 }, 0.05) end
    end)
    row:SetScript("OnLeave", function(self) Picker.PaintRow(self) end)
    row:SetScript("OnClick", function(self)
        if self.guide then Picker.Select(self.guide) end
    end)
    row:SetScript("OnDoubleClick", function(self)
        if self.guide then
            Picker.Select(self.guide)
            Picker.Start()
        end
    end)
    listRows[i] = row
    return row
end

function Picker.PaintRow(row)
    local g = row.guide
    if not g then Style.Fill(row.hl, { 1, 1, 1 }, 0) row.bar:Hide() return end
    local current = g == OXP.Engine.GetGuide()
    local sel = g == selected
    Style.Fill(row.hl, sel and C.raised or { 1, 1, 1, 0 })
    row.bar:SetShown(sel)
    Style.TextColor(row.zone, current and C.blue or sel and { 1, 1, 1 } or C.text)
end

function Picker.FillList()
    local data = Picker.ListRows(query)
    Picker.PaintTabs()
    local y = 0
    local current = OXP.Engine.GetGuide()
    for i = 1, math.max(#data, #listRows) do
        local e = data[i]
        local row = e and ListRow(i) or listRows[i]
        if e then
            local h = e.header and LIST_HEAD or LIST_ROW
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", win.list.content, "RIGHT", -14, 0)
            row:SetHeight(h)
            row.guide = e.guide
            row.head:SetShown(e.header ~= nil)
            row.headCount:SetShown(e.header ~= nil)
            row.zone:SetShown(e.guide ~= nil)
            row.right:SetShown(e.guide ~= nil)
            if e.header then
                row.head:SetText(e.header:upper())
                row.headCount:SetText(e.count)
                row.range:Hide()
                row:EnableMouse(false)
            else
                local g = e.guide
                row:EnableMouse(true)
                row.range:SetTag(Range(g), ForYourLevel(g) and C.green or C.dim, 11)
                row.range:SetWidth(50)
                row.zone:SetText(Zone(g))
                local pct = Percent(g)
                row.right:SetText(g == current and L("current") or pct >= 100 and L("done") or pct > 0 and (pct .. "%") or "")
                Style.TextColor(row.right, g == current and C.blue or pct >= 100 and C.green or C.faint)
            end
            Picker.PaintRow(row)
            row:Show()
            y = y + h
        elseif row then
            row:Hide()
            row.guide = nil
        end
    end
    win.list:SetContentHeight(y + 8)
    win.empty:SetShown(#data == 0)
    return data
end

-- the details pane
function Picker.FillDetails()
    local d = win.details
    local g = selected
    d:SetShown(g ~= nil)
    win.none:SetShown(g == nil)
    if not g then return end
    local current = g == OXP.Engine.GetGuide()
    d.group:SetText(GroupTitle(g.group):upper())
    d.zone:SetText(Zone(g))
    d.levels:SetText(Picker.LevelText(g))
    d.info:SetText(Picker.GuideInfo(g))
    local pct, done, total = Percent(g)
    local steps = #(g.steps or {})
    d.steps:SetText(fmt(L("%d steps"), total > 0 and total or steps))
    d.progressFill:SetWidth(math.max(1, (d.progressBg:GetWidth() or 300) * pct / 100))
    d.progressText:SetText(total > 0 and done > 0 and fmt(L("%d%% done, step %d of %d"), pct, done + 1 > total and total or done + 1, total)
        or L("Not started"))
    local nextG = OXP.Registry.Next(g)
    d.nextGuide:SetText(nextG and (L("Then: ") .. Text.Strip(nextG.name)) or "")
    d.yours:SetShown(ForYourLevel(g) and true or false)
    -- what the guide starts with
    local lines, n = {}, 0
    for _, step in ipairs(g.steps or {}) do
        for _, goal in ipairs(step) do
            if goal.text and goal[1] ~= "xp" then
                local t = Text.Strip(Text.Format(goal.text))
                if t ~= "" and #t < 90 then
                    n = n + 1
                    lines[#lines + 1] = "|cFF5AB8FF" .. n .. ".|r  " .. t
                end
                break
            end
        end
        if n >= 5 then break end
    end
    d.first:SetText(table.concat(lines, "\n"))
    if current then
        d.start:SetLabel(L("You're on this guide"))
        d.start:SetEnabled(false)
    else
        d.start:SetEnabled(true)
        d.start:SetLabel(done > 0 and fmt(L("Continue at step %d"), math.min(done + 1, total)) or L("Start guide"))
    end
    d.restart:SetShown(done > 0 or current)
end

function Picker.Select(g)
    selected = g
    if not win then return end
    for _, row in ipairs(listRows) do if row:IsShown() then Picker.PaintRow(row) end end
    Picker.FillDetails()
end

function Picker.Start(fromTop)
    if not selected then return end
    local save = OXP.char.guides and OXP.char.guides[selected.key]
    local fresh = not save or ((save.step or 1) <= 1 and not next(save.skipped or {}))
    if fromTop then
        OXP.Engine.Load(selected, 1)
    elseif fresh and OXP.SmartStart and OXP.SmartStart.PlaceIn then
        -- never started (or still on step 1): begin past what you've done
        OXP.SmartStart.PlaceIn(selected)
    else
        OXP.Engine.Load(selected)
    end
    if OXP.Card then OXP.Card.Refresh(true) end
    win:Hide()
end

local function BuildDetails(parent)
    local d = CreateFrame("Frame", nil, parent)
    d:SetAllPoints()
    local pad = S.xl
    d.group = Style.Text(d, 11, C.faint)
    d.group:SetPoint("TOPLEFT", pad, -pad)
    d.zone = Style.Text(d, 22, { 1, 1, 1 })
    d.zone:SetPoint("TOPLEFT", d.group, "BOTTOMLEFT", 0, -6)
    d.zone:SetPoint("RIGHT", d, "RIGHT", -pad, 0)
    d.zone:SetWordWrap(false)
    d.levels = Style.Text(d, 13, C.dim)
    d.levels:SetPoint("TOPLEFT", d.zone, "BOTTOMLEFT", 0, -6)
    d.yours = Style.Pill(d)
    d.yours:SetPoint("LEFT", d.levels, "RIGHT", 10, 0)
    d.yours:SetTag(L("YOUR LEVEL"), C.green, 10)
    d.steps = Style.Text(d, 13, C.dim)
    d.steps:SetPoint("TOPRIGHT", -pad, -pad - 18)
    d.steps:SetJustifyH("RIGHT")

    d.progressBg = d:CreateTexture(nil, "ARTWORK")
    d.progressBg:SetPoint("TOPLEFT", d.levels, "BOTTOMLEFT", 0, -18)
    d.progressBg:SetPoint("RIGHT", d, "RIGHT", -pad, 0)
    d.progressBg:SetHeight(4)
    Style.Fill(d.progressBg, C.raised)
    d.progressFill = d:CreateTexture(nil, "OVERLAY")
    d.progressFill:SetPoint("LEFT", d.progressBg, "LEFT")
    d.progressFill:SetHeight(4)
    Style.Fill(d.progressFill, C.blue)
    d.progressText = Style.Text(d, 11, C.dim)
    d.progressText:SetPoint("TOPLEFT", d.progressBg, "BOTTOMLEFT", 0, -6)

    -- raid, attunement, profession, gearing and gold guides: checked on,
    -- unconfirmed lines, income, sources (Picker.GuideInfo)
    d.info = Style.Text(d, 12, C.dim)
    d.info:SetPoint("TOPLEFT", d.progressText, "BOTTOMLEFT", 0, -14)
    d.info:SetPoint("RIGHT", d, "RIGHT", -pad, 0)
    d.info:SetWordWrap(true)
    d.info:SetSpacing(4)
    local firstHead = Style.Text(d, 11, C.faint)
    firstHead:SetPoint("TOPLEFT", d.info, "BOTTOMLEFT", 0, -14)
    firstHead:SetText(L("IT STARTS WITH"))
    d.first = Style.Text(d, 12, C.text)
    d.first:SetPoint("TOPLEFT", firstHead, "BOTTOMLEFT", 0, -8)
    d.first:SetPoint("RIGHT", d, "RIGHT", -pad, 0)
    d.first:SetWordWrap(true)
    d.first:SetSpacing(6)
    d.nextGuide = Style.Text(d, 12, C.dim)
    d.nextGuide:SetPoint("BOTTOMLEFT", pad, 64)
    d.nextGuide:SetPoint("RIGHT", d, "RIGHT", -pad, 0)
    d.nextGuide:SetWordWrap(false)

    d.start = Style.Button(d, L("Start guide"), "primary", 200, function() Picker.Start(false) end)
    d.start:SetHeight(34)
    d.start:SetPoint("BOTTOMRIGHT", -pad, pad - 4)
    d.restart = Style.Button(d, L("Start over"), "ghost", 110, function() Picker.Start(true) end,
        L("Go back to step 1 of this guide."))
    d.restart:SetHeight(34)
    d.restart:SetPoint("RIGHT", d.start, "LEFT", -8, 0)
    return d
end

local TAB_H = 40
local tabButtons = {}

--- Show a tab (search text cleared).
function Picker.SelectTab(key)
    Picker.tab = key
    if win then
        if query ~= "" then win.search:SetText("") query = "" end
        Picker.FillList()
        win.list:ScrollTo(0)
    end
end

-- The tab strip fits the window whatever the count (Leveling, Dungeons,
-- Zones, Raids, Attunements, Professions, Gearing, Gold ...) and the
-- language: narrower padding first, then a smaller font, then the labels
-- share the width and are cut (the full name in the tooltip).
local TAB_FITS = { { pad = 34, font = 13, count = 11 }, { pad = 24, font = 13, count = 11 },
                   { pad = 18, font = 12, count = 10 }, { pad = 14, font = 11, count = 10 } }

local function TabButton(i)
    local b = tabButtons[i]
    if b then return b end
    b = CreateFrame("Button", nil, win.tabs)
    b:SetHeight(TAB_H)
    b.label = Style.Text(b, 13, C.dim)
    b.label:SetPoint("CENTER", 0, 1)
    b.label:SetWordWrap(false)
    b.count = Style.Text(b, 11, C.faint)
    b.count:SetPoint("LEFT", b.label, "RIGHT", 6, 0)
    b.line = b:CreateTexture(nil, "OVERLAY")
    b.line:SetPoint("BOTTOMLEFT", 6, 0)
    b.line:SetPoint("BOTTOMRIGHT", -6, 0)
    b.line:SetHeight(2)
    Style.Fill(b.line, C.blue)
    b:SetScript("OnClick", function(self) Picker.SelectTab(self.key) end)
    b:SetScript("OnEnter", function(self)
        if self.key ~= Picker.tab then Style.TextColor(self.label, C.text) end
        if self.cut and GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.full or "", 1, 1, 1)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        Picker.PaintTabs()
    end)
    tabButtons[i] = b
    return b
end

--- Lay the tabs out in `avail` pixels: { { width, labelWidth, cut }, ... }
--- and the fit used. `measure(i, fontSize)` gives label i's and its
--- count's width at that size.
function Picker.FitTabs(n, avail, measure)
    local gap = 2
    for k, fit in ipairs(TAB_FITS) do
        local widths, total = {}, 0
        for i = 1, n do
            local lw, cw = measure(i, fit.font, fit.count)
            widths[i] = { width = lw + cw + fit.pad, label = lw }
            total = total + widths[i].width + gap
        end
        if total <= avail or k == #TAB_FITS then
            if total > avail then
                -- still too wide: every tab gets the same share, labels cut
                local share = math.floor(avail / math.max(n, 1)) - gap
                for i = 1, n do
                    local lw, cw = measure(i, fit.font, fit.count)
                    local room = math.max(share - cw - fit.pad, 12)
                    widths[i] = { width = share, label = math.min(lw, room), cut = lw > room }
                end
            end
            return widths, fit
        end
    end
end

function Picker.PaintTabs()
    if not win then return end
    local tabs = Picker.Tabs()
    for i, tab in ipairs(tabs) do
        local b = TabButton(i)
        b.key = tab.key
        b.full = tab.label
        b.label:SetText(tab.label)
        b.count:SetText(tostring(#tab.guides))
    end
    local avail = win.tabs:GetWidth() or 0
    if avail <= 0 then avail = WIN_W end
    avail = avail - Style.S.lg * 2
    local layout, fit = Picker.FitTabs(#tabs, avail, function(i, font, count)
        local b = tabButtons[i]
        Style.FixedFont(b.label, font, "")
        Style.FixedFont(b.count, count, "")
        b.label:SetWidth(0)
        return (b.label:GetStringWidth() or 60), (b.count:GetStringWidth() or 10) + 6
    end)
    Picker.tabLayout = layout
    local x = Style.S.lg
    for i = 1, math.max(#tabs, #tabButtons) do
        local tab, b = tabs[i], tabButtons[i]
        if tab then
            local on = query == "" and tab.key == Picker.tab
            local l = layout[i]
            Style.FixedFont(b.label, fit.font, "")
            Style.FixedFont(b.count, fit.count, "")
            Style.TextColor(b.label, on and { 1, 1, 1 } or C.dim)
            b.line:SetShown(on)
            b.cut = l.cut
            b.label:SetWidth(l.cut and l.label or 0)
            b:SetWidth(l.width)
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", math.floor(fit.pad / 2 - 3), 1)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", win.tabs, "BOTTOMLEFT", x, 0)
            x = x + l.width + 2
            b:Show()
        elseif b then
            b:Hide()
        end
    end
end

local function BuildWindow()
    win = Style.Window("OpenXPGuides", WIN_W, WIN_H, L("Pick a guide"),
        L("Pick a tab, then a guide. Double-click to start."))
    -- the tab strip across the top
    win.tabs = CreateFrame("Frame", nil, win.body)
    win.tabs:SetPoint("TOPLEFT")
    win.tabs:SetPoint("TOPRIGHT")
    win.tabs:SetHeight(TAB_H)
    win.tabs.bg = win.tabs:CreateTexture(nil, "BACKGROUND")
    win.tabs.bg:SetAllPoints()
    Style.Fill(win.tabs.bg, C.panel)
    local tabLine = Style.Divider(win.tabs)
    tabLine:SetPoint("BOTTOMLEFT")
    tabLine:SetPoint("BOTTOMRIGHT")
    -- left: search and list
    local left = CreateFrame("Frame", nil, win.body)
    left:SetPoint("TOPLEFT", 0, -TAB_H)
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(LIST_W)
    left.bg = left:CreateTexture(nil, "BACKGROUND")
    left.bg:SetAllPoints()
    Style.Fill(left.bg, C.panel)
    local line = Style.Divider(win.body, true)
    line:SetPoint("TOPLEFT", LIST_W, -TAB_H)
    line:SetPoint("BOTTOMLEFT", LIST_W, 0)
    win.search = Style.SearchBox(left, LIST_W - S.lg * 2, L("Search every tab: a zone or a level"), function(text)
        query = text
        Picker.FillList()
    end)
    win.search:SetPoint("TOPLEFT", S.lg, -S.lg)
    win.list = Style.ScrollArea(left)
    win.list:SetPoint("TOPLEFT", 0, -S.lg - 28 - S.sm)
    win.list:SetPoint("BOTTOMRIGHT", 0, 0)
    win.list.content:SetWidth(LIST_W)
    win.empty = Style.Text(left, 12, C.faint)
    win.empty:SetPoint("TOP", 0, -90)
    win.empty:SetText(L("No guide matches that."))
    win.empty:Hide()
    -- right: details
    local right = CreateFrame("Frame", nil, win.body)
    right:SetPoint("TOPLEFT", LIST_W + 1, -TAB_H)
    right:SetPoint("BOTTOMRIGHT")
    win.details = BuildDetails(right)
    win.none = Style.Text(right, 13, C.faint)
    win.none:SetPoint("CENTER")
    win.none:SetText(L("Pick a guide on the left."))
    -- header: find my place
    win.find = Style.Button(win, L("Find my place"), "secondary", 130, function()
        win:Hide()
        OXP.SmartStart.Run(false)
    end, L("Jump to the right guide and step for your level, zone and quests."))
    win.find:SetHeight(28)
    win.find:SetPoint("RIGHT", win.close, "LEFT", -10, 0)
    Picker.window = win
end

--- Open "Pick a guide" on the guide you're on (or the first for your level).
function Picker.ShowGuides()
    if menu then menu:Hide() end
    if not win then BuildWindow() end
    selected = OXP.Engine.GetGuide()
    if not selected then
        for _, g in ipairs(OXP.Registry.ForPlayer()) do
            if ForYourLevel(g) then selected = g break end
        end
    end
    win.search:SetText("")
    query = ""
    -- open on the tab of the guide you're on (or the first)
    Picker.tab = Picker.TabOf(selected) or (Picker.Tabs()[1] and Picker.Tabs()[1].key)
    local data = Picker.FillList()
    -- scroll the selected guide into view
    local y = 0
    for _, e in ipairs(data) do
        if e.guide and e.guide == selected then break end
        y = y + (e.header and LIST_HEAD or LIST_ROW)
    end
    win.list:ScrollTo(math.max(0, y - 120))
    Picker.FillDetails()
    win:Show()
end

function Picker.ToggleGuides()
    if win and win:IsShown() then win:Hide() else Picker.ShowGuides() end
end

OXP.AddCommand("menu", "open the OpenXP menu", function() Picker.Toggle() end)
OXP.AddCommand("guides", "pick a guide", function() Picker.ToggleGuides() end)
