local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Roster / groups / records
---------------------------------------------------------------------
-- In-memory fake raid for testing the reports (/of test). Never saved.
-- { roster = { [name] = { class, role } }, log = { flask log entries } }
testData = nil

-- A flask trade entry: who received it, which flask, how many
function IsTradeEntry(e)
    return type(e) == "table" and type(e.name) == "string" and FLASKS[e.flask] ~= nil and type(e.count) == "number"
end

-- Walks the real flask log, plus the fake one while test data is loaded (anything that isn't a trade is skipped)
function ForEachLogEntry(fn)
    for _, e in ipairs(DB.log) do if IsTradeEntry(e) then fn(e) end end
    if testData then
        for _, e in ipairs(testData.log) do if IsTradeEntry(e) then fn(e) end end
    end
end

function GetRoster()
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

function GroupOf(name, class, role)
    local o = DB.roles[name]
    if o and GROUP_LABEL[o] then return o end
    if role == "maintank" or role == "mainassist" then return "tank" end
    return CLASS_DEFAULT[class or ""] or "melee"
end

function Counts()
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

function Received(name)
    local r = Counts()[name]
    return r and r.total or 0
end

---------------------------------------------------------------------
-- Trinket hint detection
---------------------------------------------------------------------
-- shared, set further down: HintFromItem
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
function RaidModeOn()
    return GetNumRaidMembers() > 0
end

-- The trade scope in effect right now: always Ungrouped outside raid mode, whatever was saved
function EffectiveTradeMode()
    if not RaidModeOn() then return "ungrouped" end
    return (DB and DB.tradeMode) or "ungrouped"
end

trade = nil  -- { name, class, snapshot, hintLink, hintKey, autoPlacedKey, autoPlacedAmount, pendingPlaced, userRemoved }

-- Trinket-only hint box: only a trinket in the "will not be traded" slot counts as a hint.
local WHISPER_TEXT = 'Please clear the trade window and put a trinket into the "will not be traded" box to receive your flasks'
local whispered = {}   -- raiders already whispered during this raid (cleared when the group is left or joined)

-- true = trinket, false = something else, nil = not known yet (item not cached)
function IsTrinket(link)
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
function FirstTargetTradeItem()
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
function ClearWhispered(silent)
    local n = 0
    for _ in pairs(whispered) do n = n + 1 end
    whispered = {}
    Dbg(L_INFO, "WHISPER", "cleared whisper records (%d raider(s))%s", n, silent and " - group joined or left" or "")
    if not silent then
        Print("Cleared whisper records (" .. n .. " raider(s)). They can be whispered again.")
    end
end

-- Whispers the partner (once per raider per raid) when the box holds no trinket
function MaybeWhisper()
    if not trade or trade.done or not trade.name or not DB.whisperNoTrinket then return end
    if EffectiveTradeMode() == "ungrouped" then return end   -- Ungrouped: no panel, no whispers (records only)
    if whispered[trade.name] then return end
    local link, slot = FirstTargetTradeItem()
    if not link then return end                            -- nothing there yet: no whisper
    if IsTrinket(link) ~= false then return end            -- a trinket, or not cached yet
    whispered[trade.name] = true
    SendChatMessage(WHISPER_TEXT, "WHISPER", nil, trade.name)
    Dbg(L_INFO, "WHISPER", "told %s to put a trinket in the box (first item, slot %d: %s)", trade.name, slot, link)
end
-- shared, set further down: RefreshAll
-- shared, set further down: RefreshStats
-- shared, set further down: RefreshOptions
-- shared, set further down: RefreshLists
-- shared, set further down: AutoPlaceDetectedFlask
-- shared, set further down: UpdateTradeRecordButton

function SnapshotGiven()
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
function TargetFlasks()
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

function SnapshotReturned()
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
            if e.gc then GuildOnFlasksReturned(e, key, take) end   -- it counted toward the guild record
            if e.count <= 0 then table.remove(DB.log, i) end
        end
    end
    return removed
end

function RecordTrade()
    -- the trade is over: later item and bag updates (the trinket still shows in their slot until the
    -- window closes) must not be read as a new request, or the flasks just given trip the limit warning
    if trade then trade.done = true end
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
                local entry = {
                    t = time(), name = name, class = trade.class, flask = key, count = n,
                    hint = trade.hintLink, noStats = (not countStats) or nil,
                    by = UnitName("player"), guild = CurrentGuild(),   -- who gave it, and from which guild
                }
                table.insert(DB.log, entry)
                parts[#parts + 1] = n .. "x " .. FLASKS[key].name
                if countStats then
                    ACCOUNT_DB.stats[key] = (ACCOUNT_DB.stats[key] or 0) + n
                    UpdatePeriodStats(ACCOUNT_DB.stats, key, n)
                    if GuildOnFlasksGiven(key, n, entry.t) then entry.gc = true end   -- also counted toward the guild record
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
    if after > DB.limit and RaidModeOn() then
        Print("|cffff4040Warning:|r " .. name .. " is now over the limit of " .. DB.limit .. ".")
    end
    RefreshAll()
end

---------------------------------------------------------------------
-- Placing flasks into the trade window
---------------------------------------------------------------------
-- What is currently in my side of the trade window (slots 1-6): counts and slot numbers per flask
function TradeFlasks()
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

function ConsolidateAll()
    for _, key in ipairs(FLASK_ORDER) do Consolidate(key) end
end

-- Takes this flask back out of the trade window and returns it to the bags
function RemoveFlasks(key)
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
busyUntil = 0
function IsPlacing() return GetTime() < busyUntil end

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
function PlaceFlask(key, n, opts)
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

