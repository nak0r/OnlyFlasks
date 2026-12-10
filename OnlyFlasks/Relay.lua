local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Relay: alts that can't edit Guild Information send their counts to an online officer
---------------------------------------------------------------------
-- Messages (addon prefix RELAY_PREFIX):
--   HELLO            guild channel: an alt with counts asks who can write
--   HERE             whisper to the alt: this officer can write and has the relay on
--   B <id> <counts>  whisper to the officer: one batch (T=r,f,s M=<key>:r,f,s+... K=<key>:r,f,s+...)
--   ACK <id>         whisper to the alt: the batch is in Guild Information (write confirmed)
--   REJ <id>         whisper to the alt: the officer rejected the batch (also sent to blocked senders, so they stop resending)
-- Sender names come from the server, so the trusted list is keyed by character name.

-- The relay is dormant: every account is expected to have a character that can edit Guild Information.
-- While this is false the relay sends and answers nothing and has no trace in the windows or commands.
-- Set it to true to bring the relay back (options Relay page, /of relay, Guild tab relay states).
RELAY_ENABLED = false

RELAY_PREFIX = "OnlyFlasks"
local RESEND_AFTER = 120
local HELLO_EVERY = 60
local WRITER_FRESH = 600

RS = {
    writer = nil, writerAt = 0,     -- alt side: officer that answered HELLO
    lastHello = 0,
    incoming = {},                  -- officer side: [id] = { from, delta }
    rejected = {},                  -- officer side: names rejected this session
    asking = {},                    -- officer side: queue of { from, id, delta } waiting for the trust popup
    seq = 0,
}

local function G() return ACCOUNT_DB.guild end

local function Send(msg, chan, target)
    if not SendAddonMessage then return end
    SendAddonMessage(RELAY_PREFIX, msg, chan, target)
    Dbg(L_TRACE, "RELAY", "sent %s %s%s", chan, msg, target and (" to " .. target) or "")
end

---------------------------------------------------------------------
-- Encoding
---------------------------------------------------------------------
local function FmtC(c) return string.format("%d,%d,%d", c.rage or 0, c.frost or 0, c.stone or 0) end
local function ParseC(s)
    local r, f, st = (s or ""):match("^(%-?%d+),(%-?%d+),(%-?%d+)$")
    if not r then return nil end
    return { rage = tonumber(r), frost = tonumber(f), stone = tonumber(st) }
end

