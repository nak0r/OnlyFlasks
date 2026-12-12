local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Test data: a fake 25-player raid with fake flask counts (in memory only, gone on /reload)
---------------------------------------------------------------------
-- shared, set further down: LoadTestRoster, ClearTestRoster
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

function DumpEnv()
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
MakeFocusable(dbgFrame)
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

-- shared, set further down: RefreshDebug, ShowDebug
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

-- A list of labelled rows (grey label on the left, value on the right, an optional grey second line).
-- rows = { { label, value, sub?, color? } }; color "bad" = red, "good" = green, "warn" = orange.
-- Returns the list; list:Set(rows) lays them out and returns the height used.
function MakeKVList(parent, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(width); f:SetHeight(1)
    local labels, values = {}, {}
    local VALUE_X = 84
    local COLOR = { bad = "|cffff4040", good = "|cff20ff20", warn = "|cffff9900" }
    function f:Set(rows)
        local y = 0
        for i, r in ipairs(rows) do
            local l, v = labels[i], values[i]
            if not l then
                l = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                l:SetWidth(VALUE_X - 8); l:SetJustifyH("LEFT")
                v = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                v:SetWidth(width - VALUE_X); v:SetJustifyH("LEFT"); v:SetSpacing(2)
                labels[i], values[i] = l, v
            end
            local c = COLOR[r.color]
            l:SetText((r.color == "bad" and "|cffff4040" or "|cff9a9a9a") .. r.label .. "|r")
            v:SetText((c and (c .. r.value .. "|r") or r.value) .. (r.sub and ("\n|cff9a9a9a" .. r.sub .. "|r") or ""))
            l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, -y)
            v:ClearAllPoints(); v:SetPoint("TOPLEFT", VALUE_X, -y)
            l:Show(); v:Show()
            y = y + math.max(v:GetStringHeight() or 12, l:GetStringHeight() or 12) + 5
        end
        for i = #rows + 1, #labels do labels[i]:Hide(); values[i]:Hide() end
        local h = (#rows > 0) and (y - 5) or 0
        f:SetHeight(math.max(1, h))
        return h
    end
    return f
end

-- What the Guild tab shows below the numbers for this character: a notice and its buttons.
-- report = true marks Group/Self, options = true the "Guild sync options" shortcut (the options tab
-- leaves both out). Shared by the statistics window and Options > Guild Sync.
function GuildTabState()
    local role = GuildRole()
    local g = ACCOUNT_DB.guild
    local v = CurrentView((GuildRecordForDisplay()))
    local me = UnitName("player")
    local notice, actions
    local function N(style, title, text) return { style = style, title = title, text = text } end
    local function Actions(list) actions = list end
    local refresh = { label = "Refresh", w = 74, fn = function() RefreshGuildData("button"); Print("Reading Guild Information...") end }
    local group = { report = true, label = "Group", w = 64, fn = function() ReportGuildStatistics("group") end }
    local self_ = { report = true, label = "Self", w = 54, fn = function() ReportGuildStatistics("self") end }
    local options = { options = true, label = "Guild sync options", w = 140, fn = function() ShowGuildOptions(true) end }

    if role == "off" then
        notice = N("info", "Guild mode is off for " .. me,
            "Turn it on to count this character's raid flasks toward the guild record in Guild Information. Local statistics keep counting either way.")
        Actions({ { label = "Turn on guild mode", w = 140, fn = function() SetGuildMode(true) end }, options })
    elseif role == "unbound" then
        local cur = CurrentGuild()
        notice = N("info", "No guild bound",
            "Bind a guild so statistics count towards it. Until then, trades count toward local statistics only.")
        if cur then
            Actions({ { label = "Bind to <" .. cur .. ">", w = BindButtonWidth and BindButtonWidth(cur) or 220, bind = true, fn = function() AskBindGuild() end }, options })
        else
            Actions({ options })
        end
    elseif role == "noguild" or role == "otherguild" then
        local queued = DeltaTotal(g.pending)
        for _, b in pairs(g.outbox or {}) do queued = queued + DeltaTotal(b.delta) end
        local editor = AccountEditor()
        if g.last ~= nil and editor ~= nil then
            notice = N("warn", queued ~= 0 and string.format("Queued for <%s>: %d flask%s", tostring(g.bound), queued, queued == 1 and "" or "s")
                    or ("Trades here are queued for <" .. tostring(g.bound) .. ">"),
                string.format("%s isn't in the guild. %s will add these the next time it logs in.", me, editor))
        else
            notice = N("warn", "Trades here count locally only",
                string.format("%s isn't in <%s>, and no character on this account that can edit its Guild Information has synced yet.", me, tostring(g.bound)))
        end
        if role == "otherguild" then
            Actions({ { label = "Bind to <" .. tostring(CurrentGuild()) .. ">", w = BindButtonWidth and BindButtonWidth(CurrentGuild()) or 220, bind = true, fn = function() AskBindGuild() end }, options })
        else
            Actions({ options })
        end
    elseif not GS.infoLoaded and not v then
        notice = N("info", "Reading Guild Information...", "This takes a few seconds after logging in.")
        Actions({ refresh })
    elseif GS.conflict and role == "writer" then
        -- the problem itself is the first status row
        Actions({ group, self_, { label = "Resolve...", w = 90, fn = function() ShowGuildConflictPopup(GS.conflict) end }, refresh, left = 2 })
    elseif not v and not g.last then
        if role == "writer" then
            notice = N("info", "No guild flask record yet",
                "Start it with your local statistics as the starting point. You can check and change the numbers before anything is written.")
            Actions({ { label = "Start record...", w = 110, fn = function() ShowImport() end }, refresh })
        else
            notice = N("info", "No guild flask record yet",
                string.format("An officer of <%s> needs to start it from their OnlyFlasks statistics window. Until then, trades by %s count toward local statistics only.",
                    tostring(g.bound), me))
            Actions({ refresh })
        end
    elseif role == "writer" then
        Actions({ group, self_, { label = "Sync now", w = 80, fn = function() GuildSyncNow() end }, refresh, left = 2 })
    elseif role == "relay" then
        Actions({ group, self_, { label = "Send via relay", w = 110, fn = function() RelayTick(true); Print("Looking for an officer to send your flask counts to.") end }, left = 2 })
    else -- viewer: in the guild without edit rights
        local editor = AccountEditor()
        local queued = DeltaTotal(g.pending)
        if editor then
            notice = N("warn", queued ~= 0 and string.format("Queued for <%s>: %d flask%s", tostring(g.bound), queued, queued == 1 and "" or "s")
                    or ("Trades here are queued for <" .. tostring(g.bound) .. ">"),
                string.format("%s can't edit Guild Information. %s will add these the next time it logs in.", me, editor))
        else
            notice = N("info", "Viewing only", "Trades count locally only until you have sufficient rank.")
        end
        Actions({ group, self_, refresh, left = 2 })
    end
    return notice, actions or {}
end

---------------------------------------------------------------------
-- Statistics window: Local tab (lifetime totals, the record's Reset button does not touch these)
-- and Guild tab (the shared record in Guild Information)
---------------------------------------------------------------------
local statsFrame = CreateFrame("Frame", "OnlyFlasksStats", UIParent)
statsFrame:SetSize(480, 300)
statsFrame:SetPoint("CENTER", UIParent, "CENTER", -320, 60)
MakeFocusable(statsFrame)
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

do
    local sTitle = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    sTitle:SetPoint("TOPLEFT", 16, -14); sTitle:SetText("OnlyFlasks statistics")
    local sClose = CreateFrame("Button", nil, statsFrame, "UIPanelCloseButton")
    sClose:SetPoint("TOPRIGHT", -2, -2)

    local tab = "local"
    local function Vis(o, on) if on then o:Show() else o:Hide() end end
    UF_StatsGuildVisible = function() return statsFrame:IsShown() and tab == "guild" end

    -- tabs
    local tabLocal = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
    tabLocal:SetSize(70, 20); tabLocal:SetPoint("TOPLEFT", 16, -36); tabLocal:SetText("Local")
    local tabGuild = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
    tabGuild:SetSize(150, 20); tabGuild:SetPoint("LEFT", tabLocal, "RIGHT", 4, 0); tabGuild:SetText("Guild")
    local viewOnly = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    viewOnly:SetPoint("LEFT", tabGuild, "RIGHT", 10, 0)
    viewOnly:SetText("|cff8fb8ffVIEW ONLY|r")
    local tabLine = statsFrame:CreateTexture(nil, "ARTWORK")
    tabLine:SetHeight(1)
    tabLine:SetPoint("TOPLEFT", 16, -58); tabLine:SetPoint("TOPRIGHT", -16, -58)
    tabLine:SetTexture(1, 0.82, 0, 0.5)

    -- Easter egg: the <SoulShatter> logo in the bottom-right corner, on the Guild tab for characters with guild
    -- mode on while that guild is bound. Buttons on the right move left of it; the window grows to fit it.
    -- 96 units normally; 64 when the left-hand buttons need the room (a long Bind to <guild> row).
    local LOGO_SIZES, LOGO_INSET, LOGO_GAP = { 96, 64 }, 10, 16
    local guildLogo = statsFrame:CreateTexture(nil, "OVERLAY")
    guildLogo:SetPoint("BOTTOMRIGHT", statsFrame, "BOTTOMRIGHT", -LOGO_INSET, LOGO_INSET)
    guildLogo:Hide()
    local logoTex
    -- Sizes the logo and picks the texture nearest its size on screen: the client blurs a texture
    -- that is drawn larger than it is and makes it jagged when drawn at less than half its size.
    local function SetLogoSize(size)
        guildLogo:SetSize(size, size)
        local h = tonumber((GetCVar and GetCVar("gxResolution") or ""):match("%d+x(%d+)")) or 768
        local pixels = size * (statsFrame:GetEffectiveScale() or 1) * h / 768
        local tex = "Interface\\AddOns\\OnlyFlasks\\Media\\Logo" .. (pixels > 128 and "256" or pixels > 64 and "128" or "64")
        if tex ~= logoTex then guildLogo:SetTexture(tex); logoTex = tex end
    end
    SetLogoSize(LOGO_SIZES[1])

    local LOCAL_COLS = {
        { key = "lifetime", label = "Lifetime", x = 168, w = 58 },
        { key = "day",      label = "Day",      x = 232, w = 46 },
        { key = "week",     label = "Week",     x = 284, w = 48 },
        { key = "month",    label = "Month",    x = 338, w = 54 },
        { key = "year",     label = "Year",     x = 398, w = 58 },
    }
    local GUILD_COLS = {
        { key = "gT",  label = "Total",  x = 168, w = 58 },
        { key = "gM",  label = "Month",  x = 232, w = 46 },
        { key = "gK",  label = "Week",   x = 284, w = 48 },
        { key = "gAM", label = "Avg/mo", x = 338, w = 54 },
        { key = "gAW", label = "Avg/wk", x = 398, w = 58 },
    }
    local HDR_Y = -66

    local sFlaskCol = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sFlaskCol:SetPoint("TOPLEFT", 16, HDR_Y)
    sFlaskCol:SetWidth(124)
    sFlaskCol:SetJustifyH("LEFT")
    sFlaskCol:SetText("Flask")
    statsFrame.flaskHdr = sFlaskCol

    local function MakeHeaders(cols)
        local list = {}
        for _, col in ipairs(cols) do
            local hdr = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            hdr:SetPoint("TOPLEFT", col.x, HDR_Y)
            hdr:SetWidth(col.w)
            hdr:SetJustifyH("RIGHT")
            hdr:SetText(col.label)
            list[#list + 1] = hdr
        end
        return list
    end
    local localHdrs, guildHdrs = MakeHeaders(LOCAL_COLS), MakeHeaders(GUILD_COLS)

    local sHeaderLine = statsFrame:CreateTexture(nil, "ARTWORK")
    sHeaderLine:SetHeight(1)
    sHeaderLine:SetPoint("TOPLEFT", 16, HDR_Y - 15)
    sHeaderLine:SetPoint("TOPRIGHT", -16, HDR_Y - 15)
    sHeaderLine:SetTexture(1, 0.82, 0, 0.35)

    statsFrame.rows = {}
    for i, key in ipairs(FLASK_ORDER) do
        local row = {}
        local y = HDR_Y - 22 - (i - 1) * 30
        row.icon = statsFrame:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(24, 24)
        row.icon:SetPoint("TOPLEFT", 16, y)
        row.label = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.label:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.label:SetWidth(110)
        row.label:SetJustifyH("LEFT")
        row.cells = {}
        for _, cols in ipairs({ LOCAL_COLS, GUILD_COLS }) do
            for _, col in ipairs(cols) do
                local cell = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                cell:SetPoint("LEFT", statsFrame, "LEFT", col.x, 0)
                cell:SetPoint("TOP", row.icon, "TOP", 0, -5)
                cell:SetWidth(col.w)
                cell:SetJustifyH("RIGHT")
                row.cells[col.key] = cell
            end
        end
        statsFrame.rows[key] = row
    end
    local ROWS_BOTTOM = HDR_Y - 22 - 3 * 30

    statsFrame.total = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    statsFrame.total:SetPoint("TOPLEFT", 16, ROWS_BOTTOM - 6)
    statsFrame.info = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    statsFrame.info:SetPoint("TOPLEFT", statsFrame.total, "BOTTOMLEFT", 0, -6)
    statsFrame.info:SetWidth(448)
    statsFrame.info:SetJustifyH("LEFT")
    statsFrame.info:SetJustifyV("TOP")
    statsFrame.info:SetSpacing(3)
    statsFrame.kv = MakeKVList(statsFrame, 448)
    statsFrame.kv:SetPoint("TOPLEFT", statsFrame.total, "BOTTOMLEFT", 0, -8)
    local kvHeight = 0

    -- notice box (blue = information, orange = warning, red = problem)
    local notice = CreateFrame("Frame", nil, statsFrame)
    notice:SetWidth(448)
    notice:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    notice.title = notice:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    notice.title:SetPoint("TOPLEFT", 8, -7); notice.title:SetWidth(432); notice.title:SetJustifyH("LEFT")
    notice.text = notice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    notice.text:SetPoint("TOPLEFT", notice.title, "BOTTOMLEFT", 0, -3); notice.text:SetWidth(432)
    notice.text:SetJustifyH("LEFT"); notice.text:SetSpacing(2)
    local NOTICE_STYLE = {
        info = { bg = { 0.06, 0.09, 0.13 }, edge = { 0.24, 0.29, 0.36 }, title = "|cff7fb8ff" },
        warn = { bg = { 0.12, 0.09, 0.04 }, edge = { 0.42, 0.29, 0.07 }, title = "|cffff9900" },
        bad  = { bg = { 0.14, 0.04, 0.04 }, edge = { 0.5, 0.12, 0.12 }, title = "|cffff4040" },
    }
    local function ShowNotice(style, title, text)
        local s = NOTICE_STYLE[style] or NOTICE_STYLE.info
        notice:SetBackdropColor(s.bg[1], s.bg[2], s.bg[3], 1)
        notice:SetBackdropBorderColor(s.edge[1], s.edge[2], s.edge[3], 1)
        notice.title:SetText(s.title .. title .. "|r")
        notice.text:SetText(text or "")
        local h = 7 + (notice.title:GetStringHeight() or 12) + 3 + ((text and text ~= "") and (notice.text:GetStringHeight() or 12) or 0) + 8
        notice:SetHeight(h)
        notice:Show()
        return h
    end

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

    -- bottom buttons: reused for every tab and state
    local btns = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, statsFrame, "UIPanelButtonTemplate")
        b:SetSize(80, 22)
        if i == 1 then b:SetPoint("BOTTOMLEFT", 16, 14) end
        btns[i] = b
    end
    -- list = { {label, w, fn}, ... , left = n }: the first n sit on the left, the rest on the right
    local function SetButtons(list)
        local leftCount = list.left or #list
        local x = 16
        for i = 1, leftCount do
            local spec, b = list[i], btns[i]
            b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", statsFrame, "BOTTOMLEFT", x, 14)
            x = x + (spec.w or 80) + 4
        end
        local rx = 16
        if guildLogo:IsShown() then
            -- keep the buttons clear of the logo: the largest size that leaves room for a left-only row, else hidden
            local fits
            for _, size in ipairs(LOGO_SIZES) do
                if #list ~= leftCount or x - 4 <= statsFrame:GetWidth() - LOGO_INSET - size - LOGO_GAP then fits = size; break end
            end
            if fits then
                SetLogoSize(fits)
                rx = LOGO_INSET + fits + LOGO_GAP
            else
                guildLogo:Hide()
            end
        end
        for i = #list, leftCount + 1, -1 do
            local spec, b = list[i], btns[i]
            b:ClearAllPoints(); b:SetPoint("BOTTOMRIGHT", statsFrame, "BOTTOMRIGHT", -rx, 14)
            rx = rx + (spec.w or 80) + 4
        end
        for i, b in ipairs(btns) do
            local spec = list[i]
            if spec then
                b:SetText(spec.label); b:SetWidth(spec.w or 80)
                b:SetScript("OnClick", spec.fn)
                b:Show()
            else
                b:Hide()
            end
        end
    end

    local function SetTab(which)
        if which == "local" and ACCOUNT_DB and ACCOUNT_DB.guild.bound then which = "guild" end
        tab = which
        RefreshStats()
    end
    tabLocal:SetScript("OnClick", function() SetTab("local") end)
    tabGuild:SetScript("OnClick", function() SetTab("guild") end)

    local function TotalOf(c) return (c.rage or 0) + (c.frost or 0) + (c.stone or 0) end

    local function RefreshLocal()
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
            row.cells.lifetime:SetText(tostring(lifetime))
            for _, period in ipairs({ "day", "week", "month", "year" }) do
                local bucket = stats.periods and stats.periods[period] and stats.periods[period][buckets[period]]
                row.cells[period]:SetText(tostring(bucket and bucket[key] or 0))
            end
        end
        statsFrame.total:SetText("Lifetime total: |cffffd200" .. total .. "|r")
        statsFrame.info:SetText("Counting since " .. date("%Y-%m-%d %H:%M", stats.since or now) .. " · all characters on this account")
        local h = 0
        local r = GuildRole()
        if r == "otherguild" or r == "noguild" then
            h = ShowNotice("warn", "Trades here are queued for <" .. tostring(ACCOUNT_DB.guild.bound) .. ">",
                string.format("%s is not in the bound guild. Raid flask trades on this character are queued and added to the guild record the next time a character on this account that can edit its Guild Information syncs.",
                    UnitName("player")))
        end
        SetButtons({
            { label = "Reset statistics", w = 110, fn = function() StaticPopup_Show("ONLYFLASKS_RESET_STATS") end },
            { label = "Group", w = 64, fn = function() ReportStatisticsToGroup() end },
            { label = "Self", w = 54, fn = function() ReportStatistics("self") end },
        })
        return h
    end

    local function RefreshGuild()
        local role = GuildRole()
        local g = ACCOUNT_DB.guild
        local v, rows, avg = GuildRecordInfo()
        -- guild mode off on this character: no guild record or sync information, only the notice
        if role == "off" then v, rows, avg = nil, {}, nil end
        local h = 0
        Vis(viewOnly, role == "viewer")
        local DASH = "|cff6f6f6f–|r"
        for _, key in ipairs(FLASK_ORDER) do
            local row = statsFrame.rows[key]
            for _, c in ipairs({ "gT", "gM", "gK" }) do
                local val = v and v[c:sub(2)][key]
                row.cells[c]:SetText(val and tostring(val) or DASH)
            end
            local am, aw = avg and avg.perMonth[key], avg and avg.perWeek[key]
            row.cells.gAM:SetText(am and ("|cffcfe3ff" .. am .. "|r") or DASH)
            row.cells.gAW:SetText(aw and ("|cffcfe3ff" .. aw .. "|r") or DASH)
        end
        local totalText = v and ("Guild total: |cffffd200" .. TotalOf(v.T) .. "|r") or ""
        if v and avg and (avg.totalMonth or avg.totalWeek) then
            totalText = totalText .. "|cffcfe3ff" .. (avg.totalMonth and (" · " .. avg.totalMonth .. " per month") or "")
                .. (avg.totalWeek and (" · " .. avg.totalWeek .. " per week") or "") .. "|r"
        end
        statsFrame.total:SetText(totalText)
        statsFrame.info:SetText("")
        kvHeight = statsFrame.kv:Set(rows)

        local notice, actions = GuildTabState()
        if notice then h = ShowNotice(notice.style, notice.title, notice.text) end
        SetButtons(actions)
        return h
    end

    RefreshStats = function()
        if not DB or not ACCOUNT_DB or not ACCOUNT_DB.stats or not CHAR_DB then return end
        local bound = ACCOUNT_DB.guild.bound
        -- while a guild is bound (and guild mode is on for this character) only the guild statistics
        -- are shown; local statistics still count
        local guildOff = GuildRole() == "off"
        if bound and not guildOff then
            tab = "guild"
            tabLocal:Disable()
        else
            tabLocal:Enable()
        end
        tabGuild:SetText(bound and ("Guild <" .. bound .. ">") or "Guild")
        tabGuild:SetWidth(math.min(220, math.max(80, (tabGuild:GetFontString() and tabGuild:GetFontString():GetStringWidth() or 60) + 24)))
        if tab == "local" then tabLocal:LockHighlight(); tabGuild:UnlockHighlight() else tabGuild:LockHighlight(); tabLocal:UnlockHighlight() end
        Vis(guildLogo, tab == "guild" and not guildOff and bound ~= nil and bound:lower() == "soulshatter")
        -- Guild tab with guild mode off on this character: no table, only the notice
        local bare = tab == "guild" and guildOff
        for _, key in ipairs(FLASK_ORDER) do
            local row = statsFrame.rows[key]
            row.icon:SetTexture(FlaskIcon(key))
            row.label:SetText(FLASKS[key].short)
            Vis(row.icon, not bare); Vis(row.label, not bare)
            for _, col in ipairs(LOCAL_COLS) do Vis(row.cells[col.key], tab == "local") end
            for _, col in ipairs(GUILD_COLS) do Vis(row.cells[col.key], tab == "guild" and not bare) end
        end
        for _, hdr in ipairs(localHdrs) do Vis(hdr, tab == "local") end
        for _, hdr in ipairs(guildHdrs) do Vis(hdr, tab == "guild" and not bare) end
        if statsFrame.flaskHdr then Vis(statsFrame.flaskHdr, not bare) end
        notice:Hide()
        if tab ~= "guild" then viewOnly:Hide() end
        local noticeH = (tab == "local") and RefreshLocal() or RefreshGuild()
        -- size the window to fit what is shown: the "counting since" line on Local, the status rows on Guild
        local infoH, below
        if tab == "guild" then
            statsFrame.kv:Show(); statsFrame.info:Hide()
            infoH, below = kvHeight + 2, statsFrame.kv
        else
            statsFrame.kv:Hide(); statsFrame.info:Show()
            local infoText = statsFrame.info:GetText() or ""
            infoH, below = (infoText ~= "") and (statsFrame.info:GetStringHeight() or 14) or 0, statsFrame.info
        end
        notice:ClearAllPoints()
        if bare then
            statsFrame.kv:Hide()
            notice:SetPoint("TOPLEFT", statsFrame, "TOPLEFT", 16, -66)
            statsFrame:SetHeight(66 + noticeH + 50)
            return
        end
        notice:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, infoH > 0 and -10 or 0)
        local bottom = guildLogo:IsShown() and (LOGO_INSET + guildLogo:GetHeight() + 8) or 50
        local height = -ROWS_BOTTOM + 6 + 16 + 6 + infoH + (noticeH > 0 and (noticeH + 10) or 0) + bottom
        statsFrame:SetHeight(math.max(260, height))
    end

    statsFrame:SetScript("OnShow", function() RefreshStats() end)

    ShowStats = function(force, which)
        if which then tab = which end
        if statsFrame:IsShown() and not force then statsFrame:Hide() else statsFrame:Show(); RefreshStats() end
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

        -- Position tooltip hitbox over the ON/OFF segment right after "OnlyFlasks v<version>"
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


lastRosterCount = -1
wasGrouped = false   -- in a raid at the last roster change
IsGrouped = RaidModeOn

-- Brings the trade scope in line with raid membership. Called on roster changes.
function SyncGroupState()
    local groupedNow = IsGrouped()
    if UpdateTradeRecordButton then UpdateTradeRecordButton() end
    -- never asked while this character syncs with a guild: the guild record keeps the history
    if groupedNow and not wasGrouped and DB.askResetOnGroup and not GuildSyncActive() then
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

-- Guild mode on for this character and a guild bound: the reset prompt is off
function GuildSyncActive()
    return CHAR_DB and CHAR_DB.guildMode and ACCOUNT_DB and ACCOUNT_DB.guild and ACCOUNT_DB.guild.bound and true or false
end

-- "Do not show again" checkbox on the reset prompt (StaticPopup has none of its own)
local function ResetDontAskCheck(dialog)
    if not dialog.ofDontAsk then
        local name = "OnlyFlasksDontAsk" .. (dialog:GetName() or "")
        local cb = CreateFrame("CheckButton", name, dialog, "UICheckButtonTemplate")
        cb:SetSize(24, 24)
        cb:SetPoint("BOTTOM", dialog, "BOTTOM", -50, 38)
        _G[name .. "Text"]:SetText("Do not show again")
        dialog.ofDontAsk = cb
    end
    return dialog.ofDontAsk
end
local function ApplyDontAsk(dialog)
    local cb = dialog and dialog.ofDontAsk
    if cb and cb:IsShown() and cb:GetChecked() then
        DB.askResetOnGroup = false
        Print("Won't ask to reset the flask record again. Turn it back on in Options > Trading.")
        if RefreshOptions then RefreshOptions() end
    end
end

StaticPopupDialogs["ONLYFLASKS_GROUP_RESET"] = {
    text = "You joined a group. Reset the flask record? Lifetime statistics will be kept.",
    button1 = YES, button2 = NO, timeout = 0, whileDead = 1, hideOnEscape = 1,
    OnShow = function(self)
        local cb = ResetDontAskCheck(self)
        cb:SetChecked(false); cb:Show()
        self:SetHeight(self:GetHeight() + 26)
    end,
    OnHide = function(self)
        if self.ofDontAsk then self.ofDontAsk:Hide() end
    end,
    OnCancel = function(self) ApplyDontAsk(self) end,
    OnAccept = function(self)
        ApplyDontAsk(self)
        if #DB.log > 0 then
            table.insert(DB.history, 1, { t = time(), log = DB.log })
            while #DB.history > 10 do table.remove(DB.history) end
        end
        DB.log = {}
        RefreshAll()
        Print("Flask record reset for the new group. Lifetime statistics were kept.")
    end,
}

TRACE_EVENTS = {
    TRADE_SHOW = true, TRADE_CLOSED = true, TRADE_UPDATE = true, TRADE_TARGET_ITEM_CHANGED = true,
    TRADE_PLAYER_ITEM_CHANGED = true, TRADE_ACCEPT_UPDATE = true,
    RAID_ROSTER_UPDATE = true, PARTY_MEMBERS_CHANGED = true,
}

-- Clears one raider's saved group override, or all of them when no name is given
function ClearRoles(arg)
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
local MakeOpacitySlider
-- shared, set further down: MakeWindow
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
        MakeFocusable(fr)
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
-- shared, set further down: ShowTrinkets, ShowOverrides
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

-- options window: one fixed-size window with a tab per section
-- (Trading, Appearance, Debug, Data, Guild Sync). UI_Guild.lua fills the Guild Sync tab.
-- shared, set further down: ShowOptions, OptionsPane, SelectOptionsTab
do
    local VERSION = GetAddOnMetadata(ADDON, "Version") or "?"
    local WIN_W, WIN_H = 460, 440
    local PANE_TOP = 68          -- panes start under the title and the tab row
    local optionsFrame = MakeWindow("OnlyFlasksOptions", WIN_W, WIN_H, "OnlyFlasks Options  v" .. VERSION)
    optionsFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)

    ---------------------------------------------------------------------
    -- Tabs
    ---------------------------------------------------------------------
    local TABS = {
        { id = "trading",    label = "Trading",    w = 76 },
        { id = "appearance", label = "Appearance", w = 92 },
        { id = "debug",      label = "Debug",      w = 64 },
        { id = "data",       label = "Data",       w = 56 },
        { id = "guild",      label = "Guild Sync", w = 92 },
    }
    local panes, tabButtons = {}, {}
    local current, restored = "trading", false

    local tabLine = optionsFrame:CreateTexture(nil, "ARTWORK")
    tabLine:SetHeight(1)
    tabLine:SetPoint("TOPLEFT", 16, -60); tabLine:SetPoint("TOPRIGHT", -16, -60)
    tabLine:SetTexture(1, 0.82, 0, 0.5)

    local tabX = 16
    for _, t in ipairs(TABS) do
        local b = CreateFrame("Button", nil, optionsFrame, "UIPanelButtonTemplate")
        b:SetSize(t.w, 20); b:SetPoint("TOPLEFT", tabX, -36); b:SetText(t.label)
        b:SetScript("OnClick", function() SelectOptionsTab(t.id) end)
        tabButtons[t.id] = b
        tabX = tabX + t.w + 4
        local p = CreateFrame("Frame", nil, optionsFrame)
        p:SetPoint("TOPLEFT", 0, -PANE_TOP)
        p:SetPoint("BOTTOMRIGHT", 0, 0)
        p:Hide()
        panes[t.id] = p
    end

    -- The frame for one tab, so other files can build into it. A tab sets pane.GetContentHeight to a
    -- function returning how tall its contents are; the window then grows or shrinks to fit.
    OptionsPane = function(id) return panes[id] end

    ResizeOptions = function()
        local p = panes[current]
        local h = p and p.GetContentHeight and p.GetContentHeight()
        if not h then h = WIN_H - PANE_TOP - 16 end
        optionsFrame:SetHeight(math.max(180, math.floor(PANE_TOP + h + 18)))
    end

    SelectOptionsTab = function(id)
        if not panes[id] then id = "trading" end
        current, restored = id, true
        if DB then DB.optionsTab = id end
        for tid, p in pairs(panes) do
            if tid == id then
                p:Show(); tabButtons[tid]:LockHighlight()
            else
                p:Hide(); tabButtons[tid]:UnlockHighlight()
            end
        end
        ResizeOptions()
    end

    ---------------------------------------------------------------------
    -- Widgets (all positions are relative to the tab's pane)
    ---------------------------------------------------------------------
    local checks = {}
    -- tip = optional { title, line, ... } shown when hovering the box or its label
    local function AddCheck(parent, label, y, get, set, tip)
        local name = "OnlyFlasksOptCheck" .. (#checks + 1)
        local cb = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
        cb:SetSize(24, 24); cb:SetPoint("TOPLEFT", 16, y)
        local txt = _G[name .. "Text"]
        txt:SetText(label); txt:SetWidth(380); txt:SetJustifyH("LEFT")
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
        return cb
    end

    local function ActionButton(parent, label, x, y, fn, w)
        local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
        b:SetSize(w or 175, 24); b:SetPoint("TOPLEFT", x, y); b:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end

    local function Note(parent, text, y)
        local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("TOPLEFT", 20, y); fs:SetWidth(420)
        fs:SetJustifyH("LEFT"); fs:SetText(text)
        return fs
    end

    ---------------------------------------------------------------------
    -- Trading
    ---------------------------------------------------------------------
    local P = panes.trading
    AddCheck(P, "Record completed flask transactions", -4,
        function() return DB.recordTrades end, function(v) DB.recordTrades = v end, {
            "Record completed flask transactions",
            "On: every completed trade that gives or returns flasks is added to the record and the statistics.",
            "Off: nothing is recorded or counted. The trade panel and auto-place still work.",
            "To skip one trade only, use \"Do not record this transaction\" in the trade panel.",
        })
    AddCheck(P, "Set raider groups from trinket hints and flasks given", -30,
        function() return DB.autoGroup end, function(v) DB.autoGroup = v end)
    AddCheck(P, "Merge partial flask stacks automatically", -56,
        function() return DB.autoCombine end, function(v) DB.autoCombine = v end)
    ActionButton(P, "Merge now", 364, -56, function() ConsolidateAll(); Print("Merging partial flask stacks in your bags.") end, 80)
    AddCheck(P, "Remember trinket choices from completed trades", -82,
        function() return DB.learn end, function(v) DB.learn = v end)
    local askResetCheck = AddCheck(P, "Ask to reset flask record when joining a raid", -108,
        function() return DB.askResetOnGroup end, function(v) DB.askResetOnGroup = v end)
    local askTxtColor = { _G[askResetCheck:GetName() .. "Text"]:GetTextColor() }
    AddCheck(P, "Whisper raiders whose first trade item is not a trinket", -134,
        function() return DB.whisperNoTrinket end, function(v) DB.whisperNoTrinket = v end)
    AddCheck(P, "Automatically place detected flask into trade window", -160,
        function() return DB.autoPlace end, function(v) DB.autoPlace = v; UpdatePanel() end)
    local tradeNote = Note(P, "Raid mode enables the trade panel and statistics; a party is treated as ungrouped. " ..
        "Hover an option for details.", -196)
    P.GetContentHeight = function() return 196 + (tradeNote:GetStringHeight() or 12) end

    ---------------------------------------------------------------------
    -- Appearance
    ---------------------------------------------------------------------
    P = panes.appearance
    AddCheck(P, "Prefix report lines with 'OnlyFlasks: '", -4,
        function() return DB.reportPrefix end, function(v) DB.reportPrefix = v end, {
            "Prefix report lines with 'OnlyFlasks: '",
            "Applies to every report: flask record, lifetime statistics and guild statistics.",
            "Raid chat: each line starts with 'OnlyFlasks: '.",
            "Your own chat (Self): lines are tagged OnlyFlasks only while this is on.",
        })
    local borderLabel = P:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    borderLabel:SetPoint("TOPLEFT", 20, -50); borderLabel:SetText("Border style")
    local borderStyleButton = ActionButton(P, BORDER.LABEL.modern, 130, -44, function()
        local cur = (DB and DB.borderStyle) or "modern"
        local nextStyle = BORDER.STYLES[1]
        for i, s in ipairs(BORDER.STYLES) do
            if s == cur then nextStyle = BORDER.STYLES[(i % #BORDER.STYLES) + 1]; break end
        end
        DB.borderStyle = nextStyle
        Dbg(L_INFO, "CFG", "borderStyle set to %s", nextStyle)
        ApplyBorderStyle()
        RefreshOptions()
    end, 220)
    -- the slider's title sits above it and its 20%/100% labels and value below it
    MakeOpacitySlider(P, "OnlyFlasksOpacitySliderOpt", 80, -108, 300)
    local lookNote = Note(P, "Border and opacity apply to every OnlyFlasks window. Also /of border, /of opacity <20-100> and /of prefix.", -156)
    P.GetContentHeight = function() return 156 + (lookNote:GetStringHeight() or 12) end

    ---------------------------------------------------------------------
    -- Debug
    ---------------------------------------------------------------------
    P = panes.debug
    AddCheck(P, "Debug logging (errors are always recorded)", -4,
        function() return DB.dbg.on end, function(v) DB.dbg.on = v end)
    AddCheck(P, "Print log lines to the chat frame", -30,
        function() return DB.dbg.echo end, function(v) DB.dbg.echo = v end)
    local lvlOpt = ActionButton(P, "", 16, -66, function()
        DB.dbg.level = (DB.dbg.level % 3) + 1
        RefreshOptions(); RefreshDebug()
    end, 212)
    ActionButton(P, "Open debug log", 232, -66, function() ShowDebug(true) end, 212)
    local testBtn = ActionButton(P, "", 16, -96, function()
        if testData then ClearTestRoster() else LoadTestRoster() end
    end, 212)
    local debugNote = Note(P, "Test mode loads 25 fake raiders in memory only. Use Self when reporting them.", -132)
    P.GetContentHeight = function() return 132 + (debugNote:GetStringHeight() or 12) end

    ---------------------------------------------------------------------
    -- Data
    ---------------------------------------------------------------------
    P = panes.data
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
    local function CountLabel(y)
        local fs = P:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", 20, y); fs:SetWidth(220); fs:SetJustifyH("LEFT")
        return fs
    end
    local overrideCount = CountLabel(-11)
    ActionButton(P, "Show", 254, -6, function() ShowOverrides() end, 92)
    ActionButton(P, "Clear", 350, -6, function() StaticPopup_Show("ONLYFLASKS_CLEAR_ROLES") end, 92)
    local trinketCount = CountLabel(-41)
    ActionButton(P, "Show", 254, -36, function() ShowTrinkets() end, 92)
    ActionButton(P, "Clear", 350, -36, function() StaticPopup_Show("ONLYFLASKS_CLEAR_TRINKETS") end, 92)
    local divider = P:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1); divider:SetPoint("TOPLEFT", 16, -72); divider:SetPoint("TOPRIGHT", -16, -72)
    divider:SetTexture(1, 0.82, 0, 0.35)
    ActionButton(P, "Reset record", 16, -84, function() StaticPopup_Show("ONLYFLASKS_RESET") end, 212)
    ActionButton(P, "Reset statistics", 232, -84, function() StaticPopup_Show("ONLYFLASKS_RESET_STATS") end, 212)
    ActionButton(P, "Clear whisper records", 16, -114, function() ClearWhispered() end, 212)
    local dataNote = Note(P, "Reset record archives the old record (the last 10 are kept). Statistics stay until you reset them here.", -150)
    P.GetContentHeight = function() return 150 + (dataNote:GetStringHeight() or 12) end

    ---------------------------------------------------------------------
    -- Refresh and show
    ---------------------------------------------------------------------
    RefreshOptions = function()
        if not DB or not optionsFrame:IsShown() then return end
        for _, cb in ipairs(checks) do cb:SetChecked(cb.get() and true or false) end
        -- the reset prompt is off while this character syncs with a guild
        local askTxt = _G[askResetCheck:GetName() .. "Text"]
        if GuildSyncActive() then
            askResetCheck:SetChecked(false); askResetCheck:Disable()
            askTxt:SetText("Ask to reset flask record when joining a raid |cff808080(off while guild sync is on)|r")
            askTxt:SetTextColor(0.5, 0.5, 0.5)
        else
            askResetCheck:Enable()
            askTxt:SetText("Ask to reset flask record when joining a raid")
            askTxt:SetTextColor(askTxtColor[1] or 1, askTxtColor[2] or 0.82, askTxtColor[3] or 0)
        end
        borderStyleButton:SetText(BORDER.LABEL[DB.borderStyle] or BORDER.LABEL.modern)
        lvlOpt:SetText("Debug level: " .. LEVEL_WORD[DB.dbg.level])
        overrideCount:SetText("Group overrides: |cffffd200" .. Len(DB.roles) .. "|r")
        trinketCount:SetText("Trinket mappings: |cffffd200" .. Len(DB.trinkets) .. "|r")
        testBtn:SetText("Test mode: " .. (testData and "On" or "Off"))
    end
    optionsFrame:SetScript("OnShow", function()
        SetOpacity(DB.opacity or 1)
        -- the first time the window opens, go back to the tab that was open last session
        SelectOptionsTab(restored and current or (DB.optionsTab or current))
        RefreshOptions()
        ResizeOptions()
    end)

    -- tab: optional tab to open on. Without force, a second call closes the window
    -- (only when it is already showing that tab).
    ShowOptions = function(force, tab)
        if optionsFrame:IsShown() and not force and (not tab or tab == current) then
            optionsFrame:Hide()
            return
        end
        if tab then SelectOptionsTab(tab) end
        optionsFrame:Show()
    end
end

-- Options button in the main window (Stats, Debug, and Rec toggle buttons are created above)
do
    local optOpen = CreateFrame("Button", nil, logFrame, "UIPanelButtonTemplate")
    optOpen:SetSize(68, 20); optOpen:SetPoint("TOPLEFT", logFrame, "TOPLEFT", 16, -36); optOpen:SetText("Options")
    optOpen:SetScript("OnClick", function() ShowOptions() end)
end

