-- The on-screen timer: counts down on learned routes, up on new ones.

local ADDON, FF = ...

local MIN_WIDTH, MAX_WIDTH = 240, 520
local MIN_SCALE, MAX_SCALE = 0.5, 3

local preview -- { startedAt, known, dest } while previewing the timer

local frame = CreateFrame("Frame", "ForeverFlightFrame", UIParent, "BackdropTemplate")
frame:SetSize(280, 68)
frame:SetFrameStrata("MEDIUM")
frame:SetClampedToScreen(true)
frame:SetBackdrop({
    bgFile = [[Interface\Tooltips\UI-Tooltip-Background]],
    edgeFile = [[Interface\Tooltips\UI-Tooltip-Border]],
    tile = true, tileSize = 16, edgeSize = 16,
    insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
frame:SetBackdropColor(0.05, 0.05, 0.1, 0.8)
frame:SetBackdropBorderColor(0.65, 0.55, 0.25)
frame:EnableMouse(true)
frame:SetMovable(true)
frame:RegisterForDrag("LeftButton")
frame:Hide()

-- Custom font objects crash CreateFontString on this client, so start from a
-- stock one and resize it.
local function makeText(template, size, flags)
    local text = frame:CreateFontString(nil, "OVERLAY", template)
    pcall(text.SetFont, text, [[Fonts\FRIZQT__.TTF]], size, flags)
    return text
end

local timeText = makeText("GameFontNormalLarge", 22, "OUTLINE")
timeText:SetPoint("TOP", 0, -10)
timeText:SetTextColor(1, 0.82, 0)

local destText = makeText("GameFontNormal", 12, "")
destText:SetPoint("TOP", timeText, "BOTTOM", 0, -5)
destText:SetTextColor(0.92, 0.92, 0.92)

-- Position is saved in screen pixels so it survives scale changes.
local function applyLayout()
    local s = FF.DB.settings
    frame:SetScale(s.scale or 1)
    frame:ClearAllPoints()
    if s.x and s.y then
        local scale = frame:GetEffectiveScale()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", s.x / scale, s.y / scale)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
end

frame:SetScript("OnDragStart", function(self)
    if not FF.DB.settings.locked then self:StartMoving() end
end)
frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local scale = self:GetEffectiveScale()
    FF.DB.settings.x = self:GetLeft() * scale
    FF.DB.settings.y = self:GetTop() * scale
end)

local function setText(time, detail)
    timeText:SetText(time)
    destText:SetText(detail)
    local width = math.max(timeText:GetStringWidth(), destText:GetStringWidth()) + 40
    frame:SetWidth(math.max(MIN_WIDTH, math.min(MAX_WIDTH, width)))
end

local function refresh()
    local flight = FF.flight and FF.flight.startedAt and FF.flight or preview
    if not flight then
        frame:Hide()
        return
    end
    local elapsed = GetTime() - flight.startedAt
    if not flight.dest then
        setText(FF.fmt(elapsed), "in flight - destination unknown after reload")
    elseif flight.endedEarly then
        setText(FF.fmt(elapsed), "landing early")
    elseif not flight.known then
        setText(FF.fmt(elapsed), flight.dest .. " - new route, timing...")
    elseif elapsed < flight.known then
        local remaining = flight.known - elapsed
        setText(FF.fmt(remaining), flight.dest .. " - arrive " .. date("%H:%M", time() + remaining))
    elseif flight == preview then
        preview = nil
        frame:Hide()
    else
        setText("0:00", flight.dest .. " - landing soon")
    end
end

frame:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) + elapsed
    if self.wait < 0.1 then return end
    self.wait = 0
    refresh()
end)

local function show()
    frame:Show()
    refresh()
end

FF.Register({
    onLogin = function()
        applyLayout()
        -- a flight already in progress may have started before this ran
        if FF.flight then show() end
    end,
    onTakeoff = function()
        preview = nil
        show()
    end,
    onLanding = refresh,
})

-- ------------------------------------------------------------------ commands

FF.commands["test"] = function(arg)
    if FF.flight then
        FF.msg("You're already flying.")
        return
    end
    preview = { startedAt = GetTime(), known = tonumber(arg) or 30, dest = "Test flight" }
    show()
end

function FF.SetLocked(locked)
    FF.DB.settings.locked = locked
    FF.msg(locked and "Timer locked in place." or "Timer unlocked - drag it anywhere.")
end

FF.commands["lock"] = function() FF.SetLocked(true) end
FF.commands["unlock"] = function() FF.SetLocked(false) end

function FF.SetScale(scale)
    FF.DB.settings.scale = math.max(MIN_SCALE, math.min(MAX_SCALE, scale))
    applyLayout()
end

FF.commands["scale"] = function(arg)
    local scale = tonumber(arg)
    if scale then
        FF.SetScale(scale)
    else
        FF.msg("Usage: /ffly scale 1.2 (between " .. MIN_SCALE .. " and " .. MAX_SCALE .. ")")
    end
end

FF.commands["reset"] = function()
    local s = FF.DB.settings
    s.x, s.y, s.scale = nil, nil, nil
    applyLayout()
    FF.msg("Timer moved back to its default spot and size.")
end

FF.commands["sound"] = function()
    local s = FF.DB.settings
    s.sound = not s.sound
    FF.msg("Landing sound " .. (s.sound and "on." or "off."))
end
