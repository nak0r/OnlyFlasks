-- OnlyFlasks is split into several files that share one namespace.
-- Each file runs with ns.env as its environment: a name that is not local resolves to the
-- addon's shared table first, then to the game's globals. Assigning a non-local name stores it
-- in the shared table, except saved variables (OnlyFlasks*) and slash command names (SLASH_*),
-- which go to the real globals.
local ADDON_NAME, ns = ...
do
    local owned = {}
    ns.env = setmetatable({}, {
        __index = function(_, k)
            local v = ns[k]
            if v ~= nil or owned[k] then return v end
            return _G[k]
        end,
        __newindex = function(_, k, v)
            if type(k) == "string" and (k:find("^OnlyFlasks") or k:find("^SLASH_")) then
                _G[k] = v
            else
                owned[k] = true
                ns[k] = v
            end
        end,
    })
    -- Shared names that may be read before they are set: never fall back to a game global of the same name
    function ns.Declare(...)
        for i = 1, select("#", ...) do owned[(select(i, ...))] = true end
    end
end
setfenv(1, ns.env)
ns.Declare(
    "ACCOUNT_DB",
    "ADDON",
    "CHAR_DB",
    "After",
    "Announce",
    "ApplyBorderStyle",
    "ApplyOpacity",
    "AutoPlaceDetectedFlask",
    "BORDER",
    "CLASS_DEFAULT",
    "CanHandleTrade",
    "ClassHex",
    "ClearRoles",
    "ClearTestRoster",
    "ClearWhispered",
    "ConsolidateAll",
    "Counts",
    "DB",
    "Dbg",
    "DeepCopy",
    "DockPanel",
    "DumpEnv",
    "EffectiveTradeMode",
    "FLASKS",
    "FLASK_ORDER",
    "FirstTargetTradeItem",
    "FlaskIcon",
    "FlaskKeyByID",
    "FlaskLink",
    "FlushPending",
    "ForEachLogEntry",
    "GROUPS",
    "GROUP_FLASK",
    "GROUP_LABEL",
    "GetRoster",
    "GroupOf",
    "HINT_GROUP",
    "HintFromItem",
    "InitSavedVariables",
    "IsGrouped",
    "IsPlacing",
    "IsTrinket",
    "ItemID",
    "LEVEL_BY_WORD",
    "LEVEL_WORD",
    "LIMIT_MAX",
    "LIMIT_MIN",
    "L_DUMP",
    "L_ERR",
    "L_INFO",
    "L_TRACE",
    "Len",
    "LoadTestRoster",
    "MaybeWhisper",
    "OnLogAdded",
    "PlaceFlask",
    "Print",
    "ROLE_ALIAS",
    "RaidIconTexture",
    "RaidModeOn",
    "Received",
    "RecordTrade",
    "RefreshAll",
    "RefreshDebug",
    "RefreshLists",
    "RefreshLog",
    "RefreshOptions",
    "RefreshStats",
    "RegisterBG",
    "RegisterBorder",
    "RemoveFlasks",
    "Report",
    "ReportStatistics",
    "ReportStatisticsToGroup",
    "ReportToGroup",
    "Safe",
    "SetLimit",
    "SetOpacity",
    "ShowDebug",
    "ShowOptions",
    "ShowOverrides",
    "ShowStats",
    "ShowTrinkets",
    "SnapshotGiven",
    "SnapshotReturned",
    "SyncGroupState",
    "TRACE_EVENTS",
    "TRADE_ITEM_SLOTS",
    "TRADE_MODES",
    "TRADE_MODE_LABEL",
    "TRADE_MODE_TIP",
    "TRADE_NUM_SLOTS",
    "TargetFlasks",
    "TradeFlasks",
    "UpdateMarkerDropdown",
    "UpdateOnHand",
    "UpdatePanel",
    "UpdateTradeRecordButton",
    "busyUntil",
    "lastRosterCount",
    "logFrame",
    "panel",
    "testData",
    "trade",
    "wasGrouped"
)

ADDON = "OnlyFlasks"
-- shared, set further down: DB  -- (shared) ACCOUNT_DB

---------------------------------------------------------------------
-- Static data
---------------------------------------------------------------------
FLASKS = {
    rage  = { id = 46377, name = "Flask of Endless Rage",   short = "Endless Rage",  label = "Endless Rage" },
    frost = { id = 46376, name = "Flask of the Frost Wyrm", short = "Frost Wyrm", label = "Frost Wyrm" },
    stone = { id = 46379, name = "Flask of Stoneblood",     short = "Stoneblood", label = "Stoneblood" },
}
FLASK_ORDER = { "rage", "frost", "stone" }

GROUPS = { "tank", "melee", "rangeheal" }
GROUP_LABEL = {
    tank = "Tanks",
    melee = "Melee",
    rangeheal = "Range",
}
-- default flask per group (the trinket hint overrides this)
GROUP_FLASK = { tank = "stone", melee = "rage", rangeheal = "frost" }

-- the group a trinket hint points to
HINT_GROUP = { stone = "tank", rage = "melee", frost = "rangeheal" }

-- names accepted by /of role (old names heal/range still work)
ROLE_ALIAS = {
    tank = "tank", tanks = "tank",
    melee = "melee", mdps = "melee", hunter = "melee", hunters = "melee",
    range = "rangeheal", ranged = "rangeheal", rdps = "rangeheal",
    heal = "rangeheal", healer = "rangeheal", healers = "rangeheal",
    rangeheal = "rangeheal", rh = "rangeheal",
}

