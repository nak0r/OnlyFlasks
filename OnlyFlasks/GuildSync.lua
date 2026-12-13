local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Guild sync: keeps a shared flask record in the Guild Information tab
---------------------------------------------------------------------
-- Block at the end of Guild Information (only this block is ever replaced):
--   [OF:B=<YYYYMMDD>;S=<seq>;W=<name>;E=<0|1>;T=r,f,s;M=<YYYYMM>:r,f,s;K=<YYYYMMDD>:r,f,s]
--   B = date the record began, S = write number, W = character that wrote it,
--   E = 1 when that write was a manual edit by an officer, 0 for an automatic write (missing in
--       records written before 1.1.0, read as 0; older versions ignore it and write without it),
--   T = total, M = month (key = server year+month), K = raid week (key = server date of the reset).
-- A month or week whose key is not the current one counts as 0.
--
-- Each account keeps an unwritten count (flasks given since the last write, grouped by month and
-- week key). A write reads the block, adds the unwritten count, writes, and clears the count only
-- after a later read shows our write (same S, our name). Relayed counts from alts are merged the same way.

GS = {
    infoLoaded = false,      -- Guild Information text has been received since login
    rosterUpdates = 0,
    view = nil,              -- last parsed block (as read)
    conflict = nil,          -- { kind = "missing"|"older"|"edited", block = parsed }
    askedConflict = {},      -- conflict kinds already shown as a popup this session
    lastWriteAt = 0,         -- GetTime() of our last write
    lastReadAt = nil,        -- time() of the last read of Guild Information
    writeWanted = false,     -- write on the next roster update
    writeRequestedAt = 0,
    lastTrigger = "not synced yet",
    serverOffset = 0,        -- seconds to add to time() to get the server's wall clock
    paused = false,
}

local MAX_INFO = 500
local WEEK = 7 * 24 * 3600
FALLBACK_DAY, FALLBACK_HOUR = 4, 4   -- default weekly raid reset: Wednesday 04:00 server time
local MAX_BACKUPS = 10
MAX_EDITS = 20                -- manual edits kept in the edit history
local CONFIRM_TIMEOUT = 600   -- Guild Information can take minutes to show a write to the writer
local REF_BLOCK = "[OF:B=20261231;S=999999;W=" .. string.rep("x", 24) ..
    ";E=1;T=999999,999999,999999;M=202612:99999,99999,99999;K=20261231:99999,99999,99999]"

WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

---------------------------------------------------------------------
-- Count tables: { rage = n, frost = n, stone = n }
-- Deltas: { t = counts, m = { [monthKey] = counts }, k = { [weekKey] = counts } }
---------------------------------------------------------------------
local function Zero() return { rage = 0, frost = 0, stone = 0 } end
local function CountsSum(c) return (c.rage or 0) + (c.frost or 0) + (c.stone or 0) end
local function AddCounts(dst, src, sign)
    sign = sign or 1
    for _, k in ipairs(FLASK_ORDER) do dst[k] = (dst[k] or 0) + sign * (src[k] or 0) end
    return dst
end
local function CountsEqual(a, b)
    for _, k in ipairs(FLASK_ORDER) do if (a[k] or 0) ~= (b[k] or 0) then return false end end
    return true
end
function NewDelta() return { t = Zero(), m = {}, k = {} } end
function DeltaEmpty(d)
    if not d then return true end
    for _, k in ipairs(FLASK_ORDER) do if (d.t[k] or 0) ~= 0 then return false end end
    for _, c in pairs(d.m) do for _, k in ipairs(FLASK_ORDER) do if (c[k] or 0) ~= 0 then return false end end end
    for _, c in pairs(d.k) do for _, k in ipairs(FLASK_ORDER) do if (c[k] or 0) ~= 0 then return false end end end
    return true
end
function DeltaAdd(dst, src, sign)
    AddCounts(dst.t, src.t, sign)
    for key, c in pairs(src.m) do dst.m[key] = AddCounts(dst.m[key] or Zero(), c, sign) end
    for key, c in pairs(src.k) do dst.k[key] = AddCounts(dst.k[key] or Zero(), c, sign) end
    return dst
end
function DeltaTotal(d) return d and CountsSum(d.t) or 0 end
local function DeltaCopy(d) return DeltaAdd(NewDelta(), d) end

---------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------
-- ACCOUNT_DB.guild: bound, pending, inflight, last, backups, edits, resetAnchor, resetSource,
--                   fallbackDay, fallbackHour, trusted, outbox, applied, lastConfirm
-- CHAR_DB (per character): guildMode, relay
function InitGuildSavedVariables()
    OnlyFlasksPerCharDB = OnlyFlasksPerCharDB or {}
    CHAR_DB = OnlyFlasksPerCharDB
    if CHAR_DB.guildMode == nil then CHAR_DB.guildMode = false end
    if CHAR_DB.relay == nil then CHAR_DB.relay = false end
    ACCOUNT_DB.guild = ACCOUNT_DB.guild or {}
    local g = ACCOUNT_DB.guild
    g.pending = g.pending or NewDelta()
    g.backups = g.backups or {}
    g.trusted = g.trusted or {}
    g.blocked = g.blocked or {}      -- relay senders an officer never wants to hear from
    g.outbox = g.outbox or {}
    g.applied = g.applied or {}
    g.edits = g.edits or {}          -- manual edits by officers: never rotated out by ordinary writes
    -- Default weekly raid reset until a raid lockout shows the real one: Wednesday 04:00 server time
    -- (1 = Sunday). Installs that still have the old default (Wednesday 00:00) are moved to it once.
    if g.fallbackDay == nil then g.fallbackDay = FALLBACK_DAY end
    if g.fallbackHour == nil then g.fallbackHour = FALLBACK_HOUR end
    if not g.fallbackV2 then
        if g.fallbackDay == 4 and g.fallbackHour == 0 then g.fallbackHour = FALLBACK_HOUR end
        g.fallbackV2 = true
    end
    if DB.syncCooldown == nil then DB.syncCooldown = 120 end
    if DB.reportGuildSync == nil then DB.reportGuildSync = true end
    if DB.editAnnounce == nil then DB.editAnnounce = false end   -- post manual edits to officer chat
    -- forget relay batch IDs after 30 days
    local cutoff = time() - 30 * 24 * 3600
    for id, t in pairs(g.applied) do if t < cutoff then g.applied[id] = nil end end
end

local function G() return ACCOUNT_DB.guild end

---------------------------------------------------------------------
-- Server time, month and raid week keys
---------------------------------------------------------------------
-- The client only reports the server's hour and minute; compare them with the local clock.
function UpdateServerOffset()
    local sh, sm = GetGameTime()
    if not sh then return end
    local now = time()
    local lt = date("*t", now)
    local diff = (sh * 60 + sm) - (lt.hour * 60 + lt.min)
    if diff > 12 * 60 then diff = diff - 24 * 60 elseif diff < -12 * 60 then diff = diff + 24 * 60 end
    diff = math.floor(diff / 15 + 0.5) * 15           -- time zones are whole quarter hours
    GS.serverOffset = diff * 60
end

function ServerDate(fmt, t) return date(fmt, (t or time()) + GS.serverOffset) end
function MonthKey(t) return ServerDate("%Y%m", t) end

-- The real time of a recent weekly reset, from raid lockouts if seen, else from the fallback setting
function ResetAnchor()
    local g = G()
    if g.resetAnchor then return g.resetAnchor, g.resetSource or "lockout" end
    -- fallback: the most recent <day> <hour>:00 in server time
    local w = date("*t", time() + GS.serverOffset)
    w.hour, w.min, w.sec = g.fallbackHour or FALLBACK_HOUR, 0, 0
    local back = ((w.wday - (g.fallbackDay or FALLBACK_DAY)) % 7)
    w.day = w.day - back
    w.isdst = nil
    local t = time(w) - GS.serverOffset
    if t > time() then t = t - WEEK end
    return t, "setting"
