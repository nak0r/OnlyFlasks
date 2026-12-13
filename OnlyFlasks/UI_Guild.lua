local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Guild sync windows: choice popups, import review, guild sync options, guild reports
---------------------------------------------------------------------

---------------------------------------------------------------------
-- Choice popup with up to three buttons (one at a time, others wait in a queue)
---------------------------------------------------------------------
local choiceQueue = {}
local choice = MakeWindow("OnlyFlasksChoice", 420, 140, "OnlyFlasks")
choice:SetPoint("TOP", UIParent, "TOP", 0, -160)
choice:SetFrameStrata("FULLSCREEN_DIALOG")
choice.text = choice:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
choice.text:SetPoint("TOP", 0, -40); choice.text:SetWidth(384); choice.text:SetJustifyH("CENTER")
-- optional warning line (orange box) between the question and the details
choice.warnBox = CreateFrame("Frame", nil, choice)
choice.warnBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
choice.warnBox:SetBackdropColor(0.12, 0.09, 0.04, 1); choice.warnBox:SetBackdropBorderColor(0.42, 0.29, 0.07, 1)
choice.warnBox:SetPoint("TOP", choice.text, "BOTTOM", 0, -10)
choice.warn = choice.warnBox:CreateFontString(nil, "OVERLAY", "GameFontNormal")
choice.warn:SetPoint("TOP", 0, -7); choice.warn:SetJustifyH("CENTER")
choice.warnBox:Hide()
choice.sub = choice:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
choice.sub:SetPoint("TOP", choice.text, "BOTTOM", 0, -8); choice.sub:SetWidth(384); choice.sub:SetJustifyH("CENTER")
choice.buttons = {}
for i = 1, 4 do
    local b = CreateFrame("Button", nil, choice, "UIPanelButtonTemplate")
    b:SetSize(120, 22)
    choice.buttons[i] = b
end

local ShowNextChoice
local function CloseChoice()
    choice.current = nil
    choice:Hide()
    ShowNextChoice()
end

