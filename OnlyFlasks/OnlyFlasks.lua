local ADDON = "OnlyFlasks"
local DB
local ACCOUNT_DB

---------------------------------------------------------------------
-- Static data
---------------------------------------------------------------------
local FLASKS = {
    rage  = { id = 46377, name = "Flask of Endless Rage",   short = "Endless Rage",  label = "Endless Rage" },
    frost = { id = 46376, name = "Flask of the Frost Wyrm", short = "Frost Wyrm", label = "Frost Wyrm" },
    stone = { id = 46379, name = "Flask of Stoneblood",     short = "Stoneblood", label = "Stoneblood" },
}
local FLASK_ORDER = { "rage", "frost", "stone" }

local GROUPS = { "tank", "melee", "rangeheal" }
local GROUP_LABEL = {
    tank = "Tanks",
    melee = "Melee",
    rangeheal = "Range",
}
-- default flask per group (the trinket hint overrides this)
local GROUP_FLASK = { tank = "stone", melee = "rage", rangeheal = "frost" }

-- the group a trinket hint points to
local HINT_GROUP = { stone = "tank", rage = "melee", frost = "rangeheal" }

-- names accepted by /of role (old names heal/range still work)
local ROLE_ALIAS = {
    tank = "tank", tanks = "tank",
    melee = "melee", mdps = "melee", hunter = "melee", hunters = "melee",
    range = "rangeheal", ranged = "rangeheal", rdps = "rangeheal",
    heal = "rangeheal", healer = "rangeheal", healers = "rangeheal",
    rangeheal = "rangeheal", rh = "rangeheal",
}

-- default group by class (override with the button in the trade panel or /of role)
local CLASS_DEFAULT = {
    WARRIOR = "melee", ROGUE = "melee", DEATHKNIGHT = "melee", HUNTER = "melee",
    MAGE = "rangeheal", WARLOCK = "rangeheal", SHAMAN = "rangeheal",
    PRIEST = "rangeheal", PALADIN = "melee", DRUID = "rangeheal",
}

local TRADE_NOT_TRADED_SLOT = 7  -- the "will not be traded" slot (the item stays with its owner)
local TRADE_ITEM_SLOTS = 6       -- slots 1-6 are really traded
local TRADE_NUM_SLOTS = 7        -- every slot the trade window has

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OnlyFlasks:|r " .. msg) end

-- Background opacity, applied to every addon window that registers itself here
local bgFrames = {}
local function ApplyOpacity()
    local a = (DB and tonumber(DB.opacity)) or 1
    for _, fr in ipairs(bgFrames) do
        -- solid black; alpha comes from the opacity slider
        if fr.SetBackdropColor then fr:SetBackdropColor(0, 0, 0, a) end
        if fr.solidBG then fr.solidBG.tex:SetTexture(0, 0, 0, a) end
    end
end

-- Registers a window for the opacity slider and gives it its own solid black background.
-- The background lives on a separate child frame (just under the window's own level), so UI
-- replacements such as ElvUI that strip or re-skin the window's backdrop cannot make it transparent.
local function RegisterBG(fr)
    local bg = CreateFrame("Frame", nil, fr)
    bg:SetPoint("TOPLEFT", fr, "TOPLEFT", 4, -4)
    bg:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -4, 4)
    bg:SetFrameLevel(math.max(0, fr:GetFrameLevel() - 1))
    bg.tex = bg:CreateTexture(nil, "BACKGROUND")
    bg.tex:SetAllPoints(bg)
    bg.tex:SetTexture(0, 0, 0, 1)
    fr.solidBG = bg
    bgFrames[#bgFrames + 1] = fr
end

-- Window border styles ("original", "modern", "flat")
local BORDER = {
    STYLES = { "original", "modern", "flat" },
    LABEL = {
        original = "Original",
        modern   = "Modern (Thin Blizzard)",
        flat     = "Flat",
    },
    frames = {},
}

local ApplyBorderStyle, RegisterBorder
do
    local function EnsureFlatBorder(fr)
        if fr.flatEdges then return end
        local edges = {}
        local sides = {
            { "TOP",    "TOPLEFT",     "TOPRIGHT",    nil,  1 },
            { "BOTTOM", "BOTTOMLEFT",  "BOTTOMRIGHT", nil,  1 },
            { "LEFT",   "TOPLEFT",     "BOTTOMLEFT",  1,   nil },
            { "RIGHT",  "TOPRIGHT",    "BOTTOMRIGHT", 1,   nil },
        }
        for _, s in ipairs(sides) do
            local tex = fr:CreateTexture(nil, "BORDER")
            tex:SetTexture("Interface\\Buttons\\WHITE8X8")
            tex:SetVertexColor(0.35, 0.35, 0.38, 0.95)
            tex:SetPoint(s[2])
            tex:SetPoint(s[3])
            if s[4] then tex:SetWidth(s[4]) end
            if s[5] then tex:SetHeight(s[5]) end
            edges[#edges + 1] = tex
        end
        fr.flatEdges = edges
    end

    local function SetFlatEdgesShown(fr, shown)
        if not fr.flatEdges then return end
        for _, tex in ipairs(fr.flatEdges) do
            if shown then tex:Show() else tex:Hide() end
        end
    end

    ApplyBorderStyle = function()
        local style = (DB and DB.borderStyle) or "original"
        if not BORDER.LABEL[style] then style = "original" end

        for _, fr in ipairs(BORDER.frames) do
            if style == "original" then
                SetFlatEdgesShown(fr, false)
                fr:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                    tile = true, tileSize = 32, edgeSize = 24,
                    insets = { left = 6, right = 6, top = 6, bottom = 6 },
                })
                if fr.solidBG then
                    fr.solidBG:ClearAllPoints()
                    fr.solidBG:SetPoint("TOPLEFT", fr, "TOPLEFT", 4, -4)
                    fr.solidBG:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -4, 4)
                end
            elseif style == "modern" then
                SetFlatEdgesShown(fr, false)
                fr:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    tile = true, tileSize = 16, edgeSize = 12,
                    insets = { left = 3, right = 3, top = 3, bottom = 3 },
                })
                fr:SetBackdropBorderColor(0.65, 0.58, 0.35, 0.9)
                if fr.solidBG then
                    fr.solidBG:ClearAllPoints()
                    fr.solidBG:SetPoint("TOPLEFT", fr, "TOPLEFT", 2, -2)
                    fr.solidBG:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -2, 2)
                end
            else -- "flat"
                EnsureFlatBorder(fr)
                SetFlatEdgesShown(fr, true)
                fr:SetBackdrop({
                    bgFile = "Interface\\Buttons\\WHITE8X8",
                    tile = true, tileSize = 8,
                    insets = { left = 1, right = 1, top = 1, bottom = 1 },
                })
                if fr.solidBG then
                    fr.solidBG:ClearAllPoints()
                    fr.solidBG:SetPoint("TOPLEFT", fr, "TOPLEFT", 1, -1)
                    fr.solidBG:SetPoint("BOTTOMRIGHT", fr, "BOTTOMRIGHT", -1, 1)
                end
            end
        end

        if BORDER.refreshButtons then BORDER.refreshButtons() end
        ApplyOpacity()
    end

    RegisterBorder = function(fr)
        BORDER.frames[#BORDER.frames + 1] = fr
    end
end

-- Button styles: "original" and "modern" keep the stock Blizzard button art and colors (modern only
-- changes the window border). "flat" hides that art and draws a dark button with a 1 px gray edge.
local BUTTON_SKIN = {
    flat = {
        bg = { 0.16, 0.16, 0.17, 0.95 }, edge = { 0.35, 0.35, 0.38, 0.95 },
        edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1, tileSize = 8, inset = 1,
    },
}
local skinnedButtons = {}

local function CurrentBorderStyle()
    local style = (DB and DB.borderStyle) or "original"
    if not BORDER.LABEL[style] then style = "original" end
    return style
end

-- Stock button art (normal / pushed / disabled / highlight, plus the Left/Middle/Right pieces on named buttons)
local function SetButtonArtAlpha(b, a)
    for _, tex in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetDisabledTexture(), b:GetHighlightTexture() }) do
        if tex then tex:SetAlpha(a) end
    end
    local name = b:GetName()
    if name then
        for _, part in ipairs({ "Left", "Middle", "Right" }) do
            local tex = _G[name .. part]
            if tex and tex.SetAlpha then tex:SetAlpha(a) end
        end
    end
end

local function RefreshButtonSkin(b)
    local skin = BUTTON_SKIN[CurrentBorderStyle()]
    local fs = b:GetFontString()
    if not skin then
        if b.skinStyle then
            b:SetBackdrop(nil)
            b.skinStyle = nil
            SetButtonArtAlpha(b, 1)
            if b.skinHL then b.skinHL:Hide() end
            if fs then fs:SetAlpha(1) end
        end
        return
    end
    if b.skinStyle ~= skin then
        b.skinStyle = skin
        b:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = skin.edgeFile,
            tile = true, tileSize = skin.tileSize, edgeSize = skin.edgeSize,
            insets = { left = skin.inset, right = skin.inset, top = skin.inset, bottom = skin.inset },
        })
        SetButtonArtAlpha(b, 0)
        if not b.skinHL then
            b.skinHL = b:CreateTexture(nil, "HIGHLIGHT")   -- shown only while the mouse is over the button
            b.skinHL:SetTexture(1, 1, 1, 0.14)
        end
        b.skinHL:ClearAllPoints()
        b.skinHL:SetPoint("TOPLEFT", b, "TOPLEFT", skin.inset, -skin.inset)
        b.skinHL:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -skin.inset, skin.inset)
        b.skinHL:Show()
    end
    local dim = (not b:IsEnabled()) or b.grayed
    local k = dim and 0.55 or 1                 -- disabled and grayed-out buttons look muted
    local p = (b.pressed and not dim) and 0.6 or 1   -- pressed buttons look darker
    b:SetBackdropColor(skin.bg[1] * k * p, skin.bg[2] * k * p, skin.bg[3] * k * p, skin.bg[4])
    b:SetBackdropBorderColor(skin.edge[1] * k, skin.edge[2] * k, skin.edge[3] * k, skin.edge[4])
    if fs then fs:SetAlpha(b.grayed and 0.6 or 1) end
end

