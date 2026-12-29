-- ForeverFlight window: route planner, flight log and known routes.

local ADDON, FF = ...

local WIDTH = 380
local PADDING = 16
local TAB_HEIGHT = 24
local CONTENT_HEIGHT = 300
local TABS_Y = 40

local frame
local tabButtons, contentFrames = {}, {}
local tabs = {"Planner", "Flight log", "Routes"}
local selected = {} -- from, to
local lastTab = 1

local refresh -- forward declaration (pickers call it)
local function activateTab(index)
    lastTab = index
    frame.currentTab = index
    for i = 1, #tabs do
        contentFrames[i]:SetShown(i == index)
        tabButtons[i]:SetTextColor(i == index and 1 or 0.75)
    end
end

local function makeTab(index)
    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(WIDTH / 3, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", PADDING + (index - 1) * (WIDTH / 3), -TABS_Y)
    button:SetText(tabs[index])
    button:SetScript("OnClick", function() activateTab(index) end)
    tabButtons[index] = button
    _G["ForeverFlightTab" .. index] = button

    local content = CreateFrame("Frame", "ForeverFlightTab" .. index .. "Content", frame)
    content:SetSize(WIDTH - PADDING * 2, CONTENT_HEIGHT)
    content:SetPoint("TOPLEFT", PADDING, -TABS_Y - TAB_HEIGHT - 6)
    contentFrames[index] = content
end

local function makePicker(field, y, label)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("TOPLEFT", PADDING, y)
    text:SetText(label)

    local button = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    button:SetSize(WIDTH - PADDING * 2 - 60, 22)
    button:SetPoint("TOPLEFT", PADDING, y - 22)
    button:SetScript("OnClick", function()
        MenuUtil.CreateContextMenu(button, function(_, root)
            root:SetScrollMode(300)
            for _, name in ipairs(FF.KnownMasters()) do
                root:CreateRadio(name,
                    function() return selected[field] == name end,
                    function()
                        selected[field] = name
                        refresh()
                    end)
            end
        end)
    end)
    return button
end

local function fillPlanner()
    local content = contentFrames[1]
    local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 0, -14)
    title:SetText("Plan a route")

    frame.from = makePicker("from", -50, "From")
    frame.to = makePicker("to", -110, "To")

    frame.estimate = content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.estimate:SetPoint("TOPLEFT", 0, -258)
    frame.estimate:SetWidth(WIDTH - PADDING * 2)
    frame.estimate:SetWordWrap(true)
    frame.estimate:SetJustifyH("LEFT")

    frame.route = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.route:SetPoint("TOPLEFT", 0, -190)
    frame.route:SetWidth(WIDTH - PADDING * 2)
    frame.route:SetWordWrap(true)
    frame.route:SetJustifyH("LEFT")
end

local function buildLog()
    local content = contentFrames[2]
    local text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 0, -14)
    text:SetWidth(WIDTH - PADDING * 2)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    frame.log = text
end

local function buildRoutes()
    local content = contentFrames[3]
    local scroll = CreateFrame("ScrollFrame", nil, content, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -14)
    scroll:SetSize(WIDTH - PADDING * 2, CONTENT_HEIGHT - 20)

    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(WIDTH - PADDING * 2, 1)
    scroll:SetScrollChild(child)

    local text = child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", 0, -14)
    text:SetWidth(WIDTH - PADDING * 2)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    frame.list = text
end

local function fillLog()
    local st = FF.DB.stats
    local lines = {
        "Flights: " .. st.flights .. "   |   time in the air: " .. FF.fmt(st.airborne),
    }
    if st.longestRoute then
        lines[#lines + 1] = "Longest flight: " .. st.longestRoute .. " (" .. FF.fmt(st.longestTime) .. ")"
    end
    local function biggest(counts, label)
        local best, bestCount = nil, 0
        for name, count in pairs(counts) do
            if count > bestCount then best, bestCount = name, count end
        end
        if best then lines[#lines + 1] = label .. ": " .. best .. " (" .. bestCount .. ")" end
    end
    biggest(st.dests, "Most visited")
    biggest(st.origins, "Favorite launch point")
    frame.log:SetText(table.concat(lines, "\n"))
end

local function fillRoutes()
    if FF.count(FF.DB.routes) == 0 then
        frame.list:SetText("No timed routes yet. Fly a trip and it shows up here.")
        return
    end
    local sorted = {}
    for key, seconds in pairs(FF.DB.routes) do
        sorted[#sorted + 1] = key .. ": " .. FF.fmt(seconds)
    end
    table.sort(sorted)

    local masters = {}
    for name, targets in pairs(FF.DB.edges) do
        masters[#masters + 1] = name .. " (" .. FF.count(targets) .. " direct)"
    end
    table.sort(masters)

    frame.list:SetText(table.concat(sorted, "\n\n") ..
        "\n\nFlight masters and direct connections:\n" .. table.concat(masters, "\n"))
end

refresh = function()
    if not frame then return end
    frame.from:SetText("From: " .. (selected.from or "choose a master"))
    frame.to:SetText("To: " .. (selected.to or "choose a master"))
    frame.estimate:SetText("")
    frame.route:SetText("")
    if selected.from and selected.to then
        local route, estimate = FF.DescribeRoute(selected.from, selected.to)
        frame.route:SetText(route)
        frame.estimate:SetText(estimate or "")
    end
end

local function build()
    frame = CreateFrame("Frame", "ForeverFlightPlanner", UIParent, "BackdropTemplate")
    frame:SetSize(WIDTH, 470)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = [[Interface\DialogFrame\UI-DialogBox-Background]],
        edgeFile = [[Interface\DialogFrame\UI-DialogBox-Border]],
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "ForeverFlightPlanner") -- Escape closes it

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("ForeverFlight")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)

    for index = 1, #tabs do makeTab(index) end
    fillPlanner()
    buildLog()
    buildRoutes()
end

function FF.TogglePlanner()
    if not frame then build() end
    if frame:IsShown() then
        frame:Hide()
        return
    end

    -- Show first, fill second: a failure while filling must never leave the
    -- window invisible (LibDBIcon may wrap OnClick, which would hide errors).
    frame:Show()
    selected.from = FF.currentMaster or selected.from
    local ok, err = pcall(function()
        fillLog()
        fillRoutes()
        activateTab(lastTab)
        refresh()
    end)
    if not ok then
        FF.msg("Planner opened but its contents failed: " .. tostring(err))
    end
end

-- Tabs fill on first open, when the window exists.
