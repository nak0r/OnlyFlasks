local _, ns = ...
setfenv(1, ns.env)

---------------------------------------------------------------------
-- Trade panel
---------------------------------------------------------------------
panel = CreateFrame("Frame", "OnlyFlasksTradePanel", UIParent)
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
function DockPanel()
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

TRADE_MODES = { "group", "ungrouped" }
TRADE_MODE_LABEL = {
    group = "Raid",
    ungrouped = "Ungrouped",
}
TRADE_MODE_TIP = {
    group = "Raid: only when you are Raid Leader or assistant (party is ungrouped)",
    ungrouped = "Panel is hidden",
}

-- shared, set further down: UpdatePanel  -- (shared) CanHandleTrade   -- used by the trade events further down, so it lives outside the block below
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
        -- over-limit warnings only show while in a raid group
        local overLimit = RaidModeOn() and DB.autoPlace and link and IsTrinket(link) == true and got >= DB.limit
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
        if trade and trade.done then return end   -- completed: leave the panel as it was until the window closes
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
logFrame = CreateFrame("Frame", "OnlyFlasksLog", UIParent)
logFrame:SetSize(324, 544)
logFrame:SetPoint("CENTER", UIParent, "CENTER", 300, 0)
MakeFocusable(logFrame)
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

LIMIT_MIN, LIMIT_MAX = 1, 20
-- shared, set further down: UpdateOnHand, SetLimit, RefreshLog
local ReportChannel
-- shared, set further down: RaidIconTexture, Announce, UpdateMarkerDropdown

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
            ReportPrint(msg)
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
        local pre = ReportPrefix(chan)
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
        if sent == 0 then Print("No flasks handed out yet.") end
    end

    ReportStatistics = function(chan)
        chan = chan or "self"
        local stats = ACCOUNT_DB.stats
        local total = 0
        for _, key in ipairs(FLASK_ORDER) do total = total + (stats[key] or 0) end
        local prefix = ReportPrefix(chan) .. "Lifetime flask statistics (" .. total .. " flasks): "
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

