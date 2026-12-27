--=========================================================================
-- ForeverFlight - Flight timer feature
-- Countdown for learned routes, elapsed timer for new ones.
--=========================================================================

local FF = _G.ForeverFlight_NS

-- Fonts: stock font objects ONLY (custom font objects crash CreateFontString
-- on this engine); the size upgrade is pcall-guarded and no-ops if the font
-- path does not resolve.
local function applyBigFont(fontString, size, flags)
    if fontString and fontString.SetFont then
        pcall(fontString.SetFont, fontString, "Fonts\\FRIZQT__.TTF", size, flags)
    end
end

local frame = CreateFrame("Frame", "ForeverFlightFrame", UIParent, "BackdropTemplate")
frame:SetWidth(280)
frame:SetHeight(68)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
frame:SetBackdropColor(0.05, 0.05, 0.1, 0.8)
frame:SetBackdropBorderColor(0.65, 0.55, 0.25)

frame.timeText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
frame.timeText:SetJustifyH("CENTER")
frame.timeText:SetPoint("TOP", frame, "TOP", 0, -10)
frame.timeText:SetTextColor(1, 0.82, 0)
applyBigFont(frame.timeText, 22, "OUTLINE")

frame.destText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
frame.destText:SetJustifyH("CENTER")
frame.destText:SetPoint("TOP", frame.timeText, "BOTTOM", 0, -5)
frame.destText:SetTextColor(0.92, 0.92, 0.92)
applyBigFont(frame.destText, 12, "")

frame:EnableMouse(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", function(f)
    local s = FF.DB and FF.DB.settings
    if s and not s.locked then
        f:StartMoving()
    end
end)
frame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    local s = FF.DB and FF.DB.settings
    if s then
        local scale = f:GetEffectiveScale()
        s.x = f:GetLeft() * scale
        s.y = f:GetTop() * scale
    end
end)
frame:Hide()

local function RestorePosition()
    local s = FF.DB.settings
    frame:ClearAllPoints()
    if s.x and s.y then
        local scale = frame:GetEffectiveScale()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x / scale, s.y / scale)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    if s.scale then
        frame:SetScale(s.scale)
    end
end

local function FitFrame()
    -- grow/shrink the frame to fit the current text (min 240, max 520 px)
    local tw = frame.timeText:GetStringWidth() or 0
    local dw = frame.destText:GetStringWidth() or 0
    local w = math.max(240, math.min(520, math.max(tw, dw) + 40))
    frame:SetWidth(w)
end

local function UpdateDisplay()
    local s = FF.state
    local elapsed = GetTime() - s.t0
    if s.known then
        local remain = s.known - elapsed
        if remain <= 0 then
            if s.testMode then
                s.flying = false
                s.testMode = false
                frame:Hide()
                FF.msg("Test flight finished.")
                return
            end
            frame.timeText:SetText("0:00")
            frame.destText:SetText(s.dest .. " - landing soon")
            FitFrame()
            return
        end
        frame.timeText:SetText(FF.fmt(remain))
        frame.destText:SetText(s.dest .. " - arrive " .. date("%H:%M", time() + remain))
    else
        frame.timeText:SetText(FF.fmt(elapsed))
        if s.catchUp then
            frame.destText:SetText("in flight - destination unknown after reload")
        else
            frame.destText:SetText(s.dest .. " - new route, timing...")
        end
    end
    FitFrame()
end

frame:SetScript("OnUpdate", function()
    if FF.state.flying then
        UpdateDisplay()
    end
end)

FF.Register("Timer", {
    onLogin = function()
        RestorePosition()
        if FF.state.flying then
            frame:Show()
            UpdateDisplay()
        end
    end,
    onTakeoff = function()
        frame:Show()
        UpdateDisplay()
    end,
    onLanding = function()
        frame:Hide()
    end,
})

-- ---------------------------------------------------------- commands ----

FF.commands["test"] = function(arg)
    local s = FF.state
    if s.flying then
        FF.msg("Already flying.")
        return
    end
    s.dest = "Test Destination"
    s.origin = "Test"
    s.testMode = true
    s.flying = true
    s.t0 = GetTime()
    s.known = tonumber(arg) or 60
    frame:Show()
    UpdateDisplay()
    FF.msg("Previewing the timer - drag it while unlocked if you like.")
end

FF.commands["status"] = function()
    local s = FF.state
    local routes = 0
    for _ in pairs(FF.DB.routes) do routes = routes + 1 end
    local onTaxi = (type(UnitOnTaxi) == "function") and tostring(UnitOnTaxi("player")) or "n/a"
    FF.msg("flying=" .. tostring(s.flying) .. " | onTaxi=" .. onTaxi)
    FF.msg("dest=" .. tostring(s.dest) .. " | origin=" .. tostring(s.origin) .. " | known=" .. tostring(s.known))
    FF.msg("routes learned=" .. routes)
end

FF.commands["unlock"] = function()
    FF.DB.settings.locked = false
    FF.msg("Timer unlocked - drag it anywhere.")
end

FF.commands["lock"] = function()
    FF.DB.settings.locked = true
    FF.msg("Timer locked in place.")
end

FF.commands["scale"] = function(arg)
    local n = tonumber(arg)
    if n and n >= 0.5 and n <= 3 then
        FF.DB.settings.scale = n
        frame:SetScale(n)
        FF.msg("Scale set to " .. n .. ".")
    else
        FF.msg("Usage: /ffly scale 1.2 (between 0.5 and 3)")
    end
end

FF.commands["reset"] = function()
    local s = FF.DB.settings
    s.x, s.y, s.scale = nil, nil, nil
    RestorePosition()
    FF.msg("Timer moved back to its default spot.")
end

FF.commands["sound"] = function()
    local s = FF.DB.settings
    s.sound = not s.sound
    FF.msg("Landing ding " .. (s.sound and "enabled." or "disabled."))
end