end

function WeekStart(t)
    t = t or time()
    local anchor = ResetAnchor()
    return anchor + math.floor((t - anchor) / WEEK) * WEEK
end
function WeekKey(t) return ServerDate("%Y%m%d", WeekStart(t)) end

-- Weekly lockouts tell us exactly when the next reset is
function DetectResetFromLockouts()
    if not GetNumSavedInstances then return end
    local best
    for i = 1, GetNumSavedInstances() do
        local _, _, reset, _, locked, extended, _, isRaid = GetSavedInstanceInfo(i)
        if locked and isRaid and not extended and reset and reset > 0 then
            if not best or reset < best then best = reset end
        end
    end
    if not best then return end
    local nextReset = time() + best
    nextReset = math.floor(nextReset / 900 + 0.5) * 900     -- resets happen on the quarter hour
    local g = G()
    if g.resetAnchor ~= nextReset or g.resetSource ~= "lockout" then
        g.resetAnchor, g.resetSource = nextReset, "lockout"
        Dbg(L_INFO, "GSYNC", "weekly reset detected from raid lockout: %s server time", ServerDate("%a %H:%M", nextReset))
    end
end

function DescribeReset()
    local anchor, source = ResetAnchor()
    local d = ServerDate("%a %H:%M", anchor)
    if source == "lockout" then return d .. " server (detected from raid lockout)" end
    local g = G()
    if (g.fallbackDay or FALLBACK_DAY) == FALLBACK_DAY and (g.fallbackHour or FALLBACK_HOUR) == FALLBACK_HOUR then
        return d .. " server (default; no raid lockout yet)"
    end
    return d .. " server (/of sync reset; no lockout yet)"
end

---------------------------------------------------------------------
-- Block format
---------------------------------------------------------------------
local function ParseCounts(s)
    if not s then return nil end
    local r, f, st = s:match("^(%-?%d+),(%-?%d+),(%-?%d+)$")
    if not r then return nil end
    return { rage = tonumber(r), frost = tonumber(f), stone = tonumber(st) }
end
local function FmtCounts(c)
    return string.format("%d,%d,%d", c.rage or 0, c.frost or 0, c.stone or 0)
end

-- Returns parsed, prefix, suffix (the text before and after the block, untouched)
-- One [OF:...] candidate -> record table, or nil when it isn't a complete record (a begin date and
-- three totals at the least), so ordinary text such as "[OF]" or "[OF:]" is never taken for one
local function ParseRecord(inner)
    local b = { T = Zero(), M = Zero(), K = Zero(), S = 0 }
    local legacy, hasT = true, false
    for token in inner:gmatch("[^;]+") do
        local k, v = token:match("^(%u)=(.*)$")
        if k == "B" then b.B = v:match("^%d%d%d%d%d%d%d%d$")
        elseif k == "S" then
            b.S = tonumber(v:match("^%d+$") or "")
            if not b.S then return nil end
            legacy = false
        elseif k == "W" then b.W = v
        elseif k == "E" then b.E = (v == "1")
        elseif k == "T" then
            local t = ParseCounts(v)
            if not t then return nil end
            b.T, hasT = t, true
        elseif k == "M" then
            local key, c = v:match("^(%d%d%d%d%d%d):(.*)$")
            if key then b.Mkey, b.M = key, ParseCounts(c) or Zero() end
        elseif k == "K" then
            local key, c = v:match("^(%d%d%d%d%d%d%d%d):(.*)$")
            if key then b.Kkey, b.K = key, ParseCounts(c) or Zero() end
        end
    end
    if not (b.B and hasT) then return nil end
    b.legacy = legacy        -- a block in the older format (no S): only B and T carry over
    return b
end

-- Finds the flask record in Guild Information: record (or nil), text before it, text after it
function ParseBlock(text)
    if type(text) ~= "string" then return nil, "", "" end
    local from = 1
    while true do
        local s, e, inner = text:find("%[OF:([^%]]*)%]", from)
        if not s then return nil, text, "" end
        local b = ParseRecord(inner)
        if b then return b, text:sub(1, s - 1), text:sub(e + 1) end
        from = e + 1
    end
end

