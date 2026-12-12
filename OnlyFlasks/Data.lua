local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Saved variables: loading, defaults and migrations
---------------------------------------------------------------------
function Len(t) local n = 0; for _ in pairs(t) do n = n + 1 end; return n end

function DeepCopy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[DeepCopy(k)] = DeepCopy(v) end
    return out
end

-- Called once from ADDON_LOADED, before anything reads DB or ACCOUNT_DB
function InitSavedVariables()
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
    -- auto-place is on by default (0.13); switch it on once for installs that had the old default
    if DB.autoPlace == nil or not DB.autoPlaceDefaultOn then DB.autoPlace = true end
    DB.autoPlaceDefaultOn = true
    DB.forceRaidMode = nil   -- the Override option was removed in 0.12.0
    if DB.recordTrades == nil then DB.recordTrades = true end
    -- off by default since 0.13; turned off once for installs that still had the old default (on)
    if DB.askResetOnGroup == nil or not DB.askResetDefaultOff then DB.askResetOnGroup = false end
    DB.askResetDefaultOff = true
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
    -- Modern (thin) borders are the default since 0.13.1; switched once for installs that had the old default
    if not BORDER.LABEL[DB.borderStyle] or (DB.borderStyle == "original" and not DB.borderDefaultModern) then
        DB.borderStyle = "modern"
    end
    DB.borderDefaultModern = true
    if ACCOUNT_DB.stats.since == nil then ACCOUNT_DB.stats.since = time() end
    if ACCOUNT_DB.stats.periods == nil then ACCOUNT_DB.stats.periods = { day = {}, week = {}, month = {}, year = {} } end
    DB.dbg = DB.dbg or {}
    if DB.dbg.on == nil then DB.dbg.on = false end
    DB.dbg.level = DB.dbg.level or L_INFO
    DB.dbg.max = DB.dbg.max or 500
    DB.dbg.buf = DB.dbg.buf or {}
    InitGuildSavedVariables()
    MoveStrayLogEntries()
end

-- The flask record (and its saved copies) should hold only trades. Anything else found there, such as
-- a chat message written by another build sharing these saved variables, is moved to DB.strayLog.
function MoveStrayLogEntries()
    local moved = 0
    local function clean(list)
        if type(list) ~= "table" then return {} end
        local keep = {}
        for _, e in ipairs(list) do
            if IsTradeEntry(e) then
                keep[#keep + 1] = e
            else
                DB.strayLog = DB.strayLog or {}
                table.insert(DB.strayLog, e)
                moved = moved + 1
            end
        end
        return keep
    end
    DB.log = clean(DB.log)
    for _, h in ipairs(DB.history or {}) do h.log = clean(h.log) end
    if DB.strayLog then while #DB.strayLog > 50 do table.remove(DB.strayLog, 1) end end
    if moved > 0 then
        Dbg(L_INFO, "DATA", "moved %d non-trade entr%s out of the flask record into strayLog", moved, moved == 1 and "y" or "ies")
    end
end
