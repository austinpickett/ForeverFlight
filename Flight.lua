-- Flight tracking: which flight master we are at, takeoff, landing, timing.
--
-- PLAYER_CONTROL_LOST/GAINED never fire for taxis on this client, so takeoff
-- and landing are found by polling UnitOnTaxi after a taxi node is clicked.

local ADDON, FF = ...

local POLL_SECONDS = 0.25
local TAKEOFF_TIMEOUT = 20
local MIN_FLIGHT_SECONDS = 3

-- FF.flight is nil, or:
--   origin, dest  node names (both nil if we logged in mid-air)
--   clickedAt     when the node was clicked
--   startedAt     takeoff time, nil until airborne
--   known         learned duration in seconds, if any
--   untimed       true when the measured time must not be saved
FF.flight = nil
FF.currentMaster = nil -- node name of the last taxi map opened

-- Node the open taxi map belongs to.
function FF.TaxiMapOrigin()
    for i = 1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "CURRENT" then return TaxiNodeName(i) end
    end
end

local function takeOff(flight)
    flight.startedAt = GetTime()
    if flight.origin then
        flight.known = FF.DB.routes[FF.routeKey(flight.origin, flight.dest)]
    end
    FF.Dispatch("onTakeoff", flight)
end

local function land(flight)
    local elapsed = GetTime() - flight.startedAt
    FF.flight = nil
    if flight.origin and not flight.untimed and elapsed > MIN_FLIGHT_SECONDS then
        FF.DB.routes[FF.routeKey(flight.origin, flight.dest)] = math.floor(elapsed + 0.5)
    end
    if FF.DB.settings.sound then PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE) end
    FF.Dispatch("onLanding", flight, elapsed)
end

local watcher = CreateFrame("Frame")
watcher:Hide()
watcher:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) + elapsed
    if self.wait < POLL_SECONDS then return end
    self.wait = 0

    local flight, onTaxi = FF.flight, UnitOnTaxi("player")
    if flight and flight.startedAt then
        if not onTaxi then land(flight) end
    elseif flight and onTaxi then
        takeOff(flight)
    elseif flight and GetTime() - flight.clickedAt > TAKEOFF_TIMEOUT then
        FF.flight = nil -- never took off: not enough gold, walked away...
    end
    if not FF.flight then self:Hide() end
end)

hooksecurefunc("TakeTaxiNode", function(index)
    local dest = TaxiNodeName(index)
    if not FF.DB or not dest or (FF.flight and FF.flight.startedAt) then return end
    FF.flight = { origin = FF.currentMaster, dest = dest, clickedAt = GetTime() }
    watcher:Show()
end)

-- Getting off early would teach us a time that is too short.
if TaxiRequestEarlyLanding then
    hooksecurefunc("TaxiRequestEarlyLanding", function()
        if FF.flight then
            FF.flight.untimed = true
            FF.flight.endedEarly = true
        end
    end)
end

FF.Register({
    onLogin = function()
        if UnitOnTaxi("player") then
            -- reloaded mid-air: the destination went with the old session
            FF.flight = { clickedAt = GetTime(), untimed = true }
            takeOff(FF.flight)
            watcher:Show()
        end
    end,
    onTaxiMapOpened = function()
        FF.currentMaster = FF.TaxiMapOrigin()
    end,
})

FF.commands["status"] = function()
    local flight = FF.flight or {}
    FF.msg("on taxi: " .. tostring(UnitOnTaxi("player")) .. " | airborne: " .. tostring(flight.startedAt ~= nil))
    FF.msg("from: " .. tostring(flight.origin) .. " | to: " .. tostring(flight.dest) .. " | known: " .. tostring(flight.known))
    FF.msg("last flight master: " .. tostring(FF.currentMaster) .. " | routes learned: " .. FF.count(FF.DB.routes))
end