-- The record exactly as it stands in the text ("" when there is none)
function RawBlock(text)
    local parsed, prefix, suffix = ParseBlock(text or "")
    if not parsed then return "" end
    return text:sub(#prefix + 1, #text - #suffix)
end

function BuildBlock(b)
    return string.format("[OF:B=%s;S=%d;W=%s;E=%d;T=%s;M=%s:%s;K=%s:%s]",
        b.B or ServerDate("%Y%m%d"), b.S or 1, b.W or "?", b.E and 1 or 0, FmtCounts(b.T),
        b.Mkey or MonthKey(), FmtCounts(b.M), b.Kkey or WeekKey(), FmtCounts(b.K))
end

-- Month and week counts as of now: zero when the stored key is an older period
function CurrentView(b)
    if not b then return nil end
    local v = { B = b.B, S = b.S, W = b.W, E = b.E, T = AddCounts(Zero(), b.T), M = Zero(), K = Zero() }
    if b.Mkey == MonthKey() then v.M = AddCounts(Zero(), b.M) end
    if b.Kkey == WeekKey() then v.K = AddCounts(Zero(), b.K) end
    return v
end

local function SameNumbers(a, b)
    return CountsEqual(a.T, b.T) and CountsEqual(a.M, b.M) and CountsEqual(a.K, b.K)
        and (a.Mkey or "") == (b.Mkey or "") and (a.Kkey or "") == (b.Kkey or "")
end

-- base block (or nil) + delta -> new block for now
local function Combine(base, delta, seq)
    local mk, kk = MonthKey(), WeekKey()
    local nb = { B = base and base.B, S = seq, W = UnitName("player"), T = Zero(), M = Zero(), K = Zero(), Mkey = mk, Kkey = kk }
    if base then
        AddCounts(nb.T, base.T)
        if base.Mkey == mk then AddCounts(nb.M, base.M) end
        if base.Kkey == kk then AddCounts(nb.K, base.K) end
    end
    if delta then
        AddCounts(nb.T, delta.t)
        if delta.m[mk] then AddCounts(nb.M, delta.m[mk]) end
        if delta.k[kk] then AddCounts(nb.K, delta.k[kk]) end
    end
    for _, k in ipairs(FLASK_ORDER) do      -- never write negative numbers
        nb.T[k] = math.max(0, nb.T[k]); nb.M[k] = math.max(0, nb.M[k]); nb.K[k] = math.max(0, nb.K[k])
    end
    return nb
end

-- Puts the block where it was, or at the end with a line break; returns the new text and whether it fits
local function PlaceBlock(text, prefix, suffix, hadBlock, block)
    local tag = BuildBlock(block)
    local newText, refText
    if hadBlock then
        newText = prefix .. tag .. suffix
        refText = prefix .. REF_BLOCK .. suffix
    else
        local sep = (text ~= "" and not text:find("\n$")) and "\n" or ""
        newText = text .. sep .. tag
        refText = text .. sep .. REF_BLOCK
    end
    return newText, #newText <= MAX_INFO, #refText <= MAX_INFO, #refText
end

function GuildInfoSpace()
    local text = (GetGuildInfoText and GetGuildInfoText()) or ""
    local parsed, prefix, suffix = ParseBlock(text)
    local blockLen = parsed and (#text - #prefix - #suffix) or 0
    return #text - blockLen, blockLen, MAX_INFO
end

-- Would the longest possible record fit? Returns fits, characters needed in all, maximum, characters to free up
function GuildSpaceCheck()
    local text = (GetGuildInfoText and GetGuildInfoText()) or ""
    local parsed, prefix, suffix = ParseBlock(text)
    local _, _, refOk, refLen = PlaceBlock(text, prefix, suffix, parsed ~= nil,
        { B = "20261231", S = 1, W = "x", T = Zero(), M = Zero(), K = Zero() })
    return refOk, refLen, MAX_INFO, math.max(0, refLen - MAX_INFO)
end

---------------------------------------------------------------------
-- Who am I in the bound guild?
---------------------------------------------------------------------
function CurrentGuild()
    if not (IsInGuild and IsInGuild()) then return nil end
    local name = GetGuildInfo and GetGuildInfo("player")
    if not name or name == "" then return nil end
    return name
end

function InBoundGuild()
    local g = G()
    local cur = CurrentGuild()
    return cur ~= nil and g.bound ~= nil and cur:lower() == g.bound:lower()
end

-- In a guild, but the client hasn't given its name yet (for a moment after a loading screen):
-- not a sign that the character left the bound guild
function GuildNameLoading()
    return IsInGuild ~= nil and IsInGuild() and CurrentGuild() == nil
end

function CanWriteGuildInfo()
    return InBoundGuild() and CanEditGuildInfo ~= nil and CanEditGuildInfo() and true or false
end

-- "off", "noguild", "otherguild", "writer", "relay", "viewer"
function GuildRole()
    if not CHAR_DB or not CHAR_DB.guildMode then return "off" end
    if not G().bound then return "unbound" end
    local cur = CurrentGuild()
    if not cur then return "noguild" end
    if not InBoundGuild() then return "otherguild" end
    if CanWriteGuildInfo() then return "writer" end
    if RELAY_ENABLED and CHAR_DB.relay then return "relay" end
    return "viewer"
end

-- Is there a guild record we can add to? (no unwritten count before one exists: the import covers that)
function GuildRecordKnown()
    return G().last ~= nil or GS.view ~= nil
end

-- Should a trade by this character count toward the guild?
-- Characters on this account that can edit the bound guild's Guild Information (seen when they sync)
function NoteEditor()
    if CanWriteGuildInfo() then
        local g = G()
        g.editors = g.editors or {}
        g.editors[UnitName("player")] = time()
    end
end

-- This character stops writing for the account: it left the bound guild, lost edit rights, or turned
-- guild mode off. Only judged when the guild state has settled (after a roster update or a guild change).
function ForgetEditorIfGone(source)
    local g = G()
    local me = UnitName("player")
    if not (g.editors and g.editors[me]) then return end
    local why
    if not (CHAR_DB and CHAR_DB.guildMode) then why = "guild mode off"
    elseif not g.bound then why = nil
    elseif not (IsInGuild and IsInGuild()) then why = "not in a guild"
    elseif not InBoundGuild() then why = "not in the bound guild"
    elseif GS.rosterUpdates >= 1 and CanEditGuildInfo and not CanEditGuildInfo() then why = "no edit rights" end
    if why then
        g.editors[me] = nil
        Dbg(L_INFO, "GSYNC", "%s no longer writes for this account (%s, %s)", tostring(me), why, tostring(source))
        if RefreshStats then RefreshStats() end
        if RefreshGuildOptions then RefreshGuildOptions() end
    end
end

-- One of this account's characters that can edit Guild Information, or nil
function AccountEditor()
    local best, at
    for name, t in pairs(G().editors or {}) do
        if not at or t > at then best, at = name, t end
    end
    return best
end

-- Writers count straight away. Characters that can't write (in the guild without edit rights, outside the
-- guild, or in no guild) queue their trades when this account has a character that can edit Guild
-- Information: that character writes them the next time it syncs. Otherwise they count locally only.
function GuildCountsTrades()
    local role = GuildRole()
    local known = G().last ~= nil or (GS.view ~= nil and InBoundGuild())
    if role == "writer" or role == "relay" then return known end
    if role == "viewer" or role == "otherguild" or role == "noguild" then
        return known and AccountEditor() ~= nil
    end
    return false
end

-- How many of the queued flasks came from characters outside the bound guild, by name
function QueuedFromOutside()
    local by = G().pendingBy or {}
    local list, n = {}, 0
    for name, c in pairs(by) do
        if c ~= 0 then list[#list + 1] = name .. " (" .. c .. ")"; n = n + c end
    end
    table.sort(list)
    return n, list
end

---------------------------------------------------------------------
-- Counting (called from Trade.lua)
---------------------------------------------------------------------
-- Returns the bound guild's name when the trade was counted toward it (stored in the log entry as gc), else nil
function GuildOnFlasksGiven(key, n, t)
    if not GuildCountsTrades() then return nil end
    local p = G().pending
    local c = { [key] = n }
    AddCounts(p.t, c)
    local mk, kk = MonthKey(t), WeekKey(t)
    p.m[mk] = AddCounts(p.m[mk] or Zero(), c)
    p.k[kk] = AddCounts(p.k[kk] or Zero(), c)
    Dbg(L_INFO, "GSYNC", "counted %d x %s toward the guild (unwritten: %d)", n, key, DeltaTotal(p))
    local role = GuildRole()
    if role ~= "writer" and role ~= "relay" then
        local g, me = G(), UnitName("player")
        -- the officer's Queued row names the characters outside the bound guild (in another guild or none)
        if role == "otherguild" or role == "noguild" then
            g.pendingBy = g.pendingBy or {}
            g.pendingBy[me] = (g.pendingBy[me] or 0) + n
        end
        if not GS.toldQueued then
            GS.toldQueued = true
            Print(string.format("|cffff9900Queued:|r flasks given by %s are queued for <%s>. They are added to the guild record the next time %s (or another character on this account that can edit <%s> Guild Information) syncs.",
                me, tostring(g.bound), tostring(AccountEditor()), tostring(g.bound)))
        end
    end
    QueueGuildWrite("trade")
    return G().bound
end

-- entry.gc: the guild the trade was counted toward (true in older entries)
function GuildOnFlasksReturned(entry, key, n)
    if not entry.gc then return end
    local bound = G().bound
    if type(entry.gc) == "string" and not (bound and entry.gc:lower() == bound:lower()) then
        Dbg(L_INFO, "GSYNC", "return of %d x %s not taken out: it counted toward <%s>, now bound to <%s>",
            n, key, entry.gc, tostring(bound))
        return
    end
    local p = G().pending
    local c = { [key] = -n }
    AddCounts(p.t, c)
    local mk, kk = MonthKey(entry.t), WeekKey(entry.t)
    p.m[mk] = AddCounts(p.m[mk] or Zero(), c)
    p.k[kk] = AddCounts(p.k[kk] or Zero(), c)
    local g = G()
    if g.pendingBy and entry.by and g.pendingBy[entry.by] then
        g.pendingBy[entry.by] = math.max(0, g.pendingBy[entry.by] - n)
    end
    Dbg(L_INFO, "GSYNC", "took %d x %s back out of the guild count (returned)", n, key)
    QueueGuildWrite("return")
end

---------------------------------------------------------------------
-- Backups
---------------------------------------------------------------------
-- Guild Information reads as empty although this guild had text before (a backup or our own record):
-- treat it as not loaded yet until it has stayed empty for a minute over several roster updates
-- Guild Information reads as empty and hasn't stayed empty for a minute over several roster updates yet
function EmptyNotSettled()
    if not GetGuildInfoText or (GetGuildInfoText() or "") ~= "" then return false end
    return not (GS.emptySince and GetTime() - GS.emptySince >= 60 and GS.rosterUpdates >= 3)
end

function EmptyLooksUnloaded()
    if not GetGuildInfoText or (GetGuildInfoText() or "") ~= "" then return false end
    local g = G()
    local hadText = g.last ~= nil
    local cur = CurrentGuild()
    for _, b in ipairs(g.backups or {}) do
        if (b.text or "") ~= "" and cur and b.guild and b.guild:lower() == cur:lower() then hadText = true; break end
    end
    if not hadText then return false end
    return EmptyNotSettled()
end

local function Backup(text, trigger)
    local b = G().backups
    table.insert(b, 1, { t = time(), stamp = date("%Y-%m-%d %H:%M:%S"), guild = CurrentGuild(),
        by = UnitName("player"), trigger = trigger or "sync", text = text or "" })
    while #b > MAX_BACKUPS do table.remove(b) end
end

---------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------
-- The last good copy of the guild record, kept per account so characters outside the bound guild
-- (who can't read its Guild Information) still see its statistics
local function SaveSnapshot(block)
    if not block then return end
    G().snapshot = { block = block, at = time(), by = UnitName("player"), guild = G().bound }
end

-- The record to show: what was just read from Guild Information, else the newest copy this account has.
-- Characters outside the bound guild (their trades go to a character on this account that is in it) can't
-- read Guild Information, so they show the bound guild's record from the account: the last confirmed copy,
-- or the account's own later write when it is newer (a write can take minutes to show up in Guild
-- Information, and the writer may have switched characters before it did).
function GuildRecordForDisplay()
    -- keep showing what was read while the guild name is briefly unknown, so the source (and the
    -- "Shown from" row) doesn't flip to the account copy and back
    if GS.view and (InBoundGuild() or GuildNameLoading()) then return GS.view, nil end
    local g = G()
    local s = g.snapshot
    if not (s and s.block and s.guild == g.bound) then s = nil end
    local last = g.bound and g.last
    if last and (not s or (last.S or 0) > (s.block.S or 0)) then
        local inf = g.inflight
        local waiting = inf ~= nil and inf.S == last.S
        local at = (waiting and inf.at) or (g.seen and g.seen.S == last.S and g.seen.at) or nil
        return last, { block = last, at = at, by = last.W, guild = g.bound, waiting = waiting, fromLast = true }
    end
    if s then return s.block, s end
    return nil, nil
end

-- Average flasks per completed month and per completed week since the record began, as whole numbers.
-- The current week and month are left out (they are not over yet). Worked out locally from the record.
function GuildAverages(v)
    if not v or not v.B then return nil end
    local y, m, d = tostring(v.B):match("^(%d%d%d%d)(%d%d)(%d%d)$")
    if not y then return nil end
    local began = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 0 }) - GS.serverOffset
    -- Only weeks and months the record covers from their first day count: the week or month it began in
    -- is partial, so it is skipped unless the record began right at its start
    local firstWeek = WeekStart(began)
    if firstWeek < began then firstWeek = firstWeek + WEEK end
    local weeks = math.floor((WeekStart() - firstWeek) / WEEK + 0.5)
    local cy, cm = tonumber(ServerDate("%Y")), tonumber(ServerDate("%m"))
    local months = (cy * 12 + cm) - (tonumber(y) * 12 + tonumber(m))
    if tonumber(d) > 1 then months = months - 1 end
    local a = { weeks = math.max(0, weeks), months = math.max(0, months), perWeek = {}, perMonth = {} }
    local function avg(total, n) if n >= 1 then return math.floor(math.max(0, total) / n + 0.5) end end
    local tw, tm = 0, 0
    for _, k in ipairs(FLASK_ORDER) do
        a.perWeek[k] = avg((v.T[k] or 0) - (v.K[k] or 0), a.weeks)
        a.perMonth[k] = avg((v.T[k] or 0) - (v.M[k] or 0), a.months)
        tw = tw + ((v.T[k] or 0) - (v.K[k] or 0))
        tm = tm + ((v.T[k] or 0) - (v.M[k] or 0))
    end
    a.totalWeek, a.totalMonth = avg(tw, a.weeks), avg(tm, a.months)
    return a
