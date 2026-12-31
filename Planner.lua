-- ForeverFlight main window: route planner, flight log, routes browser and settings.

local ADDON, FF = ...

local WIDTH = 440
local HEIGHT = 480
local PADDING = 16
local INNER = WIDTH - PADDING * 2
local TAB_HEIGHT = 26
local TAB_GAP = -4 -- overlap the rounded ends so the row reads as one strip
local TABS_Y = 56
local TAB_SEAT = 6 -- sit the row on the content frame's top border
local INSET_TOP = TABS_Y + TAB_HEIGHT - TAB_SEAT
local SCROLLBAR_SPACE = 26

local TABS = { "Planner", "Flight Log", "Routes", "Settings" }
local SORT_MODES = { "A-Z", "Longest", "Shortest" }
local SCALES = { 0.75, 1, 1.25, 1.5, 2 }

local frame
local tabButtons, contentFrames = {}, {}
local selected = {} -- from, to
local lastTab = 1
local routeSearch = ""
local routeSortIndex = 1
local routeViewMode = "routes" -- "routes" or "masters"

local activateTab, refreshPlanner, refreshLog, refreshRoutes, refreshSettings

-- ------------------------------------------------------------------ UI helpers

local function setButtonTextColor(button, r, g, b)
    local fs = button.GetFontString and button:GetFontString()
    if fs and fs.SetTextColor then
        fs:SetTextColor(r, g, b)
    end
end

