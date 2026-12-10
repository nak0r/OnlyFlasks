local _, ns = ...
setfenv(1, ns.env)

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
        InitSavedVariables()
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

    elseif cmd == "sync" or cmd == "guild" then
        GuildSlash(rest)

    elseif cmd == "relay" and RELAY_ENABLED then
        RelaySlash(rest)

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
        Print("/of sync [status|on|off|now|read|bind|unbind|import|options|cooldown <s>|reset <day> [hour]|backup [n]]  (guild flask record in Guild Information)")
        if RELAY_ENABLED then Print("/of relay [status|on|off|send|trust|untrust <name>|list|block|unblock <name>|blocked]  (alts send counts to an officer)") end
        Print("/of options (all settings in one window) | /of opacity <20-100> | /of border [original|modern|flat] | /of trinkets | /of overrides (list windows)")
    end
end

SlashCmdList["ONLYFLASKS"] = Safe("slash", function(msg)
    SlashHandler(msg)
    if RefreshOptions then RefreshOptions() end
    if RefreshLists then RefreshLists() end
end)

-- every window exists now: opening one brings it to the front
HookFocusOnShow()