end

-- What the statistics window and the Guild Sync options show: the record as of now (month and week
-- rolled over), its status lines and its averages
function GuildRecordInfo()
    local record, snap = GuildRecordForDisplay()
    local v = CurrentView(record)
    local avg = GuildAverages(v)
    return v, GuildStatusRows(v, snap, avg), avg
end

local function AckBatches(batches)
    for id, from in pairs(batches or {}) do
        G().applied[id] = time()
        if RelaySendAck then RelaySendAck(from, id) end
    end
end

local function ConfirmInflight(parsed)
    local g = G()
    local inf = g.inflight
    if not inf then return end
    -- the character that made the write (any character on this account may be the one reading it back)
    local writer = inf.W or UnitName("player")
    if parsed and parsed.S == inf.S and parsed.W == writer then
        Dbg(L_INFO, "GSYNC", "write #%d confirmed", inf.S)
        g.inflight = nil
        SaveSnapshot(parsed)
        g.lastWrite = { S = inf.S, delta = inf.delta, W = writer, edit = inf.edit }   -- kept until a newer write shows up
        AckBatches(inf.batches)
        if inf.edit then
            Print(string.format("Your edit of the <%s> flask record shows in Guild Information (write #%d).", tostring(g.bound), inf.S))
            if inf.announce and DB.editAnnounce then SendChatMessage(inf.announce, "OFFICER") end
            if not DeltaEmpty(g.pending) then QueueGuildWrite("after-edit") end
        elseif DB.reportGuildSync then
            Print(string.format("Wrote the flask record to <%s> Guild Information (write #%d, %d flask(s) added).",
                tostring(g.bound), inf.S, DeltaTotal(inf.delta)))
        end
    elseif parsed and parsed.S == inf.S and parsed.W ~= writer then
        -- another officer wrote the same number from the same starting point: ours was replaced
        Dbg(L_INFO, "GSYNC", "write #%d was replaced by %s; requeueing %d flask(s)", inf.S, tostring(parsed.W), DeltaTotal(inf.delta))
        DeltaAdd(g.pending, inf.own or inf.delta)
        for id, from in pairs(inf.batches or {}) do if RelayRequeue then RelayRequeue(id, from) end end
        g.inflight = nil
        g.last = parsed
        if inf.edit then EditLost(parsed.W) end
        QueueGuildWrite("requeue")
    elseif parsed and parsed.S > inf.S then
        -- a later write built on ours
        Dbg(L_INFO, "GSYNC", "write #%d superseded by #%d (%s); treating as confirmed", inf.S, parsed.S, tostring(parsed.W))
        g.inflight = nil
        AckBatches(inf.batches)
    elseif time() - (inf.at or 0) > CONFIRM_TIMEOUT then
        Dbg(L_INFO, "GSYNC", "write #%d never showed up in Guild Information; requeueing", inf.S)
        DeltaAdd(g.pending, inf.own or inf.delta)
        -- remembered in case it still shows up later: then those flasks are already in the record
        g.unconfirmed = { S = inf.S, own = DeltaCopy(inf.own or inf.delta), at = time(), W = writer }
        for id, from in pairs(inf.batches or {}) do if RelayRequeue then RelayRequeue(id, from) end end
        g.inflight = nil
        g.last = inf.prevLast
        if inf.edit then EditLost(nil) end
    end
end

-- A manual edit was replaced by another officer's write, or never showed up: say so (the backup is in the edit history)
function EditLost(by)
    local msg = by and ("Your edit of the flask record was replaced by " .. tostring(by) .. "'s write before it showed up.")
        or "Your edit of the flask record never showed up in Guild Information."
    Print("|cffff9900" .. msg .. " Check the numbers in Options > Guild Sync > Edit record.|r")
    Dbg(L_INFO, "GSYNC", "%s", msg)
end

-- A write we gave up on and requeued showed up after all: take its flasks back out of the queue so
-- they are not added twice. Anything else settles the question and the note is dropped.
function ReconcileLateWrite(parsed)
    local g = G()
    local u = g.unconfirmed
    if not u or not parsed or parsed.legacy then return end
    if g.inflight and g.inflight.S == u.S then
        g.unconfirmed = nil          -- our rewrite reused the number and replaces it (it holds the requeued flasks)
    elseif parsed.S == u.S and parsed.W == (u.W or UnitName("player")) then
        Dbg(L_INFO, "GSYNC", "write #%d showed up late; taking %d requeued flask(s) back out", u.S, DeltaTotal(u.own))
        DeltaAdd(g.pending, u.own, -1)
        g.unconfirmed = nil
        g.last = parsed
        SaveSnapshot(parsed)
    elseif parsed.S >= u.S then
        g.unconfirmed = nil
    end