local function RegisterButton(b)
    skinnedButtons[#skinnedButtons + 1] = b
    b.RefreshSkin = function() RefreshButtonSkin(b) end
    b:HookScript("OnMouseDown", function() b.pressed = true; RefreshButtonSkin(b) end)
    b:HookScript("OnMouseUp", function() b.pressed = false; RefreshButtonSkin(b) end)
    pcall(function()
        b:HookScript("OnEnable", function() RefreshButtonSkin(b) end)
        b:HookScript("OnDisable", function() RefreshButtonSkin(b) end)
    end)
    if DB then RefreshButtonSkin(b) end   -- buttons created after load (list rows) get the saved style right away
end

BORDER.refreshButtons = function()
    for _, b in ipairs(skinnedButtons) do RefreshButtonSkin(b) end
end

-- From here on, every button made from UIPanelButtonTemplate is registered for skinning automatically
local RawCreateFrame = CreateFrame
local function CreateFrame(frameType, name, parent, template, ...)
    local f = RawCreateFrame(frameType, name, parent, template, ...)
    if template == "UIPanelButtonTemplate" then RegisterButton(f) end
    return f
end

local function ClassHex(class)
    local c = class and RAID_CLASS_COLORS[class]
    if c then return string.format("ff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "ffffffff"
end

local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end

local function FlaskKeyByID(id)
    for k, f in pairs(FLASKS) do if f.id == id then return k end end
end

local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local function FlaskIcon(key)
    return (GetItemIcon and GetItemIcon(FLASKS[key].id)) or FALLBACK_ICON
end

-- The exact item link for a flask (built by hand when the client has not cached the item yet)
local function FlaskLink(key)
    local fl = FLASKS[key]
    local _, link = GetItemInfo(fl.id)
    return link or string.format("|cffffffff|Hitem:%d:0:0:0:0:0:0:0:0|h[%s]|h|r", fl.id, fl.name)
end

local timers = {}
local timerFrame = CreateFrame("Frame")
timerFrame:SetScript("OnUpdate", function(_, _)
    local now = GetTime()
    for i = #timers, 1, -1 do
        if now >= timers[i].t then
            local fn = timers[i].fn
            table.remove(timers, i)
            fn()
        end
    end
end)
local function After(sec, fn) table.insert(timers, { t = GetTime() + sec, fn = fn }) end

---------------------------------------------------------------------
-- Debug logging (ring buffer kept in SavedVariables)
---------------------------------------------------------------------
local L_DUMP, L_ERR, L_INFO, L_TRACE = 0, 1, 2, 3
local LEVEL_TAG = { [0] = "D", "E", "I", "T" }
local LEVEL_WORD = { "error", "info", "trace" }
local LEVEL_BY_WORD = { error = 1, info = 2, trace = 3 }
local pending = {}   -- lines logged before saved variables are loaded
local OnLogAdded     -- set by the debug window

local function SafeStr(v)
    if type(v) == "table" then return "<table>" end
    return tostring(v)
end

local function Dbg(level, cat, fmt, ...)
    local msg = fmt
    local n = select("#", ...)
    if n > 0 then
        local args = { ... }
        for i = 1, n do args[i] = SafeStr(args[i]) end
        local ok, res = pcall(string.format, fmt, unpack(args, 1, n))
        msg = ok and res or (tostring(fmt) .. " [format error]")
    end
    local stamp = date("%H:%M:%S") .. string.format(".%03d", (GetTime() % 1) * 1000)
    local line = string.format("%s [%s][%s] %s", stamp, LEVEL_TAG[level] or "?", cat, tostring(msg))
    if not (DB and DB.dbg) then
        if #pending < 100 then pending[#pending + 1] = { level = level, line = line } end
        return
    end
    local d = DB.dbg
    -- errors and dumps are always kept; info/trace follow the on/off switch and level
    if level > L_ERR and (not d.on or level > d.level) then return end
    table.insert(d.buf, line)
    while #d.buf > d.max do table.remove(d.buf, 1) end
    if d.echo then DEFAULT_CHAT_FRAME:AddMessage("|cff888888" .. line .. "|r") end
    if OnLogAdded then OnLogAdded() end
end

local function FlushPending()
    local d = DB.dbg
    for _, p in ipairs(pending) do
        if p.level <= L_ERR or (d.on and p.level <= d.level) then table.insert(d.buf, p.line) end
    end
    pending = {}
    while #d.buf > d.max do table.remove(d.buf, 1) end
end

-- Wraps a handler so Lua errors are logged with a stack trace instead of failing silently
local errCount = 0
local function Safe(name, fn)
    return function(...)
        local args = { ... }
        local n = select("#", ...)
        local ok = xpcall(function() return fn(unpack(args, 1, n)) end, function(e)
            Dbg(L_ERR, "LUA", "%s: %s", name, e)
            Dbg(L_ERR, "LUA", "stack: %s", debugstack(2, 8, 0))
            return e
        end)
        if not ok then
            errCount = errCount + 1
            if errCount <= 3 then
                Print("|cffff4040Error in " .. name .. ".|r It was logged. Type /of debug to view the log.")
            end
        end
    end
end

---------------------------------------------------------------------
-- Roster / groups / records
---------------------------------------------------------------------
-- In-memory fake raid for testing the reports (/of test). Never saved.
-- { roster = { [name] = { class, role } }, log = { flask log entries } }
local testData = nil

-- Walks the real flask log, plus the fake one while test data is loaded
local function ForEachLogEntry(fn)
    for _, e in ipairs(DB.log) do fn(e) end
    if testData then
        for _, e in ipairs(testData.log) do fn(e) end
    end
end

local function GetRoster()
    local list = {}
    local me = UnitName("player")
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do
            local name, _, _, _, _, fileName, _, _, _, role = GetRaidRosterInfo(i)
            -- the client returns "MAINTANK" / "MAINASSIST" in capitals; normalize to lowercase
            if name and name ~= me then list[name] = { class = fileName, role = role and role:lower() or nil } end
        end
    end
    if testData then
        for name, info in pairs(testData.roster) do
            if not list[name] and name ~= me then list[name] = info end   -- real members win over test names
        end
    end
    return list
end

local function GroupOf(name, class, role)
    local o = DB.roles[name]
    if o and GROUP_LABEL[o] then return o end
    if role == "maintank" or role == "mainassist" then return "tank" end
    return CLASS_DEFAULT[class or ""] or "melee"
end

local function Counts()
    local c = {}
    ForEachLogEntry(function(e)
        local r = c[e.name]
        if not r then r = { total = 0, rage = 0, frost = 0, stone = 0, class = e.class }; c[e.name] = r end
        r[e.flask] = (r[e.flask] or 0) + e.count
        r.total = r.total + e.count
        r.class = r.class or e.class
    end)
    return c
end

local function Received(name)
    local r = Counts()[name]
    return r and r.total or 0
end

---------------------------------------------------------------------
-- Trinket hint detection
---------------------------------------------------------------------
local HintFromItem
do
    local scan = CreateFrame("GameTooltip", "OnlyFlasksScan", nil, "GameTooltipTemplate")
    local PRIMARY_STATS = { strength = true, agility = true, stamina = true, intellect = true, spirit = true }
    local KEYWORDS = {
        tank = { "defense rating", "dodge rating", "parry rating", "block value",
                 "block rating", "chance to block", "your armor", "shield block" },
        melee = { "attack power", "armor penetration", "expertise rating", "strength", "agility" },
        spell = { "spell power", "healing", "intellect", "spirit", "mana per 5", "mana every" },
    }

    local function Score(text, list)
        local s = 0
        for _, kw in ipairs(list) do
            if text:find(kw, 1, true) then s = s + 1 end
        end
        return s
    end

    -- returns flaskKey, source  (source: "saved" or "item text") or nil
    HintFromItem = function(link)
        if not link then return nil end
        local id = ItemID(link)
        if id and DB.trinkets[id] then return DB.trinkets[id], "saved mapping" end

        scan:SetOwner(UIParent, "ANCHOR_NONE")
        scan:ClearLines()
        scan:SetHyperlink(link)
        local parts = {}
        for i = 2, scan:NumLines() do
            local fs = _G["OnlyFlasksScanTextLeft" .. i]
            if fs and fs:GetText() then parts[#parts + 1] = fs:GetText():lower() end
        end
        local text = table.concat(parts, "\n")
        local t, m, s = Score(text, KEYWORDS.tank), Score(text, KEYWORDS.melee), Score(text, KEYWORDS.spell)
        Dbg(L_TRACE, "HINT", "item %s scores tank=%d melee=%d spell=%d (%d tooltip lines)", id, t, m, s, #parts)
        if #parts == 0 then Dbg(L_TRACE, "HINT", "tooltip was empty for item %s (not cached yet?)", id) end

        -- rule 1: stamina is the highest of the "+N Stat" primary stats -> Stoneblood
        -- rule 2: armor penetration -> Endless Rage
        local stats = {}
        for _, line in ipairs(parts) do
            local n, statName = line:match("^%+(%d+)%s+(%a+)")
            if n and PRIMARY_STATS[statName] then stats[statName] = math.max(stats[statName] or 0, tonumber(n)) end
        end
        local sta, topOther = stats.stamina or 0, 0
        for statName, v in pairs(stats) do
            if statName ~= "stamina" and v > topOther then topOther = v end
        end
        local arp = text:find("armor penetration", 1, true) ~= nil
        Dbg(L_TRACE, "HINT", "item %s primary stats: sta=%d str=%d agi=%d int=%d spi=%d, armor penetration=%s",
            id, sta, stats.strength or 0, stats.agility or 0, stats.intellect or 0, stats.spirit or 0, arp and "yes" or "no")
        if sta > 0 and sta > topOther then return "stone", "item text (stamina is the highest stat)" end
        if arp then return "rage", "item text (armor penetration)" end

        if t > 0 then return "stone", "item text (tank stats)" end
        if m > s then return "rage", "item text (attack stats)" end
        if s > m then return "frost", "item text (spell stats)" end
        return nil
    end
end

---------------------------------------------------------------------
-- Trade state
---------------------------------------------------------------------
-- Raid mode: the addon only hands out flasks (panel, auto-place, statistics) in a raid
local function RaidModeOn()
    return GetNumRaidMembers() > 0
end

-- The trade scope in effect right now: always Ungrouped outside raid mode, whatever was saved
local function EffectiveTradeMode()
    if not RaidModeOn() then return "ungrouped" end
    return (DB and DB.tradeMode) or "ungrouped"
end

local trade = nil  -- { name, class, snapshot, hintLink, hintKey, autoPlacedKey, autoPlacedAmount, pendingPlaced, userRemoved }

-- Trinket-only hint box: only a trinket in the "will not be traded" slot counts as a hint.
local WHISPER_TEXT = 'Please clear the trade window and put a trinket into the "will not be traded" box to receive your flasks'
local whispered = {}   -- raiders already whispered during this raid (cleared when the group is left or joined)

-- true = trinket, false = something else, nil = not known yet (item not cached)
local function IsTrinket(link)
    if not link then return false end
    local id = ItemID(link)
    if id and DB.trinkets[id] then return true end   -- saved mappings are trinkets by definition
    local equipLoc = select(9, GetItemInfo(link))
    if equipLoc == nil then return nil end
    return equipLoc == "INVTYPE_TRINKET"
end

-- The partner's hint item is the first non-empty box on their side of the trade (slots 1-7).
-- A box holding one of our flasks is skipped: that is a flask being returned, not a hint.
-- Returns the item link (nil while the client is still loading it) and the slot number.
local function FirstTargetTradeItem()
    for slot = 1, TRADE_NUM_SLOTS do
        local name = GetTradeTargetItemInfo(slot)
        if name then
            local link = GetTradeTargetItemLink(slot)
            if not (link and FlaskKeyByID(ItemID(link))) then
                return link, slot
            end
        end
    end
end

-- silent = true when the group changed (joined or left): logged, but nothing printed to chat
local function ClearWhispered(silent)
    local n = 0
    for _ in pairs(whispered) do n = n + 1 end
    whispered = {}
    Dbg(L_INFO, "WHISPER", "cleared whisper records (%d raider(s))%s", n, silent and " - group joined or left" or "")
    if not silent then
        Print("Cleared whisper records (" .. n .. " raider(s)). They can be whispered again.")
    end
end

-- Whispers the partner (once per raider per raid) when the box holds no trinket
local function MaybeWhisper()
    if not trade or not trade.name or not DB.whisperNoTrinket then return end
    if EffectiveTradeMode() == "ungrouped" then return end   -- Ungrouped: no panel, no whispers (records only)
    if whispered[trade.name] then return end
    local link, slot = FirstTargetTradeItem()
    if not link then return end                            -- nothing there yet: no whisper
    if IsTrinket(link) ~= false then return end            -- a trinket, or not cached yet
    whispered[trade.name] = true
    SendChatMessage(WHISPER_TEXT, "WHISPER", nil, trade.name)
    Dbg(L_INFO, "WHISPER", "told %s to put a trinket in the box (first item, slot %d: %s)", trade.name, slot, link)
end
local RefreshAll -- forward
local RefreshStats -- forward
local RefreshOptions -- forward
local RefreshLists -- forward
local AutoPlaceDetectedFlask -- forward
local UpdateTradeRecordButton -- forward (title ON/OFF status, built with the main window)

local function SnapshotGiven()
    local given, any = {}, false
    for i = 1, 6 do
        local name, _, qty = GetTradePlayerItemInfo(i)
        if name then
            local key = FlaskKeyByID(ItemID(GetTradePlayerItemLink(i)))
            if key then given[key] = (given[key] or 0) + (qty or 1); any = true end
        end
    end
    if any then
        Dbg(L_INFO, "TRADE", "snapshot of my side: rage=%d frost=%d stone=%d",
            given.rage or 0, given.frost or 0, given.stone or 0)
    else
        Dbg(L_INFO, "TRADE", "snapshot of my side: no flasks in my trade slots")
    end
    return any and given or nil
end

-- Flasks on the partner's side (slots 1-6; slot 7 is never traded): counts per flask
local function TargetFlasks()
    local counts, any = {}, false
    for i = 1, TRADE_ITEM_SLOTS do
        local name, _, qty = GetTradeTargetItemInfo(i)
        if name then
            local key = FlaskKeyByID(ItemID(GetTradeTargetItemLink(i)))
            if key then counts[key] = (counts[key] or 0) + (qty or 1); any = true end
        end
    end
    return counts, any
end

local function SnapshotReturned()
    local counts, any = TargetFlasks()
    if any then
        Dbg(L_INFO, "TRADE", "snapshot of their side: returning rage=%d frost=%d stone=%d",
            counts.rage or 0, counts.frost or 0, counts.stone or 0)
    else
        Dbg(L_INFO, "TRADE", "snapshot of their side: no flasks being returned")
    end
    return any and counts or nil
end

local function UpdatePeriodStats(stats, key, amount, stamp)
    stamp = stamp or time()
    stats.periods = stats.periods or { day = {}, week = {}, month = {}, year = {} }
    local buckets = {
        day = date("%Y-%m-%d", stamp),
        week = date("%Y-W%W", stamp),
        month = date("%Y-%m", stamp),
        year = date("%Y", stamp),
    }
    for period, bucket in pairs(buckets) do
        stats.periods[period][bucket] = stats.periods[period][bucket] or {}
        local counts = stats.periods[period][bucket]
        counts[key] = (counts[key] or 0) + amount
    end
end

-- Backs flasks out of the period statistics at the time they were originally recorded
local function ReversePeriodStats(stats, key, amount, stamp)
    if not stats.periods then return end
    local buckets = {
        day = date("%Y-%m-%d", stamp), week = date("%Y-W%W", stamp),
        month = date("%Y-%m", stamp), year = date("%Y", stamp),
    }
    for period, bucket in pairs(buckets) do
        local counts = stats.periods[period] and stats.periods[period][bucket]
        if counts and counts[key] then counts[key] = math.max(0, counts[key] - amount) end
    end
end

-- A raider handed flasks back: take up to n of that flask out of their record, newest entries
-- first, and out of the statistics too. Returns how many were actually found in the record.
local function UndoGiven(name, key, n)
    local removed = 0
    local since = ACCOUNT_DB.stats.since or 0
    for i = #DB.log, 1, -1 do
        if removed >= n then break end
        local e = DB.log[i]
        if e.name == name and e.flask == key and (e.count or 0) > 0 then
            local take = math.min(e.count, n - removed)
            e.count = e.count - take
            removed = removed + take
            if not e.noStats and (e.t or 0) >= since then   -- entries from before a statistics reset, or made in Ungrouped scope, are not in the statistics
                ACCOUNT_DB.stats[key] = math.max(0, (ACCOUNT_DB.stats[key] or 0) - take)
                ReversePeriodStats(ACCOUNT_DB.stats, key, take, e.t)
            end
            if e.count <= 0 then table.remove(DB.log, i) end
        end
    end
    return removed
end

local function RecordTrade()
    if trade and trade.skipRecord then
        Dbg(L_INFO, "REC", "recording skipped for this trade (checkbox selected)")
        trade.snapshot, trade.returnSnap = nil, nil
        return
    end
    if DB and DB.recordTrades == false then
        Dbg(L_INFO, "REC", "transaction recording disabled; completed trade ignored")
        if trade then trade.snapshot, trade.returnSnap = nil, nil end
        return
    end
    -- statistics are only counted in a raid
    if not trade then
        Dbg(L_TRACE, "REC", "trade-complete message but no trade state; nothing recorded")
        return
    end
    local before = Received(trade.name)
    if trade.returnSnap and before <= 0 then
        Dbg(L_INFO, "REC", "ignoring return snapshot for %s because no flasks have been traded to them", tostring(trade.name))
        trade.returnSnap = nil
    end
    if not trade.snapshot and not trade.returnSnap then
        Dbg(L_INFO, "REC", "trade-complete with %s but no flask snapshot; nothing recorded (normal if the message fired twice, or no flasks changed hands)", tostring(trade.name))
        return
    end
    local snap, ret, name = trade.snapshot, trade.returnSnap, trade.name
    trade.snapshot, trade.returnSnap = nil, nil

    -- flasks I handed out
    local parts = {}
    if snap then
        for _, key in ipairs(FLASK_ORDER) do
            local n = snap[key]
            if n then
                -- statistics are only counted in a raid
                local countStats = RaidModeOn()
                table.insert(DB.log, {
                    t = time(), name = name, class = trade.class, flask = key, count = n,
                    hint = trade.hintLink, noStats = (not countStats) or nil,
                })
                parts[#parts + 1] = n .. "x " .. FLASKS[key].name
                if countStats then
                    ACCOUNT_DB.stats[key] = (ACCOUNT_DB.stats[key] or 0) + n
                    UpdatePeriodStats(ACCOUNT_DB.stats, key, n)
                else
                    Dbg(L_INFO, "REC", "statistics not counted (trade scope is Ungrouped)")
                end
                -- optional learning of trinket -> flask
                if DB.learn and trade.hintLink then
                    local id = ItemID(trade.hintLink)
                    local _, _, _, _, _, _, _, _, equipLoc = GetItemInfo(trade.hintLink)
                    if id and equipLoc == "INVTYPE_TRINKET" then
                        DB.trinkets[id] = key
                        Dbg(L_INFO, "LEARN", "saved trinket %d -> %s", id, key)
                    end
                end
                -- a clear tank/melee flask choice from a hint fixes the raider's group
                if trade.hintKey and DB.autoGroup then
                    local newRole
                    if key == "stone" then newRole = "tank"
                    elseif key == "rage" and trade.class ~= "HUNTER" then newRole = "melee" end
                    if newRole then
                        DB.roles[name] = newRole
                        Dbg(L_INFO, "GROUP", "auto-group %s -> %s (from trinket hint)", name, newRole)
                    end
                end
            end
        end
    end

    -- flasks handed back to me
    local backParts, extraParts = {}, {}
    if ret then
        for _, key in ipairs(FLASK_ORDER) do
            local n = ret[key]
            if n then
                local removed = UndoGiven(name, key, n)
                backParts[#backParts + 1] = n .. "x " .. FLASKS[key].name
                if removed < n then extraParts[#extraParts + 1] = (n - removed) .. "x " .. FLASKS[key].short end
                Dbg(L_INFO, "REC", "%s returned %d x %s: %d taken out of the record, %d were not in it",
                    name, n, FLASKS[key].short, removed, n - removed)
            end
        end
    end

    local after = Received(name)
    if #parts > 0 or #backParts > 0 then
        Dbg(L_INFO, "REC", "%s: received [%s] returned [%s] (total %d -> %d, limit %d)",
            name, table.concat(parts, ", "), table.concat(backParts, ", "), before, after, DB.limit)
    end
    if #extraParts > 0 then
        Print("|cffff9900Note:|r " .. name .. " returned " .. table.concat(extraParts, ", ") ..
              " more than the record showed (nothing further to take out).")
    end
    if after > DB.limit then
        Print("|cffff4040Warning:|r " .. name .. " is now over the limit of " .. DB.limit .. ".")
    end
    RefreshAll()
end

---------------------------------------------------------------------
-- Placing flasks into the trade window
---------------------------------------------------------------------
-- What is currently in my side of the trade window (slots 1-6): counts and slot numbers per flask
local function TradeFlasks()
    local counts, slots = {}, {}
    for i = 1, 6 do
        local name, _, qty = GetTradePlayerItemInfo(i)
        if name then
            local key = FlaskKeyByID(ItemID(GetTradePlayerItemLink(i)))
            if key then
                counts[key] = (counts[key] or 0) + (qty or 1)
                slots[key] = slots[key] or {}
                table.insert(slots[key], i)
            end
        end
    end
    return counts, slots
end

local function StackMax(key)
    return select(8, GetItemInfo(FLASKS[key].id)) or 20
end

-- Auto-combine, part 1: put the item on the cursor back into the bags, merging it into a partial
-- stack of the same flask if there is one, otherwise into the first empty slot.
local function ReturnCursorToBags(key)
    local id, stackMax = FLASKS[key].id, StackMax(key)
    for bag = 0, 4 do
        for slot = 1, GetContainerNumSlots(bag) do
            if not CursorHasItem() then return true end
            if ItemID(GetContainerItemLink(bag, slot)) == id then
                local _, count, locked = GetContainerItemInfo(bag, slot)
                if count and count < stackMax and not locked then PickupContainerItem(bag, slot) end
            end
        end
    end
    for bag = 0, 4 do
        for slot = 1, GetContainerNumSlots(bag) do
            if not CursorHasItem() then return true end
            if not GetContainerItemLink(bag, slot) then PickupContainerItem(bag, slot) end
        end
    end
    if CursorHasItem() then ClearCursor(); return false end
    return true
end

-- Auto-combine, part 2: merge partial stacks of one flask in the bags, one merge per step
local function ConsolidateStep(key)
    if CursorHasItem() then return false end   -- the player is holding something, don't interfere
    local id, stackMax = FLASKS[key].id, StackMax(key)
    local partial = {}
    for bag = 0, 4 do
        for slot = 1, GetContainerNumSlots(bag) do
            if ItemID(GetContainerItemLink(bag, slot)) == id then
                local _, count, locked = GetContainerItemInfo(bag, slot)
                if count and count < stackMax and not locked then
                    partial[#partial + 1] = { bag = bag, slot = slot, count = count }
                end
            end
        end
    end
    if #partial < 2 then return false end
    table.sort(partial, function(a, b) return a.count < b.count end)
    local src, dst = partial[1], partial[#partial]
    Dbg(L_INFO, "COMBINE", "%s: merging %d (bag %d slot %d) into %d (bag %d slot %d)",
        FLASKS[key].short, src.count, src.bag, src.slot, dst.count, dst.bag, dst.slot)
    PickupContainerItem(src.bag, src.slot)
    PickupContainerItem(dst.bag, dst.slot)
    if CursorHasItem() then ClearCursor() end
    return true
end

local function Consolidate(key, tries)
    tries = tries or 0
    if tries >= 6 then return end
    if ConsolidateStep(key) then
        After(0.4, function() Consolidate(key, tries + 1) end)   -- let the client update before the next merge
    end
end

local function ConsolidateAll()
    for _, key in ipairs(FLASK_ORDER) do Consolidate(key) end
end

-- Takes this flask back out of the trade window and returns it to the bags
local function RemoveFlasks(key)
    local _, slots = TradeFlasks()
    local list = slots[key]
    if not list then return end
    for _, slotNo in ipairs(list) do
        ClearCursor()
        ClickTradeButton(slotNo)
        if CursorHasItem() then
            local ok = ReturnCursorToBags(key)
            Dbg(L_INFO, "REMOVE", "trade slot %d: %s returned to bags (%s)", slotNo, FLASKS[key].short, ok and "ok" or "put back where it came from")
        else
            Dbg(L_INFO, "REMOVE", "trade slot %d: %s removed (nothing left on the cursor)", slotNo, FLASKS[key].short)
        end
    end
    if DB.autoCombine then After(0.5, function() Consolidate(key) end) end
end

-- Placing flasks: auto-split, then put the exact-size stack into the trade window.
-- The trade packet carries only a bag slot (no quantity), so a partial stack is first split into an
-- empty bag slot, we wait until that new stack exists, and only then is it moved into the trade.
local busyUntil = 0
local function IsPlacing() return GetTime() < busyUntil end

local function FindEmptyBagSlot()
    for bag = 0, 4 do
        local freeSlots, bagType = GetContainerNumFreeSlots(bag)
        if freeSlots and freeSlots > 0 and bagType == 0 then
            for slot = 1, GetContainerNumSlots(bag) do
                if not GetContainerItemLink(bag, slot) then return bag, slot end
            end
        end
    end
end

-- Polls cond() until it is true (then onOk) or the timeout passes (then onFail)
local function WaitFor(cond, onOk, onFail, timeout)
    local deadline = GetTime() + (timeout or 2.5)
    local poll
    poll = Safe("wait", function()
        if cond() then onOk()
        elseif GetTime() >= deadline then onFail()
        else After(0.1, poll) end
    end)
    After(0.15, poll)
end

-- Checks that a trade slot ended up holding the expected number of flasks
local function VerifyTradeSlot(slotNo, expected, onDone)
    After(0.6, Safe("verifyPlace", function()
        if not TradeFrame:IsShown() then
            if onDone then onDone(false) end
            return
        end
        local name, _, qty = GetTradePlayerItemInfo(slotNo)
        if name and qty == expected then
            Dbg(L_INFO, "PLACE", "trade slot %d holds %d x %s (expected %d)", slotNo, qty, name, expected)
            if onDone then onDone(true, qty) end
        else
            Dbg(L_ERR, "PLACE", "trade slot %d holds %s x %s but %d was expected", slotNo, tostring(qty), tostring(name), expected)
            Print("Warning: the trade slot holds " .. tostring(qty or 0) .. " flask(s) but " .. expected ..
                  " were expected. See /of debug.")
            if onDone then onDone(false, qty or 0) end
        end
    end))
end

local function PutStackInTrade(bag, slot, slotNo, expected, onDone)
    ClearCursor()
    PickupContainerItem(bag, slot)
    ClickTradeButton(slotNo)
    if CursorHasItem() then
        Dbg(L_ERR, "PLACE", "cursor still holds an item after ClickTradeButton(%d); clearing it", slotNo)
        ClearCursor()
    end
    VerifyTradeSlot(slotNo, expected, onDone)
end

-- Moves `take` flasks from stack `st` into trade slot `slotNo`, splitting first when needed
local function PlacePiece(key, st, take, slotNo, done)
    local id = FLASKS[key].id
    if take >= st.count then
        Dbg(L_INFO, "PLACE", "bag %d slot %d: whole stack of %d -> trade slot %d", st.bag, st.slot, st.count, slotNo)
        PutStackInTrade(st.bag, st.slot, slotNo, st.count, function(ok) done(ok, st.count) end)
        return
    end
    local eb, es = FindEmptyBagSlot()
    ClearCursor()
    SplitContainerItem(st.bag, st.slot, take)
    if not eb then
        Dbg(L_INFO, "PLACE", "no empty bag slot: splitting %d of %d straight onto the cursor -> trade slot %d",
            take, st.count, slotNo)
        ClickTradeButton(slotNo)
        if CursorHasItem() then ClearCursor() end
        VerifyTradeSlot(slotNo, take, function(ok) done(ok, take) end)
        return
    end
    PickupContainerItem(eb, es)
    Dbg(L_INFO, "PLACE", "split %d off bag %d slot %d (stack of %d) into empty bag %d slot %d",
        take, st.bag, st.slot, st.count, eb, es)
    WaitFor(function()
        local _, count, locked = GetContainerItemInfo(eb, es)
        return count == take and not locked and ItemID(GetContainerItemLink(eb, es)) == id
    end, function()
        if not trade or not TradeFrame:IsShown() then
            Dbg(L_ERR, "PLACE", "trade closed before the split stack of %d could be placed", take)
            done(false, 0)
            return
        end
        Dbg(L_INFO, "PLACE", "split stack of %d ready in bag %d slot %d -> trade slot %d", take, eb, es, slotNo)
        PutStackInTrade(eb, es, slotNo, take, function(ok) done(ok, take) end)
    end, function()
        Dbg(L_ERR, "PLACE", "the split stack of %d never appeared in bag %d slot %d", take, eb, es)
        if CursorHasItem() then ClearCursor() end
        done(false, 0)
    end, 2.5)
end


-- Puts exactly n flasks into the trade: from the smallest stack that covers n (splitting it),
-- otherwise from the biggest stacks first. Optional `opts` = { silent = bool, onPlaced = fn(placedTotal) }
local function PlaceFlask(key, n, opts)
    opts = type(opts) == "table" and opts or {}
    local silent = opts.silent
    if IsPlacing() then
        if not silent then Print("Still working on the previous click, one moment.") end
        return false
    end
    local id = FLASKS[key].id
    ClearCursor()
    local stacks = {}
    for bag = 0, 4 do
        for slot = 1, GetContainerNumSlots(bag) do
            if ItemID(GetContainerItemLink(bag, slot)) == id then
                local _, count, locked = GetContainerItemInfo(bag, slot)
                if not locked then
                    stacks[#stacks + 1] = { bag = bag, slot = slot, count = count or 1 }
                end
            end
        end
    end
    if #stacks == 0 then
        Dbg(L_ERR, "PLACE", "no usable %s (id %d) in bags 0-4 (missing, or all stacks locked)", FLASKS[key].name, id)
        if not silent then Print("No " .. FLASKS[key].name .. " available in your bags.") end
        return false
    end

    local covering
    for _, st in ipairs(stacks) do
        if st.count >= n and (not covering or st.count < covering.count) then covering = st end
    end
    local pieces, need = {}, n
    if covering then
        pieces[1] = { st = covering, take = n }
        need = 0
    else
        table.sort(stacks, function(a, b) return a.count > b.count end)
        for _, st in ipairs(stacks) do
            if need <= 0 then break end
            local take = math.min(need, st.count)
            pieces[#pieces + 1] = { st = st, take = take }
            need = need - take
        end
    end

    local free = {}
    for i = 1, 6 do
        if not GetTradePlayerItemInfo(i) then free[#free + 1] = i end
    end
    while #pieces > #free do
        local dropped = table.remove(pieces)
        need = need + dropped.take
    end
    local queuedAmount = 0
    for _, p in ipairs(pieces) do queuedAmount = queuedAmount + p.take end
    Dbg(L_INFO, "PLACE", "%s x%d requested: %d piece(s), %d free trade slot(s), short by %d",
        FLASKS[key].short, n, #pieces, #free, need)
    if #pieces == 0 then
        if not silent then Print("No free trade slots.") end
        return false
    end

    busyUntil = GetTime() + 12   -- safety net so a failed step can never lock the buttons
    local idx, placedTotal = 0, 0
    local function nextPiece(ok, placedQty)
        if placedQty and placedQty > 0 then placedTotal = placedTotal + placedQty end
        if not ok then
            busyUntil = 0
            if not silent then Print("Could not place the flasks. See /of debug for details.") end
            if opts.onPlaced then opts.onPlaced(placedTotal, false) end
            return
        end
        idx = idx + 1
        local piece = pieces[idx]
        if not piece then
            busyUntil = 0
            if need > 0 then
                Dbg(L_ERR, "PLACE", "short by %d flask(s): not enough in bags or no free trade slots", need)
                if not silent then Print("Not enough flasks / free trade slots for the full amount.") end
            end
            if opts.onPlaced then opts.onPlaced(placedTotal > 0 and placedTotal or queuedAmount, true) end
            return
        end
        PlacePiece(key, piece.st, piece.take, free[idx], nextPiece)
    end
    nextPiece(true, 0)
    return true, queuedAmount
end

---------------------------------------------------------------------
-- Trade panel
---------------------------------------------------------------------
local panel = CreateFrame("Frame", "OnlyFlasksTradePanel", UIParent)
panel:SetSize(260, 278)   -- taller while the over-limit warning is shown
panel:SetFrameStrata("DIALOG")
panel:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
})
RegisterBG(panel)
RegisterBorder(panel)
panel:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", -27, -12)   -- replaced by DockPanel() each time a trade opens

-- Docks the panel just right of the trade window's visible edge.
-- The stock TradeFrame is 384 px wide but its art ends 35 px short of that (its hit-rect inset), and the
-- close button pokes a few px past the art. UI skins (ElvUI and similar) strip the art and draw a
-- .backdrop instead, so when one exists its box is the visible edge.
local PANEL_GAP = 4          -- space between the trade window and the panel
local ART_TOP = 12           -- the stock art's top border sits 12 px below the frame's top
local CLOSE_PAD = 6          -- transparent padding on the right of the close button's texture
local function DockPanel()
    local tf = TradeFrame
    local tfRight, tfTop = tf and tf:GetRight(), tf and tf:GetTop()
    if not (tfRight and tfTop) then return end   -- not laid out yet: keep the default anchor
    local edge, top
    local bd = tf.backdrop
    if bd and bd.GetRight and bd:GetRight() and bd:GetTop() then
        edge, top = bd:GetRight(), bd:GetTop()
    else
        local _, insetRight = tf:GetHitRectInsets()
        edge, top = tfRight - (insetRight or 35), tfTop - ART_TOP
        local cb = TradeFrameCloseButton
        if cb and cb:IsShown() and cb:GetRight() then edge = math.max(edge, cb:GetRight() - CLOSE_PAD) end
    end
    -- offsets are measured in the trade frame's scale; SetPoint wants them in the panel's
    local ratio = (tf:GetEffectiveScale() or 1) / (panel:GetEffectiveScale() or 1)
    local x, y = (edge - tfRight + PANEL_GAP) * ratio, (top - tfTop) * ratio
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", tf, "TOPRIGHT", x, y)
    Dbg(L_TRACE, "PANEL", "docked at %.1f, %.1f from the trade frame's top right (%s)", x, y, bd and "skin backdrop" or "stock art")
end
panel:Hide()

local TRADE_MODES = { "group", "ungrouped" }
local TRADE_MODE_LABEL = {
    group = "Raid",
    ungrouped = "Ungrouped",
}
local TRADE_MODE_TIP = {
    group = "Raid: only when you are Raid Leader or assistant (party is ungrouped)",
    ungrouped = "Panel is hidden",
}

local UpdatePanel
local CanHandleTrade   -- used by the trade events further down, so it lives outside the block below
do
    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.title:SetPoint("TOPLEFT", 16, -16)

    panel.skipRecord = CreateFrame("CheckButton", "OnlyFlasksSkipRecordTrade", panel, "UICheckButtonTemplate")
    panel.skipRecord:SetSize(24, 24)
    panel.skipRecord:SetPoint("TOPLEFT", 12, -38)
    _G["OnlyFlasksSkipRecordTradeText"]:SetText("Do not record this transaction")
    _G["OnlyFlasksSkipRecordTradeText"]:SetWidth(220)
    panel.skipRecord:SetScript("OnClick", function(self)
        if trade then trade.skipRecord = self:GetChecked() and true or false end
    end)

    panel.groupBtn = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    panel.groupBtn:SetSize(228, 22)
    panel.groupBtn:SetPoint("TOPLEFT", 16, -66)
    panel.groupBtn:SetScript("OnClick", function()
        if not trade then return end
        local info = GetRoster()[trade.name] or {}
        local cur = GroupOf(trade.name, trade.class or info.class, info.role)
        for i, g in ipairs(GROUPS) do
            if g == cur then DB.roles[trade.name] = GROUPS[(i % #GROUPS) + 1]; break end
        end
        RefreshAll()
    end)

    panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.status:SetPoint("TOPLEFT", 16, -96)

    panel.hintBtn = CreateFrame("Button", nil, panel)
    panel.hintBtn:SetSize(28, 28)
    panel.hintBtn:SetPoint("TOPLEFT", 16, -118)
    panel.hintBtn.icon = panel.hintBtn:CreateTexture(nil, "ARTWORK")
    panel.hintBtn.icon:SetAllPoints()
    panel.hintBtn:SetScript("OnEnter", function(self)
        if trade and trade.hintLink then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(trade.hintLink)
            GameTooltip:Show()
        end
    end)
    panel.hintBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    panel.hintText = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.hintText:SetPoint("TOPLEFT", panel.hintBtn, "TOPRIGHT", 8, 0)
    panel.hintText:SetWidth(190)
    panel.hintText:SetHeight(48)
    panel.hintText:SetJustifyH("LEFT")
    panel.hintText:SetJustifyV("TOP")

    -- Turns a flask button gray (desaturates and dims its button art) or restores it
    local function SetButtonGray(b, gray)
        local c = gray and 0.55 or 1
        local found = false
        b.grayed = gray and true or false
        if b.RefreshSkin then b.RefreshSkin() end   -- modern/flat styles show the gray state themselves
        local function tint(tex)
            if tex then
                tex:SetDesaturated(gray and 1 or 0)
                tex:SetVertexColor(c, c, c)
                found = true
            end
        end
        tint(b:GetNormalTexture())
        tint(b:GetPushedTexture())
        tint(b:GetDisabledTexture())
        local name = b:GetName()
        if name then
            for _, part in ipairs({ "Left", "Middle", "Right" }) do tint(_G[name .. part]) end
        end
        -- fallback when the template exposes no textures: a gray wash over the button
        if not found then
            if gray then b.grayFrame:Show() else b.grayFrame:Hide() end
        end
    end

    local PANEL_HEIGHT = 278
    local WARN_TOP, WARN_BOTTOM_PAD, WARN_FALLBACK_H = 270, 14, 26   -- fallback = two lines of small text
    local function OverLimitText(name, got)
        return tostring(name) .. " already has " .. got .. "/" .. DB.limit .. " flasks. Shift-click a flask button to give another."
    end

    panel.flaskBtn = {}
    for i, key in ipairs(FLASK_ORDER) do
        local b = CreateFrame("Button", "OnlyFlasksFlaskButton" .. key, panel, "UIPanelButtonTemplate")
        b:SetSize(228, 26)
        b:SetPoint("TOPLEFT", 16, -178 - (i - 1) * 30)
        b.key = key
        b.grayFrame = CreateFrame("Frame", nil, b)   -- only used if the button art cannot be tinted
        b.grayFrame:SetAllPoints(b)
        b.grayFrame:SetFrameLevel(b:GetFrameLevel() + 3)
        b.gray = b.grayFrame:CreateTexture(nil, "OVERLAY")
        b.gray:SetAllPoints(b.grayFrame)
        b.gray:SetTexture(0.5, 0.5, 0.5, 0.55)
        b.grayFrame:Hide()
        b:SetScript("OnClick", Safe("flaskButton", function(self)
            if not trade then return end
            if IsPlacing() then Print("Still working on the previous click, one moment."); return end
            local counts, slots = TradeFlasks()
            if slots[self.key] then   -- already in the trade: second click takes it back out
                trade.userRemoved = trade.userRemoved or {}
                trade.userRemoved[self.key] = true
                if trade.pendingPlaced then trade.pendingPlaced[self.key] = nil end
                if trade.autoPlacedKey == self.key then
                    trade.autoPlacedKey, trade.autoPlacedAmount = nil, nil
                end
                Dbg(L_INFO, "REMOVE", "button clicked: removing %s from the trade (cancelling my accept first)", self.key)
                if CancelTradeAccept then CancelTradeAccept() end
                RemoveFlasks(self.key)
                UpdatePanel()
                return
            end
            local others = 0   -- flasks of the other types already sitting in the trade
            for _, c in pairs(counts) do others = others + c end
            local remaining = DB.limit - Received(trade.name) - others
            if remaining <= 0 then
                if IsShiftKeyDown() then remaining = 1
                elseif others > 0 then
                    Print("The trade already holds " .. others .. " flask(s). Click that flask again to take it out first.")
                    return
                else
                    Print(OverLimitText(trade.name, Received(trade.name)))
                    return
                end
            end
            if trade.userRemoved then trade.userRemoved[self.key] = nil end
            Dbg(L_INFO, "PLACE", "button clicked: %s for %s, placing %d", self.key, tostring(trade.name), remaining)
            local placedKey = self.key
            local started, queued = PlaceFlask(placedKey, remaining, {
                onPlaced = function(finalQty)
                    if trade and trade.pendingPlaced then
                        if finalQty and finalQty > 0 then
                            trade.pendingPlaced[placedKey] = finalQty
                        else
                            trade.pendingPlaced[placedKey] = nil
                        end
                        UpdatePanel()
                    end
                end,
            })
            if started and queued and queued > 0 and trade then
                trade.pendingPlaced = trade.pendingPlaced or {}
                trade.pendingPlaced[placedKey] = queued
                UpdatePanel()
            end
        end))
        panel.flaskBtn[key] = b
    end

    panel.warning = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.warning:SetPoint("TOPLEFT", 16, -270)
    panel.warning:SetWidth(228)
    panel.warning:SetJustifyH("LEFT")
    panel.warning:Hide()

    local function SetOverLimitWarning(show, got)
        if show then
            -- two fixed lines, so the text never wraps mid-word against the border
            panel.warning:SetText("|cffff4040Over limit:|r already received " .. got .. "/" .. DB.limit ..
                ".\nShift-click a flask to give more.")
            panel.warning:Show()
            local h = panel.warning.GetStringHeight and panel.warning:GetStringHeight()
            if not h or h < WARN_FALLBACK_H then h = WARN_FALLBACK_H end
            panel:SetHeight(math.ceil(WARN_TOP + h + WARN_BOTTOM_PAD))
        else
            panel.warning:Hide()
            panel:SetHeight(PANEL_HEIGHT)
        end
    end

    -- Auto-place on: a raider who already has the limit offers a trinket (asks for more flasks).
    -- Warn in chat once per trade, right away, and in the panel for as long as it holds.
    local function CheckOverLimitRequest(link, got)
        local overLimit = DB.autoPlace and link and IsTrinket(link) == true and got >= DB.limit
        SetOverLimitWarning(overLimit, got)
        if overLimit and not trade.overLimitWarned then
            trade.overLimitWarned = true
            Print("|cffff4040Warning:|r " .. OverLimitText(trade.name, got))
            Dbg(L_INFO, "AUTOPLACE", "%s offered %s but already has %d/%d flasks; nothing placed",
                tostring(trade.name), tostring(link), got, DB.limit)
        end
    end

    CanHandleTrade = function(partnerName)
        if EffectiveTradeMode() == "ungrouped" or GetNumRaidMembers() == 0 then return true, nil end
        if not (partnerName and GetRoster()[partnerName]) then
            return false, "partner is not in your raid"
        end
        if not (IsRaidLeader() or IsRaidOfficer()) then
            return false, "in a raid this requires raid leader or assistant"
        end
        return true, nil
    end

    -- Automatically places the detected flask amount into the trade window ONLY when a trinket
    -- is traded and produces a known flask (saved mapping or tooltip heuristic; no group fallback).
    -- Never calls AcceptTrade(); the user still clicks Trade manually.
    AutoPlaceDetectedFlask = function(trinketLink, detectedKey)
        if not trade or not TradeFrame or not TradeFrame:IsShown() then
            Dbg(L_TRACE, "AUTOPLACE", "skip: trade state or TradeFrame not active (trade=%s, shown=%s)",
                tostring(trade ~= nil), tostring(TradeFrame and TradeFrame:IsShown()))
            return
        end
        if not (DB and DB.autoPlace) then
            Dbg(L_TRACE, "AUTOPLACE", "skip for %s: option autoPlace is disabled", tostring(trade.name))
            return
        end
        if EffectiveTradeMode() == "ungrouped" or not CanHandleTrade(trade.name) then
            Dbg(L_TRACE, "AUTOPLACE", "skip for %s: tradeMode=%s or trade not handled",
                tostring(trade.name), EffectiveTradeMode())
            return
        end
        if not trinketLink then
            Dbg(L_TRACE, "AUTOPLACE", "skip for %s: no hint item in target trade slots", tostring(trade.name))
            return
        end
        local isTrink = IsTrinket(trinketLink)
        if isTrink ~= true then
            Dbg(L_TRACE, "AUTOPLACE", "skip trinket %s for %s: IsTrinket=%s (not confirmed as a trinket)",
                tostring(trinketLink), tostring(trade.name), tostring(isTrink))
            return
        end
        if not detectedKey then
            Dbg(L_TRACE, "AUTOPLACE", "skip trinket %s for %s: no saved mapping or tooltip heuristic match (group fallback disabled)",
                tostring(trinketLink), tostring(trade.name))
            return
        end
        if IsPlacing() then
            Dbg(L_TRACE, "AUTOPLACE", "skip trinket %s -> %s for %s: placement already in progress",
                tostring(trinketLink), tostring(detectedKey), tostring(trade.name))
            return
        end
        trade.userRemoved = trade.userRemoved or {}
        if trade.userRemoved[detectedKey] then
            Dbg(L_TRACE, "AUTOPLACE", "skip trinket %s -> %s for %s: user manually removed %s earlier in this trade",
                tostring(trinketLink), tostring(detectedKey), tostring(trade.name), tostring(detectedKey))
            return
        end

        -- If a previous auto-placed flask type no longer matches the detected flask, pull it back first
        if trade.autoPlacedKey and trade.autoPlacedKey ~= detectedKey then
            local _, prevSlots = TradeFlasks()
            if prevSlots[trade.autoPlacedKey] then
                Dbg(L_INFO, "AUTOPLACE", "detected flask changed (%s -> %s); removing prior auto-placed %s",
                    trade.autoPlacedKey, detectedKey, trade.autoPlacedKey)
                RemoveFlasks(trade.autoPlacedKey)
            end
            if trade.pendingPlaced then trade.pendingPlaced[trade.autoPlacedKey] = nil end
            trade.autoPlacedKey, trade.autoPlacedAmount = nil, nil
        end

        local counts = TradeFlasks()
        local others, otherParts = 0, {}
        for k, c in pairs(counts) do
            if k ~= detectedKey then
                others = others + c
                otherParts[#otherParts + 1] = string.format("%s x%d", k, c)
            end
        end
        local got = Received(trade.name)
        local desiredTotal = math.max(0, DB.limit - got - others)
        local currentQty = counts[detectedKey] or 0
        local toAdd = desiredTotal - currentQty
        if toAdd <= 0 then
            Dbg(L_TRACE, "AUTOPLACE", "skip for %s (trinket=%s -> %s): already satisfied or at limit (inTrade[%s]=%d, otherInTrade=[%s] total=%d, received=%d, limit=%d, desiredTotal=%d)",
                tostring(trade.name), tostring(trinketLink), tostring(detectedKey),
                tostring(detectedKey), currentQty, #otherParts > 0 and table.concat(otherParts, ", ") or "none",
                others, got, DB.limit, desiredTotal)
            if currentQty > 0 then
                trade.autoPlacedKey = detectedKey
                trade.autoPlacedAmount = currentQty
            end
            return
        end
        if trade.autoPlacedKey == detectedKey and trade.autoPlacedAmount == desiredTotal and currentQty > 0 then
            Dbg(L_TRACE, "AUTOPLACE", "skip for %s (trinket=%s -> %s): already auto-placed %s x%d (desiredTotal=%d)",
                tostring(trade.name), tostring(trinketLink), tostring(detectedKey),
                tostring(detectedKey), currentQty, desiredTotal)
            return
        end
        local onHand = GetItemCount(FLASKS[detectedKey].id)
        if onHand <= 0 then
            Dbg(L_TRACE, "AUTOPLACE", "skip trinket %s -> %s for %s: 0 %s in bags",
                tostring(trinketLink), tostring(detectedKey), tostring(trade.name), FLASKS[detectedKey].short)
            return
        end

        Dbg(L_INFO, "AUTOPLACE", "placing %d x %s for %s (trinket=%s, inTrade=%d, received=%d, limit=%d, others=%d)",
            toAdd, FLASKS[detectedKey].short, tostring(trade.name), tostring(trinketLink),
            currentQty, got, DB.limit, others)
        local started, queued = PlaceFlask(detectedKey, toAdd, {
            silent = true,
            onPlaced = function(finalQty)
                if trade then
                    if finalQty and finalQty > 0 then
                        trade.autoPlacedKey = detectedKey
                        trade.autoPlacedAmount = finalQty
                        if trade.pendingPlaced then trade.pendingPlaced[detectedKey] = finalQty end
                    else
                        if trade.pendingPlaced then trade.pendingPlaced[detectedKey] = nil end
                    end
                    UpdatePanel()
                end
            end,
        })
        if started and queued and queued > 0 then
            trade.autoPlacedKey = detectedKey
            trade.autoPlacedAmount = currentQty + queued
            trade.pendingPlaced = trade.pendingPlaced or {}
            trade.pendingPlaced[detectedKey] = currentQty + queued
            UpdatePanel()
        end
    end

    local function RefreshFlaskButtons(suggested)
        local inTrade = TradeFlasks()
        trade.pendingPlaced = trade.pendingPlaced or {}
        for key, b in pairs(panel.flaskBtn) do
            local n = GetItemCount(FLASKS[key].id)
            local actualPlaced = inTrade[key] or 0
            local pendingQty = trade.pendingPlaced[key] or 0
            -- Clear pending override once the trade slot reflects the item or placement is no longer active
            if actualPlaced > 0 then
                pendingQty = 0
                trade.pendingPlaced[key] = nil
            elseif pendingQty > 0 and not IsPlacing() and trade.autoPlacedKey ~= key then
                pendingQty = 0
                trade.pendingPlaced[key] = nil
            end
            local placed = actualPlaced > 0 and actualPlaced or pendingQty
            if placed > 0 then
                b:SetText("Remove Flask (" .. placed .. ")")
            else
                b:SetText(FlaskLink(key) .. "  (" .. n .. ")")
            end
            if n > 0 or placed > 0 then b:Enable() else b:Disable() end
            -- the selected flask (suggested, or already in the trade) keeps its normal color; the others turn gray
            SetButtonGray(b, not (key == suggested or placed > 0))
        end
    end

    UpdatePanel = function()
        if not trade or EffectiveTradeMode() == "ungrouped" or not CanHandleTrade(trade.name) then
            panel:Hide()
            return
        end
        local info = GetRoster()[trade.name] or {}
        local class = trade.class or info.class
        local group = GroupOf(trade.name, class, info.role)
        local got = Received(trade.name)

        panel.title:SetText("|c" .. ClassHex(class) .. trade.name .. "|r")
        SetOverLimitWarning(false)
        panel.skipRecord:SetChecked(trade.skipRecord and true or false)
        panel.groupBtn:SetText("Group: " .. GROUP_LABEL[group] .. " (click to change)")

        -- match roster count colors: red if over limit, green at limit, yellow below limit
        local color = got > DB.limit and "|cffff4040" or (got == DB.limit and "|cff20ff20" or "|cffffff20")
        local back = {}   -- flasks the partner is handing back in this trade (only when they have received flasks)
        local retCounts = (got > 0) and TargetFlasks() or {}
        for _, key in ipairs(FLASK_ORDER) do
            if retCounts[key] then back[#back + 1] = "|T" .. FlaskIcon(key) .. ":14|t x" .. retCounts[key] end
        end
        panel.status:SetText("Received: " .. color .. got .. "/" .. DB.limit .. "|r" ..
            (#back > 0 and ("   |cff66ccffReturning:|r " .. table.concat(back, " ")) or ""))

        -- trinket hint: the first non-empty box on their side (flasks they are returning are skipped)
        local link, hintSlot = FirstTargetTradeItem()
        local hintKey, src
        trade.hintLink, trade.hintKey = nil, nil
        if link and IsTrinket(link) == false then
            Dbg(L_TRACE, "HINT", "slot %d item %s is not a trinket; ignored", hintSlot, link)
            Dbg(L_TRACE, "AUTOPLACE", "skip slot %d item %s for %s: item is not a trinket",
                hintSlot, tostring(link), tostring(trade.name))
            panel.hintBtn:Hide()
            panel.hintText:SetText(link .. "\n|cffff6060not a trinket, ignored|r")
            panel.hintText:ClearAllPoints()
            panel.hintText:SetPoint("TOPLEFT", 16, -120)
            panel.hintText:SetWidth(228)
            link = nil
            trade.lastHint = nil
            hintKey = nil
            local suggestedNT = GROUP_FLASK[group]
            RefreshFlaskButtons(suggestedNT)
            return
        end
        if link then
            hintKey, src = HintFromItem(link)
            trade.hintLink, trade.hintKey = link, hintKey
            if trade.lastHint ~= link then
                trade.lastHint = link
                Dbg(L_INFO, "HINT", "slot %d item %s -> %s (%s)",
                    hintSlot, link, hintKey or "none", src or "no stat match, using group default")
            end
            if hintKey and DB.autoGroup and trade.groupFromHint ~= link and GetRoster()[trade.name] then
                trade.groupFromHint = link
                local g = HINT_GROUP[hintKey]
                if g and DB.roles[trade.name] ~= g then
                    DB.roles[trade.name] = g
                    group = g
                    panel.groupBtn:SetText("Group: " .. GROUP_LABEL[group] .. " (click to change)")
                    Dbg(L_INFO, "GROUP", "%s -> %s (from the trinket hint)", tostring(trade.name), g)
                    After(0.05, function() RefreshAll() end)   -- update the roster window
                end
            end
            local _, _, _, _, _, _, _, _, _, tex = GetItemInfo(link)
            panel.hintBtn.icon:SetTexture(tex or select(2, GetTradeTargetItemInfo(hintSlot)))
            panel.hintBtn:Show()
            if hintKey then
                panel.hintText:SetText(link .. "\n-> " .. FlaskLink(hintKey) .. "\n|cff999999" .. src .. "|r")
            else
                panel.hintText:SetText(link .. "\n|cff999999no stat hint, using group default|r")
            end
        else
            if trade.lastHint then
                Dbg(L_INFO, "HINT", "hint item removed from the trade")
                trade.lastHint = nil
            end
            panel.hintBtn:Hide()
            panel.hintText:SetText("|cff999999No hint item in the trade window|r")
            panel.hintText:ClearAllPoints()
            panel.hintText:SetPoint("TOPLEFT", 16, -120)
            panel.hintText:SetWidth(228)
        end
        if link then
            panel.hintText:ClearAllPoints()
            panel.hintText:SetPoint("TOPLEFT", panel.hintBtn, "TOPRIGHT", 8, 0)
            panel.hintText:SetWidth(190)
        end

        local suggested = hintKey or GROUP_FLASK[group]
        if trade.lastSuggest ~= suggested then
            trade.lastSuggest = suggested
            Dbg(L_INFO, "PANEL", "%s group=%s received=%d suggested=%s", tostring(trade.name), group, got, suggested)
        end
        CheckOverLimitRequest(link, got)
        AutoPlaceDetectedFlask(link, hintKey)
        RefreshFlaskButtons(suggested)
    end
end

---------------------------------------------------------------------
-- Record window & Reporting
---------------------------------------------------------------------
local logFrame = CreateFrame("Frame", "OnlyFlasksLog", UIParent)
logFrame:SetSize(324, 544)
logFrame:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
logFrame:SetMovable(true); logFrame:EnableMouse(true)
logFrame:RegisterForDrag("LeftButton")
logFrame:SetScript("OnDragStart", logFrame.StartMoving)
logFrame:SetScript("OnDragStop", logFrame.StopMovingOrSizing)
logFrame:SetClampedToScreen(true)
logFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
})
RegisterBG(logFrame)
RegisterBorder(logFrame)
logFrame:Hide()

local LIMIT_MIN, LIMIT_MAX = 1, 20
local UpdateOnHand, SetLimit, RefreshLog
local Report, ReportChannel, ReportToGroup, ReportStatistics, ReportStatisticsToGroup
local RaidIconTexture, Announce, UpdateMarkerDropdown

do
    local function FormatLogTitle()
        return "OnlyFlasks v" .. (GetAddOnMetadata(ADDON, "Version") or "?")
    end

    local lt = logFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lt:SetPoint("TOPLEFT", 16, -14)
    lt:SetText(FormatLogTitle())
    logFrame.titleText = lt

    local closeBtn = CreateFrame("Button", nil, logFrame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", -2, -2)

    logFrame.summary = logFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    logFrame.summary:SetPoint("TOPLEFT", 16, -62)

    -- flasks on hand: one row per flask (icon, label, count), stacked vertically
    local onhandHeader = logFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    onhandHeader:SetPoint("TOPLEFT", 16, -80)
    onhandHeader:SetText("On hand")
    logFrame.onhandRows = {}
    for i, key in ipairs(FLASK_ORDER) do
        local y = -94 - (i - 1) * 28
        local row = {}
        row.btn = CreateFrame("Button", nil, logFrame)
        row.btn:SetSize(280, 24)
        row.btn:SetPoint("TOPLEFT", 16, y)
        row.btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(FlaskLink(key))
            GameTooltip:Show()
        end)
        row.btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.icon = row.btn:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("LEFT", row.btn, "LEFT", 0, 0)
        row.label = row.btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.count = row.btn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.count:SetPoint("RIGHT", row.btn, "RIGHT", 0, 0)
        row.count:SetJustifyH("RIGHT")
        logFrame.onhandRows[key] = row
    end

    UpdateOnHand = function()
        for _, key in ipairs(FLASK_ORDER) do
            local row = logFrame.onhandRows[key]
            local n = GetItemCount(FLASKS[key].id)
            row.icon:SetTexture(FlaskIcon(key))
            row.label:SetText(FLASKS[key].label)
            row.count:SetText(string.format("|cff%s%d|r", n > 0 and "20ff20" or "ff4040", n))
        end
    end

    -- flasks each raider receives
    SetLimit = function(n)
        n = math.max(LIMIT_MIN, math.min(LIMIT_MAX, n))
        if n == DB.limit then return end
        DB.limit = n
        Dbg(L_INFO, "CFG", "flasks per raider set to %d", n)
        RefreshAll()
    end

    local limLabel = logFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    limLabel:SetPoint("TOPLEFT", 16, -193)
    limLabel:SetText("Flasks per raider:")
    local limMinus = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    limMinus:SetSize(22, 20); limMinus:SetPoint("TOPLEFT", 120, -190); limMinus:SetText("-")
    limMinus:SetScript("OnClick", function() SetLimit(DB.limit - 1) end)
    logFrame.limValue = logFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    logFrame.limValue:SetPoint("LEFT", limMinus, "RIGHT", 0, 0)
    logFrame.limValue:SetWidth(30); logFrame.limValue:SetJustifyH("CENTER")
    local limPlus = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    limPlus:SetSize(22, 20); limPlus:SetPoint("LEFT", logFrame.limValue, "RIGHT", 0, 0); limPlus:SetText("+")
    limPlus:SetScript("OnClick", function() SetLimit(DB.limit + 1) end)

    local scroll = CreateFrame("ScrollFrame", "OnlyFlasksLogScroll", logFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -218)
    scroll:SetPoint("BOTTOMRIGHT", -32, 108)
    local UI = {
        ROW_WIDTH = 278,
        NAME_WIDTH = 108,
        COUNT_WIDTH = 28,
        ROSTER_ICON = 18,
        ROW_PAD = 2,
    }
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(UI.ROW_WIDTH, 10)
    scroll:SetScrollChild(content)
    local text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT"); text:SetWidth(UI.ROW_WIDTH - 8); text:SetJustifyH("LEFT")
    text:SetSpacing(2)

    -- Builds the per-group data used by both the window and the report
    local function BuildGroups(servedOnly)
        local roster, counts = GetRoster(), Counts()
        local all = {}
        for name, c in pairs(counts) do
            local info = roster[name]
            all[name] = { class = (info and info.class) or c.class, role = info and info.role }
        end
        if not servedOnly then
            for name, info in pairs(roster) do
                if not all[name] then all[name] = { class = info.class, role = info.role } end
            end
        end
        local groups = {}
        for _, g in ipairs(GROUPS) do groups[g] = {} end
        for name, info in pairs(all) do
            local g = GroupOf(name, info.class, info.role)
            table.insert(groups[g], { name = name, class = info.class, c = counts[name] })
        end
        for _, g in ipairs(GROUPS) do
            table.sort(groups[g], function(a, b) return a.name < b.name end)
        end
        return groups
    end

    -- Roster rows: one frame per line, so each flask icon can show the flask tooltip on hover
    local rosterRows = {}
    local collapsedGroups = {}
    local function RosterRow(i)
        local row = rosterRows[i]
        if row then return row end
        row = CreateFrame("Frame", nil, content)
        row:SetSize(UI.ROW_WIDTH, UI.ROSTER_ICON + UI.ROW_PAD)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.text:SetPoint("LEFT", 4, 0); row.text:SetWidth(UI.NAME_WIDTH); row.text:SetJustifyH("LEFT")
        row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.count:SetPoint("LEFT", row.text, "RIGHT", 0, 0)
        row.count:SetWidth(UI.COUNT_WIDTH)
        row.count:SetJustifyH("LEFT")
        row:EnableMouse(true)
        row.icons = {}
        local iconStartX = 4 + UI.NAME_WIDTH + UI.COUNT_WIDTH + 10
        for k = 1, #FLASK_ORDER do
            local b = CreateFrame("Button", nil, row)
            b:SetSize(UI.ROSTER_ICON, UI.ROSTER_ICON)
            b:SetPoint("LEFT", row, "LEFT", iconStartX + (k - 1) * 44, 0)
            b.tex = b:CreateTexture(nil, "ARTWORK")
            b.tex:SetAllPoints(b)
            b.count = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            b.count:SetPoint("LEFT", b, "RIGHT", 2, 0)
            b:SetScript("OnEnter", function(self)
                if not self.key then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(FlaskLink(self.key))
                GameTooltip:AddLine("Received by " .. tostring(self.raider) .. ": " .. tostring(self.qty), 1, 1, 1)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.icons[k] = b
        end
        rosterRows[i] = row
        return row
    end

    RefreshLog = function()
        if not logFrame:IsShown() then return end
        local groups = BuildGroups()
        local entries, total, given = {}, 0, 0
        ForEachLogEntry(function(e) given = given + e.count end)
        for _, g in ipairs(GROUPS) do
            local gd = 0
            for _, r in ipairs(groups[g]) do
                total = total + 1
                if r.c and r.c.total >= DB.limit then gd = gd + 1 end
            end
            entries[#entries + 1] = { group = g, header = string.format("|cffffd200%s %s (%d/%d)|r", collapsedGroups[g] and "[+]" or "[-]", GROUP_LABEL[g], gd, #groups[g]) }
            if not collapsedGroups[g] then
                for _, r in ipairs(groups[g]) do
                    local n = r.c and r.c.total or 0
                    local col = n > DB.limit and "ffff4040" or (n == DB.limit and "ff20ff20" or "ffffff20")
                    entries[#entries + 1] = {
                        raider = r.name,
                        c = r.c,
                        nameText = string.format("|c%s%s|r", ClassHex(r.class), r.name),
                        countText = string.format("|c%s%d/%d|r", col, n, DB.limit),
                    }
                end
            end
        end
        local isEmpty = (total == 0)
        if isEmpty then entries = { { emptyMsg = true, header = "|cff999999Join a raid group.|r" } } end
        if UpdateTradeRecordButton then UpdateTradeRecordButton() else lt:SetText(FormatLogTitle()) end
        logFrame.summary:SetText(string.format("Flasks given: %d", given))
        logFrame.limValue:SetText(tostring(DB.limit))
        UpdateOnHand()

        local y = isEmpty and 28 or 0
        for i, e in ipairs(entries) do
            local row = RosterRow(i)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
            row.text:ClearAllPoints()
            if e.group or e.emptyMsg then
                row.text:SetPoint("LEFT", 0, 0)
                row.text:SetWidth(UI.ROW_WIDTH)
                row.text:SetJustifyH("CENTER")
                row.text:SetText(e.header)
                row.count:SetText("")
                row.count:Hide()
            else
                row.text:SetPoint("LEFT", 4, 0)
                row.text:SetWidth(UI.NAME_WIDTH)
                row.text:SetJustifyH("LEFT")
                row.text:SetText(e.nameText or e.header or "")
                row.count:SetText(e.countText or "")
                row.count:Show()
            end
            row:SetScript("OnMouseUp", e.group and function()
                collapsedGroups[e.group] = not collapsedGroups[e.group]
                RefreshLog()
            end or nil)
            local k = 0
            if e.raider then
                for _, key in ipairs(FLASK_ORDER) do
                    local q = e.c and e.c[key] or 0
                    if q > 0 then
                        k = k + 1
                        local b = row.icons[k]
                        b.key, b.qty, b.raider = key, q, e.raider
                        b.tex:SetTexture(FlaskIcon(key))
                        b.count:SetText("x" .. q)
                        b:Show()
                    end
                end
                row:SetHeight(UI.ROSTER_ICON + UI.ROW_PAD)
                y = y + UI.ROSTER_ICON + UI.ROW_PAD
            else
                row:SetHeight(18)
                y = y + 18
            end
            for j = k + 1, #row.icons do row.icons[j]:Hide() end
            row:Show()
        end
        for i = #entries + 1, #rosterRows do rosterRows[i]:Hide() end
        content:SetHeight(math.max(y + 4, 10))
    end
    logFrame:SetScript("OnShow", RefreshLog)

    -- Reporting
    local function Send(chan, msg)
        if chan == "self" then
            Print(msg)
        else
            SendChatMessage(msg, chan)
        end
    end

    local function SendList(chan, prefix, items, sep)
        sep = sep or "; "
        local cur, has = prefix, false
        for _, it in ipairs(items) do
            if has and #cur + #it + #sep > 240 then
                Send(chan, cur); cur = prefix .. "(cont.) "; has = false
            end
            cur = cur .. (has and sep or "") .. it
            has = true
        end
        if has then Send(chan, cur) end
    end

    Report = function(chan)
        chan = chan or "self"
        local pre = DB.reportPrefix and "OnlyFlasks: " or ""
        local groups = BuildGroups(true)
        local byFlask = {}
        for _, key in ipairs(FLASK_ORDER) do byFlask[key] = {} end
        for _, g in ipairs(GROUPS) do
            for _, raider in ipairs(groups[g]) do
                if raider.c then
                    for _, key in ipairs(FLASK_ORDER) do
                        local quantity = raider.c[key] or 0
                        if quantity > 0 then
                            table.insert(byFlask[key], raider.name .. "(" .. quantity .. ")")
                        end
                    end
                end
            end
        end
        local sent = 0
        for _, key in ipairs(FLASK_ORDER) do
            if #byFlask[key] > 0 then
                SendList(chan, pre .. FLASKS[key].name .. ": ", byFlask[key], ", ")
                sent = sent + 1
            end
        end
        if sent == 0 then Send("self", pre .. "no flasks handed out yet.") end
    end

    ReportStatistics = function(chan)
        chan = chan or "self"
        local stats = ACCOUNT_DB.stats
        local total = 0
        for _, key in ipairs(FLASK_ORDER) do total = total + (stats[key] or 0) end
        local prefix = "OnlyFlasks lifetime statistics (" .. total .. " flasks): "
        local parts = {}
        for _, key in ipairs(FLASK_ORDER) do
            parts[#parts + 1] = FLASKS[key].short .. " " .. (stats[key] or 0)
        end
        SendList(chan, prefix, parts)
    end

    ReportStatisticsToGroup = function()
        local chan = ReportChannel()
        if not chan then
            Print("No group chat available. Printing statistics here instead.")
            ReportStatistics("self")
        else
            ReportStatistics(chan)
        end
    end

    local function MakeButton(label, x, fn, w)
        local b = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
        b:SetSize(w or 76, 22); b:SetPoint("BOTTOMLEFT", x, 24); b:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end

    ReportChannel = function()
        if GetNumRaidMembers() > 0 then
            if IsRaidLeader() or IsRaidOfficer() then return "RAID" end
            return nil
        end
        return nil
    end

    ReportToGroup = function()
        local chan = ReportChannel()
        if not chan then
            Print("Raid chat needs you to be in a raid as leader or assist. Printing here instead.")
            Report("self")
            return
        end
        Dbg(L_INFO, "REPORT", "posting report to %s", chan)
        Report(chan)
    end

    local function RaidIconTag(i) return "{rt" .. i .. "}" end
    RaidIconTexture = function(i, size)
        return string.format("|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%d:%d|t", i, size or 16)
    end

    Announce = function()
        if GetNumRaidMembers() == 0 then
            Print("|cffff4040You must be in a raid to announce.|r")
            return
        end
        if not (IsRaidLeader() or IsRaidOfficer()) then
            Print("|cffff4040You must be raid leader or have assist to announce (marking and raid warning need it).|r")
            Dbg(L_INFO, "ANNOUNCE", "refused: not raid leader or assistant")
            return
        end
        local icon = tonumber(DB.raidIcon) or 8
        if icon < 1 or icon > 8 then icon = 8 end
        if GetRaidTargetIndex("player") ~= icon then SetRaidTarget("player", icon) end
        local tag = RaidIconTag(icon)
        local msg = string.format("%s Trade a trinket to %s %s %s for your flasks.", tag, tag, UnitName("player"), tag)
        local thankName = (DB.thankRaider or ""):match("^%s*(.-)%s*$")
        if thankName ~= "" then
            msg = msg .. " Thanks " .. thankName .. "!"
        end
        SendChatMessage(msg, "RAID_WARNING")
        Dbg(L_INFO, "ANNOUNCE", "marked self with icon %d and announced to raid warning", icon)
    end

    local announceBtn = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    announceBtn:SetSize(156, 22); announceBtn:SetPoint("BOTTOM", logFrame, "BOTTOM", 46, 80)
    announceBtn:SetText("Announce to raid")
    announceBtn:SetScript("OnClick", Safe("announce", Announce))
    announceBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Mark yourself with " .. RaidIconTexture(tonumber(DB.raidIcon) or 8) ..
            " and tell the raid to trade you a trinket for flasks")
        GameTooltip:AddLine("Raid leader or assist only", 1, 1, 1)
        GameTooltip:Show()
    end)
    announceBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- raid marker dropdown, to the left of the announce button (same row)
    local MARKER_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
    local markerDD = CreateFrame("Frame", "OnlyFlasksMarkerDropDown", logFrame, "UIDropDownMenuTemplate")
    markerDD:SetPoint("RIGHT", announceBtn, "LEFT", 2, -2)
    _G["OnlyFlasksMarkerDropDownMiddle"]:SetWidth(40)   -- sized by hand: the helper's argument order differs between client versions
    markerDD:SetWidth(90)
    local markerText = _G["OnlyFlasksMarkerDropDownText"]
    markerText:SetWidth(30)
    markerText:ClearAllPoints()
    markerText:SetPoint("LEFT", markerDD, "LEFT", 30, 2)
    markerText:SetJustifyH("LEFT")

    UpdateMarkerDropdown = function()
        local icon = tonumber(DB and DB.raidIcon) or 8
        if icon < 1 or icon > 8 then icon = 8 end
        markerText:SetText(RaidIconTexture(icon, 16))
    end
    UIDropDownMenu_Initialize(markerDD, function()
        local cur = tonumber(DB and DB.raidIcon) or 8
        for i = 1, 8 do
            local info = (UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo()) or {}
            info.text = RaidIconTexture(i, 16) .. " " .. MARKER_NAMES[i]
            info.value = i
            info.checked = (cur == i)
            info.func = function()
                DB.raidIcon = i
                Dbg(L_INFO, "CFG", "announce marker set to %d", i)
                UpdateMarkerDropdown()
                CloseDropDownMenus()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    local markerArrow = _G["OnlyFlasksMarkerDropDownButton"]
    markerArrow:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Raid marker used in the raid warning")
        GameTooltip:Show()
    end)
    markerArrow:HookScript("OnLeave", function() GameTooltip:Hide() end)

    -- "Flasks provided by" box, below the announce button
    local thankLabel = logFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    thankLabel:SetPoint("BOTTOMLEFT", 16, 58); thankLabel:SetText("Flasks provided by:")
    local thankHover = CreateFrame("Frame", nil, logFrame)
    thankHover:SetPoint("TOPLEFT", thankLabel, "TOPLEFT", -2, 2)
    thankHover:SetPoint("BOTTOMRIGHT", thankLabel, "BOTTOMRIGHT", 2, -2)
    thankHover:EnableMouse(true)
    thankHover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Send a thank you to the flask supplier")
        GameTooltip:Show()
    end)
    thankHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local thankEdit = CreateFrame("EditBox", "OnlyFlasksThankRaiderEdit", logFrame, "InputBoxTemplate")
    thankEdit:SetSize(150, 20)
    thankEdit:SetPoint("BOTTOMLEFT", 146, 54)
    thankEdit:SetAutoFocus(false)
    thankEdit:SetMaxLetters(40)
    thankEdit:SetScript("OnEnterPressed", function(self)
        DB.thankRaider = (self:GetText() or ""):match("^%s*(.-)%s*$")
        self:SetText(DB.thankRaider)
        self:ClearFocus()
        Dbg(L_INFO, "CFG", "thankRaider set to '%s'", DB.thankRaider)
    end)
    thankEdit:SetScript("OnEscapePressed", function(self)
        self:SetText(DB.thankRaider or "")
        self:ClearFocus()
    end)
    thankEdit:SetScript("OnEditFocusLost", function(self)
        DB.thankRaider = (self:GetText() or ""):match("^%s*(.-)%s*$")
        self:SetText(DB.thankRaider)
    end)

    -- footer credit, centered at the very bottom
    local footer = logFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOM", logFrame, "BOTTOM", 0, 10)
    footer:SetText("Made for <SoulShatter> on Warmane: Icecrown.")

    -- pick up the saved marker and name each time the window opens
    logFrame:HookScript("OnShow", function()
        UpdateMarkerDropdown()
        if not thankEdit:HasFocus() then thankEdit:SetText(DB.thankRaider or "") end
    end)

    local reportLabel = logFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    reportLabel:SetPoint("BOTTOMLEFT", 14, 29)
    reportLabel:SetText("Report")
    local reportBtn = MakeButton("Raid", 62, ReportToGroup, 60)
    reportBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local chan = ReportChannel()
        GameTooltip:SetText(chan and "Post report to raid chat"
            or "Not raid leader/assist in a raid: prints to your chat frame")
        GameTooltip:Show()
    end)
    reportBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local printBtn = MakeButton("Self", 126, function() Report("self") end, 60)
    printBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Print the report in your own chat frame only")
        GameTooltip:Show()
    end)
    printBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    MakeButton("Reset", 232, function() StaticPopup_Show("ONLYFLASKS_RESET") end)
end

StaticPopupDialogs["ONLYFLASKS_RESET"] = {
    text = "Clear the flask record? (The old one is archived. Statistics are kept.)",
    button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function()
        if #DB.log > 0 then
            table.insert(DB.history, 1, { t = time(), log = DB.log })
            while #DB.history > 10 do table.remove(DB.history) end
        end
        DB.log = {}
        RefreshAll()
        Print("Record cleared.")
    end,
}

function RefreshAll()
    if UpdateTradeRecordButton then UpdateTradeRecordButton() end
    RefreshLog(); UpdatePanel()
    if RefreshStats then RefreshStats() end
    if RefreshOptions then RefreshOptions() end
    if RefreshLists then RefreshLists() end
end

---------------------------------------------------------------------
-- Test data: a fake 25-player raid with fake flask counts (in memory only, gone on /reload)
---------------------------------------------------------------------
local LoadTestRoster, ClearTestRoster
do
    local TEST_NAMES = {
        "Aldwyn", "Brisa", "Caedmon", "Dorrin", "Elowen", "Fenric", "Galadrathiel", "Hestia", "Ivor",
        "Jessamy", "Korvin", "Lysandravale", "Maelis", "Nerys", "Orrin", "Perdita", "Quillon", "Rhosyn",
        "Soren", "Tamsin", "Ulfar", "Vesna", "Wystan", "Xandrathorne", "Yorick",
    }
    local TEST_CLASSES = { "WARRIOR", "PALADIN", "DEATHKNIGHT", "DRUID", "ROGUE", "HUNTER",
                           "MAGE", "WARLOCK", "PRIEST", "SHAMAN" }

    LoadTestRoster = function()
        testData = nil                                  -- so GetRoster() below is the real group only
        local real, me = GetRoster(), UnitName("player")
        local roster, log, now = {}, {}, time()
        local limit = DB.limit
        local none, partial, full, over = 0, 0, 0, 0

        for i, name in ipairs(TEST_NAMES) do
            if real[name] or name == me then name = name .. "Tst" end   -- never clash with a real player

            local class, role
            if i <= 3 then            -- two main tanks and a main assist, so the Tanks group is filled
                class = ({ "WARRIOR", "PALADIN", "DRUID" })[i]
                role = (i == 3) and "mainassist" or "maintank"
            else
                class = TEST_CLASSES[(i % #TEST_CLASSES) + 1]
            end
            roster[name] = { class = class, role = role }

            -- spread the raiders over every state the report has to handle
            local state, total = i % 5, limit
            if state == 0 then total = 0; none = none + 1
            elseif state == 1 then total = math.max(1, limit - 1); partial = partial + 1
            elseif state == 4 then total = limit + 1; over = over + 1
            else full = full + 1 end

            local pref = GROUP_FLASK[GroupOf(name, class, role)]
            local alt
            for _, key in ipairs(FLASK_ORDER) do if key ~= pref then alt = key; break end end
            local n = { [pref] = total }
            if total >= 2 and i % 4 == 0 then   -- every 4th raider got two different flasks
                n[pref] = total - 1
                n[alt] = 1
            end
            for _, key in ipairs(FLASK_ORDER) do
                if n[key] and n[key] > 0 then
                    log[#log + 1] = { t = now - math.random(60, 7200), name = name, class = class,
                                      flask = key, count = n[key] }
                end
            end
        end

        testData = { roster = roster, log = log }
        Dbg(L_INFO, "TEST", "loaded %d test raiders: %d none, %d below limit, %d at limit, %d over limit",
            #TEST_NAMES, none, partial, full, over)
        Print(string.format("Loaded %d fake raiders (%d with no flasks, %d below the limit, %d at it, %d over). In memory only.",
            #TEST_NAMES, none, partial, full, over))
        Print("|cffff8000Note:|r the Raid button and /of report post these fake names to real group chat. Use Self to keep it local. /of test clear removes them.")
        if not logFrame:IsShown() then logFrame:Show() end
        RefreshAll()
    end

    ClearTestRoster = function()
        if not testData then Print("No test data is loaded."); return end
        testData = nil
        Dbg(L_INFO, "TEST", "test data cleared")
        Print("Test data cleared.")
        RefreshAll()
    end
end

---------------------------------------------------------------------
-- Debug window and environment dump
---------------------------------------------------------------------
local function Len(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

local function DumpEnv()
    local ver, build, bdate, toc = GetBuildInfo()
    Dbg(L_DUMP, "DUMP", "===== environment dump =====")
    Dbg(L_DUMP, "DUMP", "addon=%s client=%s build=%s (%s) toc=%s",
        GetAddOnMetadata(ADDON, "Version"), ver, build, bdate, toc)
    Dbg(L_DUMP, "DUMP", "realm=%s player=%s raid=%d party=%d raidLeader=%s",
        GetRealmName(), UnitName("player"), GetNumRaidMembers(), GetNumPartyMembers(),
        IsRaidLeader() and "yes" or "no")
    Dbg(L_DUMP, "DUMP", "ERR_TRADE_COMPLETE='%s'", ERR_TRADE_COMPLETE)
    Dbg(L_DUMP, "DUMP", "ERR_TRADE_CANCELLED='%s'", ERR_TRADE_CANCELLED)
    for _, key in ipairs(FLASK_ORDER) do
        local fl = FLASKS[key]
        local iname = GetItemInfo(fl.id)
        local note = ""
        if iname and iname ~= fl.name then note = "  <-- NAME MISMATCH, check the item id" end
        Dbg(L_DUMP, "DUMP", "flask %s id=%d expected='%s' client='%s' carried=%d%s",
            key, fl.id, fl.name, iname or "not cached", GetItemCount(fl.id), note)
    end
    local missing = {}
    for _, a in ipairs({ "GetTradeTargetItemLink", "GetTradePlayerItemLink", "GetTradeTargetItemInfo",
        "GetTradePlayerItemInfo", "ClickTradeButton", "SplitContainerItem", "GetRaidRosterInfo",
        "GetContainerItemLink", "debugstack" }) do
        if type(_G[a]) ~= "function" then missing[#missing + 1] = a end
    end
    Dbg(L_DUMP, "DUMP", "missing APIs: %s", #missing > 0 and table.concat(missing, ", ") or "none")
    Dbg(L_DUMP, "DUMP", "settings: limit=%d learn=%s autoGroup=%s autoPlace=%s roleOverrides=%d trinketMappings=%d archived=%d logEntries=%d",
        DB.limit, DB.learn and "on" or "off", DB.autoGroup and "on" or "off", DB.autoPlace and "on" or "off",
        Len(DB.roles), Len(DB.trinkets), #DB.history, #DB.log)
    Dbg(L_DUMP, "DUMP", "tradeMode=%s (%s) autoCombine=%s borderStyle=%s",
        tostring(DB.tradeMode), TRADE_MODE_LABEL[DB.tradeMode] or "unknown",
        DB.autoCombine and "on" or "off", tostring(DB.borderStyle))
    Dbg(L_DUMP, "DUMP", "stats: endless rage=%d frost wyrm=%d stoneblood=%d",
        ACCOUNT_DB.stats.rage or 0, ACCOUNT_DB.stats.frost or 0, ACCOUNT_DB.stats.stone or 0)
    Dbg(L_DUMP, "DUMP", "record: %d raiders have received flasks; roster (excluding you): %d",
        Len(Counts()), Len(GetRoster()))
    Dbg(L_DUMP, "DUMP", "test data: %s", testData and string.format("LOADED (%d fake raiders, %d fake log entries)",
        Len(testData.roster), #testData.log) or "off")
    local nmt, nma, tankNames = 0, 0, {}
    for rname, info in pairs(GetRoster()) do
        if info.role == "maintank" then nmt = nmt + 1; tankNames[#tankNames + 1] = rname .. "(MT)"
        elseif info.role == "mainassist" then nma = nma + 1; tankNames[#tankNames + 1] = rname .. "(MA)" end
    end
    Dbg(L_DUMP, "DUMP", "roster roles (excluding you): maintank=%d mainassist=%d (both count as Tanks): %s",
        nmt, nma, #tankNames > 0 and table.concat(tankNames, ", ") or "none")
    for rname in pairs(DB.roles) do
        Dbg(L_DUMP, "DUMP", "override: %s -> %s (beats Main Tank/Assist)", rname, tostring(DB.roles[rname]))
    end
    if trade then
        Dbg(L_DUMP, "DUMP", "trade open: partner=%s class=%s snapshot=%s hint=%s autoPlaced=%s x%s",
            trade.name, trade.class, trade.snapshot and "yes" or "no", trade.hintLink or "none",
            tostring(trade.autoPlacedKey), tostring(trade.autoPlacedAmount))
        local items = {}
        for i = 1, TRADE_NUM_SLOTS do
            local nm, _, q = GetTradeTargetItemInfo(i)
            if nm then items[#items + 1] = string.format("%d:%s x%d", i, nm, q or 1) end
        end
        Dbg(L_DUMP, "DUMP", "their trade slots: %s", #items > 0 and table.concat(items, ", ") or "empty")
        local hl, hs = FirstTargetTradeItem()
        Dbg(L_DUMP, "DUMP", "hint item (first non-empty box, flasks skipped): %s (slot %s)", hl or "none", hs or "-")
        local rc = TargetFlasks()
        Dbg(L_DUMP, "DUMP", "flasks they are returning: rage=%d frost=%d stone=%d", rc.rage or 0, rc.frost or 0, rc.stone or 0)
    else
        Dbg(L_DUMP, "DUMP", "no trade open (run the dump during a trade to inspect the trade slots)")
    end
    local d = DB.dbg
    Dbg(L_DUMP, "DUMP", "logging: on=%s level=%s buffer=%d/%d echo=%s",
        d.on and "yes" or "no", LEVEL_WORD[d.level], #d.buf, d.max, d.echo and "on" or "off")
    Dbg(L_DUMP, "DUMP", "===== end dump =====")
end

local dbgFrame = CreateFrame("Frame", "OnlyFlasksDebug", UIParent)
dbgFrame:SetSize(560, 380)
dbgFrame:SetPoint("CENTER", UIParent, "CENTER", -100, 0)
dbgFrame:SetFrameStrata("DIALOG")
dbgFrame:SetMovable(true); dbgFrame:EnableMouse(true)
dbgFrame:RegisterForDrag("LeftButton")
dbgFrame:SetScript("OnDragStart", dbgFrame.StartMoving)
dbgFrame:SetScript("OnDragStop", dbgFrame.StopMovingOrSizing)
dbgFrame:SetClampedToScreen(true)
dbgFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
})
RegisterBG(dbgFrame)
RegisterBorder(dbgFrame)
dbgFrame:Hide()

local RefreshDebug, ShowDebug
do
    local dTitle = dbgFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dTitle:SetPoint("TOPLEFT", 16, -14); dTitle:SetText("OnlyFlasks - debug log")
    local dCount = dbgFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    dCount:SetPoint("TOPLEFT", 16, -32)
    local dClose = CreateFrame("Button", nil, dbgFrame, "UIPanelCloseButton")
    dClose:SetPoint("TOPRIGHT", -2, -2)

    local dScroll = CreateFrame("ScrollFrame", "OnlyFlasksDebugScroll", dbgFrame, "UIPanelScrollFrameTemplate")
    dScroll:SetPoint("TOPLEFT", 14, -48)
    dScroll:SetPoint("BOTTOMRIGHT", -32, 44)
    local dEdit = CreateFrame("EditBox", nil, dScroll)
    dEdit:SetMultiLine(true)
    dEdit:SetAutoFocus(false)
    dEdit:SetMaxLetters(0)
    dEdit:SetFontObject(GameFontHighlightSmall)
    dEdit:SetWidth(500)
    dEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    dScroll:SetScrollChild(dEdit)

    local dbgToggleBtn
    RefreshDebug = function()
        if not dbgFrame:IsShown() or not DB then return end
        if dbgToggleBtn then dbgToggleBtn:SetText("Logging: " .. (DB.dbg.on and "ON" or "OFF")) end
        local buf = DB.dbg.buf
        local rows = 0
        for _, line in ipairs(buf) do rows = rows + math.ceil(#line / 90) end
        dEdit:SetText(table.concat(buf, "\n"))
        dEdit:SetHeight(math.max(rows * 12 + 20, 300))
        dCount:SetText(string.format("%d lines  |  level: %s  |  logging %s  |  click the text, Ctrl+A then Ctrl+C to copy",
            #buf, LEVEL_WORD[DB.dbg.level], DB.dbg.on and "on" or "off"))
        After(0.05, function() dScroll:SetVerticalScroll(dScroll:GetVerticalScrollRange()) end)
    end

    local function DbgButton(label, x, w, fn)
        local b = CreateFrame("Button", nil, dbgFrame, "UIPanelButtonTemplate")
        b:SetSize(w, 22); b:SetPoint("BOTTOMLEFT", x, 12); b:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end
    DbgButton("Refresh", 14, 70, RefreshDebug)
    DbgButton("Dump", 90, 70, function() DumpEnv(); RefreshDebug() end)
    DbgButton("Clear", 166, 70, function() DB.dbg.buf = {}; RefreshDebug() end)
    local lvlBtn = DbgButton("", 242, 120, function(self)
        DB.dbg.level = (DB.dbg.level % 3) + 1
        DB.dbg.on = true
        self:SetText("Level: " .. LEVEL_WORD[DB.dbg.level])
        RefreshDebug()
    end)
    dbgToggleBtn = DbgButton("", 368, 120, function()
        DB.dbg.on = not DB.dbg.on
        Print("Debug logging " .. (DB.dbg.on and "ON" or "OFF") .. (DB.dbg.on and "" or " (errors are still recorded)"))
        RefreshDebug()
        if RefreshOptions then RefreshOptions() end
    end)
    dbgFrame:SetScript("OnShow", function()
        lvlBtn:SetText("Level: " .. LEVEL_WORD[DB.dbg.level])
        RefreshDebug()
    end)

    local refreshQueued = false
    OnLogAdded = function()
        if not dbgFrame:IsShown() or refreshQueued then return end
        refreshQueued = true
        After(0.3, function() refreshQueued = false; RefreshDebug() end)
    end

    ShowDebug = function(force)
        if dbgFrame:IsShown() and not force then dbgFrame:Hide() else dbgFrame:Show() end
    end
end

---------------------------------------------------------------------
-- Statistics window: lifetime totals. The record's Reset button does not touch these.
---------------------------------------------------------------------
local statsFrame = CreateFrame("Frame", "OnlyFlasksStats", UIParent)
statsFrame:SetSize(460, 276)
statsFrame:SetPoint("CENTER", UIParent, "CENTER", -320, 60)
statsFrame:SetFrameStrata("DIALOG")
statsFrame:SetMovable(true); statsFrame:EnableMouse(true)
statsFrame:RegisterForDrag("LeftButton")
statsFrame:SetScript("OnDragStart", statsFrame.StartMoving)
statsFrame:SetScript("OnDragStop", statsFrame.StopMovingOrSizing)
statsFrame:SetClampedToScreen(true)
statsFrame:SetBackdrop({
    bgFile = "Interface\\Buttons\\WHITE8X8",
    edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
    tile = true, tileSize = 32, edgeSize = 24,
    insets = { left = 6, right = 6, top = 6, bottom = 6 },
})
RegisterBG(statsFrame)
RegisterBorder(statsFrame)
statsFrame:Hide()

local ShowStats
do
    local sTitle = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sTitle:SetPoint("TOPLEFT", 16, -14); sTitle:SetText("OnlyFlasks statistics")
    local sClose = CreateFrame("Button", nil, statsFrame, "UIPanelCloseButton")
    sClose:SetPoint("TOPRIGHT", -2, -2)

    local STAT_COLS = {
        { key = "lifetime", label = "Lifetime", x = 148, w = 58 },
        { key = "day",      label = "Day",      x = 212, w = 46 },
        { key = "week",     label = "Week",     x = 264, w = 48 },
        { key = "month",    label = "Month",    x = 318, w = 54 },
        { key = "year",     label = "Year",     x = 378, w = 58 },
    }

    local sFlaskCol = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sFlaskCol:SetPoint("TOPLEFT", 16, -42)
    sFlaskCol:SetWidth(124)
    sFlaskCol:SetJustifyH("LEFT")
    sFlaskCol:SetText("Flask")

    for _, col in ipairs(STAT_COLS) do
        local hdr = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hdr:SetPoint("TOPLEFT", col.x, -42)
        hdr:SetWidth(col.w)
        hdr:SetJustifyH("RIGHT")
        hdr:SetText(col.label)
    end

    local sHeaderLine = statsFrame:CreateTexture(nil, "ARTWORK")
    sHeaderLine:SetHeight(1)
    sHeaderLine:SetPoint("TOPLEFT", 16, -57)
    sHeaderLine:SetPoint("TOPRIGHT", -16, -57)
    sHeaderLine:SetTexture(1, 0.82, 0, 0.35)

    statsFrame.rows = {}
    for i, key in ipairs(FLASK_ORDER) do
        local row = {}
        local y = -64 - (i - 1) * 30
        row.icon = statsFrame:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("TOPLEFT", 16, y)
        row.label = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.label:SetWidth(94)
        row.label:SetJustifyH("LEFT")
        row.cells = {}
        for _, col in ipairs(STAT_COLS) do
            local cell = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            cell:SetPoint("LEFT", statsFrame, "LEFT", col.x, 0)
            cell:SetPoint("TOP", row.icon, "TOP", 0, -5)
            cell:SetWidth(col.w)
            cell:SetJustifyH("RIGHT")
            row.cells[col.key] = cell
        end
        statsFrame.rows[key] = row
    end
    statsFrame.total = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    statsFrame.total:SetPoint("TOPLEFT", 16, -164)
    statsFrame.since = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statsFrame.since:SetPoint("TOPLEFT", 16, -186)

    StaticPopupDialogs["ONLYFLASKS_RESET_STATS"] = {
        text = "Reset the flask statistics? The record of who received flasks is not affected.",
        button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnAccept = function()
            ACCOUNT_DB.stats = { rage = 0, frost = 0, stone = 0, since = time(), periods = { day = {}, week = {}, month = {}, year = {} } }
            Dbg(L_INFO, "STATS", "statistics reset")
            RefreshStats()
            Print("Statistics reset.")
        end,
    }
    local sReset = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
    sReset:SetSize(110, 22); sReset:SetPoint("BOTTOMLEFT", 16, 14); sReset:SetText("Reset statistics")
    sReset:SetScript("OnClick", function() StaticPopup_Show("ONLYFLASKS_RESET_STATS") end)
    local sReportGroup = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
    sReportGroup:SetSize(64, 22); sReportGroup:SetPoint("LEFT", sReset, "RIGHT", 6, 0)
    sReportGroup:SetText("Group")
    sReportGroup:SetScript("OnClick", ReportStatisticsToGroup)
    local sReportSelf = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
    sReportSelf:SetSize(54, 22); sReportSelf:SetPoint("LEFT", sReportGroup, "RIGHT", 4, 0)
    sReportSelf:SetText("Self")
    sReportSelf:SetScript("OnClick", function() ReportStatistics("self") end)

    RefreshStats = function()
        if not DB or not ACCOUNT_DB or not ACCOUNT_DB.stats then return end
        local stats = ACCOUNT_DB.stats
        local now = time()
        local buckets = {
            day = date("%Y-%m-%d", now), week = date("%Y-W%W", now),
            month = date("%Y-%m", now), year = date("%Y", now),
        }
        local total = 0
        for _, key in ipairs(FLASK_ORDER) do
            local lifetime = stats[key] or 0
            total = total + lifetime
            local row = statsFrame.rows[key]
            row.icon:SetTexture(FlaskIcon(key))
            row.label:SetText(FLASKS[key].short)
            row.cells.lifetime:SetText(tostring(lifetime))
            for _, period in ipairs({ "day", "week", "month", "year" }) do
                local bucket = stats.periods and stats.periods[period] and stats.periods[period][buckets[period]]
                row.cells[period]:SetText(tostring(bucket and bucket[key] or 0))
            end
        end
        statsFrame.total:SetText("Lifetime total: |cffffd200" .. total .. "|r")
        statsFrame.since:SetText("Counting since " .. date("%Y-%m-%d %H:%M", stats.since or now))
    end

    statsFrame:SetScript("OnShow", function() RefreshStats() end)

    ShowStats = function(force)
        if statsFrame:IsShown() and not force then statsFrame:Hide() else statsFrame:Show() end
    end
end

-- Debug and Statistics buttons, and the ON/OFF status in the main window's title
do
    local statsOpen = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    statsOpen:SetSize(68, 20)
    statsOpen:SetPoint("TOPLEFT", logFrame, "TOPLEFT", 90, -36)
    statsOpen:SetText("Stats")
    statsOpen:SetScript("OnClick", function() ShowStats() end)

    local dbgOpen = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    dbgOpen:SetSize(68, 20)
    dbgOpen:SetPoint("TOPLEFT", logFrame, "TOPLEFT", 164, -36)
    dbgOpen:SetText("Debug")
    dbgOpen:SetScript("OnClick", function() ShowDebug() end)

    local IsRaidGroupedMode = RaidModeOn

    local function DescribeTradePanelState()
        if EffectiveTradeMode() == "ungrouped" then
            return false, "ungrouped"
        end
        if GetNumRaidMembers() > 0 then
            if IsRaidLeader() or IsRaidOfficer() then
                return true, "shown in raid"
            end
            return false, "not raid leader/assist"
        end
        return false, "not in raid"
    end

    local function ShowTradeRecordTooltip(self)
        local inRaid = IsRaidGroupedMode()
        local modeText = inRaid and "|cff20ff20Raid|r" or "|cffffd200Solo/Party|r"
        local panelActive = DescribeTradePanelState()
        local panelText = panelActive and "|cff20ff20Enabled|r" or "|cffff4040Disabled|r"
        local recText = inRaid and "|cff20ff20Enabled|r" or "|cffff4040Disabled|r"
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Mode: " .. modeText, 1, 1, 1, true)
        GameTooltip:AddLine("Trade Panel: " .. panelText, 1, 1, 1, true)
        GameTooltip:AddLine("Record Stats: " .. recText, 1, 1, 1, true)
        GameTooltip:Show()
    end

    -- Single-string title layout so ON/OFF and the TEST DATA tag always render inside titleText's bounds,
    -- paired with an invisible hover frame positioned directly over the ON/OFF text for tooltips.
    local titleFS = logFrame.titleText
    local statusHoverFrame = CreateFrame("Frame", nil, logFrame)
    statusHoverFrame:SetSize(34, 16)
    statusHoverFrame:SetPoint("TOPLEFT", titleFS, "TOPLEFT", 104, 0)
    statusHoverFrame:EnableMouse(true)
    statusHoverFrame:SetFrameLevel(logFrame:GetFrameLevel() + 5)
    statusHoverFrame:Show()
    statusHoverFrame:SetScript("OnEnter", ShowTradeRecordTooltip)
    statusHoverFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local lastStatusActive = nil
    local function SyncStatusLabel()
        local active = IsRaidGroupedMode()
        local ver = GetAddOnMetadata(ADDON, "Version") or "?"
        local statusTag = active and " |cff20ff20ON|r" or " |cffff4040OFF|r"
        local suffixTag = testData and "   |cffff8000TEST DATA|r" or ""
        titleFS:ClearAllPoints()
        titleFS:SetPoint("TOPLEFT", 16, -14)
        titleFS:SetWidth(270)
        titleFS:SetJustifyH("LEFT")
        titleFS:SetText("OnlyFlasks v" .. ver .. statusTag .. suffixTag)
        titleFS:Show()

        -- Position tooltip hitbox over the ON/OFF segment right after "OnlyFlasks v0.11.0"
        local prevText = titleFS:GetText()
        titleFS:SetText("OnlyFlasks v" .. ver)
        local baseWidth = titleFS:GetStringWidth() or 92
        titleFS:SetText("OnlyFlasks v" .. ver .. statusTag)
        local withStatusWidth = titleFS:GetStringWidth() or (baseWidth + 26)
        titleFS:SetText(prevText)

        statusHoverFrame:ClearAllPoints()
        statusHoverFrame:SetPoint("TOPLEFT", titleFS, "TOPLEFT", math.max(0, baseWidth - 2), 1)
        statusHoverFrame:SetWidth(math.max(20, (withStatusWidth - baseWidth) + 6))
        statusHoverFrame:SetHeight(16)
        statusHoverFrame:Show()

        if active ~= lastStatusActive then
            lastStatusActive = active
            if GameTooltip:IsOwned(statusHoverFrame) then
                ShowTradeRecordTooltip(statusHoverFrame)
            end
        end
    end

    local statusPollFrame = CreateFrame("Frame", nil, UIParent)
    local statusPollElapsed = 0
    statusPollFrame:SetScript("OnUpdate", function(_, elapsed)
        statusPollElapsed = statusPollElapsed + (elapsed or 0)
        if statusPollElapsed >= 0.25 then
            statusPollElapsed = 0
            SyncStatusLabel()
        end
    end)

    UpdateTradeRecordButton = function()
        lastStatusActive = nil
        SyncStatusLabel()
    end

    logFrame:HookScript("OnShow", function()
        lastStatusActive = nil
        SyncStatusLabel()
    end)

    SyncStatusLabel()
end

local function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[DeepCopy(k)] = DeepCopy(v) end
    return out
end

local lastRosterCount = -1
local wasGrouped = false   -- in a raid at the last roster change
local IsGrouped = RaidModeOn

-- Brings the trade scope in line with raid membership. Called on roster changes.
local function SyncGroupState()
    local groupedNow = IsGrouped()
    if UpdateTradeRecordButton then UpdateTradeRecordButton() end
    if groupedNow and not wasGrouped and DB.askResetOnGroup then
        StaticPopup_Show("ONLYFLASKS_GROUP_RESET")
    end
    if groupedNow ~= wasGrouped then ClearWhispered(true) end   -- joined or left: whisper again
    -- trade scope follows the raid: joining -> Raid, leaving -> Ungrouped
    local newMode
    if groupedNow and not wasGrouped then newMode = "group"
    elseif not groupedNow and wasGrouped then newMode = "ungrouped" end
    if newMode and DB.tradeMode ~= newMode then
        DB.tradeMode = newMode
        Dbg(L_INFO, "CFG", "tradeMode set to %s (raid joined or left)", newMode)
        Print("Show trade panel: " .. TRADE_MODE_LABEL[newMode])
        if RefreshOptions then RefreshOptions() end
    end
    wasGrouped = groupedNow
    UpdatePanel()
end

StaticPopupDialogs["ONLYFLASKS_GROUP_RESET"] = {
    text = "You joined a group. Reset the flask record? Lifetime statistics will be kept.",
    button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnAccept = function()
        if #DB.log > 0 then
            table.insert(DB.history, 1, { t = time(), log = DB.log })
            while #DB.history > 10 do table.remove(DB.history) end
        end
        DB.log = {}
        RefreshAll()
        Print("Flask record reset for the new group. Lifetime statistics were kept.")
    end,
}

local TRACE_EVENTS = {
    TRADE_SHOW = true, TRADE_CLOSED = true, TRADE_UPDATE = true, TRADE_TARGET_ITEM_CHANGED = true,
    TRADE_PLAYER_ITEM_CHANGED = true, TRADE_ACCEPT_UPDATE = true,
    RAID_ROSTER_UPDATE = true, PARTY_MEMBERS_CHANGED = true,
}

-- Clears one raider's saved group override, or all of them when no name is given
local function ClearRoles(arg)
    arg = (arg or ""):match("^%s*(.-)%s*$")
    if arg ~= "" then
        local name = arg:sub(1, 1):upper() .. arg:sub(2):lower()
        if DB.roles[name] then
            DB.roles[name] = nil
            Dbg(L_INFO, "GROUP", "cleared group override for %s", name)
            Print("Cleared the group override for " .. name .. ".")
            RefreshAll()
        else
            Print(name .. " has no group override.")
        end
        return
    end
    local n = Len(DB.roles)
    DB.roles = {}
    Dbg(L_INFO, "GROUP", "cleared all %d group override(s)", n)
    Print("Cleared " .. n .. " group override(s). Groups now come from Main Tank/Main Assist and class defaults.")
    RefreshAll()
end

---------------------------------------------------------------------
-- Opacity popup, list windows, and options window
---------------------------------------------------------------------
local SetOpacity, MakeOpacitySlider, MakeWindow
do
    local OPACITY_MIN = 0.2
    local opacitySliders = {}
    local settingSliders = false

    SetOpacity = function(v)
        v = math.max(OPACITY_MIN, math.min(1, tonumber(v) or 1))
        v = math.floor(v * 20 + 0.5) / 20   -- steps of 5%
        DB.opacity = v
        ApplyOpacity()
        settingSliders = true
        for _, sl in ipairs(opacitySliders) do
            sl:SetValue(v)
            sl.valueText:SetText(math.floor(v * 100 + 0.5) .. "%")
        end
        settingSliders = false
    end

    MakeOpacitySlider = function(parent, name, x, y, width)
        local sl = CreateFrame("Slider", name, parent, "OptionsSliderTemplate")
        sl:SetPoint("TOPLEFT", x, y)
        sl:SetWidth(width)
        sl:SetMinMaxValues(OPACITY_MIN, 1)
        sl:SetValueStep(0.05)
        _G[name .. "Low"]:SetText("20%")
        _G[name .. "High"]:SetText("100%")
        _G[name .. "Text"]:SetText("Background opacity")
        sl.valueText = sl:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        sl.valueText:SetPoint("TOP", sl, "BOTTOM", 0, -2)
        sl:SetScript("OnValueChanged", function(self, value)
            if settingSliders then return end
            SetOpacity(value)
        end)
        opacitySliders[#opacitySliders + 1] = sl
        return sl
    end

    MakeWindow = function(name, w, h, title)
        local fr = CreateFrame("Frame", name, UIParent)
        fr:SetSize(w, h)
        fr:SetFrameStrata("DIALOG")
        fr:SetMovable(true); fr:EnableMouse(true)
        fr:RegisterForDrag("LeftButton")
        fr:SetScript("OnDragStart", fr.StartMoving)
        fr:SetScript("OnDragStop", fr.StopMovingOrSizing)
        fr:SetClampedToScreen(true)
        fr:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
        RegisterBG(fr)
        RegisterBorder(fr)
        fr:Hide()
        local t = fr:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("TOPLEFT", 16, -14); t:SetText(title)
        local x = CreateFrame("Button", nil, fr, "UIPanelCloseButton")
        x:SetPoint("TOPRIGHT", -2, -2)
        return fr
    end
end

-- List windows (saved trinket mappings, group overrides)
local ShowTrinkets, ShowOverrides
do
    local function MakeListWindow(name, title, hint, emptyText)
        local win = MakeWindow(name, 380, 320, title)
        local h = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        h:SetPoint("TOPLEFT", 16, -34); h:SetWidth(344)
        h:SetJustifyH("LEFT"); h:SetText(hint)
        win.scroll = CreateFrame("ScrollFrame", name .. "Scroll", win, "UIPanelScrollFrameTemplate")
        win.scroll:SetPoint("TOPLEFT", 14, -68)
        win.scroll:SetPoint("BOTTOMRIGHT", -32, 14)
        win.content = CreateFrame("Frame", nil, win.scroll)
        win.content:SetSize(320, 10)
        win.scroll:SetScrollChild(win.content)
        win.rows = {}
        win.empty = win.content:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        win.empty:SetPoint("TOPLEFT", 4, -4); win.empty:SetText(emptyText)
        return win
    end

    local function ListRow(win, i)
        local row = win.rows[i]
        if row then return row end
        row = CreateFrame("Button", nil, win.content)
        row:SetSize(318, 20)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * 22)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.text:SetPoint("LEFT", 2, 0); row.text:SetWidth(170); row.text:SetJustifyH("LEFT")
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.value:SetPoint("LEFT", 176, 0); row.value:SetWidth(100); row.value:SetJustifyH("LEFT")
        row.remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
        row.remove:SetSize(24, 18); row.remove:SetPoint("RIGHT", 0, 0); row.remove:SetText("x")
        row:SetScript("OnEnter", function(self)
            if self.tip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.tip)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        win.rows[i] = row
        return row
    end

    local function FillList(win, entries)
        for i, e in ipairs(entries) do
            local row = ListRow(win, i)
            row.text:SetText(e.text)
            row.value:SetText(e.value or "")
            row.tip = e.tip
            row.remove:SetScript("OnClick", function() e.remove() end)
            row:Show()
        end
        for i = #entries + 1, #win.rows do win.rows[i]:Hide() end
        if #entries == 0 then win.empty:Show() else win.empty:Hide() end
        win.content:SetHeight(math.max(#entries * 22, 10))
    end

    local function TrinketEntries()
        local ids = {}
        for id in pairs(DB.trinkets) do ids[#ids + 1] = id end
        table.sort(ids)
        local out = {}
        for _, id in ipairs(ids) do
            local key = DB.trinkets[id]
            local _, link = GetItemInfo(id)
            out[#out + 1] = {
                text = link or ("item " .. id),
                value = FLASKS[key] and FLASKS[key].short or tostring(key),
                tip = "item:" .. id,
                remove = function()
                    DB.trinkets[id] = nil
                    Dbg(L_INFO, "CFG", "removed the trinket mapping for item %d", id)
                    RefreshAll()
                end,
            }
        end
        return out
    end

    local function OverrideEntries()
        local roster, counts = GetRoster(), Counts()
        local names = {}
        for n in pairs(DB.roles) do names[#names + 1] = n end
        table.sort(names)
        local out = {}
        for _, n in ipairs(names) do
            local info, c = roster[n], counts[n]
            local class = (info and info.class) or (c and c.class)
            out[#out + 1] = {
                text = "|c" .. ClassHex(class) .. n .. "|r",
                value = GROUP_LABEL[DB.roles[n]] or tostring(DB.roles[n]),
                remove = function()
                    DB.roles[n] = nil
                    Dbg(L_INFO, "GROUP", "removed the group override for %s", n)
                    RefreshAll()
                end,
            }
        end
        return out
    end

    local trinketWin = MakeListWindow("OnlyFlasksTrinkets", "Saved trinket mappings",
        "Hover a trinket for its tooltip.\nClick x to remove a mapping.", "No trinket mappings saved.")
    trinketWin:SetPoint("CENTER", UIParent, "CENTER", 40, 30)
    local roleWin = MakeListWindow("OnlyFlasksOverrides", "Group overrides",
        "These beat Main Tank/Assist and class defaults.\nClick x to remove one.", "No group overrides.")
    roleWin:SetPoint("CENTER", UIParent, "CENTER", 80, -10)

    RefreshLists = function()
        if not DB then return end
        if trinketWin:IsShown() then FillList(trinketWin, TrinketEntries()) end
        if roleWin:IsShown() then FillList(roleWin, OverrideEntries()) end
    end
    trinketWin:SetScript("OnShow", function() RefreshLists() end)
    roleWin:SetScript("OnShow", function() RefreshLists() end)

    ShowTrinkets = function(force)
        if trinketWin:IsShown() and not force then trinketWin:Hide() else trinketWin:Show() end
    end
    ShowOverrides = function(force)
        if roleWin:IsShown() and not force then roleWin:Hide() else roleWin:Show() end
    end
end

-- options window
local ShowOptions
do
    local VERSION = GetAddOnMetadata(ADDON, "Version") or "?"
    local optionsFrame = MakeWindow("OnlyFlasksOptions", 400, 724, "OnlyFlasks Options  v" .. VERSION)
    optionsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

    local function Header(text, y)
        local h = optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        h:SetPoint("TOP", 0, y)
        h:SetWidth(360)
        h:SetJustifyH("CENTER")
        h:SetText(text)
        return h
    end

    local checks = {}
    -- tip = optional { title, line, ... } shown when hovering the box or its label
    local function AddCheck(label, y, get, set, tip)
        local name = "OnlyFlasksOptCheck" .. (#checks + 1)
        local cb = CreateFrame("CheckButton", name, optionsFrame, "UICheckButtonTemplate")
        cb:SetSize(24, 24); cb:SetPoint("TOPLEFT", 16, y)
        local txt = _G[name .. "Text"]
        txt:SetText(label); txt:SetWidth(332); txt:SetJustifyH("LEFT")
        if tip then
            cb:SetHitRectInsets(0, -300, 0, 0)   -- the label is part of the hover (and click) area
            cb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(tip[1], 1, 0.82, 0)
                for i = 2, #tip do GameTooltip:AddLine(tip[i], 1, 1, 1, true) end
                GameTooltip:Show()
            end)
            cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        cb:SetScript("OnClick", function(self)
            local on = self:GetChecked() and true or false
            set(on)
            Dbg(L_INFO, "CFG", "option '%s' set to %s", label, on and "on" or "off")
            RefreshOptions()
        end)
        cb.get = get
        checks[#checks + 1] = cb
    end

    local function ActionButton(label, x, y, fn, w)
        local b = CreateFrame("Button", nil, optionsFrame, "UIPanelButtonTemplate")
        b:SetSize(w or 175, 24); b:SetPoint("TOPLEFT", x, y); b:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end

    local tradingHeader = Header("Trading", -40)
    local tradingHover = CreateFrame("Frame", nil, optionsFrame)
    tradingHover:SetPoint("TOP", tradingHeader, "TOP", 0, 2)
    tradingHover:SetPoint("BOTTOM", tradingHeader, "BOTTOM", 0, -2)
    tradingHover:SetWidth(140)
    tradingHover:EnableMouse(true)
    tradingHover:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Raid Trading", 1, 0.82, 0)
        GameTooltip:AddLine("Raid mode enables the trade panel and stats; party is treated as ungrouped. Completed flask trades are recorded (unless turned off below), while stats only count in a raid.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    tradingHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

    AddCheck("Record completed flask transactions", -68,
        function() return DB.recordTrades end, function(v) DB.recordTrades = v end, {
            "Record completed flask transactions",
            "On: every completed trade that gives or returns flasks is added to the record and the statistics.",
            "Off: nothing is recorded or counted. The trade panel and auto-place still work.",
            "To skip one trade only, use \"Do not record this transaction\" in the trade panel.",
        })
    AddCheck("Set raider groups from trinket hints and flasks given", -94,
        function() return DB.autoGroup end, function(v) DB.autoGroup = v end)
    AddCheck("Merge partial flask stacks automatically", -120,
        function() return DB.autoCombine end, function(v) DB.autoCombine = v end)
    ActionButton("Merge now", 304, -120, function() ConsolidateAll(); Print("Merging partial flask stacks in your bags.") end, 80)
    AddCheck("Remember trinket choices from completed trades", -146,
        function() return DB.learn end, function(v) DB.learn = v end)
    AddCheck("Ask to reset flask record when joining a raid", -172,
        function() return DB.askResetOnGroup end, function(v) DB.askResetOnGroup = v end)
    AddCheck("Whisper raiders whose first trade item is not a trinket", -198,
        function() return DB.whisperNoTrinket end, function(v) DB.whisperNoTrinket = v end)
    AddCheck("Automatically place detected flask into trade window", -224,
        function() return DB.autoPlace end, function(v) DB.autoPlace = v; UpdatePanel() end)

    AddCheck("Prefix report lines with 'OnlyFlasks: '", -250,
        function() return DB.reportPrefix end, function(v) DB.reportPrefix = v end)

    Header("Appearance", -282)
    local borderStyleButton = ActionButton("Border style: Original", 50, -302, function()
        local cur = (DB and DB.borderStyle) or "original"
        local nextStyle = BORDER.STYLES[1]
        for i, s in ipairs(BORDER.STYLES) do
            if s == cur then nextStyle = BORDER.STYLES[(i % #BORDER.STYLES) + 1]; break end
        end
        DB.borderStyle = nextStyle
        Dbg(L_INFO, "CFG", "borderStyle set to %s", nextStyle)
        ApplyBorderStyle()
        RefreshOptions()
    end, 300)
    MakeOpacitySlider(optionsFrame, "OnlyFlasksOpacitySliderOpt", 80, -350, 240)

    Header("Debug", -398)
    AddCheck("Debug logging (errors are always recorded)", -416,
        function() return DB.dbg.on end, function(v) DB.dbg.on = v end)
    AddCheck("Print log lines to the chat frame", -442,
        function() return DB.dbg.echo end, function(v) DB.dbg.echo = v end)
    local lvlOpt = ActionButton("", 20, -472, function()
        DB.dbg.level = (DB.dbg.level % 3) + 1
        RefreshOptions(); RefreshDebug()
    end, 175)
    ActionButton("Open debug log", 205, -472, function() ShowDebug(true) end, 175)
    local testBtn = ActionButton("", 20, -500, function()
        if testData then ClearTestRoster() else LoadTestRoster() end
    end, 175)

    Header("Data", -538)
    StaticPopupDialogs["ONLYFLASKS_CLEAR_ROLES"] = {
        text = "Clear all saved group overrides? Groups will come from Main Tank/Main Assist and class defaults again.",
        button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnAccept = function() ClearRoles() end,
    }
    StaticPopupDialogs["ONLYFLASKS_CLEAR_TRINKETS"] = {
        text = "Clear all saved trinket mappings?",
        button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
        OnAccept = function()
            DB.trinkets = {}
            Dbg(L_INFO, "CFG", "cleared all trinket mappings")
            Print("Cleared all saved trinket mappings.")
            RefreshOptions()
        end,
    }
    ActionButton("Show group overrides", 20, -570, function() ShowOverrides() end, 175)
    ActionButton("Clear group overrides", 205, -570, function() StaticPopup_Show("ONLYFLASKS_CLEAR_ROLES") end, 175)
    ActionButton("Show trinket mappings", 20, -614, function() ShowTrinkets() end, 175)
    ActionButton("Clear trinket mappings", 205, -614, function() StaticPopup_Show("ONLYFLASKS_CLEAR_TRINKETS") end, 175)
    ActionButton("Reset statistics", 20, -646, function() StaticPopup_Show("ONLYFLASKS_RESET_STATS") end, 175)
    ActionButton("Reset record", 205, -646, function() StaticPopup_Show("ONLYFLASKS_RESET") end, 175)
    ActionButton("Clear whisper records", 20, -674, function() ClearWhispered() end, 175)

    local function CountText(x, y)
        local fs = optionsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", x, y); fs:SetWidth(175); fs:SetJustifyH("CENTER")
        return fs
    end
    optionsFrame.overrideCount = CountText(20, -556)
    optionsFrame.trinketCount = CountText(20, -600)

    RefreshOptions = function()
        if not DB or not optionsFrame:IsShown() then return end
        for _, cb in ipairs(checks) do cb:SetChecked(cb.get() and true or false) end
        borderStyleButton:SetText("Border style: " .. (BORDER.LABEL[DB.borderStyle] or BORDER.LABEL.original))
        lvlOpt:SetText("Debug level: " .. LEVEL_WORD[DB.dbg.level])
        optionsFrame.overrideCount:SetText("Saved group overrides: " .. Len(DB.roles))
        optionsFrame.trinketCount:SetText("Saved trinket mappings: " .. Len(DB.trinkets))
        testBtn:SetText("Test mode: " .. (testData and "On" or "Off"))
    end
    optionsFrame:SetScript("OnShow", function()
        SetOpacity(DB.opacity or 1)
        RefreshOptions()
    end)

    ShowOptions = function(force)
        if optionsFrame:IsShown() and not force then optionsFrame:Hide() else optionsFrame:Show() end
    end
end

-- Options button in the main window (Stats, Debug, and Rec toggle buttons are created above)
do
    local optOpen = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    optOpen:SetSize(68, 20); optOpen:SetPoint("TOPLEFT", logFrame, "TOPLEFT", 16, -36); optOpen:SetText("Options")
    optOpen:SetScript("OnClick", function() ShowOptions() end)
end

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
local f = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SHOW", "TRADE_CLOSED", "TRADE_UPDATE",
    "TRADE_TARGET_ITEM_CHANGED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_ACCEPT_UPDATE",
    "UI_INFO_MESSAGE", "CHAT_MSG_SYSTEM", "RAID_ROSTER_UPDATE", "PARTY_MEMBERS_CHANGED",
    "BAG_UPDATE", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do f:RegisterEvent(e) end

-- Only the client's own trade messages are worth logging (ERR_TRADE_*), not any text containing "trade"
local tradeMsgs
local function IsTradeSystemMessage(msg)
    if type(msg) ~= "string" then return false end
    if not tradeMsgs then
        tradeMsgs = {}
        for k, v in pairs(_G) do
            if type(k) == "string" and k:find("^ERR_TRADE") and type(v) == "string" then tradeMsgs[v] = true end
        end
    end
    return tradeMsgs[msg] == true
end

f:SetScript("OnEvent", Safe("OnEvent", function(_, event, a1, a2)
    if TRACE_EVENTS[event] then Dbg(L_TRACE, "EVT", "%s %s %s", event, a1, a2) end
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        -- Everything is account-wide (all three variables are listed under SavedVariables in the .toc).
        -- OnlyFlasksCharDB keeps its old name (records and settings); OnlyFlasksAccountDB holds the statistics.
        -- The old OnlyFlasksDB is only a migration source.
        OnlyFlasksDB = OnlyFlasksDB or {}
        OnlyFlasksCharDB = OnlyFlasksCharDB or {}
        OnlyFlasksAccountDB = OnlyFlasksAccountDB or {}
        DB = OnlyFlasksCharDB
        ACCOUNT_DB = OnlyFlasksAccountDB
        local legacy = OnlyFlasksDB
        if not DB.migratedFrom0104 then
            for _, key in ipairs({ "limit", "log", "history", "roles", "trinkets", "autoGroup",
                "groupOnly", "autoCombine", "learn", "opacity", "borderStyle", "dbg", "recordTrades", "tradeMode" }) do
                if DB[key] == nil and legacy[key] ~= nil then
                    DB[key] = DeepCopy(legacy[key])
                end
            end
            DB.migratedFrom0104 = true
        end
        if not ACCOUNT_DB.stats then
            if legacy.stats then
                ACCOUNT_DB.stats = DeepCopy(legacy.stats)
            else
                ACCOUNT_DB.stats = { rage = 0, frost = 0, stone = 0 }
                local earliest
                local function seed(log)
                    for _, e in ipairs(log or {}) do
                        if e.flask and e.count then ACCOUNT_DB.stats[e.flask] = (ACCOUNT_DB.stats[e.flask] or 0) + e.count end
                        if e.t and (not earliest or e.t < earliest) then earliest = e.t end
                    end
                end
                seed(legacy.log)
                for _, h in ipairs(legacy.history or {}) do seed(h.log) end
                ACCOUNT_DB.stats.since = earliest or time()
            end
        end
        DB.limit = DB.limit or 2
        DB.log = DB.log or {}
        DB.history = DB.history or {}
        DB.roles = DB.roles or {}
        DB.trinkets = DB.trinkets or {}
        if DB.autoGroup == nil then DB.autoGroup = true end
        if DB.autoCombine == nil then DB.autoCombine = true end
        if DB.autoPlace == nil then DB.autoPlace = false end
        DB.forceRaidMode = nil   -- the Override option was removed in 0.12.0
        if DB.recordTrades == nil then DB.recordTrades = true end
        if DB.askResetOnGroup == nil then DB.askResetOnGroup = true end
        -- Migrate older tradeMode values: "raid"/"raid_lead"/"group" -> "group", "everyone"/"always" -> "ungrouped"
        if DB.tradeMode == nil then
            DB.tradeMode = "ungrouped"   -- default when not in a group
        elseif DB.tradeMode == "always" then
            DB.tradeMode = (DB.groupOnly == false) and "ungrouped" or "group"
        elseif DB.tradeMode == "everyone" then
            DB.tradeMode = "ungrouped"
        elseif DB.tradeMode == "raid" or DB.tradeMode == "raid_lead" then
            DB.tradeMode = "group"
        elseif not TRADE_MODE_LABEL[DB.tradeMode] then
            DB.tradeMode = "ungrouped"
        end
        DB.groupOnly = nil
        if DB.whisperNoTrinket == nil then DB.whisperNoTrinket = true end
        if DB.reportPrefix == nil then DB.reportPrefix = false end
        if not tonumber(DB.raidIcon) then DB.raidIcon = 8 end
        DB.thankRaider = DB.thankRaider or ""
        if not BORDER.LABEL[DB.borderStyle] then DB.borderStyle = "original" end
        if ACCOUNT_DB.stats.since == nil then ACCOUNT_DB.stats.since = time() end
        if ACCOUNT_DB.stats.periods == nil then ACCOUNT_DB.stats.periods = { day = {}, week = {}, month = {}, year = {} } end
        DB.dbg = DB.dbg or {}
        if DB.dbg.on == nil then DB.dbg.on = false end
        DB.dbg.level = DB.dbg.level or L_INFO
        DB.dbg.max = DB.dbg.max or 500
        DB.dbg.buf = DB.dbg.buf or {}
        FlushPending()
        Dbg(L_INFO, "INIT", "---- session start ---- v%s, %d recorded trades, limit %d",
            GetAddOnMetadata(ADDON, "Version"), #DB.log, DB.limit)
        local migrated, dropped = 0, 0
        for rname, g in pairs(DB.roles) do
            if g == "heal" or g == "range" then DB.roles[rname] = "rangeheal"; migrated = migrated + 1
            elseif not GROUP_LABEL[g] then DB.roles[rname] = nil; dropped = dropped + 1 end
        end
        if migrated > 0 or dropped > 0 then
            Dbg(L_INFO, "GROUP", "migrated %d saved override(s) to Range, dropped %d invalid", migrated, dropped)
        end
        SetOpacity(tonumber(DB.opacity) or 1)
        ApplyBorderStyle()
        wasGrouped = IsGrouped()
        if UpdateTradeRecordButton then UpdateTradeRecordButton() end
        Print("loaded. /of to open the record window, /of help for commands.")

    elseif event == "TRADE_SHOW" then
        local name = UnitName("NPC") or (TradeFrameRecipientNameText and TradeFrameRecipientNameText:GetText())
        local _, class = UnitClass("NPC")
        trade = { name = name, class = class, skipRecord = false, pendingPlaced = {}, userRemoved = {} }
        Dbg(L_INFO, "TRADE", "opened with %s (class %s) [NPC unit=%s, frame text=%s]",
            tostring(name), tostring(class), tostring(UnitName("NPC")),
            tostring(TradeFrameRecipientNameText and TradeFrameRecipientNameText:GetText()))
        if not name then Dbg(L_ERR, "TRADE", "could not determine the trade partner's name") end
        local ok, reason = CanHandleTrade(name)
        if not ok then
            Dbg(L_INFO, "TRADE", "ignoring trade with %s (%s mode: %s; /of trademode to change)",
                tostring(name), tostring(DB.tradeMode), tostring(reason))
            trade = nil
            panel:Hide()
            return
        end
        if EffectiveTradeMode() == "ungrouped" then
            Dbg(L_INFO, "TRADE", "Ungrouped mode: no panel or whispers for %s; the trade is still recorded", tostring(name))
            panel:Hide()
            return
        end
        DockPanel()
        panel:Show()
        UpdatePanel()

    elseif event == "TRADE_ACCEPT_UPDATE" then
        if trade then
            Dbg(L_INFO, "TRADE", "accept update: player=%s target=%s", a1, a2)
            if a1 == 1 and a2 == 1 then
                trade.snapshot = SnapshotGiven()
                trade.returnSnap = SnapshotReturned()
            else
                trade.snapshot, trade.returnSnap = nil, nil
            end
            if a2 == 1 then MaybeWhisper() end   -- non-trinket still in the box when they clicked Trade (fallback)
        else
            Dbg(L_ERR, "TRADE", "accept update (%s, %s) arrived with no trade state", a1, a2)
        end

    elseif event == "UI_INFO_MESSAGE" or event == "CHAT_MSG_SYSTEM" then
        if IsTradeSystemMessage(a1) then
            Dbg(L_INFO, "MSG", "%s: '%s'%s", event, a1,
                a1 == ERR_TRADE_COMPLETE and "  (matches ERR_TRADE_COMPLETE)" or "")
        end
        if a1 == ERR_TRADE_COMPLETE then RecordTrade() end

    elseif event == "TRADE_CLOSED" then
        panel:Hide()
        busyUntil = 0
        local t = trade
        Dbg(L_INFO, "TRADE", "closed (partner=%s, snapshot pending=%s)",
            t and tostring(t.name) or "nil", (t and (t.snapshot or t.returnSnap)) and "yes" or "no")
        -- keep state briefly in case "Trade complete" arrives just after the close event
        After(1.0, function() if trade == t then trade = nil end end)
        -- tidy up partial flask stacks left in the bags after a handled trade
        if t and DB.autoCombine then After(1.5, ConsolidateAll) end

    elseif event == "TRADE_UPDATE" or event == "TRADE_TARGET_ITEM_CHANGED"
        or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "BAG_UPDATE" then
        if event == "BAG_UPDATE" and logFrame:IsShown() then UpdateOnHand() end
        if trade and panel:IsShown() then UpdatePanel() end
        -- whisper as soon as a non-trinket shows up; later updates retry if the item was not cached yet
        if trade and event ~= "BAG_UPDATE" then MaybeWhisper() end

    elseif event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
        if a1 == ADDON then Dbg(L_ERR, "BLOCKED", "%s: the game blocked the call to %s", event, tostring(a2)) end

    else -- roster changes: the window lists everyone in the group, so keep it current
        SyncGroupState()
        local rc = Len(GetRoster())
        if rc ~= lastRosterCount then
            lastRosterCount = rc
            Dbg(L_INFO, "ROSTER", "group roster updated: %d member(s) besides you", rc)
        end
        RefreshLog()
    end
end))

---------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------
SLASH_ONLYFLASKS1 = "/of"
SLASH_ONLYFLASKS2 = "/onlyflasks"
local function SlashHandler(msg)
    msg = msg or ""
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()

    if cmd == "" then
        if logFrame:IsShown() then logFrame:Hide() else logFrame:Show(); RefreshLog() end

    elseif cmd == "report" then
        local ch = rest:lower()
        local map = { raid = "RAID", party = "PARTY", guild = "GUILD", say = "SAY", self = "self", [""] = "self" }
        if ch == "group" or ch == "auto" then ReportToGroup()
        elseif map[ch] then Report(map[ch])
        else Print("report [group|raid|party|guild|say|self]") end

    elseif cmd == "reset" then
        StaticPopup_Show("ONLYFLASKS_RESET")

    elseif cmd == "limit" or cmd == "stack" then
        local n = tonumber(rest)
        if n and n >= LIMIT_MIN and n <= LIMIT_MAX then
            SetLimit(math.floor(n)); Print("Flasks per raider: " .. DB.limit)
        else Print("Usage: /of limit <" .. LIMIT_MIN .. "-" .. LIMIT_MAX .. ">  (flasks each raider receives)") end

    elseif cmd == "role" then
        local first, remainder = rest:match("^(%S+)%s*(.-)$")
        if first and first:lower() == "clear" then
            ClearRoles(remainder)
        else
            local name, g = rest:match("^(%S+)%s+(%S+)$")
            g = g and ROLE_ALIAS[g:lower()]
            if name and g then
                name = name:sub(1, 1):upper() .. name:sub(2):lower()
                DB.roles[name] = g; RefreshAll(); Print(name .. " -> " .. GROUP_LABEL[g])
            else Print("Usage: /of role <name> <tank|melee|range>  |  /of role clear [name]") end
        end

    elseif cmd == "clearroles" then
        ClearRoles(rest)

    elseif cmd == "trinket" then
        local sub = rest:match("^(%S+)")
        if sub == "list" then
            for id, key in pairs(DB.trinkets) do
                local _, link = GetItemInfo(id)
                Print((link or ("item:" .. id)) .. " -> " .. FLASKS[key].name)
            end
        elseif sub == "del" then
            local id = ItemID(rest)
            if id and DB.trinkets[id] then DB.trinkets[id] = nil; Print("Removed.") else Print("Not found.") end
        else
            local id = ItemID(rest)
            local k = rest:lower():match("(%a+)%s*$")
            local key = ({ rage = "rage", frost = "frost", stone = "stone" })[k or ""]
            if id and key then
                DB.trinkets[id] = key; Print("Saved: item " .. id .. " -> " .. FLASKS[key].name)
            else
                Print("Usage: /of trinket <shift-click item> <rage|frost|stone>  |  del <item>  |  list")
            end
        end

    elseif cmd == "debug" then
        local sub, arg = rest:match("^(%S*)%s*(.-)$")
        sub, arg = sub:lower(), arg:lower()
        local d = DB.dbg
        if sub == "" then ShowDebug()
        elseif sub == "on" then d.on = true; Print("Debug logging ON (level " .. LEVEL_WORD[d.level] .. ")")
        elseif sub == "off" then d.on = false; Print("Debug logging OFF (errors are still recorded)")
        elseif sub == "level" then
            local lv = LEVEL_BY_WORD[arg]
            if lv then d.level = lv; d.on = true; Print("Debug level: " .. arg)
            else Print("Usage: /of debug level <error|info|trace>") end
        elseif sub == "clear" then d.buf = {}; Print("Debug log cleared."); RefreshDebug()
        elseif sub == "dump" then DumpEnv(); ShowDebug(true)
        elseif sub == "echo" then d.echo = not d.echo; Print("Echo log lines to chat: " .. (d.echo and "ON" or "OFF"))
        else Print("/of debug [on|off|level <error|info|trace>|clear|dump|echo]") end

    elseif cmd == "learn" then
        DB.learn = not DB.learn
        Print("Learning trinket->flask from completed trades: " .. (DB.learn and "ON" or "OFF"))

    elseif cmd == "options" or cmd == "config" then
        ShowOptions()

    elseif cmd == "opacity" then
        local n = tonumber(rest)
        if n then
            if n > 1 then n = n / 100 end
            SetOpacity(n)
            Print("Background opacity: " .. math.floor(DB.opacity * 100 + 0.5) .. "%")
        else Print("Usage: /of opacity <20-100>") end

    elseif cmd == "border" then
        local arg = rest:lower()
        if BORDER.LABEL[arg] then
            DB.borderStyle = arg
        else
            local cur = DB.borderStyle or "original"
            local nextStyle = BORDER.STYLES[1]
            for i, s in ipairs(BORDER.STYLES) do
                if s == cur then nextStyle = BORDER.STYLES[(i % #BORDER.STYLES) + 1]; break end
            end
            DB.borderStyle = nextStyle
        end
        ApplyBorderStyle()
        Print("Border style (windows and buttons): " .. BORDER.LABEL[DB.borderStyle])

    elseif cmd == "trinkets" then
        ShowTrinkets()

    elseif cmd == "overrides" then
        ShowOverrides()

    elseif cmd == "stats" then
        if rest:lower() == "reset" then StaticPopup_Show("ONLYFLASKS_RESET_STATS") else ShowStats() end

    elseif cmd == "combine" then
        if rest:lower() == "now" then
            ConsolidateAll(); Print("Merging partial flask stacks in your bags.")
        else
            DB.autoCombine = not DB.autoCombine
            Print("Auto-combine partial flask stacks: " .. (DB.autoCombine and "ON" or "OFF") .. "  (/of combine now = run once)")
        end

    elseif cmd == "record" then
        DB.recordTrades = not DB.recordTrades
        Print("Record completed flask transactions: " .. (DB.recordTrades and "ON" or "OFF"))

    elseif cmd == "trademode" or cmd == "grouponly" then
        local arg = rest:lower()
        local map = {
            group = "group", party = "group", raid = "group", raidlead = "group", raid_lead = "group", lead = "group",
            ungrouped = "ungrouped", everyone = "ungrouped", all = "ungrouped", always = "ungrouped",
        }
        if map[arg] then
            DB.tradeMode = map[arg]
        else
            local cur = DB.tradeMode or "ungrouped"
            local nextMode = TRADE_MODES[1]
            for i, m in ipairs(TRADE_MODES) do
                if m == cur then nextMode = TRADE_MODES[(i % #TRADE_MODES) + 1]; break end
            end
            DB.tradeMode = nextMode
        end
        Print("Show trade panel: " .. TRADE_MODE_LABEL[DB.tradeMode] .. " (" .. TRADE_MODE_TIP[DB.tradeMode]:gsub("\n", ". ") .. ")")
        UpdatePanel()

    elseif cmd == "whisper" and rest:lower() == "clear" then
        ClearWhispered()

    elseif cmd == "whisper" then
        DB.whisperNoTrinket = not DB.whisperNoTrinket
        Print("Whisper raiders with no trinket in the box: " .. (DB.whisperNoTrinket and "ON" or "OFF"))

    elseif cmd == "autoplace" then
        DB.autoPlace = not DB.autoPlace
        Print("Automatically place detected flask into trade window: " .. (DB.autoPlace and "ON" or "OFF"))
        UpdatePanel()

    elseif cmd == "test" then
        local sub = rest:lower()
        if sub == "clear" or sub == "off" then ClearTestRoster() else LoadTestRoster() end

    elseif cmd == "announce" then
        Announce()

    elseif cmd == "icon" then
        local n = tonumber(rest)
        if n and n >= 1 and n <= 8 then
            DB.raidIcon = math.floor(n); if UpdateMarkerDropdown then UpdateMarkerDropdown() end; Print("Announce marker: " .. RaidIconTexture(DB.raidIcon))
        else Print("Usage: /of icon <1-8>  (1 star, 2 circle, 3 diamond, 4 triangle, 5 moon, 6 square, 7 cross, 8 skull)") end

    elseif cmd == "prefix" then
        DB.reportPrefix = not DB.reportPrefix
        Print("Prefix report lines with 'OnlyFlasks: ': " .. (DB.reportPrefix and "ON" or "OFF"))

    elseif cmd == "autogroup" then
        DB.autoGroup = not DB.autoGroup
        Print("Auto-group from trinket hints: " .. (DB.autoGroup and "ON" or "OFF"))

    else
        Print("/of - toggle record window")
        Print("/of report [group|raid|party|guild|say|self]  (group = raid chat if leader/assist, else your own chat frame)")
        Print("/of reset | /of limit <n> | /of role <name> <tank|melee|range>")
        Print("/of role clear [name] | /of clearroles  (clear saved group overrides)")
        Print("/of trinket <item link> <rage|frost|stone> | trinket del <item> | trinket list")
        Print("/of learn | /of autogroup | /of autoplace | /of record | /of trademode [group|ungrouped] | /of limit <1-20> | /of combine [now] | /of whisper [clear] | /of announce | /of icon <1-8> | /of prefix | /of stats [reset]")
        Print("/of test (load 25 fake raiders with fake flask counts for testing reports) | /of test clear")
        Print("/of debug [on|off|level <error|info|trace>|clear|dump|echo]  (no argument opens the log window)")
        Print("/of options (all settings in one window) | /of opacity <20-100> | /of border [original|modern|flat] | /of trinkets | /of overrides (list windows)")
    end
end

SlashCmdList["ONLYFLASKS"] = Safe("slash", function(msg)
    SlashHandler(msg)
    if RefreshOptions then RefreshOptions() end
    if RefreshLists then RefreshLists() end
end)