-- Opaque rock, same fill as the character and quest panels. The old dialog
-- backdrop draws see-through on this client, so the world shows through it.
local function makeInset(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetBackdrop({
        bgFile = [[Interface\FrameGeneral\UI-Background-Rock]],
        edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    box:SetBackdropColor(0.22, 0.20, 0.18, 1)
    box:SetBackdropBorderColor(0.72, 0.60, 0.32, 1)
    return box
end

local function makeScrollArea(parent, topOffset, bottomOffset)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", parent, "TOPLEFT", 8, -(topOffset or 8))
    scroll:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", -(SCROLLBAR_SPACE + 4), bottomOffset or 8)

    local child = CreateFrame("Frame", nil, scroll)
    local childWidth = INNER - 12 - SCROLLBAR_SPACE
    child:SetSize(childWidth, 1)
    scroll:SetScrollChild(child)
    return scroll, child, childWidth
end

local function makeDivider(parent, x, y, width)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    line:SetSize(width, 1)
    line:SetColorTexture(0.55, 0.48, 0.28, 0.35)
    return line
end

-- -------------------------------------------------------------------- Tab bar

activateTab = function(index)
    lastTab = index
    frame.currentTab = index
    for i = 1, #TABS do
        local active = (i == index)
        contentFrames[i]:SetShown(active)
        local tab = tabButtons[i]
        if tab.baseLevel then
            tab:SetFrameLevel(tab.baseLevel + (active and 3 or 0))
        end
        if tab.on then tab.on:SetShown(active) end
        if tab.off then tab.off:SetShown(not active) end
        if tab.label then
            if active then
                tab.label:SetTextColor(1, 1, 1)
            else
                tab.label:SetTextColor(1, 0.82, 0)
            end
        end
    end
end

local function sliceTab(parent, layer, sub, atlas, r, g, b)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
    local file = info and (info.file or info.filename)
    local parts = {}
    local function shown(on)
        for _, tex in ipairs(parts) do tex:SetShown(on) end
    end
    if not file or not info.width or info.width < 8 then
        local tex = parent:CreateTexture(nil, layer, nil, sub)
        tex:SetAllPoints()
        tex:SetColorTexture(r, g, b, 1)
        parts[1] = tex
    else
        -- Keep the rounded ends their own shape and stretch only the middle,
        -- so the tab fills the button instead of leaving a gap of empty atlas.
        local cap = math.min(24, math.floor(info.width / 3))
        local left = parent:CreateTexture(nil, layer, nil, sub)
        local mid = parent:CreateTexture(nil, layer, nil, sub)
        local right = parent:CreateTexture(nil, layer, nil, sub)
        left:SetPoint("TOPLEFT")
        left:SetPoint("BOTTOMLEFT")
        left:SetWidth(cap)
        right:SetPoint("TOPRIGHT")
        right:SetPoint("BOTTOMRIGHT")
        right:SetWidth(cap)
        mid:SetPoint("TOPLEFT", left, "TOPRIGHT")
        mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")
        local w = info.width
        local L, R = info.leftTexCoord, info.rightTexCoord
        local T, B = info.topTexCoord, info.bottomTexCoord
        local function paint(tex, x0, x1)
            tex:SetTexture(file, nil, nil, "TRILINEAR")
            tex:SetTexCoord(L + (R - L) * x0 / w, L + (R - L) * x1 / w, T, B)
        end
        paint(left, 0, cap)
        paint(mid, cap, w - cap)
        paint(right, w - cap, w)
        parts = { left, mid, right }
    end
    return {
        SetShown = function(_, on) shown(on and true or false) end,
    }
end

local function makeTab(index, inset)
    local tabWidth = math.floor((INNER - TAB_GAP * (#TABS - 1)) / #TABS)
    local button = CreateFrame("Button", "ForeverFlightTab" .. index, frame)
    button:SetSize(tabWidth, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING + (index - 1) * (tabWidth + TAB_GAP), -TABS_Y)
    button:SetScript("OnClick", function() activateTab(index) end)

    button.off = sliceTab(button, "BACKGROUND", 0, "common-internaltab", 0.10, 0.08, 0.06)
    button.on = sliceTab(button, "BACKGROUND", 1, "common-internaltab-selected", 0.45, 0.36, 0.12)
    sliceTab(button, "HIGHLIGHT", 0, "common-internaltab-hover", 1, 1, 1)
    button.on:SetShown(false)

    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("CENTER", 0, 1)
    label:SetText(TABS[index])
    button.label = label

    tabButtons[index] = button

    local content = CreateFrame("Frame", "ForeverFlightTab" .. index .. "Content", inset)
    content:SetAllPoints(inset)
    content:Hide()
    contentFrames[index] = content
end

-- ------------------------------------------------------------ Tab 1: Planner

local function makePicker(parent, field, y, label, buttonWidth)
    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    text:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
    text:SetText(label)

    local function fillMenu(_, root)
        root:SetScrollMode(300)
        local masters = FF.KnownMasters()
        if #masters == 0 then
            root:CreateTitle("No flight masters discovered yet")
            return
        end
        for _, name in ipairs(masters) do
            root:CreateRadio(name,
                function() return selected[field] == name end,
                function()
                    selected[field] = name
                    refreshPlanner()
                end)
        end
    end

    local dropdown
    local ok, created = pcall(CreateFrame, "DropdownButton", nil, parent, "WowStyle1DropdownTemplate")
    if ok and created and created.SetupMenu then
        dropdown = created
        dropdown:SetupMenu(fillMenu)
    else
        dropdown = CreateFrame("Button", nil, parent, "BackdropTemplate")
        dropdown:SetBackdrop({
            bgFile = [[Interface\FrameGeneral\UI-Background-Rock]],
            edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
            tile = true, tileSize = 16, edgeSize = 12,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        dropdown:SetBackdropColor(0.16, 0.14, 0.12, 1)
        dropdown:SetBackdropBorderColor(0.72, 0.60, 0.32, 1)
        local fs = dropdown:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", 10, 0)
        fs:SetPoint("RIGHT", -10, 0)
        fs:SetJustifyH("LEFT")
        dropdown.label = fs
        dropdown:SetScript("OnClick", function()
            MenuUtil.CreateContextMenu(dropdown, fillMenu)
        end)
    end

    dropdown:SetSize(buttonWidth, 26)
    dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y - 16)
    return dropdown
end

local function buildPlanner()
    local content = contentFrames[1]
    local pickerWidth = INNER - 12 - 12 - 64 - 8

    frame.from = makePicker(content, "from", -12, "From", pickerWidth)
    frame.to = makePicker(content, "to", -62, "To", pickerWidth)

    local swap = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    swap:SetSize(64, 24)
    swap:SetPoint("TOPLEFT", frame.from, "TOPRIGHT", 8, -25)
    swap:SetText("Swap")
    swap:SetScript("OnClick", function()
        selected.from, selected.to = selected.to, selected.from
        refreshPlanner()
    end)
    frame.swap = swap

    local resultBox = makeInset(content)
    resultBox:SetPoint("TOPLEFT", content, "TOPLEFT", 10, -114)
    resultBox:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -10, 10)

    local estimate = resultBox:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    estimate:SetPoint("TOPLEFT", resultBox, "TOPLEFT", 12, -12)
    estimate:SetWidth(INNER - 44)
    estimate:SetJustifyH("LEFT")
    estimate:SetWordWrap(true)
    frame.estimate = estimate

    local routeSummary = resultBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    routeSummary:SetPoint("TOPLEFT", estimate, "BOTTOMLEFT", 0, -6)
    routeSummary:SetWidth(INNER - 44)
    routeSummary:SetJustifyH("LEFT")
    routeSummary:SetWordWrap(true)
    frame.route = routeSummary

    local legScroll, legChild, legWidth = makeScrollArea(resultBox, 64, 8)
    legWidth = INNER - 20 - 12 - SCROLLBAR_SPACE
    legChild:SetSize(legWidth, 1)
    frame.legScroll = legScroll
    frame.legChild = legChild
    frame.legWidth = legWidth
    frame.legRows = {}
end

local function getLegRow(index)
    local row = frame.legRows[index]
    if row then return row end

    row = CreateFrame("Frame", nil, frame.legChild)
    row:SetWidth(frame.legWidth)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row.bg = bg

    local timeText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    timeText:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -6)
    timeText:SetWidth(60)
    timeText:SetJustifyH("RIGHT")
    row.timeText = timeText

    local legText = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    legText:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -6)
    legText:SetPoint("RIGHT", timeText, "LEFT", -8, 0)
    legText:SetJustifyH("LEFT")
    legText:SetWordWrap(true)
    row.legText = legText

    frame.legRows[index] = row
    return row
end

refreshPlanner = function()
    if not frame then return end
    local function showPicker(picker, value)
        if picker.OverrideText then
            picker:OverrideText(value)
        elseif picker.label then
            picker.label:SetText(value)
        else
            picker:SetText(value)
        end
    end
    showPicker(frame.from, selected.from or "Choose departure...")
    showPicker(frame.to, selected.to or "Choose destination...")

    for _, row in ipairs(frame.legRows) do row:Hide() end

    if not selected.from or not selected.to then
        frame.estimate:SetText("Pick a departure and destination")
        frame.estimate:SetTextColor(1, 0.82, 0)
        if #FF.KnownMasters() == 0 then
            frame.route:SetText("Open a flight master's map to start mapping connections, or fly a route to record its time.")
        else
            frame.route:SetText("Tip: click any route in the Routes tab to load it here.")
        end
        frame.legChild:SetHeight(1)
        return
    end

    if selected.from == selected.to then
        frame.estimate:SetText("You're already there.")
        frame.estimate:SetTextColor(0.6, 0.9, 0.6)
        frame.route:SetText(selected.from)
        frame.legChild:SetHeight(1)
        return
    end

    local path, seconds, untimed = FF.FindRoute(selected.from, selected.to)
    local routeText, estimateText = FF.DescribeRoute(selected.from, selected.to)

    if not path then
        frame.estimate:SetText("No known route yet")
        frame.estimate:SetTextColor(0.95, 0.55, 0.45)
        frame.route:SetText(routeText)
        frame.legChild:SetHeight(1)
        return
    end

    if untimed == 0 then
        local eta = FF.fmtClock(time() + seconds)
        frame.estimate:SetText(estimateText .. "  |cff99e699(arrive at " .. eta .. ")|r")
        frame.estimate:SetTextColor(1, 0.82, 0)
    else
        frame.estimate:SetText(estimateText or "Not timed yet")
        frame.estimate:SetTextColor(1, 0.82, 0)
    end
    frame.route:SetText(routeText)

    local legs = FF.RouteLegs(path)
    local y = 0
    for i, leg in ipairs(legs) do
        local row = getLegRow(i)
        row.legText:SetText("|cffffd100" .. i .. ".|r " .. leg.from .. "  |cffffd100>|r  " .. leg.to)
        if leg.seconds then
            row.timeText:SetText(FF.fmt(leg.seconds))
            row.timeText:SetTextColor(1, 0.82, 0)
        else
            row.timeText:SetText("untimed")
            row.timeText:SetTextColor(0.7, 0.7, 0.7)
        end
        local textHeight = row.legText:GetStringHeight() or 14
        local h = math.max(24, math.ceil(textHeight) + 12)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.legChild, "TOPLEFT", 0, -y)
        row:SetHeight(h)
        if i % 2 == 1 then
            row.bg:SetColorTexture(0.14, 0.14, 0.18, 0.35)
        else
            row.bg:SetColorTexture(0.06, 0.06, 0.09, 0.2)
        end
        row:Show()
        y = y + h + 2
    end
    frame.legChild:SetHeight(math.max(1, y))
    if frame.legScroll.SetVerticalScroll then
        frame.legScroll:SetVerticalScroll(0)
    end
end

-- ---------------------------------------------------------- Tab 2: Flight Log

local function makeStatCard(parent, x, width, label)
    local card = makeInset(parent)
    card:SetSize(width, 54)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, 0)

    local value = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    value:SetPoint("TOP", card, "TOP", 0, -10)
    value:SetTextColor(1, 0.82, 0)

    local caption = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("BOTTOM", card, "BOTTOM", 0, 8)
    caption:SetTextColor(0.75, 0.75, 0.78)
    caption:SetText(label)

    card.value = value
    return card
end

local function buildLog()
    local content = contentFrames[2]
    local scroll, child, childWidth = makeScrollArea(content, 8, 8)
    frame.logScroll = scroll
    frame.logChild = child
    frame.logWidth = childWidth

    local cardGap = 6
    local cardWidth = math.floor((childWidth - cardGap * 2) / 3)
    frame.cardFlights = makeStatCard(child, 0, cardWidth, "Flights")
    frame.cardAirborne = makeStatCard(child, cardWidth + cardGap, cardWidth, "Airborne")
    frame.cardRoutes = makeStatCard(child, (cardWidth + cardGap) * 2, cardWidth, "Timed Routes")

    local logBody = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    logBody:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -68)
    logBody:SetWidth(childWidth - 8)
    logBody:SetJustifyH("LEFT")
    logBody:SetWordWrap(true)
    frame.log = logBody
end

refreshLog = function()
    if not frame then return end
    local st = FF.DB.stats
    frame.cardFlights.value:SetText(tostring(st.flights or 0))
    frame.cardAirborne.value:SetText(FF.fmt(st.airborne or 0))
    frame.cardRoutes.value:SetText(tostring(FF.count(FF.DB.routes)))

    if (st.flights or 0) == 0 then
        frame.log:SetText("|cffbbbbbbNo flights recorded yet.|r\n\nTake any flight master trip and your personal records, top destinations and launch points will appear here.")
        frame.logChild:SetHeight(140)
        return
    end

    local lines = {}
    if st.longestRoute then
        lines[#lines + 1] = "|cffffd100Personal Record|r"
        lines[#lines + 1] = st.longestRoute .. "  |cffffd100(" .. FF.fmt(st.longestTime or 0) .. ")|r"
        lines[#lines + 1] = ""
    end

    local topDests = FF.TopCounts(st.dests, 5)
    if #topDests > 0 then
        lines[#lines + 1] = "|cffffd100Top Destinations|r"
        for i, entry in ipairs(topDests) do
            local unit = entry.count == 1 and "landing" or "landings"
            lines[#lines + 1] = string.format("%d. %s  |cffaaaaaa(%d %s)|r", i, entry.name, entry.count, unit)
        end
        lines[#lines + 1] = ""
    end

    local topOrigins = FF.TopCounts(st.origins, 5)
    if #topOrigins > 0 then
        lines[#lines + 1] = "|cffffd100Favorite Launch Points|r"
        for i, entry in ipairs(topOrigins) do
            local unit = entry.count == 1 and "departure" or "departures"
            lines[#lines + 1] = string.format("%d. %s  |cffaaaaaa(%d %s)|r", i, entry.name, entry.count, unit)
        end
    end

    frame.log:SetText(table.concat(lines, "\n"))
    local textHeight = frame.log:GetStringHeight() or 120
    frame.logChild:SetHeight(math.max(120, 76 + math.ceil(textHeight) + 16))
end

-- -------------------------------------------------------------- Tab 3: Routes

local function buildRoutes()
    local content = contentFrames[3]

    -- Search box (SearchBoxTemplate with InputBoxTemplate fallback)
    local okBox, search = pcall(CreateFrame, "EditBox", nil, content, "SearchBoxTemplate")
    if not okBox or not search then
        search = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    end
    search:SetSize(166, 22)
    search:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -10)
    search:SetAutoFocus(false)
    if search.Instructions then search.Instructions:SetText("Filter routes...") end
    search:HookScript("OnTextChanged", function(self)
        routeSearch = (self:GetText() or ""):lower()
        refreshRoutes()
    end)
    search:HookScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    frame.routeSearch = search

    local sortBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    sortBtn:SetSize(96, 22)
    sortBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
    sortBtn:SetScript("OnClick", function()
        routeSortIndex = (routeSortIndex % #SORT_MODES) + 1
        refreshRoutes()
    end)
    frame.routeSortBtn = sortBtn

    local modeBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    modeBtn:SetSize(102, 22)
    modeBtn:SetPoint("LEFT", sortBtn, "RIGHT", 6, 0)
    modeBtn:SetScript("OnClick", function()
        routeViewMode = (routeViewMode == "routes") and "masters" or "routes"
        refreshRoutes()
    end)
    frame.routeModeBtn = modeBtn

    local summary = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    summary:SetPoint("TOPLEFT", content, "TOPLEFT", 12, -38)
    summary:SetTextColor(0.75, 0.75, 0.78)
    frame.routeSummary = summary

    local scroll, child, childWidth = makeScrollArea(content, 56, 8)
    frame.routeScroll = scroll
    frame.routeChild = child
    frame.routeWidth = childWidth
    frame.routeRows = {}

    local emptyText = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    emptyText:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -8)
    emptyText:SetWidth(childWidth - 8)
    emptyText:SetJustifyH("LEFT")
    emptyText:SetWordWrap(true)
    frame.list = emptyText
end

local function getRouteRow(index)
    local row = frame.routeRows[index]
    if row then return row end

    row = CreateFrame("Button", nil, frame.routeChild)
    row:SetWidth(frame.routeWidth)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    row.bg = bg

    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    hl:SetColorTexture(1, 0.82, 0, 0.14)

    local right = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    right:SetPoint("TOPRIGHT", row, "TOPRIGHT", -6, -6)
    right:SetWidth(58)
    right:SetJustifyH("RIGHT")
    row.right = right

    local left = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    left:SetPoint("TOPLEFT", row, "TOPLEFT", 6, -6)
    left:SetPoint("RIGHT", right, "LEFT", -8, 0)
    left:SetJustifyH("LEFT")
    left:SetWordWrap(true)
    row.left = left

    frame.routeRows[index] = row
    return row
end

refreshRoutes = function()
    if not frame then return end

    local totalRoutes = FF.count(FF.DB.routes)
    local totalMasters = FF.count(FF.DB.edges)
    frame.routeSortBtn:SetText("Sort: " .. SORT_MODES[routeSortIndex])
    if routeViewMode == "routes" then
        frame.routeModeBtn:SetText("Masters (" .. totalMasters .. ")")
    else
        frame.routeModeBtn:SetText("Routes (" .. totalRoutes .. ")")
    end

    for _, row in ipairs(frame.routeRows) do row:Hide() end

    local entries = {}
    if routeViewMode == "routes" then
        for key, seconds in pairs(FF.DB.routes) do
            if routeSearch == "" or key:lower():find(routeSearch, 1, true) then
                local from, to = FF.splitRoute(key)
                entries[#entries + 1] = {
                    key = key,
                    from = from,
                    to = to,
                    seconds = seconds,
                    label = (from or key) .. "  |cffffd100>|r  " .. (to or ""),
                    right = FF.fmt(seconds),
                }
            end
        end
        if routeSortIndex == 2 then
            table.sort(entries, function(a, b)
                if a.seconds ~= b.seconds then return a.seconds > b.seconds end
                return a.key < b.key
            end)
        elseif routeSortIndex == 3 then
            table.sort(entries, function(a, b)
                if a.seconds ~= b.seconds then return a.seconds < b.seconds end
                return a.key < b.key
            end)
        else
            table.sort(entries, function(a, b) return a.key < b.key end)
        end

        if routeSearch ~= "" then
            frame.routeSummary:SetText("Showing " .. #entries .. " of " .. totalRoutes .. " timed routes (click a route to plan it)")
        else
            frame.routeSummary:SetText(totalRoutes .. " timed routes  |  click any route to open in Planner")
        end
    else
        for name, targets in pairs(FF.DB.edges) do
            if routeSearch == "" or name:lower():find(routeSearch, 1, true) then
                local n = FF.count(targets)
                entries[#entries + 1] = {
                    key = name,
                    seconds = n,
                    label = name,
                    right = n .. " hop" .. (n == 1 and "" or "s"),
                }
            end
        end
        if routeSortIndex == 2 then
            table.sort(entries, function(a, b)
                if a.seconds ~= b.seconds then return a.seconds > b.seconds end
                return a.key < b.key
            end)
        elseif routeSortIndex == 3 then
            table.sort(entries, function(a, b)
                if a.seconds ~= b.seconds then return a.seconds < b.seconds end
                return a.key < b.key
            end)
        else
            table.sort(entries, function(a, b) return a.key < b.key end)
        end
        frame.routeSummary:SetText(totalMasters .. " flight masters mapped from taxi maps")
    end

    if #entries == 0 then
        if routeViewMode == "routes" then
            if totalRoutes == 0 then
                frame.list:SetText("No timed routes yet. Fly a trip and it shows up here.")
            else
                frame.list:SetText("No routes match \"" .. routeSearch .. "\".")
            end
        else
            if totalMasters == 0 then
                frame.list:SetText("No flight masters mapped yet. Open any taxi map and ForeverFlight will learn its direct hops.")
            else
                frame.list:SetText("No flight masters match \"" .. routeSearch .. "\".")
            end
        end
        frame.list:Show()
        frame.routeChild:SetHeight(60)
        return
    end

    frame.list:Hide()
    local y = 0
    for i, entry in ipairs(entries) do
        local row = getRouteRow(i)
        row.left:SetText(entry.label)
        row.right:SetText(entry.right)
        row.right:SetTextColor(1, 0.82, 0)

        local textHeight = row.left:GetStringHeight() or 14
        local h = math.max(24, math.ceil(textHeight) + 12)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", frame.routeChild, "TOPLEFT", 0, -y)
        row:SetHeight(h)
        if i % 2 == 1 then
            row.bg:SetColorTexture(0.14, 0.14, 0.18, 0.35)
        else
            row.bg:SetColorTexture(0.06, 0.06, 0.09, 0.2)
        end

        if entry.from and entry.to then
            row:SetScript("OnClick", function()
                selected.from = entry.from
                selected.to = entry.to
                refreshPlanner()
                activateTab(1)
            end)
        else
            row:SetScript("OnClick", nil)
        end

        row:Show()
        y = y + h + 2
    end
    frame.routeChild:SetHeight(math.max(1, y))
    if frame.routeScroll.SetVerticalScroll then
        frame.routeScroll:SetVerticalScroll(0)
    end
end

-- ------------------------------------------------------------ Tab 4: Settings

local function makeCheckbox(parent, y, label, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", parent, "TOPLEFT", 10, y)
    check:SetScript("OnClick", function(self)
        onClick(self:GetChecked() and true or false)
    end)

    local text = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", check, "RIGHT", 4, 0)
    text:SetText(label)
    check.label = text
    return check
end

local function buildSettings()
    local content = contentFrames[4]

    local header = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    header:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -14)
    header:SetText("Timer & Interface")

    frame.chkLock = makeCheckbox(content, -36, "Lock timer position", function(checked)
        FF.SetLocked(checked)
    end)
    frame.chkSound = makeCheckbox(content, -66, "Play landing sound", function()
        FF.commands["sound"]()
    end)
    frame.chkMinimap = makeCheckbox(content, -96, "Show minimap button", function(checked)
        if FF.SetMinimapHidden then
            FF.SetMinimapHidden(not checked)
        else
            FF.commands["minimap"]()
        end
    end)
    frame.chkClock12 = makeCheckbox(content, -126, "Use 12-hour clock (AM/PM)", function(checked)
        FF.SetClock12(checked)
    end)

    local scaleLabel = content:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    scaleLabel:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -166)
    scaleLabel:SetText("Timer size")

    frame.scaleButtons = {}
    local btnW = 68
    local btnGap = 6
    for i, scale in ipairs(SCALES) do
        local b = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
        b:SetSize(btnW, 24)
        b:SetPoint("TOPLEFT", content, "TOPLEFT", 14 + (i - 1) * (btnW + btnGap), -184)
        b:SetText(math.floor(scale * 100) .. "%")
        b:SetScript("OnClick", function()
            FF.SetScale(scale)
        end)
        frame.scaleButtons[i] = { button = b, scale = scale }
    end

    local previewBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    previewBtn:SetSize(176, 26)
    previewBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -222)
    previewBtn:SetText("Preview Timer (30s)")
    previewBtn:SetScript("OnClick", function() FF.commands["test"]() end)

    local resetBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    resetBtn:SetSize(176, 26)
    resetBtn:SetPoint("LEFT", previewBtn, "RIGHT", 12, 0)
    resetBtn:SetText("Reset Position & Size")
    resetBtn:SetScript("OnClick", function() FF.commands["reset"]() end)

    makeDivider(content, 14, -264, INNER - 28)

    local dataHeader = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    dataHeader:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -278)
    dataHeader:SetText("Saved Data")

    local dataInfo = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    dataInfo:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -298)
    dataInfo:SetWidth(INNER - 28)
    dataInfo:SetJustifyH("LEFT")
    dataInfo:SetWordWrap(true)
    frame.dataInfo = dataInfo

    local clearBtn = CreateFrame("Button", nil, content, "UIPanelButtonTemplate")
    clearBtn:SetSize(160, 26)
    clearBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 14, -330)
    clearBtn:SetText("Clear All Data...")
    clearBtn:SetScript("OnClick", function() FF.commands["clear"]() end)
end

refreshSettings = function()
    if not frame then return end
    local s = FF.DB.settings
    frame.chkLock:SetChecked(s.locked and true or false)
    frame.chkSound:SetChecked(s.sound and true or false)
    frame.chkMinimap:SetChecked(not FF.DB.minimap.hide)
    frame.chkClock12:SetChecked(s.clock12 and true or false)

    local currentScale = s.scale or 1
    for _, item in ipairs(frame.scaleButtons) do
        local active = math.abs(currentScale - item.scale) < 0.01
        item.button:SetAlpha(active and 1 or 0.72)
        if active then
            setButtonTextColor(item.button, 1, 1, 1)
        else
            setButtonTextColor(item.button, 1, 0.82, 0)
        end
    end

    frame.dataInfo:SetText(string.format(
        "%d timed routes  |  %d mapped flight masters  |  %d flights logged",
        FF.count(FF.DB.routes),
        FF.count(FF.DB.edges),
        FF.DB.stats.flights or 0
    ))
end

-- --------------------------------------------------------------- Main window

local function build()
    frame = CreateFrame("Frame", "ForeverFlightPlanner", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "ForeverFlightPlanner")

    local solid = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    solid:SetPoint("TOPLEFT", frame, "TOPLEFT", 2, -2)
    solid:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    solid:SetColorTexture(0.05, 0.04, 0.03, 1)
    local rock = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    rock:SetTexture([[Interface\FrameGeneral\UI-Background-Rock]], "REPEAT", "REPEAT")
    pcall(rock.SetHorizTile, rock, true)
    pcall(rock.SetVertTile, rock, true)
    rock:SetAllPoints(solid)
    local wash = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
    wash:SetAllPoints(rock)
    wash:SetColorTexture(0, 0, 0, 0.28)

    local border = CreateFrame("Frame", nil, frame)
    border:SetAllPoints()
    border:SetFrameLevel(frame:GetFrameLevel() + 6)
    local metal = NineSliceUtil and NineSliceUtil.ApplyLayoutByName
        and pcall(NineSliceUtil.ApplyLayoutByName, border, "PortraitFrameTemplate")
    if metal and border.Center then border.Center:Hide() end
    if not metal then
        frame:SetBackdrop({
            bgFile = [[Interface\FrameGeneral\UI-Background-Rock]],
            edgeFile = [[Interface\DialogFrame\UI-DialogBox-Border]],
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
        frame:SetBackdropColor(0.35, 0.32, 0.28, 1)
    end

    local portrait = border:CreateTexture(nil, "BORDER")
    portrait:SetSize(58, 58)
    portrait:SetPoint("TOPLEFT", frame, "TOPLEFT", -3, 7)
    portrait:SetTexture([[Interface\AddOns\ForeverFlight\Assets\icon]])
    pcall(function()
        if not border.CreateMaskTexture then return end
        local mask = border:CreateMaskTexture()
        mask:SetTexture([[Interface\CharacterFrame\TempPortraitAlphaMask]], "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(portrait)
        portrait:AddMaskTexture(mask)
    end)

    local title = border:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", frame, "TOP", 0, -6)
    title:SetText("ForeverFlight")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 2, 2)
    close:SetFrameLevel(border:GetFrameLevel() + 2)

    local inset = makeInset(frame)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", PADDING, -INSET_TOP)
    inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PADDING, PADDING)
    frame.inset = inset

    for index = 1, #TABS do makeTab(index, inset) end
    local tabLevel = border:GetFrameLevel() + 2
    for index = 1, #TABS do
        tabButtons[index].baseLevel = tabLevel
        tabButtons[index]:SetFrameLevel(tabLevel)
    end
    buildPlanner()
    buildLog()
    buildRoutes()
    buildSettings()
end

function FF.RefreshWindow()
    if not frame or not frame:IsShown() then return end
    refreshPlanner()
    refreshLog()
    refreshRoutes()
    refreshSettings()
end

function FF.TogglePlanner()
    if not frame then build() end
    if frame:IsShown() then
        frame:Hide()
        return
    end

    frame:Show()
    selected.from = FF.currentMaster or selected.from
    local ok, err = pcall(function()
        refreshLog()
        refreshRoutes()
        refreshSettings()
        activateTab(lastTab)
        refreshPlanner()
    end)
    if not ok then
        FF.msg("ForeverFlight window error: " .. tostring(err))
    end
end

FF.Register({
    onLanding = function()
        FF.RefreshWindow()
    end,
    onTaxiMapOpened = function()
        if frame and frame:IsShown() then
            selected.from = FF.currentMaster or selected.from
            FF.RefreshWindow()
        end
    end,
})
