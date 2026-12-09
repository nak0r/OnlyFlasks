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

-- shared, set further down: ShowStats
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


lastRosterCount = -1
wasGrouped = false   -- in a raid at the last roster change
IsGrouped = RaidModeOn

-- Brings the trade scope in line with raid membership. Called on roster changes.
function SyncGroupState()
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
local MakeOpacitySlider, MakeWindow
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

-- options window
-- shared, set further down: ShowOptions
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