end

-- Reads Guild Information, confirms our write, and notices a missing, older or hand-edited block
function ReadGuildInfo(source)
    if not InBoundGuild() or not GetGuildInfoText then
        GS.view = nil
        return nil
    end
    local text = GetGuildInfoText() or ""
    if text == "" then GS.emptySince = GS.emptySince or GetTime() else GS.emptySince = nil end
    if text == "" and GS.rosterUpdates < 2 then
        Dbg(L_TRACE, "GSYNC", "Guild Information still empty after %d roster update(s); waiting", GS.rosterUpdates)
        return nil
    end
    GS.infoLoaded = true
    GS.lastReadAt = time()
    NoteEditor()
    local parsed = ParseBlock(text)
    local g = G()
    if parsed and not parsed.legacy and (not g.seen or g.seen.S ~= parsed.S) then
        g.seen = { S = parsed.S, at = time() }      -- when this account first saw this write
    end
    ConfirmInflight(parsed)
    ReconcileLateWrite(parsed)
    -- an empty text that may simply not have loaded yet keeps the last good read
    if parsed or not (GS.view and EmptyLooksUnloaded()) then GS.view = parsed end

    -- another officer replaced our confirmed write with the same number (both started from the same text)
    local lw = g.lastWrite
    if lw and parsed and not g.inflight and not parsed.legacy then
        if parsed.S == lw.S and parsed.W ~= (lw.W or UnitName("player")) then
            Dbg(L_INFO, "GSYNC", "write #%d was replaced by %s; requeueing %d flask(s)", lw.S, tostring(parsed.W), DeltaTotal(lw.delta))
            DeltaAdd(g.pending, lw.delta)
            if lw.edit then EditLost(parsed.W) end
            g.lastWrite = nil
            g.last = parsed
            QueueGuildWrite("requeue")
        elseif parsed.S > lw.S then
            g.lastWrite = nil
        end
    end

    local conflict
    if g.inflight then
        -- our own write has not shown up yet: what we read is the text from before it
    elseif not parsed then
        -- an empty text that may simply not have loaded yet is not a missing record
        if g.last and not EmptyLooksUnloaded() then conflict = { kind = "missing" } end
    elseif g.last and not parsed.legacy then
        if parsed.S < g.last.S then
            conflict = { kind = "older", block = parsed }
        elseif parsed.S == g.last.S and not SameNumbers(parsed, g.last) and not g.inflight then
            conflict = { kind = "edited", block = parsed }
        end
    end
    if conflict then
        if not GS.conflict or GS.conflict.kind ~= conflict.kind then
            Dbg(L_INFO, "GSYNC", "guild record problem: %s (%s)", conflict.kind, tostring(source))
        end
        GS.conflict = conflict
        if CanWriteGuildInfo() and CHAR_DB.guildMode and not GS.askedConflict[conflict.kind] then
            GS.askedConflict[conflict.kind] = true
            if ShowGuildConflictPopup then ShowGuildConflictPopup(conflict) end
        end
    else
        GS.conflict = nil
        if parsed and (not g.last or parsed.legacy or parsed.S >= (g.last.S or 0)) then
            g.last = parsed
        end
        if parsed and not g.inflight then SaveSnapshot(parsed) end
    end
    if GS.writeWanted then
        GS.writeWanted = false
        WriteGuildInfo(GS.writeTrigger or "auto")
    end
    -- first read after a bind: a character that can edit Guild Information and finds no record is asked to start it
    -- (an empty text that may not have loaded yet waits for a later read)
    if GS.offerImport and not EmptyNotSettled() then
        GS.offerImport = nil
        if ImportAvailable() and ShowImportOffer then ShowImportOffer() end
    end
    if RefreshStats then RefreshStats() end
    if RefreshGuildOptions then RefreshGuildOptions() end
    return parsed
end

---------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------
function CooldownRemaining()
    local cd = tonumber(DB.syncCooldown) or 120
    if GS.lastWriteAt <= 0 then return 0 end
    return math.max(0, GS.lastWriteAt + cd - GetTime())
end

-- Something to write: our own unwritten count or relayed batches
local function HasWork()
    if not DeltaEmpty(G().pending) then return true end
    return RelayIncomingWaiting and RelayIncomingWaiting() or false
end

-- Asks the server for fresh guild data and writes when it arrives
-- The last write didn't fit and Guild Information hasn't changed since: automatic writes wait
function SpaceBlocked()
    return GS.spaceProblem ~= nil and GS.spaceText ~= nil and GetGuildInfoText ~= nil
        and (GetGuildInfoText() or "") == GS.spaceText
end

function QueueGuildWrite(trigger)
    if GuildRole() ~= "writer" then return end
    if not HasWork() then return end
    if SpaceBlocked() then return end
    GS.writeTrigger = trigger
    if GS.writeScheduled then return end
    GS.writeScheduled = true
    local wait = math.max(2, CooldownRemaining() + 1)
    After(wait, Safe("guildWrite", function()
        GS.writeScheduled = false
        if GuildRole() ~= "writer" or not HasWork() then return end
        if CooldownRemaining() > 0 then QueueGuildWrite(trigger); return end
        GS.writeWanted = true
        GS.writeRequestedAt = GetTime()
        if GuildRoster then GuildRoster() end
        -- if the roster update does not come, write from what we have
        After(10, Safe("guildWriteFallback", function()
            if GS.writeWanted and GetTime() - GS.writeRequestedAt >= 9 then
                GS.writeWanted = false
                ReadGuildInfo("write-fallback")
                WriteGuildInfo(trigger)
            end
        end))
    end))
end