-- default group by class (override with the button in the trade panel or /of role)
CLASS_DEFAULT = {
    WARRIOR = "melee", ROGUE = "melee", DEATHKNIGHT = "melee", HUNTER = "melee",
    MAGE = "rangeheal", WARLOCK = "rangeheal", SHAMAN = "rangeheal",
    PRIEST = "rangeheal", PALADIN = "melee", DRUID = "rangeheal",
}

local TRADE_NOT_TRADED_SLOT = 7  -- the "will not be traded" slot (the item stays with its owner)
TRADE_ITEM_SLOTS = 6       -- slots 1-6 are really traded
TRADE_NUM_SLOTS = 7        -- every slot the trade window has

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99OnlyFlasks:|r " .. msg) end

-- Report lines shown in your own chat frame: tagged "OnlyFlasks:" only when report prefixes are on
function ReportPrint(msg)
    if DB and DB.reportPrefix then Print(msg) else DEFAULT_CHAT_FRAME:AddMessage(msg) end
end

-- Prefix for report lines sent to raid chat ("" for your own chat frame: ReportPrint tags those)
function ReportPrefix(chan)
    return (DB and DB.reportPrefix and chan ~= "self") and "OnlyFlasks: " or ""
end

-- Background opacity, applied to every addon window that registers itself here
local bgFrames = {}
function ApplyOpacity()
    local a = (DB and tonumber(DB.opacity)) or 1
    for _, fr in ipairs(bgFrames) do
        -- solid black; alpha comes from the opacity slider
        if fr.SetBackdropColor then fr:SetBackdropColor(0, 0, 0, a) end
        if fr.solidBG then fr.solidBG.tex:SetTexture(0, 0, 0, a) end
    end
end

-- Windows that come to the front when clicked or opened. All share the DIALOG layer; the game raises a
-- "top-level" window above the others on that layer, together with everything inside it.
FOCUS_FRAMES = {}
function MakeFocusable(fr)
    fr:SetFrameStrata("DIALOG")
    fr:SetToplevel(true)
    FOCUS_FRAMES[#FOCUS_FRAMES + 1] = fr
end

-- Called once every window exists (end of Events.lua): opening a window also brings it to the front.
-- Hooked last so that each window's own OnShow script stays in place.
function HookFocusOnShow()
    for _, fr in ipairs(FOCUS_FRAMES) do
        fr:HookScript("OnShow", function(self)
            self:Raise()
            if self.solidBG then self.solidBG:SetFrameLevel(math.max(0, self:GetFrameLevel() - 1)) end
        end)
        fr:HookScript("OnMouseDown", function(self)
            if self.solidBG then self.solidBG:SetFrameLevel(math.max(0, self:GetFrameLevel() - 1)) end
        end)
    end
end

-- Registers a window for the opacity slider and gives it its own solid black background.
-- The background lives on a separate child frame (just under the window's own level), so UI
-- replacements such as ElvUI that strip or re-skin the window's backdrop cannot make it transparent.
function RegisterBG(fr)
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
BORDER = {
    STYLES = { "original", "modern", "flat" },
    LABEL = {
        original = "Original",
        modern   = "Modern (Thin Blizzard)",
        flat     = "Flat",
    },
    frames = {},
}

-- shared, set further down: ApplyBorderStyle, RegisterBorder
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
function CreateFrame(frameType, name, parent, template, ...)
    local f = RawCreateFrame(frameType, name, parent, template, ...)
    if template == "UIPanelButtonTemplate" then RegisterButton(f) end
    return f
end

function ClassHex(class)
    local c = class and RAID_CLASS_COLORS[class]
    if c then return string.format("ff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255) end
    return "ffffffff"
end

function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end

function FlaskKeyByID(id)
    for k, f in pairs(FLASKS) do if f.id == id then return k end end
end

local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
function FlaskIcon(key)
    return (GetItemIcon and GetItemIcon(FLASKS[key].id)) or FALLBACK_ICON
end

-- The exact item link for a flask (built by hand when the client has not cached the item yet)
function FlaskLink(key)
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
function After(sec, fn) table.insert(timers, { t = GetTime() + sec, fn = fn }) end

---------------------------------------------------------------------
-- Debug logging (ring buffer kept in SavedVariables)
---------------------------------------------------------------------
L_DUMP, L_ERR, L_INFO, L_TRACE = 0, 1, 2, 3
local LEVEL_TAG = { [0] = "D", "E", "I", "T" }
LEVEL_WORD = { "error", "info", "trace" }
LEVEL_BY_WORD = { error = 1, info = 2, trace = 3 }
local pending = {}   -- lines logged before saved variables are loaded
-- shared, set further down: OnLogAdded  -- set by the debug window

local function SafeStr(v)
    if type(v) == "table" then return "<table>" end
    return tostring(v)
end

function Dbg(level, cat, fmt, ...)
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

function FlushPending()
    local d = DB.dbg
    for _, p in ipairs(pending) do
        if p.level <= L_ERR or (d.on and p.level <= d.level) then table.insert(d.buf, p.line) end
    end
    pending = {}
    while #d.buf > d.max do table.remove(d.buf, 1) end
end

-- Wraps a handler so Lua errors are logged with a stack trace instead of failing silently
local errCount = 0
function Safe(name, fn)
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

