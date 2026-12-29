--=========================================================================
-- ForeverFlight (minimap button + UI)
-- Left-click: route planner panel (type two master names, get the route).
-- Right-click: menu with every command, checkmarks on toggles.
-- Drag: move the button around the minimap; position is saved.
--
-- No interface textures are used (this client ships slug atlases, not the
-- classic texture set) - the button is drawn entirely from our own asset.
--=========================================================================

local ADDON = ...
local FF = _G.ForeverFlight_NS

local ICON      = "Interface\\AddOns\\ForeverFlight\\Assets\\icon"
local BUTTON_SZ = 33
local ICON_SZ   = 21
local RADIUS    = 78      -- distance from minimap center to button center

-- ------------------------------------------------------------- helpers ---

local function saveAngle(deg)
    FF.DB.settings.mmAngle = deg
end

local function applyAngle(btn, deg)
    local rad = math.rad(deg)
    local x = math.cos(rad) * RADIUS
    local y = math.sin(rad) * RADIUS
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- -------------------------------------------------------- plan panel -----

local planFrame

local function PlanRoute()
    local from = planFrame.from:GetText()
    local to   = planFrame.to:GetText()
    if from ~= "" and to ~= "" then
        FF.commands["plan"](from .. " " .. to)
    end
end

local function makeEditBox(parent, title, y)
    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y)
    label:SetText(title)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(190, 20)
    eb:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, y - 22)
    eb:SetAutoFocus(false)
    eb:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        PlanRoute()
    end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return eb
end

local function togglePlanPanel()
    if planFrame:IsShown() then
        planFrame:Hide()
        return
    end
    -- pre-fill "from" with the last master we stood at, if known
    if FF.state and FF.state.origin and FF.state.origin ~= "In flight" then
        planFrame.from:SetText(FF.state.origin)
    end
    planFrame:ClearAllPoints()
    planFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
    planFrame:Show()
    planFrame.to:SetFocus()
end

local function buildPlanPanel()
    local f = CreateFrame("Frame", "ForeverFlightPlanPanel", UIParent, "BackdropTemplate")
    f:SetSize(230, 150)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetFrameStrata("DIALOG")
    f:Hide()
    tinsert(UISpecialFrames, "ForeverFlightPlanPanel")  -- Escape closes

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", f, "TOP", 0, -16)
    title:SetText("Plan a route")

    f.from = makeEditBox(f, "From:", -40)
    f.to   = makeEditBox(f, "To:", -86)

    local go = CreateFrame("Button", nil, f, "GameMenuButtonTemplate")
    go:SetSize(100, 22)
    go:SetPoint("BOTTOM", f, "BOTTOM", 0, 14)
    go:SetText("Plan route")
    go:SetScript("OnClick", PlanRoute)

    planFrame = f
end

-- ------------------------------------------------------------- menu ------

local menuFrame
local menuList = {
    { text = "ForeverFlight", isTitle = true, notCheckable = true },
    { text = "Plan a route...",   notCheckable = true, func = function() togglePlanPanel() end },
    { text = "Flight stats",      notCheckable = true, func = function() FF.commands["stats"]() end },
    { text = "Known routes",      notCheckable = true, func = function() FF.commands["routes"]() end },
    { text = "Flight masters",    notCheckable = true, func = function() FF.commands["masters"]() end },
    { text = "Export route data", notCheckable = true, func = function() FF.commands["export"]() end },
    { text = "", separator = true, notCheckable = true },
    { text = "Test timer (30s)",  notCheckable = true, func = function() FF.commands["test"]("30") end },
    { text = "", separator = true, notCheckable = true },
    { text = "Landing sound",  keepChecked = true, isNotRadio = true,
      checked = function() return FF.DB.settings.sound end,
      func = function() FF.commands["sound"]() end },
    { text = "Lock timer",     keepChecked = true, isNotRadio = true,
      checked = function() return FF.DB.settings.locked end,
      func = function()
          if FF.DB.settings.locked then FF.commands["unlock"]() else FF.commands["lock"]() end
      end },
    { text = "Bigger timer",    notCheckable = true,
      func = function() FF.commands["scale"](tostring(math.min((FF.DB.settings.scale or 1) + 0.1, 3))) end },
    { text = "Smaller timer",   notCheckable = true,
      func = function() FF.commands["scale"](tostring(math.max((FF.DB.settings.scale or 1) - 0.1, 0.5))) end },
    { text = "Reset timer position", notCheckable = true, func = function() FF.commands["reset"]() end },
    { text = "", separator = true, notCheckable = true },
    { text = "Clear all data",  notCheckable = true, func = function() FF.commands["clear"]() end },
}

-- ------------------------------------------------------------- button ----

local btn = CreateFrame("Button", "ForeverFlightMinimapButton", Minimap)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:SetSize(BUTTON_SZ, BUTTON_SZ)
btn:EnableMouse(true)
btn:RegisterForClicks("AnyUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture(ICON, "ADD")

btn.icon = btn:CreateTexture(nil, "BACKGROUND")
btn.icon:SetTexture(ICON)
btn.icon:SetSize(ICON_SZ, ICON_SZ)
btn.icon:SetPoint("TOPLEFT", btn, "TOPLEFT", (BUTTON_SZ - ICON_SZ) / 2, -(BUTTON_SZ - ICON_SZ) / 2)

btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
    GameTooltip:SetText("ForeverFlight")
    GameTooltip:AddLine("Left-click: plan a route", 1, 1, 1)
    GameTooltip:AddLine("Right-click: menu", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

btn:SetScript("OnClick", function(self, button)
    if button == "RightButton" then
        if not menuFrame then
            menuFrame = CreateFrame("Frame", "ForeverFlightMenuFrame", UIParent, "UIDropDownMenuTemplate")
        end
        EasyMenu(menuList, menuFrame, "cursor", 0, 0, "MENU")
    else
        togglePlanPanel()
    end
end)

-- drag around the minimap (standard follower pattern)
btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function(self2)
        local cx, cy = Minimap:GetCenter()
        local px, py = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        px, py = px / scale, py / scale
        local deg = math.deg(math.atan2(py - cy, px - cx)) - 90
        applyAngle(self2, deg)
        saveAngle(deg)
    end)
end)
btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
end)

-- -------------------------------------------------------------- init -----

btn:RegisterEvent("PLAYER_LOGIN")
btn:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    buildPlanPanel()
    applyAngle(self, FF.DB.settings.mmAngle or 195)
end)