function RelayEncode(d)
    local parts = { "T=" .. FmtC(d.t) }
    local m, k = {}, {}
    for key, c in pairs(d.m) do m[#m + 1] = key .. ":" .. FmtC(c) end
    for key, c in pairs(d.k) do k[#k + 1] = key .. ":" .. FmtC(c) end
    table.sort(m); table.sort(k)
    if #m > 0 then parts[#parts + 1] = "M=" .. table.concat(m, "+") end
    if #k > 0 then parts[#parts + 1] = "K=" .. table.concat(k, "+") end
    return table.concat(parts, " ")
end

function RelayDecode(s)
    local d = NewDelta()
    local okT = false
    for tok in (s or ""):gmatch("%S+") do
        local kind, v = tok:match("^(%u)=(.+)$")
        if kind == "T" then
            local c = ParseC(v)
            if not c then return nil end
            d.t, okT = c, true
        elseif kind == "M" or kind == "K" then
            for item in v:gmatch("[^+]+") do
                local key, cs = item:match("^(%d+):(.+)$")
                local c = ParseC(cs)
                if not key or not c then return nil end
                if kind == "M" then d.m[key] = c else d.k[key] = c end
            end
        end
    end
    if not okT then return nil end
    return d
end

---------------------------------------------------------------------
-- Alt side
---------------------------------------------------------------------
local function NewBatchID()
    RS.seq = RS.seq + 1
    return string.format("%s-%x-%d", UnitName("player") or "?", time(), RS.seq)
end

-- Moves the unwritten count into a batch so it can be sent
local function PackPending()
    local g = G()
    if DeltaEmpty(g.pending) then return end
    local id = NewBatchID()
    g.outbox[id] = { delta = g.pending, created = time(), sentAt = 0 }
    g.pending, g.pendingBy = NewDelta(), nil
    Dbg(L_INFO, "RELAY", "packed batch %s (%d flask(s))", id, DeltaTotal(g.outbox[id].delta))
end

local function SendBatches(force)
    local g = G()
    if not RS.writer then return end
    for id, b in pairs(g.outbox) do
        if force or time() - (b.sentAt or 0) >= RESEND_AFTER then
            b.sentAt, b.to = time(), RS.writer
            Send("B " .. id .. " " .. RelayEncode(b.delta), "WHISPER", RS.writer)
        end
    end
end

function RelayWaitingTotal()
    local g = G()
    local n = DeltaTotal(g.pending)
    for _, b in pairs(g.outbox) do n = n + DeltaTotal(b.delta) end
    return n
end

-- Called every 15 s and by the "Send via relay" button
function RelayTick(force)
    if not RELAY_ENABLED then return end
    if not CHAR_DB or GuildRole() ~= "relay" then
        if CHAR_DB and CHAR_DB.relay and GuildRole() == "writer" then RelayOfficerTick() end
        return
    end
    PackPending()
    if not next(G().outbox) then return end
    if RS.writer and time() - RS.writerAt < WRITER_FRESH then
        SendBatches(force)
    end
    if force or time() - RS.lastHello >= HELLO_EVERY then
        RS.lastHello = time()
        Send("HELLO", "GUILD")
    end
end

function RelayStatusLines()
    local g = G()
    local lines = {}
    local n = RelayWaitingTotal()
    local online = RS.writer and time() - RS.writerAt < WRITER_FRESH
    if n ~= 0 then
        lines[#lines + 1] = string.format("Waiting: |cffff9900%d flask(s)|r · %s", n,
            online and ("sending to " .. RS.writer) or "no officer online")
    else
        lines[#lines + 1] = "Waiting: none"
    end
    if g.lastConfirm then
        lines[#lines + 1] = string.format("Last confirmed by %s at %s (batch of %d)", g.lastConfirm.by,
            date("%H:%M", g.lastConfirm.at), g.lastConfirm.n or 0)
    end
    if g.lastReject and (not g.lastConfirm or g.lastReject.at > g.lastConfirm.at) then
        lines[#lines + 1] = "|cffff4040Rejected by " .. g.lastReject.by .. " at " .. date("%H:%M", g.lastReject.at) .. "|r"
    end
    return lines
end

---------------------------------------------------------------------
-- Officer side
---------------------------------------------------------------------
local function OfficerRelayOn()
    return CHAR_DB and CHAR_DB.relay and GuildRole() == "writer"
end

function RelayIncomingWaiting() return next(RS.incoming) ~= nil end

-- WriteGuildInfo takes everything queued; the batches are confirmed once the write shows up
function RelayTakeIncoming()
    local t = RS.incoming
    RS.incoming = {}
    return t
end

-- A write with this batch failed or was replaced: forget it, the alt sends it again
function RelayRequeue(id, from)
    Dbg(L_INFO, "RELAY", "batch %s from %s not written; the sender will resend it", tostring(id), tostring(from))
end

function RelaySendAck(to, id)
    if to and to ~= UnitName("player") then Send("ACK " .. id, "WHISPER", to) end
end

local function InFlight(id)
    local inf = G().inflight
    return inf and inf.batches and inf.batches[id] ~= nil
end

local function Accept(from, id, delta)
    RS.incoming[id] = { from = from, delta = delta }
    Dbg(L_INFO, "RELAY", "accepted batch %s from %s (%d flask(s))", id, from, DeltaTotal(delta))
    QueueGuildWrite("relay")
end

local function AskNext()
    local q = RS.asking[1]
    if not q or RS.askOpen then return end
    RS.askOpen = true
    ShowRelayTrustPopup(q.from, q.delta, function(choice)
        RS.askOpen = false
        local from = q.from
        if choice == "trust" then
            G().trusted[from] = true
            Print(from .. " added to the trusted relay list.")
        elseif choice == "reject" then
            RS.rejected[from] = true
        elseif choice == "block" then
            G().blocked[from] = true
            G().trusted[from] = nil
            Print(from .. " blocked: relay requests from them are ignored. Undo in the guild sync options or with /of relay unblock " .. from .. ".")
        end
        -- answer every waiting batch from this sender the same way ("once" only covers the first)
        local rest = {}
        for i, item in ipairs(RS.asking) do
            if item.from == from and (i == 1 or choice ~= "once") then
                if choice == "reject" or choice == "block" then Send("REJ " .. item.id, "WHISPER", from)
                else Accept(from, item.id, item.delta) end
            else
                rest[#rest + 1] = item
            end
        end
        RS.asking = rest
        AskNext()
    end)
end

function RelayOfficerTick()
    if RS.asking[1] and not RS.askOpen then AskNext() end
end

local function OnBatch(from, id, payload)
    if not OfficerRelayOn() then return end
    local g = G()
    if g.applied[id] then Send("ACK " .. id, "WHISPER", from); return end
    if RS.incoming[id] or InFlight(id) then return end
    for _, item in ipairs(RS.asking) do if item.id == id then return end end
    if RS.rejected[from] or g.blocked[from] then Send("REJ " .. id, "WHISPER", from); return end
    local delta = RelayDecode(payload)
    if not delta then Dbg(L_ERR, "RELAY", "could not read batch %s from %s", id, from); return end
    if g.trusted[from] then
        Accept(from, id, delta)
    else
        RS.asking[#RS.asking + 1] = { from = from, id = id, delta = delta }
        AskNext()
    end
end

---------------------------------------------------------------------
-- Messages
---------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:SetScript("OnEvent", Safe("RelayEvent", function(_, _, prefix, msg, chan, sender)
    if not RELAY_ENABLED or prefix ~= RELAY_PREFIX or not DB or not CHAR_DB then return end
    if not sender or sender == UnitName("player") then return end
    sender = sender:match("^([^%-]+)") or sender
    Dbg(L_TRACE, "RELAY", "got %s %s from %s", tostring(chan), tostring(msg), sender)
    local cmd, rest = msg:match("^(%S+)%s*(.-)$")
    if cmd == "HELLO" then
        if OfficerRelayOn() and not RS.rejected[sender] and not G().blocked[sender] then Send("HERE", "WHISPER", sender) end
    elseif cmd == "HERE" then
        if GuildRole() == "relay" then
            RS.writer, RS.writerAt = sender, time()
            SendBatches(true)
        end
    elseif cmd == "B" then
        local id, payload = rest:match("^(%S+)%s+(.+)$")
        if id then OnBatch(sender, id, payload) end
    elseif cmd == "ACK" then
        local g = G()
        local b = g.outbox[rest]
        if b then
            g.outbox[rest] = nil
            g.lastConfirm = { by = sender, at = time(), n = DeltaTotal(b.delta) }
            Dbg(L_INFO, "RELAY", "batch %s confirmed by %s", rest, sender)
            if RefreshStats then RefreshStats() end
        end
    elseif cmd == "REJ" then
        local g = G()
        if g.outbox[rest] then
            g.outbox[rest] = nil
            g.lastReject = { by = sender, at = time() }
            Print("|cffff9900" .. sender .. " rejected your relayed flask counts.|r They still count in your local statistics.")
            if RefreshStats then RefreshStats() end
        end
    end
end))

---------------------------------------------------------------------
-- Trusted list
---------------------------------------------------------------------
local function Cap(name)
    name = (name or ""):match("^%s*(.-)%s*$")
    if name == "" then return nil end
    return name:sub(1, 1):upper() .. name:sub(2):lower()
end

function RelayTrust(name)
    name = Cap(name)
    if not name then return end
    G().trusted[name] = true
    G().blocked[name] = nil
    RS.rejected[name] = nil
    Print(name .. " is now trusted for relayed flask counts.")
end

function RelayBlock(name)
    name = Cap(name)
    if not name then return end
    G().blocked[name] = true
    G().trusted[name] = nil
    Print(name .. " blocked: relay requests from them are ignored.")
end

function RelayUnblock(name)
    name = Cap(name)
    if not name then return end
    if G().blocked[name] then
        G().blocked[name] = nil
        RS.rejected[name] = nil
        Print(name .. " unblocked. Their next relay request will ask you again.")
    else
        Print(name .. " is not blocked.")
    end
end

function RelayBlockedNames()
    local out = {}
    for n in pairs(G().blocked) do out[#out + 1] = n end
    table.sort(out)
    return out
end

function RelayUntrust(name)
    name = Cap(name)
    if not name then return end
    if G().trusted[name] then
        G().trusted[name] = nil
        Print(name .. " removed from the trusted relay list.")
    else
        Print(name .. " is not on the trusted relay list.")
    end
end

function RelayTrustedNames()
    local out = {}
    for n in pairs(G().trusted) do out[#out + 1] = n end
    table.sort(out)
    return out
end