-- forceBlock: write exactly this block plus the unwritten count (restore after a problem)
function WriteGuildInfo(trigger, opts)
    opts = opts or {}
    local g = G()
    if GuildRole() ~= "writer" then
        Dbg(L_TRACE, "GSYNC", "write skipped: role %s", GuildRole())
        return false, "This character can't write to Guild Information."
    end
    -- never write before Guild Information has loaded, not even by hand: the write replaces the whole text
    if not GS.infoLoaded then return false, "Guild Information has not loaded yet. Try again in a few seconds." end
    if EmptyLooksUnloaded() then
        return false, "Guild Information reads as empty, but it had text before. Waiting to be sure it has loaded: click Refresh, or try again in a minute."
    end
    if GS.conflict and not opts.resolve and not opts.edit then
        return false, "Guild sync is paused until the guild record problem is answered."
    end
    if g.inflight and not opts.resolve then
        ConfirmInflight(ParseBlock(GetGuildInfoText() or ""))
        if g.inflight then return false, "Waiting for the last write to show up." end
    end
    if not opts.force and CooldownRemaining() > 0 then
        QueueGuildWrite(trigger)
        return false, string.format("Cooldown: %ds left.", math.ceil(CooldownRemaining()))
    end

    local text = GetGuildInfoText() or ""
    local parsed, prefix, suffix = ParseBlock(text)
    if opts.import then
        -- the import starts a record: never over one that is already there (another officer may have
        -- started it while the import window was open)
        if parsed then
            return false, "The guild already has a flask record in Guild Information. Nothing was written."
        end
        -- this account may never have seen this guild's text, so an empty read is only trusted once it has
        -- stayed empty for a while: the write replaces the whole text
        if EmptyNotSettled() then
            return false, "Guild Information reads as empty. Waiting to be sure it has loaded: click Refresh, or try again in a minute."
        end
    end
    if opts.edit then
        -- a manual edit replaces the record it was made from, and nothing else: refuse when the record is
        -- gone or has changed since the edit panel opened (another officer wrote in the meantime)
        if not parsed then
            return false, "The flask record is missing from Guild Information. Nothing was written."
        end
        if RawBlock(text) ~= opts.expect then
            return false, "The guild record changed while you were editing (" ..
                string.format("now write #%d by %s", parsed.S or 0, tostring(parsed.W)) .. "). Nothing was written: reopen Edit record and check the numbers."
        end
    end
    ReconcileLateWrite(parsed)
    local base = opts.base or parsed
    if not base and not opts.import then
        return false, "No guild flask record yet. Start it with the import."
    end

    local own = DeltaCopy(g.pending)
    local delta = DeltaCopy(g.pending)
    local batches = {}
    if RelayTakeIncoming and not opts.edit then     -- an edit writes exactly the numbers in the panel
        for id, b in pairs(RelayTakeIncoming()) do
            DeltaAdd(delta, b.delta)
            batches[id] = b.from
        end
    end
    if DeltaEmpty(delta) and not opts.resolve and not opts.import and not opts.edit and parsed and not parsed.legacy then
        return true, "Nothing to write."
    end

    local seq = math.max(base and base.S or 0, (opts.minSeq or 0)) + 1
    local block = opts.import or opts.edit or Combine(base, delta, seq)
    if opts.edit then
        -- unwritten flasks are held back: written on top once the edit has shown up
        own, delta = NewDelta(), NewDelta()
        block.S, block.W, block.E = seq, UnitName("player"), true     -- E=1: this write is a manual edit
    elseif opts.import then
        -- the import replaces the unwritten count: local statistics already hold those flasks
        own, delta = NewDelta(), NewDelta()
        block.S, block.W, block.E = 1, UnitName("player"), nil
    end
    block.B = block.B or (base and base.B) or ServerDate("%Y%m%d")

    local newText, fits, refFits, refLen = PlaceBlock(text, prefix, suffix, parsed ~= nil, block)
    if not fits or not refFits then
        for id, from in pairs(batches) do if RelayRequeue then RelayRequeue(id, from) end end
        local msg = string.format("Not enough room in Guild Information: needs up to %d of %d characters. Nothing was written.",
            math.max(#newText, refLen), MAX_INFO)
        -- say it once per Guild Information text
        if text ~= GS.spaceText and trigger ~= "manual" then   -- Sync now prints the message itself
            Print("|cffff4040" .. msg .. "|r")
            Dbg(L_ERR, "GSYNC", "%s", msg)
        end
        GS.spaceText = text
        GS.spaceProblem = math.max(#newText, refLen) - MAX_INFO
        if RefreshStats then RefreshStats() end
        return false, msg
    end

    Backup(text, trigger)
    if opts.edit then
        -- edit history: kept apart from the rotating backups, so ordinary writes never push an edit out
        local e = G().edits
        table.insert(e, 1, { t = time(), stamp = date("%Y-%m-%d %H:%M:%S"), guild = CurrentGuild(), by = UnitName("player"),
            old = RawBlock(text), new = BuildBlock(block), text = text })
        while #e > MAX_EDITS do table.remove(e) end
    end
    SetGuildInfoText(newText)
    GS.spaceProblem, GS.spaceText = nil, nil
    g.seen = { S = block.S, at = time() }
    GS.lastWriteAt = GetTime()
    GS.lastTrigger = (trigger or "sync") .. " @ " .. date("%H:%M:%S")
    if not opts.edit then g.pending, g.pendingBy = NewDelta(), nil end
    g.inflight = { S = block.S, W = block.W, delta = delta, own = own, at = time(), batches = batches, prevLast = g.last,
        edit = opts.edit and true or nil, announce = opts.announce }
    g.last = block
    GS.view = block
    GS.conflict = nil
    Dbg(L_INFO, "GSYNC", "wrote %s (%s)", BuildBlock(block), tostring(trigger))
    -- check that it stuck
    After(3, Safe("guildConfirm", function()
        ReadGuildInfo("confirm")            -- the client often has the new text right away
        if g.inflight and GuildRoster then GuildRoster() end
    end))
    After(CONFIRM_TIMEOUT + 5, Safe("guildConfirmTimeout", function()
        if g.inflight and g.inflight.S == block.S then ReadGuildInfo("confirm-timeout") end
    end))
    if RefreshStats then RefreshStats() end
    return true, "Written."
end

---------------------------------------------------------------------
-- Answers to the popups
---------------------------------------------------------------------
function GuildResolve(action)
    local c = GS.conflict
    local g = G()
    if action == "restore" then
        local text = GetGuildInfoText() or ""
        local parsed = ParseBlock(text)
        local ok, msg = WriteGuildInfo("restore", { resolve = true, force = true, base = g.last,
            minSeq = math.max(parsed and parsed.S or 0, g.last and g.last.S or 0) })
        Print(ok and "Restored the guild flask record." or ("Restore failed: " .. tostring(msg)))
    elseif action == "useguild" and c and c.block then
        g.last = c.block
        GS.conflict = nil
        Print("Using the numbers in Guild Information.")
        QueueGuildWrite("after-accept")
    elseif action == "off" then
        CHAR_DB.guildMode = false
        GS.conflict = nil
        Print("Guild mode turned off for " .. UnitName("player") .. ". Turn it back on in the guild sync options.")
    end
    if RefreshStats then RefreshStats() end
end

---------------------------------------------------------------------
-- Binding and guild mode
---------------------------------------------------------------------
function SetGuildMode(on)
    CHAR_DB.guildMode = on and true or false
    if on then
        -- the first bind asks too (AskBindGuild lives in UI_Guild.lua)
        if not G().bound and CurrentGuild() and AskBindGuild then AskBindGuild() end
        RefreshGuildData("guild-mode-on")
    end
    if not on then ForgetEditorIfGone("guild-mode-off") end
    Dbg(L_INFO, "GSYNC", "guild mode %s for %s", on and "on" or "off", tostring(UnitName("player")))
    if RefreshStats then RefreshStats() end
    if RefreshOptions then RefreshOptions() end   -- the reset-prompt option follows guild sync
end

-- Keeps the old guild's unwritten flasks aside (not written anywhere) and forgets its record
local function SetAside(g)
    if g.bound and (not DeltaEmpty(g.pending) or g.inflight) then
        g.setAside = g.setAside or {}
        table.insert(g.setAside, { guild = g.bound, pending = g.pending, inflight = g.inflight, t = time() })
    end
    g.pending, g.inflight, g.last, g.lastWrite, g.snapshot, g.pendingBy, g.editors = NewDelta(), nil, nil, nil, nil, nil, nil
    g.unconfirmed = nil
    GS.view, GS.conflict, GS.askedConflict, GS.infoLoaded = nil, nil, {}, false
end

-- Binds to this character's guild only: a guild you are not in on this character can't be bound
function BindGuild()
    local g = G()
    local name = CurrentGuild()
    if not name or (g.bound and g.bound:lower() == name:lower()) then return end
    local first = (g.bound == nil)
    SetAside(g)
    g.bound = name
    GS.offerImport = true      -- once Guild Information has loaded: offer to start the record if there is none
    Print("Guild sync bound to <" .. name .. ">. Statistics count towards this guild.")
    RefreshGuildData("bind")
    if first and ShowStats then ShowStats(true, "guild") end
    if RefreshOptions then RefreshOptions() end
end

function UnbindGuild()
    local g = G()
    if not g.bound then return end
    local old = g.bound
    SetAside(g)
    g.bound = nil
    Print("Guild sync unbound from <" .. old .. ">. Statistics count locally only until a guild is bound.")
    if RefreshStats then RefreshStats() end
    if RefreshOptions then RefreshOptions() end
end

function RefreshGuildData(source)
    UpdateServerOffset()
    if RequestRaidInfo then RequestRaidInfo() end
    if GuildRoster then GuildRoster() end
    GS.refreshSource = source
end

---------------------------------------------------------------------
-- One-time import
---------------------------------------------------------------------
function ImportAvailable()
    return GuildRole() == "writer" and GS.infoLoaded and not GS.view and not G().last
end

-- Suggested starting numbers: local total, local month, week rebuilt from the trade log
function ImportSuggestion()
    local stats = ACCOUNT_DB.stats
    local s = { B = date("%Y%m%d", stats.since or time()), T = Zero(), M = Zero(), K = Zero() }
    for _, k in ipairs(FLASK_ORDER) do s.T[k] = stats[k] or 0 end
    local mb = stats.periods and stats.periods.month and stats.periods.month[date("%Y-%m")]
    if mb then for _, k in ipairs(FLASK_ORDER) do s.M[k] = mb[k] or 0 end end
    local ws = WeekStart()
    local since = stats.since or 0
    local total = 0
    local function scan(log)
        for _, e in ipairs(log or {}) do
            if not e.noStats and e.t and e.t >= ws and e.t >= since and e.flask and (e.count or 0) > 0 then
                s.K[e.flask] = (s.K[e.flask] or 0) + e.count
                total = total + e.count
            end
        end
    end
    scan(DB.log)
    for _, h in ipairs(DB.history or {}) do scan(h.log) end
    for _, k in ipairs(FLASK_ORDER) do
        s.M[k] = math.max(s.M[k], 0)
        s.K[k] = math.min(s.K[k], s.M[k] > 0 and s.M[k] or s.K[k], s.T[k])
    end
    -- every flask given counts for the guild (the addon is for the guild's own raids), so no roster check
    s.hint = { total = total }
    s.weekStart = ws
    return s
end

function DoImport(values)
    local b = { B = values.B, T = values.T, M = values.M, K = values.K, Mkey = MonthKey(), Kkey = WeekKey() }
    local ok, msg = WriteGuildInfo("import", { import = b, force = true })
    if ok then Print("Started the guild flask record for <" .. tostring(G().bound) .. ">.") end
    return ok, msg
end

---------------------------------------------------------------------
-- Manual edit by an officer (Options > Guild Sync > Edit record, /of sync edit)
---------------------------------------------------------------------
-- Can this character edit the record now? Returns ok, reason
function EditAvailable()
    if GuildRole() ~= "writer" then return false, "Only a character that can edit Guild Information can edit the record." end
    if not GS.infoLoaded then return false, "Guild Information has not loaded yet. Try again in a few seconds." end
    if EmptyLooksUnloaded() then return false, "Guild Information hasn't finished loading. Click Refresh, or try again in a minute." end
    if not ParseBlock(GetGuildInfoText() or "") then
        if G().last then return false, "The flask record is missing from Guild Information. Restore it first (Guild tab > Resolve)." end
        return false, "No guild flask record yet. Start it with Start record."
    end
    if G().inflight then return false, "The last write hasn't shown up in Guild Information yet. Try again in a minute." end
    return true
end

-- The record as it is in Guild Information now, as the edit panel shows it (month and week of an
-- earlier period read as 0), plus the exact text it came from for the change check
function EditSnapshot()
    local text = GetGuildInfoText() or ""
    local parsed = ParseBlock(text)
    if not parsed then return nil end
    local v = CurrentView(parsed)
    v.raw = RawBlock(text)
    return v
end

local EDIT_NAMES = { T = "total", M = "month", K = "week" }

-- What an edit changes: list of { key, col, old, new } and whether anything goes down
function EditChanges(old, values)
    local list, lower = {}, false
    if (values.B or "") ~= (old.B or "") then
        list[#list + 1] = { col = "B", old = old.B, new = values.B }
    end
    for _, col in ipairs({ "T", "M", "K" }) do
        for _, k in ipairs(FLASK_ORDER) do
            local o, n = old[col][k] or 0, values[col][k] or 0
            if o ~= n then
                list[#list + 1] = { key = k, col = col, old = o, new = n }
                if n < o then lower = true end
            end
        end
    end
    return list, lower
end

function EditChangeText(c)
    if c.col == "B" then return "Record began " .. FormatYMD(c.old) .. " -> " .. FormatYMD(c.new) end
    return string.format("%s %s %d -> %d", FLASKS[c.key].short, EDIT_NAMES[c.col], c.old, c.new)
end

-- One officer chat line (at most 255 characters)
local function EditAnnouncement(changes)
    local parts = {}
    for _, c in ipairs(changes) do parts[#parts + 1] = EditChangeText(c) end
    local msg = "[OnlyFlasks] " .. UnitName("player") .. " edited the flask record: " .. table.concat(parts, ", ")
    if #msg > 255 then msg = msg:sub(1, 252) .. "..." end
    return msg
end

-- Writes the edited numbers. snapshot = EditSnapshot() from when the panel opened; values = { B, T, M, K }
function DoEdit(snapshot, values)
    local ok, why = EditAvailable()
    if not ok then return false, why end
    local changes = EditChanges(snapshot, values)
    if #changes == 0 then return false, "Nothing changed." end
    local g = G()
    local b = { B = values.B, T = values.T, M = values.M, K = values.K, Mkey = MonthKey(), Kkey = WeekKey() }
    local seen = math.max(g.last and g.last.S or 0, g.seen and g.seen.S or 0)
    local wrote, msg = WriteGuildInfo("edit", { edit = b, expect = snapshot.raw, force = true, minSeq = seen,
        announce = EditAnnouncement(changes) })
    if wrote then
        Print(string.format("Edited the <%s> flask record (%d change%s). The previous record is saved in the edit history.",
            tostring(g.bound), #changes, #changes == 1 and "" or "s"))
        if not DeltaEmpty(g.pending) then
            Print(DeltaTotal(g.pending) .. " unwritten flask(s) are held back and will be added once the edit shows up.")
        end
    end
    return wrote, msg
end

-- The record saved before edit n of the edit history, as values for the edit panel (nil if unreadable)
function EditHistoryValues(n)
    local e = G().edits[n]
    local parsed = e and ParseBlock(e.old or "")
    return parsed and CurrentView(parsed), e
end

---------------------------------------------------------------------
-- Status text for the stats window and /of sync status
---------------------------------------------------------------------
-- Status rows for the Guild tab and the Guild Sync options: { label, value, sub?, color? } each.
-- color: "bad" (red label and value), "good" (green value), "warn" (orange value).
function FriendlyYMD(ymd)
    local y, m, d = tostring(ymd or ""):match("^(%d%d%d%d)(%d%d)(%d%d)$")
    if not y then return tostring(ymd or "?") end
    local t = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
    return tonumber(d) .. " " .. date("%b %Y", t)
end

function FriendlyTime(t)
    if not t then return nil end
    local today, that = date("%Y%m%d"), date("%Y%m%d", t)
    if that == today then return "today " .. date("%H:%M", t) end
    if that == date("%Y%m%d", time() - 86400) then return "yesterday " .. date("%H:%M", t) end
    return tonumber(date("%d", t)) .. " " .. date("%b %H:%M", t)
end

local function Plural(n, word) return n .. " " .. word .. (n == 1 and "" or "s") end

local function ProblemRow(role)
    local g = G()
    local c = GS.conflict
    local writer = (role == "writer")
    if c and InBoundGuild() then
        local title, sub
        if c.kind == "missing" then
            title = "Record missing from Guild Information · sync paused"
            sub = writer and "Click Resolve to put it back." or "An officer needs to put it back."
        elseif c.kind == "older" then
            title = string.format("Guild Information has an older record (#%d) · sync paused", c.block and c.block.S or 0)
            sub = string.format("Last confirmed #%d. %s", g.last and g.last.S or 0, writer and "Click Resolve." or "An officer needs to resolve it.")
        else
            title = "Record changed by hand · sync paused"
            sub = "The numbers differ from the last confirmed write."
            if c.block and g.last then
                for _, k in ipairs(FLASK_ORDER) do
                    local a, b = c.block.T[k] or 0, g.last.T[k] or 0
                    if a ~= b then
                        sub = string.format("Write #%d shows %d %s; last confirmed %d.", c.block.S or 0, a, FLASKS[k].short, b)
                        break
                    end
                end
            end
            sub = sub .. (writer and " Click Resolve." or " An officer needs to resolve it.")
        end
        return { label = "Problem", value = title, sub = sub, color = "bad" }
    end
    if GS.spaceProblem and writer then
        return { label = "Problem", value = "Guild Information is full · nothing written",
            sub = "Remove at least " .. GS.spaceProblem .. " characters from Guild Information.", color = "bad" }
    end
end

function GuildStatusRows(v, snap, avg)
    local g = G()
    local role = GuildRole()
    local me = UnitName("player")
    local rows = {}
    local p = ProblemRow(role)
    if p then rows[#rows + 1] = p end
    if v then
        rows[#rows + 1] = { label = "Record", value = string.format("<%s>, started %s%s", tostring(g.bound), FriendlyYMD(v.B),
            v.legacy and " (older format; upgraded on the next write)" or "") }
        if v.S and v.S > 0 then
            local seen = g.seen and g.seen.S == v.S and FriendlyTime(g.seen.at)
            rows[#rows + 1] = { label = "Last write", value = string.format("#%d by %s%s%s", v.S, tostring(v.W or "?"), seen and (", " .. seen) or "",
                v.E and " · |cffff9900manual edit|r" or "") }
        end
        if snap and snap.fromLast then
            local when = FriendlyTime(snap.at)
            rows[#rows + 1] = { label = "Shown from", value = "the copy on this account" .. (when and (", " .. when) or ""),
                sub = snap.waiting and "Written from this account; not yet seen in Guild Information." or nil }
        elseif snap then
            rows[#rows + 1] = { label = "Shown from", value = string.format("the copy %s synced %s", tostring(snap.by), FriendlyTime(snap.at) or "") }
        end
        if avg then
            if avg.weeks >= 1 or avg.months >= 1 then
                local parts = {}
                if avg.weeks >= 1 then parts[#parts + 1] = Plural(avg.weeks, "full week") end
                if avg.months >= 1 then parts[#parts + 1] = Plural(avg.months, "full month") end
                rows[#rows + 1] = { label = "Averages", value = "over " .. table.concat(parts, " and ") }
            else
                rows[#rows + 1] = { label = "Averages", value = "after the first full week" }
            end
        end
    end
    if role == "writer" then
        local unwritten = DeltaTotal(g.pending) + (g.inflight and DeltaTotal(g.inflight.delta) or 0)
        local value
        if g.inflight then
            value = "write #" .. g.inflight.S .. " waiting to show up"
            if DeltaTotal(g.pending) ~= 0 then value = "|cffff9900" .. Plural(DeltaTotal(g.pending), "flask") .. "|r, " .. value end
        elseif unwritten ~= 0 then
            local rem = CooldownRemaining()
            value = "|cffff9900" .. Plural(unwritten, "flask") .. "|r" .. ((GS.conflict or GS.spaceProblem) and ", waiting until the problem is resolved"
                or (rem > 0 and string.format(", next write in %d:%02d", math.floor(rem / 60), math.ceil(rem) % 60) or ", writing now"))
        else
            value = "none"
        end
        local outside = QueuedFromOutside()
        local sub
        if outside > 0 then
            local _, names = QueuedFromOutside()
            sub = (outside == unwritten and "all" or tostring(outside)) .. " of them from " .. table.concat(names, ", "):gsub(" %(%d+%)", "")
        end
        rows[#rows + 1] = { label = "Queued", value = value, sub = sub }
        local other, block, max = GuildInfoSpace()
        rows[#rows + 1] = { label = "Space", value = string.format("%d of %d characters used", other + block, max) }
        rows[#rows + 1] = { label = "Access", value = me .. " can edit Guild Information", color = "good" }
    elseif role == "viewer" or role == "otherguild" or role == "noguild" or role == "relay" then
        local editor = AccountEditor()
        local bound = tostring(g.bound)
        local cur = CurrentGuild()
        local value, why
        if not cur then
            value = "Can't edit: " .. me .. " isn't in a guild"
        elseif not InBoundGuild() then
            value = "Can't edit: " .. me .. " isn't in the bound guild <" .. bound .. ">"
            why = "It's in <" .. cur .. ">."
        else
            value = "Can't edit: " .. me .. " has no Guild Information rights in <" .. bound .. ">"
        end
        local who = editor and (editor .. " writes for this account")
            or ("No character on this account can edit <" .. bound .. ">, so trades count locally only")
        rows[#rows + 1] = { label = "Access", value = value, color = "warn", sub = why and (why .. " " .. who) or who }
    end
    if role == "relay" and RELAY_ENABLED and RelayStatusLines then
        for _, l in ipairs(RelayStatusLines()) do rows[#rows + 1] = { label = "Relay", value = l } end
    end
    return rows
end

-- Plain text of the status rows, for /of sync status
function GuildStatusLines()
    if GuildRole() == "off" then
        return { "Guild mode is off for this character. Turn it on with /of sync on." }
    end
    local v, rows = GuildRecordInfo()
    local out = {}
    for _, r in ipairs(rows) do
        out[#out + 1] = r.label .. ": " .. r.value .. (r.sub and (" (" .. r.sub .. ")") or "")
    end
    return out
end

function FormatYMD(s)
    if type(s) ~= "string" then return "?" end
    local y, m, d = s:match("^(%d%d%d%d)(%d%d)(%d%d)$")
    if y then return y .. "-" .. m .. "-" .. d end
    return s
end

---------------------------------------------------------------------
-- Events
---------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "GUILD_ROSTER_UPDATE", "PLAYER_GUILD_UPDATE", "UPDATE_INSTANCE_INFO" }) do
    ev:RegisterEvent(e)
end
local loginDone = false
ev:SetScript("OnEvent", Safe("GuildSyncEvent", function(_, event, a1)
    if not DB or not CHAR_DB then return end
    if event == "PLAYER_ENTERING_WORLD" then
        if not loginDone then
            loginDone = true
            After(3, Safe("guildLogin", function() RefreshGuildData("login"); ForgetEditorIfGone("login") end))
        end
    elseif event == "UPDATE_INSTANCE_INFO" then
        DetectResetFromLockouts()
    elseif event == "PLAYER_GUILD_UPDATE" then
        GS.infoLoaded, GS.rosterUpdates, GS.emptySince = false, 0, nil
        -- this event also fires on loading screens and rank changes: keep the last read unless the
        -- character really is out of the bound guild (the next roster update reads it again)
        if not InBoundGuild() and not GuildNameLoading() then GS.view = nil end
        if GuildRoster then GuildRoster() end
        -- left or joined a guild: settle for a moment, then check whether this character still writes
        After(2, Safe("guildChanged", function() ForgetEditorIfGone("guild-update") end))
        if RefreshStats then RefreshStats() end
    elseif event == "GUILD_ROSTER_UPDATE" then
        GS.rosterUpdates = GS.rosterUpdates + 1
        ForgetEditorIfGone("roster")
        if CHAR_DB.guildMode and InBoundGuild() then
            ReadGuildInfo("roster")
            if GuildRole() == "writer" and HasWork() and not GS.writeScheduled and not GS.conflict then
                QueueGuildWrite("roster")
            end
        elseif not InBoundGuild() and not GuildNameLoading() then
            GS.view = nil
        end
    end
end))

-- Ticks every 15 s: keeps the server offset current and retries pending work
local tick = CreateFrame("Frame")
local acc = 0
tick:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (elapsed or 0)
    if acc < 15 then return end
    acc = 0
    if not DB or not CHAR_DB then return end
    UpdateServerOffset()
    if RelayTick then RelayTick() end
    if CHAR_DB.guildMode and G().inflight and InBoundGuild() then ReadGuildInfo("tick") end
    if CHAR_DB.guildMode and GuildRole() == "writer" and HasWork() and not GS.writeScheduled and not GS.conflict then
        QueueGuildWrite("retry")
    end
    if UF_StatsGuildVisible and UF_StatsGuildVisible() and RefreshStats then RefreshStats() end
    if RefreshGuildOptions then RefreshGuildOptions() end      -- only does work while the Guild Sync tab is open
end)