ShowNextChoice = function()
    if choice.current or not choiceQueue[1] then return end
    local spec = table.remove(choiceQueue, 1)
    choice.current = spec
    choice.text:SetText(spec.text or "")
    choice.sub:SetText(spec.sub or "")
    local n = #spec.buttons
    local widths, total = {}, 0
    for i, bs in ipairs(spec.buttons) do
        widths[i] = math.max(80, #bs.label * 7 + 20)
        total = total + widths[i] + (i > 1 and 6 or 0)
    end
    -- widen the popup when the buttons need more room than the default 420
    local width = math.max(420, total + 40)
    choice:SetWidth(width)
    choice.text:SetWidth(width - 36); choice.sub:SetWidth(width - 36)
    local warnH = 0
    choice.sub:ClearAllPoints()
    if spec.warn and spec.warn ~= "" then
        choice.warnBox:SetWidth(width - 36); choice.warn:SetWidth(width - 56)
        choice.warn:SetText("|cffff9900" .. spec.warn .. "|r")
        warnH = (choice.warn:GetStringHeight() or 14) + 14
        choice.warnBox:SetHeight(warnH)
        choice.warnBox:Show()
        choice.sub:SetPoint("TOP", choice.warnBox, "BOTTOM", 0, -8)
        warnH = warnH + 10
    else
        choice.warnBox:Hide()
        choice.sub:SetPoint("TOP", choice.text, "BOTTOM", 0, -8)
    end
    local x = -total / 2
    for i, b in ipairs(choice.buttons) do
        local bs = spec.buttons[i]
        if bs then
            b:SetText(bs.label); b:SetWidth(widths[i])
            b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", choice, "BOTTOM", x, 16)
            x = x + widths[i] + 6
            b:SetScript("OnClick", function()
                CloseChoice()
                if bs.fn then bs.fn() end
            end)
            b:Show()
        else
            b:Hide()
        end
    end
    local h = 40 + (choice.text:GetStringHeight() or 14) + warnH + 8 + ((spec.sub and spec.sub ~= "") and (choice.sub:GetStringHeight() or 12) or 0) + 54
    choice:SetHeight(math.max(120, h))
    choice:Show()
end

-- spec = { text, warn (optional), sub, buttons = { { label, fn }, ... } }
function ShowChoice(spec)
    choiceQueue[#choiceQueue + 1] = spec
    ShowNextChoice()
end

local function Guild() return "<" .. tostring(ACCOUNT_DB.guild.bound) .. ">" end
local function WriteDesc(b)
    if not b then return "?" end
    local total = (b.T.rage or 0) + (b.T.frost or 0) + (b.T.stone or 0)
    return string.format("write #%d by %s%s, %d flasks", b.S or 0, tostring(b.W or "?"), b.E and " (manual edit)" or "", total)
end

function ShowGuildConflictPopup(c)
    if not c then return end
    local g = ACCOUNT_DB.guild
    local unwritten = DeltaTotal(g.pending)
    if c.kind == "missing" then
        ShowChoice({
            text = "The OnlyFlasks record is missing from " .. Guild() .. " Guild Information.",
            sub = "Last confirmed: " .. WriteDesc(g.last) .. "." .. (unwritten ~= 0 and (" " .. unwritten .. " unwritten flask(s) are waiting.") or ""),
            buttons = {
                { label = "Restore", fn = function() GuildResolve("restore") end },
                { label = "Not now" },
                { label = "Turn off guild sync", fn = function() GuildResolve("off") end },
            },
        })
    else
        local text = (c.kind == "older") and "Guild Information has an older OnlyFlasks record than the last one confirmed."
            or "The OnlyFlasks numbers in Guild Information were changed without a new write."
        local sub = "Guild Info: " .. WriteDesc(c.block) .. " · Last confirmed: " .. WriteDesc(g.last)
        if c.kind == "edited" then sub = sub .. ". This looks like a hand edit." end
        ShowChoice({
            text = text, sub = sub,
            buttons = {
                { label = "Restore newer record", fn = function() GuildResolve("restore") end },
                { label = "Use Guild Info's numbers", fn = function() GuildResolve("useguild") end },
                { label = "Not now" },
            },
        })
    end
end

local function DescribeDelta(d)
    local parts = {}
    for _, key in ipairs(FLASK_ORDER) do
        local n = d.t[key] or 0
        if n ~= 0 then parts[#parts + 1] = n .. " " .. FLASKS[key].short end
    end
    return #parts > 0 and table.concat(parts, ", ") or "no flasks"
end

function ShowRelayTrustPopup(from, delta, cb)
    ShowChoice({
        text = from .. " wants to add " .. DescribeDelta(delta) .. " to the guild flask record.",
        sub = from .. " is not on your trusted list.",
        buttons = {
            { label = "Trust & apply", fn = function() cb("trust") end },
            { label = "Apply once", fn = function() cb("once") end },
            { label = "Reject", fn = function() cb("reject") end },
            { label = "Never ask about this character", fn = function() cb("block") end },
        },
    })
end

local function WaitingText(g)
    local waiting = DeltaTotal(g.pending) + (g.inflight and DeltaTotal(g.inflight.delta) or 0)
    if waiting == 0 then return "" end
    return waiting .. " unwritten flask(s) for <" .. g.bound .. "> will be set aside. "
end

-- Only this character's guild can be bound; asks before binding or changing the bound guild
function AskBindGuild()
    local g = ACCOUNT_DB.guild
    local name = CurrentGuild()
    if not name then Print("This character is not in a guild. Log in a character that is a member of the guild to bind it."); return end
    if g.bound and g.bound:lower() == name:lower() then Print("Guild sync is already bound to <" .. g.bound .. ">."); return end
    ShowChoice({
        text = g.bound and ("Bind guild sync to <" .. name .. "> instead of <" .. g.bound .. ">?")
            or ("Bind guild sync to <" .. name .. ">?"),
        warn = g.bound and ("This changes the guild for every character on this account, not just " .. UnitName("player") .. ".") or nil,
        sub = (g.bound and WaitingText(g) or "") .. "Statistics count towards this guild for every character on this account. Guild mode stays as set on each character.",
        buttons = {
            { label = "Bind", fn = function() BindGuild(); if RefreshGuildOptions then RefreshGuildOptions() end end },
            { label = "Cancel" },
        },
    })
end

function AskUnbindGuild()
    local g = ACCOUNT_DB.guild
    if not g.bound then Print("Guild sync is not bound to a guild."); return end
    ShowChoice({
        text = "Unbind guild sync from <" .. g.bound .. ">?",
        warn = "This unbinds every character on this account, not just " .. UnitName("player") .. ".",
        sub = WaitingText(g) .. "Statistics count locally only until a guild is bound again. The record in Guild Information is not changed.",
        buttons = {
            { label = "Unbind", fn = function() UnbindGuild(); if RefreshGuildOptions then RefreshGuildOptions() end end },
            { label = "Cancel" },
        },
    })
end

function GuildSyncNow()
    local role = GuildRole()
    if role ~= "writer" then
        Print("This character can't write to Guild Information (" .. role .. ").")
        return
    end
    if GuildRoster then GuildRoster() end
    Print("Reading Guild Information...")
    After(2, Safe("syncNow", function()
        ReadGuildInfo("manual")
        local ok, msg = WriteGuildInfo("manual", { force = true })
        if msg then Print(msg) end
    end))
end

---------------------------------------------------------------------
-- Guild reports (Group / Self on the Guild tab)
---------------------------------------------------------------------
function ReportGuildStatistics(where)
    if GuildRole() == "off" then Print("Guild mode is off for this character."); return end
    local v = CurrentView((GuildRecordForDisplay()))
    if not v then Print("No guild flask record to report yet."); return end
    local chan = "self"
    if where == "group" then
        if GetNumRaidMembers() > 0 and (IsRaidLeader() or IsRaidOfficer()) then chan = "RAID"
        else Print("No group chat available. Printing the guild statistics here instead.") end
    end
    local function line(label, c)
        local parts = {}
        for _, key in ipairs(FLASK_ORDER) do parts[#parts + 1] = FLASKS[key].short .. " " .. (c[key] or 0) end
        local total = (c.rage or 0) + (c.frost or 0) + (c.stone or 0)
        return label .. " (" .. total .. "): " .. table.concat(parts, ", ")
    end
    local pre = ReportPrefix(chan) .. Guild() .. " flasks "
    for _, msg in ipairs({ line(pre .. "total", v.T), line(pre .. "this month", v.M), line(pre .. "this week", v.K) }) do
        if chan == "self" then ReportPrint(msg) else SendChatMessage(msg, chan) end
    end
end

---------------------------------------------------------------------
-- One-time import review
---------------------------------------------------------------------
local imp = MakeWindow("OnlyFlasksImport", 520, 420, "Start the guild flask record")
imp:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
imp.intro = imp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
imp.intro:SetPoint("TOPLEFT", 16, -38); imp.intro:SetWidth(488); imp.intro:SetJustifyH("LEFT"); imp.intro:SetSpacing(2)

local function Box(name, parent, w, numeric)
    local e = CreateFrame("EditBox", name, parent, "InputBoxTemplate")
    e:SetSize(w, 20); e:SetAutoFocus(false)
    if numeric then e:SetNumeric(true); e:SetJustifyH("RIGHT") end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

local beganLabel = imp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
beganLabel:SetPoint("TOPLEFT", 16, -96); beganLabel:SetText("Record began")
imp.began = Box("OnlyFlasksImportBegan", imp, 90)
imp.began:SetPoint("LEFT", beganLabel, "RIGHT", 14, 0)
local beganHint = imp:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
beganHint:SetPoint("LEFT", imp.began, "RIGHT", 8, 0); beganHint:SetText("YYYY-MM-DD (from local statistics)")

local IMP_COLS = { { key = "T", x = 258 }, { key = "M", x = 336 }, { key = "K", x = 414 } }
imp.hdr = {}
for _, col in ipairs(IMP_COLS) do
    local h = imp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", col.x, -126); h:SetWidth(70); h:SetJustifyH("RIGHT")
    imp.hdr[col.key] = h
end
local impFlask = imp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
impFlask:SetPoint("TOPLEFT", 16, -126); impFlask:SetText("Flask")
imp.boxes = {}
for i, key in ipairs(FLASK_ORDER) do
    local y = -146 - (i - 1) * 28
    local icon = imp:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22); icon:SetPoint("TOPLEFT", 16, y)
    icon:SetTexture(FlaskIcon(key))
    local lbl = imp:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", icon, "RIGHT", 8, 0); lbl:SetText(FLASKS[key].short)
    imp.boxes[key] = {}
    for _, col in ipairs(IMP_COLS) do
        local b = Box("OnlyFlasksImport" .. key .. col.key, imp, 62, true)
        b:SetPoint("TOPLEFT", col.x + 8, y - 1)
        imp.boxes[key][col.key] = b
    end
end
local srcY = -146 - 3 * 28
for _, col in ipairs(IMP_COLS) do
    local s = imp:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    s:SetPoint("TOPLEFT", col.x, srcY); s:SetWidth(70); s:SetJustifyH("RIGHT")
    s:SetText(col.key == "K" and "trade log" or "local stats")
end
imp.hint = imp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
imp.hint:SetPoint("TOPLEFT", 16, srcY - 22); imp.hint:SetWidth(488); imp.hint:SetJustifyH("LEFT"); imp.hint:SetSpacing(2)
imp.warn = imp:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
imp.warn:SetPoint("TOPLEFT", imp.hint, "BOTTOMLEFT", 0, -8); imp.warn:SetWidth(488); imp.warn:SetJustifyH("LEFT"); imp.warn:SetSpacing(2)
imp.space = imp:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
imp.space:SetPoint("TOPLEFT", imp.warn, "BOTTOMLEFT", 0, -10); imp.space:SetWidth(488); imp.space:SetJustifyH("LEFT"); imp.space:SetSpacing(2)

local impCancel = CreateFrame("Button", nil, imp, "UIPanelButtonTemplate")
impCancel:SetSize(80, 22); impCancel:SetPoint("BOTTOMRIGHT", -150, 14); impCancel:SetText("Cancel")
impCancel:SetScript("OnClick", function() imp:Hide() end)
local impWrite = CreateFrame("Button", nil, imp, "UIPanelButtonTemplate")
impWrite:SetSize(130, 22); impWrite:SetPoint("BOTTOMRIGHT", -16, 14); impWrite:SetText("Write to Guild Info")

local function FillImport()
    local s = ImportSuggestion()
    imp.intro:SetText(Guild() .. " has no OnlyFlasks record in Guild Information yet. Your local statistics will be the starting point. " ..
        "Check the numbers and change any that shouldn't count for the guild. Nothing is written until you confirm.")
    imp.began:SetText(FormatYMD(s.B))
    imp.hdr.T:SetText("Total"); imp.hdr.M:SetText(ServerDate("%b %Y")); imp.hdr.K:SetText("This week")
    for _, key in ipairs(FLASK_ORDER) do
        imp.boxes[key].T:SetText(tostring(s.T[key] or 0))
        imp.boxes[key].M:SetText(tostring(s.M[key] or 0))
        imp.boxes[key].K:SetText(tostring(s.K[key] or 0))
    end
    local h = s.hint
    local since = ServerDate("%a %Y-%m-%d %H:%M", s.weekStart) .. " server time"
    if h.total == 0 then
        imp.hint:SetText("|cff7fb8ffHint:|r no flasks in the trade log since the weekly reset (" .. since .. ").")
    else
        imp.hint:SetText(string.format("|cff7fb8ffHint:|r %d flask%s given since the weekly reset (%s), all counted for %s.",
            h.total, h.total == 1 and "" or "s", since, Guild()))
    end
    imp.warn:SetText("")
    local other = GuildInfoSpace()
    local fits, need, max, free = GuildSpaceCheck()
    if fits then
        imp.space:SetFontObject(GameFontDisableSmall)
        imp.space:SetText(string.format("Space check: |cff20ff20fits|r, the guild text and the record need up to %d of %d characters.", need, max))
        impWrite:Enable()
    else
        imp.space:SetFontObject(GameFontNormal)
        imp.space:SetText(string.format("|cffff4040Does not fit: Guild Information is too full.|r\n" ..
            "|cffffffffThe guild text uses %d of %d characters. Remove at least %d characters from Guild Information, then reopen this window.|r",
            other, max, free))
        impWrite:Disable()
    end
end

local function ReadNum(box) return tonumber(box:GetText()) or 0 end

impWrite:SetScript("OnClick", function()
    local y, m, d = (imp.began:GetText() or ""):match("^(%d%d%d%d)%-?(%d%d)%-?(%d%d)$")
    if not y then Print("Record began must be a date like 2026-11-29."); return end
    local values = { B = y .. m .. d, T = {}, M = {}, K = {} }
    for _, key in ipairs(FLASK_ORDER) do
        values.T[key] = ReadNum(imp.boxes[key].T)
        values.M[key] = ReadNum(imp.boxes[key].M)
        values.K[key] = ReadNum(imp.boxes[key].K)
    end
    local ok, msg = DoImport(values)
    if ok then imp:Hide() else Print("Import failed: " .. tostring(msg)) end
end)

imp:SetScript("OnShow", function() FillImport() end)

-- Asked once after binding a guild that has no record yet, if this character can edit Guild Information
function ShowImportOffer()
    ShowChoice({
        text = Guild() .. " has no guild flask record yet. Start it now?",
        sub = "Your local statistics are the starting point. You can check and change the numbers before anything is written to Guild Information. You can also start it later from the Guild tab.",
        buttons = {
            { label = "Start record...", fn = function() ShowImport() end },
            { label = "Not now" },
        },
    })
end

function ShowImport()
    if not ImportAvailable() then
        if GuildRole() ~= "writer" then Print("Only a character that can edit Guild Information can start the record.")
        elseif GS.view or ACCOUNT_DB.guild.last then Print("The guild already has a flask record.")
        else Print("Guild Information has not loaded yet. Try again in a few seconds.") end
        return
    end
    imp:Show()
end


---------------------------------------------------------------------
-- Manual edit of the guild record (officers): edit window, review, confirmation
---------------------------------------------------------------------
local ED_ROW = 34
local ed = MakeWindow("OnlyFlasksEdit", 520, 484, "Edit the guild flask record")
ed:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
ed.intro = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ed.intro:SetPoint("TOPLEFT", 16, -38); ed.intro:SetWidth(488); ed.intro:SetJustifyH("LEFT"); ed.intro:SetSpacing(2)

local edBeganLabel = ed:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
edBeganLabel:SetPoint("TOPLEFT", 16, -90); edBeganLabel:SetText("Record began")
ed.began = Box("OnlyFlasksEditBegan", ed, 90)
ed.began:SetPoint("LEFT", edBeganLabel, "RIGHT", 14, 0)
ed.beganWas = ed:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
ed.beganWas:SetPoint("LEFT", ed.began, "RIGHT", 8, 0)

local ED_COLS = { { key = "T", x = 258 }, { key = "M", x = 336 }, { key = "K", x = 414 } }
local edHdr = {}
for _, col in ipairs(ED_COLS) do
    local h = ed:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", col.x, -118); h:SetWidth(70); h:SetJustifyH("RIGHT")
    edHdr[col.key] = h
end
local edFlask = ed:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
edFlask:SetPoint("TOPLEFT", 16, -118); edFlask:SetText("Flask")
ed.boxes, ed.was = {}, {}
local EditChanged          -- defined below: updates the "was" labels and the status line
for i, key in ipairs(FLASK_ORDER) do
    local y = -136 - (i - 1) * ED_ROW
    local icon = ed:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22); icon:SetPoint("TOPLEFT", 16, y)
    icon:SetTexture(FlaskIcon(key))
    local lbl = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    lbl:SetPoint("LEFT", icon, "RIGHT", 8, 0); lbl:SetText(FLASKS[key].short)
    ed.boxes[key], ed.was[key] = {}, {}
    for _, col in ipairs(ED_COLS) do
        local b = Box("OnlyFlasksEdit" .. key .. col.key, ed, 62, true)
        b:SetPoint("TOPLEFT", col.x + 8, y - 1)
        b:SetScript("OnTextChanged", function() if EditChanged then EditChanged() end end)
        ed.boxes[key][col.key] = b
        local w = ed:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        w:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -1); w:SetJustifyH("RIGHT")
        ed.was[key][col.key] = w
    end
end
local ED_BELOW = -136 - 3 * ED_ROW
ed.held = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
ed.held:SetPoint("TOPLEFT", 16, ED_BELOW - 2); ed.held:SetWidth(488); ed.held:SetJustifyH("LEFT"); ed.held:SetSpacing(2)
ed.status = ed:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
ed.status:SetPoint("TOPLEFT", ed.held, "BOTTOMLEFT", 0, -6); ed.status:SetWidth(488); ed.status:SetJustifyH("LEFT"); ed.status:SetSpacing(2)

-- Edit history: the record as it was before each of the last edits (newest first), loadable into the boxes
local ED_HIST_ROWS = 5
local histHead = ed:CreateFontString(nil, "OVERLAY", "GameFontNormal")
histHead:SetPoint("TOPLEFT", 16, ED_BELOW - 52)
local histLine = ed:CreateTexture(nil, "ARTWORK")
histLine:SetHeight(1); histLine:SetPoint("TOPLEFT", 16, ED_BELOW - 68); histLine:SetPoint("TOPRIGHT", -16, ED_BELOW - 68)
histLine:SetTexture(1, 0.82, 0, 0.35)
ed.hist = {}
for i = 1, ED_HIST_ROWS do
    local y = ED_BELOW - 74 - (i - 1) * 22
    local t = ed:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("TOPLEFT", 20, y - 4); t:SetWidth(380); t:SetJustifyH("LEFT")
    local b = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
    b:SetSize(80, 20); b:SetPoint("TOPRIGHT", -16, y)
    b:SetText("Load")
    ed.hist[i] = { text = t, button = b }
end
ed.histEmpty = ed:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
ed.histEmpty:SetPoint("TOPLEFT", 20, ED_BELOW - 78)
ed.histEmpty:SetText("No edits yet. The record is saved here automatically before every edit.")

local edCancel = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edCancel:SetSize(80, 22); edCancel:SetPoint("BOTTOMRIGHT", -150, 14); edCancel:SetText("Cancel")
edCancel:SetScript("OnClick", function() ed:Hide() end)
local edReview = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edReview:SetSize(130, 22); edReview:SetPoint("BOTTOMRIGHT", -16, 14); edReview:SetText("Review changes...")
local edUndo = CreateFrame("Button", nil, ed, "UIPanelButtonTemplate")
edUndo:SetSize(110, 22); edUndo:SetPoint("BOTTOMLEFT", 16, 14); edUndo:SetText("Undo my changes")

local function FillBoxes(v)
    ed.began:SetText(FormatYMD(v.B))
    for _, key in ipairs(FLASK_ORDER) do
        for _, col in ipairs(ED_COLS) do ed.boxes[key][col.key]:SetText(tostring(v[col.key][key] or 0)) end
    end
end

-- The numbers in the boxes: values, or nil and the problem
local function EditValues()
    local y, m, d = (ed.began:GetText() or ""):match("^(%d%d%d%d)%-?(%d%d)%-?(%d%d)$")
    if not y then return nil, "Record began must be a date like 2026-11-29." end
    local values = { B = y .. m .. d, T = {}, M = {}, K = {} }
    for _, key in ipairs(FLASK_ORDER) do
        for _, col in ipairs(ED_COLS) do
            local n = tonumber(ed.boxes[key][col.key]:GetText() or "")
            if not n then return nil, FLASKS[key].short .. ": every box needs a number (0 for none)." end
            values[col.key][key] = n
        end
        -- a week can reach into the previous month, so only the total limits the month and the week
        if values.M[key] > values.T[key] then return nil, FLASKS[key].short .. ": this month can't be more than the total." end
        if values.K[key] > values.T[key] then return nil, FLASKS[key].short .. ": this week can't be more than the total." end
    end
    return values
end

EditChanged = function()
    local snap = ed.snapshot
    if not snap or not ed:IsShown() then return end
    for _, key in ipairs(FLASK_ORDER) do
        for _, col in ipairs(ED_COLS) do
            local n = tonumber(ed.boxes[key][col.key]:GetText() or "")
            local old = snap[col.key][key] or 0
            local w = ed.was[key][col.key]
            if n == old then w:SetText("")
            elseif n and n < old then w:SetText("|cffff6040was " .. old .. "|r")
            else w:SetText("|cffffd100was " .. old .. "|r") end
        end
    end
    local typed = (ed.began:GetText() or ""):gsub("%-", "")
    ed.beganWas:SetText(typed ~= (snap.B or "") and ("|cffffd100was " .. FormatYMD(snap.B) .. "|r") or "YYYY-MM-DD")
    local values, problem = EditValues()
    if not values then
        ed.status:SetText("|cffff4040" .. problem .. "|r"); edReview:Disable(); return
    end
    local changes, lower = EditChanges(snap, values)
    if #changes == 0 then
        ed.status:SetText("|cff9a9a9aNo changes yet.|r"); edReview:Disable()
    else
        ed.status:SetText(string.format("%d change%s.%s", #changes, #changes == 1 and "" or "s",
            lower and " |cffff9900Some numbers go down.|r" or ""))
        edReview:Enable()
    end
end

local function FillHistory()
    local list = ACCOUNT_DB.guild.edits or {}
    histHead:SetText(string.format("Edit history (%d of %d kept)", #list, MAX_EDITS))
    if #list == 0 then ed.histEmpty:Show() else ed.histEmpty:Hide() end
    for i, row in ipairs(ed.hist) do
        local e = list[i]
        if e then
            local v = EditHistoryValues(i)
            local total = v and ((v.T.rage or 0) + (v.T.frost or 0) + (v.T.stone or 0)) or 0
            row.text:SetText(string.format("%s by %s · before: %d flasks", e.stamp, tostring(e.by), total))
            row.button:SetScript("OnClick", function()
                local hv = EditHistoryValues(i)
                if not hv then Print("That edit history entry can't be read."); return end
                FillBoxes(hv)
                Print("Loaded the record from before the edit of " .. e.stamp .. ". Review and confirm to write it.")
            end)
            row.text:Show(); row.button:Show()
        else
            row.text:Hide(); row.button:Hide()
        end
    end
end

local function FillEdit()
    local snap = EditSnapshot()
    ed.snapshot = snap
    if not snap then ed:Hide(); return end
    local g = ACCOUNT_DB.guild
    ed.intro:SetText(string.format("%s flask record, write #%d by %s%s. Changes are written for every officer. " ..
        "The current record is saved in the edit history before anything is written.", Guild(), snap.S or 0, tostring(snap.W or "?"), snap.E and " (manual edit)" or ""))
    edHdr.T:SetText("Total"); edHdr.M:SetText(ServerDate("%b %Y")); edHdr.K:SetText("This week")
    FillBoxes(snap)
    local held = DeltaTotal(g.pending)
    ed.held:SetText(held ~= 0 and string.format("|cff7fb8ffNote:|r %d unwritten flask%s from this account %s held back: added on top of these numbers once the edit shows up in Guild Information.",
        held, held == 1 and "" or "s", held == 1 and "is" or "are")
        or "|cff7fb8ffNote:|r the boxes hold exactly what will be written to Guild Information.")
    FillHistory()
    EditChanged()
end
edUndo:SetScript("OnClick", function() if ed.snapshot then FillBoxes(ed.snapshot); EditChanged() end end)
ed:SetScript("OnShow", function() FillEdit() end)
ed.began:SetScript("OnTextChanged", function() EditChanged() end)

-- Confirmation 2 of 2: the guild-wide warning, then the write (which checks that the record hasn't changed)
local function ConfirmEdit(snap, values, count)
    ShowChoice({
        text = "This changes the flask record for every officer in " .. Guild() .. ".",
        sub = string.format("%d change%s. The current record is saved in the edit history first.%s",
            count, count == 1 and "" or "s",
            DB.editAnnounce and " A line about the edit is posted to officer chat." or ""),
        buttons = {
            { label = "Write to Guild Info", fn = function()
                local ok, msg = DoEdit(snap, values)
                if ok then ed:Hide()
                else
                    Print("Edit not written: " .. tostring(msg))
                    if ed:IsShown() then ed.status:SetText("|cffff4040" .. tostring(msg) .. "|r") end
                end
            end },
            { label = "Cancel" },
        },
    })
end

-- Confirmation 1 of 2: what changes, old -> new, with a warning when numbers go down
edReview:SetScript("OnClick", function()
    local snap = ed.snapshot
    local values, problem = EditValues()
    if not snap or not values then Print(problem or "Nothing to review."); return end
    local changes, lower = EditChanges(snap, values)
    if #changes == 0 then return end
    local lines = {}
    for i, c in ipairs(changes) do
        if i > 10 then lines[#lines + 1] = "... and " .. (#changes - 10) .. " more"; break end
        local t = EditChangeText(c)
        lines[#lines + 1] = (c.col ~= "B" and c.new < c.old) and ("|cffff6040" .. t .. "|r") or t
    end
    ShowChoice({
        text = "Review your changes to the " .. Guild() .. " flask record",
        warn = lower and "Some numbers go down. Lowering takes those flasks off the guild record for everyone, and later writes build on the lower numbers." or nil,
        sub = table.concat(lines, "\n"),
        buttons = {
            { label = "Continue", fn = function() ConfirmEdit(snap, values, #changes) end },
            { label = "Back to editing" },
        },
    })
end)

function ShowEdit()
    local ok, why = EditAvailable()
    if not ok then Print(why); return end
    if ed:IsShown() then FillEdit() else ed:Show() end
end

---------------------------------------------------------------------
-- Guild sync options: the Guild Sync tab of the options window (a Relay page too when the relay is enabled)
---------------------------------------------------------------------
local guildPane = OptionsPane("guild")
local subPanes, subButtons = {}, {}
local currentSub = "sync"

local function SelectGuildPage(id)
    currentSub = id
    for sid, p in pairs(subPanes) do
        if sid == id then
            p:Show(); subButtons[sid]:LockHighlight()
        else
            p:Hide(); subButtons[sid]:UnlockHighlight()
        end
    end
end

local PAGES = RELAY_ENABLED and { { id = "sync", label = "Sync" }, { id = "relay", label = "Relay" } }
    or { { id = "sync", label = "Sync" } }
for i, s in ipairs(PAGES) do
    local b = CreateFrame("Button", nil, guildPane, "UIPanelButtonTemplate")
    b:SetSize(70, 20); b:SetPoint("TOPLEFT", 16 + (i - 1) * 74, -4); b:SetText(s.label)
    b:SetScript("OnClick", function() SelectGuildPage(s.id); RefreshGuildOptions() end)
    subButtons[s.id] = b
    if #PAGES == 1 then b:Hide() end      -- a single page needs no page buttons
    local p = CreateFrame("Frame", nil, guildPane)
    p:SetPoint("TOPLEFT", 0, #PAGES == 1 and -4 or -32)
    p:SetPoint("BOTTOMRIGHT", 0, 0)
    p:Hide()
    subPanes[s.id] = p
end
local syncPage, relayPage = subPanes.sync, subPanes.relay

local optChecks = {}
local function OptCheck(parent, label, y, get, set, sub)
    local name = "OnlyFlasksGuildOptCheck" .. (#optChecks + 1)
    local cb = CreateFrame("CheckButton", name, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24); cb:SetPoint("TOPLEFT", 16, y)
    _G[name .. "Text"]:SetText(label)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); RefreshGuildOptions() end)
    cb.get = get
    if sub then
        local s = parent:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        s:SetPoint("TOPLEFT", 44, y - 22); s:SetWidth(396); s:SetJustifyH("LEFT"); s:SetText(sub)
        cb.sub = s
    end
    optChecks[#optChecks + 1] = cb
    return cb
end
local function OptLabel(parent, text, y)
    local l = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    l:SetPoint("TOPLEFT", 20, y); l:SetWidth(110); l:SetJustifyH("LEFT"); l:SetText(text)
    local v = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    v:SetPoint("TOPLEFT", 134, y); v:SetWidth(220); v:SetJustifyH("LEFT")
    return v
end
local function OptButton(parent, label, x, y, w, fn)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 20); b:SetPoint("TOPLEFT", x, y); b:SetText(label); b:SetScript("OnClick", fn)
    return b
end

-- Sync page
local modeCheck = OptCheck(syncPage, "Guild mode for this character", -4,
    function() return CHAR_DB.guildMode end, function(v) SetGuildMode(v) end,
    "Per character. Local statistics keep counting either way.")
local boundText = OptLabel(syncPage, "Bound guild", -52)
-- one button: Unbind while a guild is bound, Bind to <this character's guild> while none is
local bindBtn = OptButton(syncPage, "", 364, -48, 80, function()
    if ACCOUNT_DB.guild.bound then AskUnbindGuild() else AskBindGuild() end
end)
local boundSub = syncPage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
boundSub:SetPoint("TOPLEFT", 20, -68); boundSub:SetWidth(424); boundSub:SetJustifyH("LEFT")
-- Width for every "Bind to <guild>" button: fits a typical 24-character guild name (ordinary mixed-case
-- letters, measured once in the button font), and grows only if this guild's name needs more room.
local BIND_SAMPLE = "Bind to <Knights of the Frozen Th>"   -- 24-character name
local measureFS
local function TextWidth(text)
    measureFS = measureFS or syncPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    measureFS:SetText(text); measureFS:Hide()
    local w = measureFS.GetStringWidth and measureFS:GetStringWidth()
    return (w and w > 0) and w or nil
end
local sampleWidth
function BindButtonWidth(guild)
    sampleWidth = sampleWidth or TextWidth(BIND_SAMPLE)
    local w = sampleWidth or 200
    local own = guild and TextWidth("Bind to <" .. guild .. ">")
    if own and own > w then w = own end
    return math.min(310, math.ceil(w + 24))
end
local resetText = OptLabel(syncPage, "Weekly raid reset", -94)
resetText:SetWidth(300)
-- Hovering the row explains where the reset time comes from. The fallback (used until a raid lockout on this
-- account shows the real reset) has no buttons here: the default fits the server, and /of sync reset changes it.
local function ResetTooltip(self)
    local _, source = ResetAnchor()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Weekly raid reset")
    GameTooltip:AddLine("The day and hour your raid lockouts reset each week, in server time. The raid week "
        .. "(the Week column and the weekly averages) starts then.", 1, 1, 1, true)
    GameTooltip:AddLine(" ")
    if source == "lockout" then
        GameTooltip:AddLine("Detected from a raid lockout on this account.", 0.5, 1, 0.5, true)
    else
        GameTooltip:AddLine("No raid lockout seen on this account yet, so OnlyFlasks uses the fallback "
            .. "until a character on it is saved to a raid. To change the fallback: /of sync reset <day> [hour]", 1, 0.82, 0, true)
    end
    GameTooltip:Show()
end
local resetHover = CreateFrame("Frame", nil, syncPage)
resetHover:SetPoint("TOPLEFT", 20, -90); resetHover:SetSize(424, 20); resetHover:EnableMouse(true)
resetHover:SetScript("OnEnter", ResetTooltip)
resetHover:SetScript("OnLeave", function() GameTooltip:Hide() end)
OptLabel(syncPage, "Sync cooldown", -122)
local cdBox = Box("OnlyFlasksGuildCooldown", syncPage, 50, true)
cdBox:SetPoint("TOPLEFT", 140, -117)
cdBox:SetScript("OnEnterPressed", function(self)
    DB.syncCooldown = math.max(0, tonumber(self:GetText()) or 120)
    self:ClearFocus(); RefreshGuildOptions()
end)
cdBox:SetScript("OnEditFocusGained", function(self) self.editing = true end)
cdBox:SetScript("OnEditFocusLost", function(self)
    self.editing = false
    DB.syncCooldown = math.max(0, tonumber(self:GetText()) or 120); RefreshGuildOptions()
end)
local cdSub = syncPage:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
cdSub:SetPoint("LEFT", cdBox, "RIGHT", 8, 0); cdSub:SetText("seconds")
OptCheck(syncPage, "Print a chat line when Guild Information is written", -142,
    function() return DB.reportGuildSync end, function(v) DB.reportGuildSync = v end)
OptCheck(syncPage, "Post manual edits of the record to officer chat", -166,
    function() return DB.editAnnounce end, function(v) DB.editAnnounce = v end)
local backupText = OptLabel(syncPage, "Backups", -198)
OptButton(syncPage, "View", 364, -194, 80, function()
    local b = ACCOUNT_DB.guild.backups
    if #b == 0 then Print("No Guild Information backups yet."); return end
    Print("Guild Information backups (newest first; /of sync backup <n> prints one):")
    for i, e in ipairs(b) do
        Print(string.format("%d. %s <%s> by %s (%s), %d characters", i, e.stamp, tostring(e.guild), tostring(e.by), tostring(e.trigger), #(e.text or "")))
    end
end)

local editText = OptLabel(syncPage, "Manual edit", -222)
local editBtn = OptButton(syncPage, "Edit record...", 344, -218, 100, function() ShowEdit() end)
editBtn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Edit the guild flask record")
    local ok, why = EditAvailable()
    GameTooltip:AddLine(ok and "Change the numbers in Guild Information by hand. You review the changes and confirm twice; the current record is backed up first."
        or why, 1, 0.82, 0, true)
    GameTooltip:Show()
end)
editBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- The guild record, as on the statistics window's Guild tab
local REC_Y = -256
local recHead = syncPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
recHead:SetPoint("TOPLEFT", 16, REC_Y); recHead:SetText("Guild record")
local recLine = syncPage:CreateTexture(nil, "ARTWORK")
recLine:SetHeight(1); recLine:SetPoint("TOPLEFT", 16, REC_Y - 16); recLine:SetPoint("TOPRIGHT", -16, REC_Y - 16)
recLine:SetTexture(1, 0.82, 0, 0.35)
local REC_COLS = {
    { key = "T", label = "Total", x = 186 }, { key = "M", label = "Month", x = 238 }, { key = "K", label = "Week", x = 290 },
    { key = "AM", label = "Avg/mo", x = 342, avg = "perMonth" }, { key = "AW", label = "Avg/wk", x = 394, avg = "perWeek" },
}
local recFlask = syncPage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
recFlask:SetPoint("TOPLEFT", 20, REC_Y - 24); recFlask:SetText("Flask")
for _, col in ipairs(REC_COLS) do
    local h = syncPage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("TOPLEFT", col.x, REC_Y - 24); h:SetWidth(50); h:SetJustifyH("RIGHT"); h:SetText(col.label)
end
local recRows = {}
for i, key in ipairs(FLASK_ORDER) do
    local y = REC_Y - 42 - (i - 1) * 22
    local icon = syncPage:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18); icon:SetPoint("TOPLEFT", 20, y)
    local lbl = syncPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lbl:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    local cells = {}
    for _, col in ipairs(REC_COLS) do
        local c = syncPage:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        c:SetPoint("TOPLEFT", col.x, y - 3); c:SetWidth(50); c:SetJustifyH("RIGHT")
        cells[col.key] = c
    end
    recRows[key] = { icon = icon, label = lbl, cells = cells }
end
local REC_INFO_Y = REC_Y - 42 - 3 * 22 - 6
local recTotal = syncPage:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
recTotal:SetPoint("TOPLEFT", 20, REC_INFO_Y); recTotal:SetWidth(420); recTotal:SetJustifyH("LEFT")
local recInfo = MakeKVList(syncPage, 420)
recInfo:SetPoint("TOPLEFT", 20, REC_INFO_Y - 22)

-- the same notice and buttons as the statistics window's Guild tab (without Group/Self)
local recNotice = CreateFrame("Frame", nil, syncPage)
recNotice:SetWidth(424)
recNotice:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8",
    edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
recNotice.title = recNotice:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
recNotice.title:SetPoint("TOPLEFT", 8, -7); recNotice.title:SetWidth(408); recNotice.title:SetJustifyH("LEFT")
recNotice.text = recNotice:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
recNotice.text:SetPoint("TOPLEFT", recNotice.title, "BOTTOMLEFT", 0, -3); recNotice.text:SetWidth(408)
recNotice.text:SetJustifyH("LEFT"); recNotice.text:SetSpacing(2)
recNotice:Hide()
local NOTICE_STYLE = {
    info = { bg = { 0.06, 0.09, 0.13 }, edge = { 0.24, 0.29, 0.36 }, title = "|cff7fb8ff" },
    warn = { bg = { 0.12, 0.09, 0.04 }, edge = { 0.42, 0.29, 0.07 }, title = "|cffff9900" },
    bad  = { bg = { 0.14, 0.04, 0.04 }, edge = { 0.5, 0.12, 0.12 }, title = "|cffff4040" },
}
local recButtons = {}
for i = 1, 3 do
    local b = CreateFrame("Button", nil, syncPage, "UIPanelButtonTemplate")
    b:SetSize(80, 22); b:Hide()
    recButtons[i] = b
end
local recBottom = 0     -- how far down the record section reaches (for the window height)

local function FillRecord()
    local v, rows, avg = GuildRecordInfo()
    local DASH = "|cff6f6f6f–|r"
    for _, key in ipairs(FLASK_ORDER) do
        local r = recRows[key]
        r.icon:SetTexture(FlaskIcon(key))
        r.label:SetText(FLASKS[key].short)
        for _, col in ipairs(REC_COLS) do
            local val
            if col.avg then val = avg and avg[col.avg][key] else val = v and v[col.key][key] end
            r.cells[col.key]:SetText(val and (col.avg and ("|cffcfe3ff" .. val .. "|r") or tostring(val)) or DASH)
        end
    end
    if v then
        local text = "Guild total: |cffffd200" .. ((v.T.rage or 0) + (v.T.frost or 0) + (v.T.stone or 0)) .. "|r"
        if avg and (avg.totalMonth or avg.totalWeek) then
            text = text .. "|cffcfe3ff" .. (avg.totalMonth and (" · " .. avg.totalMonth .. " per month") or "")
                .. (avg.totalWeek and (" · " .. avg.totalWeek .. " per week") or "") .. "|r"
        end
        recTotal:SetText(text)
    else
        recTotal:SetText("|cff9a9a9aNo guild flask record to show yet.|r")
    end
    local infoH = recInfo:Set(rows)

    -- notice and buttons under the status rows
    local y = REC_INFO_Y - 22 - ((infoH > 0) and (infoH + 10) or 0)
    local notice, actions = GuildTabState()
    if notice then
        local s = NOTICE_STYLE[notice.style] or NOTICE_STYLE.info
        recNotice:SetBackdropColor(s.bg[1], s.bg[2], s.bg[3], 1)
        recNotice:SetBackdropBorderColor(s.edge[1], s.edge[2], s.edge[3], 1)
        recNotice.title:SetText(s.title .. notice.title .. "|r")
        recNotice.text:SetText(notice.text or "")
        local nh = 7 + (recNotice.title:GetStringHeight() or 12) + 3
            + ((notice.text and notice.text ~= "") and (recNotice.text:GetStringHeight() or 12) or 0) + 8
        recNotice:SetHeight(nh)
        recNotice:ClearAllPoints(); recNotice:SetPoint("TOPLEFT", 18, y)
        recNotice:Show()
        y = y - nh - 8
    else
        recNotice:Hide()
    end
    local x, n = 18, 0
    for _, a in ipairs(actions) do
        -- Change guild above already offers binding, so its button is not repeated here
        if not a.report and not a.options and not a.bind and n < #recButtons then
            n = n + 1
            local b = recButtons[n]
            b:SetText(a.label); b:SetWidth(a.w or 80)
            b:SetScript("OnClick", function() a.fn(); RefreshGuildOptions() end)
            b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, y)
            b:Show()
            x = x + (a.w or 80) + 4
        end
    end
    for i = n + 1, #recButtons do recButtons[i]:Hide() end
    if n > 0 then y = y - 26 end
    recBottom = -y
end

-- Relay page (only built when the relay is enabled)
local trustList, blockList
if relayPage then
OptCheck(relayPage, "Relay for this character", -4,
    function() return CHAR_DB.relay end, function(v) CHAR_DB.relay = v end,
    "Officers write counts sent by trusted alts. Alts send their counts to an online officer.")
-- A list of character names with a per-row button, and an add box under it
local function NameList(parent, title, y, rowCount, emptyText, rowButton, onRow, addLabel, onAdd, boxName)
    local l = {}
    local head = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    head:SetPoint("TOPLEFT", 20, y); head:SetText(title)
    local listH = rowCount * 23 + 6
    local bg = CreateFrame("Frame", nil, parent)
    bg:SetPoint("TOPLEFT", 16, y - 16); bg:SetSize(428, listH)
    bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    bg:SetBackdropColor(0.07, 0.07, 0.07, 1); bg:SetBackdropBorderColor(0.29, 0.27, 0.24, 1)
    l.rows = {}
    for i = 1, rowCount do
        local r = CreateFrame("Frame", nil, bg)
        r:SetSize(420, 22); r:SetPoint("TOPLEFT", 4, -3 - (i - 1) * 23)
        r.name = r:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        r.name:SetPoint("LEFT", 6, 0)
        r.button = CreateFrame("Button", nil, r, "UIPanelButtonTemplate")
        r.button:SetSize(70, 18); r.button:SetPoint("RIGHT", -2, 0); r.button:SetText(rowButton)
        l.rows[i] = r
    end
    l.empty = bg:CreateFontString(nil, "OVERLAY", "GameFontDisable")
    l.empty:SetPoint("TOPLEFT", 8, -8); l.empty:SetText(emptyText)
    l.more = bg:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    l.more:SetPoint("BOTTOMRIGHT", -80, 6)
    local boxY = y - 16 - listH - 8
    local box = Box(boxName, parent, 330)
    box:SetPoint("TOPLEFT", 22, boxY)
    local function Add()
        local n = box:GetText()
        if n and n ~= "" then onAdd(n); box:SetText(""); box:ClearFocus(); RefreshGuildOptions() end
    end
    box:SetScript("OnEnterPressed", Add)
    OptButton(parent, addLabel, 364, boxY, 80, Add)
    l.Fill = function(names, moreHint)
        for i, r in ipairs(l.rows) do
            local n = names[i]
            if n then
                r.name:SetText(n)
                r.button:SetScript("OnClick", function() onRow(n); RefreshGuildOptions() end)
                r:Show()
            else
                r:Hide()
            end
        end
        if #names == 0 then l.empty:Show() else l.empty:Hide() end
        l.more:SetText(#names > #l.rows and ("+" .. (#names - #l.rows) .. " more (" .. moreHint .. ")") or "")
    end
    return l
end

trustList = NameList(relayPage, "Trusted characters |cff9a9a9a(shared by this account)|r", -60, 4,
    "No trusted characters yet.", "Remove", RelayUntrust, "Add", RelayTrust, "OnlyFlasksGuildTrustAdd")
blockList = NameList(relayPage, "Blocked characters |cff9a9a9a(never asked about, shared by this account)|r", -214, 2,
    "No blocked characters.", "Unblock", RelayUnblock, "Block", RelayBlock, "OnlyFlasksGuildBlockAdd")
end

-- Everything on the Sync page below the guild mode checkbox: hidden while guild mode is off
local syncBody
local function SyncBody()
    if syncBody then return syncBody end
    syncBody = {}
    local keep = { [modeCheck] = true }
    if modeCheck.sub then keep[modeCheck.sub] = true end
    for _, list in ipairs({ { syncPage:GetChildren() }, { syncPage:GetRegions() } }) do
        for _, o in ipairs(list) do
            if not keep[o] then syncBody[#syncBody + 1] = { obj = o, shown = o:IsShown() } end
        end
    end
    return syncBody
end
local OFF_BOTTOM = 52   -- the checkbox and its note
local bodyHidden = false
local function ShowSyncBody(show)
    local body = SyncBody()
    if show == not bodyHidden then return end
    for _, e in ipairs(body) do
        if show then
            -- record buttons and the notice are shown by FillRecord as needed
            if e.shown then e.obj:Show() end
        else
            e.shown = e.obj:IsShown(); e.obj:Hide()
        end
    end
    bodyHidden = not show
end

function RefreshGuildOptions()
    if not CHAR_DB or not guildPane:IsVisible() then return end
    local guildOn = GuildRole() ~= "off"
    ShowSyncBody(guildOn)
    if not guildOn then
        for _, cb in ipairs(optChecks) do cb:SetChecked(cb.get() and true or false) end
        recBottom = OFF_BOTTOM
        if ResizeOptions then ResizeOptions() end
        if RefreshStats then RefreshStats() end
        return
    end
    local g = ACCOUNT_DB.guild
    for _, cb in ipairs(optChecks) do cb:SetChecked(cb.get() and true or false) end
    boundText:SetText(g.bound and ("<" .. g.bound .. ">") or "|cff9a9a9anot bound|r")
    boundSub:SetText(g.bound and "Statistics count towards this guild for every character on this account."
        or "Trades count toward local statistics only until a guild is bound.")
    local cur = CurrentGuild()
    local w
    if g.bound then
        bindBtn:SetText("Unbind"); w = 80; bindBtn:Enable()
    elseif cur then
        bindBtn:SetText("Bind to <" .. cur .. ">"); w = BindButtonWidth(cur); bindBtn:Enable()
    else
        bindBtn:SetText("Bind to a guild"); w = 120; bindBtn:Disable()
        boundSub:SetText("This character isn't in a guild. Log in a character in the guild to bind it.")
    end
    -- right-aligned on the Bound guild row
    bindBtn:SetWidth(w)
    bindBtn:ClearAllPoints(); bindBtn:SetPoint("TOPLEFT", 444 - w, -48)
    resetText:SetText(DescribeReset())
    if not cdBox.editing then cdBox:SetText(tostring(DB.syncCooldown or 120)) end
    backupText:SetText(#g.backups .. " saved copies of Guild Information")
    editText:SetText(#(g.edits or {}) .. " edit" .. (#(g.edits or {}) == 1 and "" or "s") .. " in the history")
    -- shown to characters that can edit Guild Information; greyed out while an edit isn't possible
    if GuildRole() == "writer" then
        editBtn:Show()
        if EditAvailable() then editBtn:Enable() else editBtn:Disable() end
    else
        editBtn:Hide()
        editText:SetText("|cff9a9a9aofficers only (needs Guild Information rights)|r")
    end
    if trustList then trustList.Fill(RelayTrustedNames(), "/of relay list") end
    if blockList then blockList.Fill(RelayBlockedNames(), "/of relay blocked") end
    FillRecord()
    if ResizeOptions then ResizeOptions() end
    if RefreshStats then RefreshStats() end
end

-- How tall the Guild Sync tab's contents are, so the options window fits them
guildPane.GetContentHeight = function()
    if currentSub == "relay" then return 330 end
    if bodyHidden then return OFF_BOTTOM end
    return 4 + recBottom
end
SelectGuildPage("sync")
guildPane:SetScript("OnShow", function()
    SelectGuildPage(currentSub)
    RefreshGuildOptions()
end)

-- Opens the options window on the Guild Sync tab (page: optional "sync" or "relay")
function ShowGuildOptions(force, page)
    if page and subPanes[page] then SelectGuildPage(page) end
    ShowOptions(force, "guild")
end

---------------------------------------------------------------------
-- Slash commands: /of sync ..., /of relay ...
---------------------------------------------------------------------
function GuildSlash(rest)
    local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = sub:lower()
    if sub == "" or sub == "status" then
        Print("Guild sync: " .. GuildRole() .. " · bound guild " .. Guild())
        for _, l in ipairs(GuildStatusLines()) do Print(l) end
        if GuildRole() == "relay" and RELAY_ENABLED then for _, l in ipairs(RelayStatusLines()) do Print(l) end end
    elseif sub == "on" or sub == "off" then
        SetGuildMode(sub == "on")
        Print("Guild mode for " .. UnitName("player") .. ": " .. (CHAR_DB.guildMode and "ON" or "OFF"))
    elseif sub == "now" or sub == "push" then
        GuildSyncNow()
    elseif sub == "read" then
        RefreshGuildData("slash")
        After(2, Safe("syncRead", function()
            local p = ReadGuildInfo("slash")
            if p then Print("Guild Information: " .. BuildBlock(p)) else Print("No OnlyFlasks record found in Guild Information.") end
        end))
    elseif sub == "bind" then
        AskBindGuild()
    elseif sub == "unbind" then
        AskUnbindGuild()
    elseif sub == "import" or sub == "start" then
        ShowImport()
    elseif sub == "options" then
        ShowGuildOptions(true)
    elseif sub == "edit" then
        ShowEdit()
    elseif sub == "edits" then
        local list = ACCOUNT_DB.guild.edits or {}
        if #list == 0 then Print("No manual edits in the edit history yet.") end
        for i, e in ipairs(list) do
            Print(string.format("%d. %s <%s> by %s", i, e.stamp, tostring(e.guild), tostring(e.by)))
            Print("   before: " .. tostring(e.old))
            Print("   after:  " .. tostring(e.new))
        end
    elseif sub == "cooldown" or sub == "cd" then
        local n = tonumber(arg)
        if n and n >= 0 then DB.syncCooldown = math.floor(n); Print("Guild sync cooldown: " .. DB.syncCooldown .. "s")
        else Print("Usage: /of sync cooldown <seconds>  (now " .. tostring(DB.syncCooldown) .. "s)") end
    elseif sub == "reset" then
        local day, hour = arg:match("^(%a+)%s*(%d*)")
        local g = ACCOUNT_DB.guild
        local found
        if day then
            for i, n in ipairs(WEEKDAYS) do if n:lower():sub(1, 3) == day:lower():sub(1, 3) then found = i end end
        end
        if found then
            g.fallbackDay = found
            g.fallbackHour = math.min(23, tonumber(hour) or 0)
            Print(string.format("Fallback weekly raid reset: %s %02d:00 server time. Now using: %s", WEEKDAYS[found], g.fallbackHour, DescribeReset()))
        else
            Print("Usage: /of sync reset <day> [hour]   e.g. /of sync reset wed 4. Now using: " .. DescribeReset())
        end
    elseif sub == "backup" then
        local b = ACCOUNT_DB.guild.backups
        local n = tonumber(arg) or 1
        local e = b[n]
        if not e then Print("No backup #" .. n .. "."); return end
        Print(string.format("Backup #%d from %s by %s:", n, e.stamp, tostring(e.by)))
        for line in ((e.text or "") .. "\n"):gmatch("(.-)\n") do Print("  " .. line) end
    else
        Print("/of sync [status|on|off|now|read|bind|unbind|import|edit|edits|options|cooldown <s>|reset <day> [hour]|backup [n]]  (bind = this character's guild)")
    end
    if RefreshGuildOptions then RefreshGuildOptions() end
    if RefreshStats then RefreshStats() end
end

function RelaySlash(rest)
    local sub, arg = (rest or ""):match("^(%S*)%s*(.-)$")
    sub = sub:lower()
    if sub == "on" or sub == "off" then
        CHAR_DB.relay = (sub == "on")
        Print("Relay for " .. UnitName("player") .. ": " .. (CHAR_DB.relay and "ON" or "OFF"))
    elseif sub == "trust" then
        RelayTrust(arg)
    elseif sub == "untrust" then
        RelayUntrust(arg)
    elseif sub == "list" then
        local names = RelayTrustedNames()
        Print("Trusted relay characters: " .. (#names > 0 and table.concat(names, ", ") or "none"))
    elseif sub == "block" then
        RelayBlock(arg)
    elseif sub == "unblock" then
        RelayUnblock(arg)
    elseif sub == "blocked" then
        local names = RelayBlockedNames()
        Print("Blocked relay characters: " .. (#names > 0 and table.concat(names, ", ") or "none"))
    elseif sub == "send" then
        RelayTick(true)
    elseif sub == "" or sub == "status" then
        Print("Relay for " .. UnitName("player") .. ": " .. (CHAR_DB.relay and "ON" or "OFF") .. " (" .. GuildRole() .. ")")
        if GuildRole() == "relay" then for _, l in ipairs(RelayStatusLines()) do Print(l) end end
    else
        Print("/of relay [status|on|off|send|trust <name>|untrust <name>|list|block <name>|unblock <name>|blocked]")
    end
    if RefreshGuildOptions then RefreshGuildOptions() end
    if RefreshStats then RefreshStats() end
end
