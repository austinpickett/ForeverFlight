--=========================================================================
-- ForeverFlight (core)
-- One flight addon for World of Warcraft: Forever (_forever_ client):
--   * Flight timer  - learns each route the first time you fly it, then
--     shows a live countdown and your arrival time.
--   * Flight stats  - bingo-style records, milestones and landing quips.
--   * Network mapper - remembers every flight master and connection you've
--     seen and plans multi-hop trips over the network you've discovered.
--
-- Takeoff/landing detection is by POLLING: PLAYER_CONTROL_LOST/GAINED do
-- not fire for taxi flights on this client. Watch after the taxi-map click
-- until UnitOnTaxi turns true (takeoff, give up after 20s), then until it
-- turns false (landing).
--
-- Slash: /ffly (legacy alias /fft)
--=========================================================================

local ADDON = ...
local FF = _G.ForeverFlight_NS or {}
_G.ForeverFlight_NS = FF

-- --------------------------------------------------------------- helpers --

function FF.msg(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverFlight:|r " .. text)
end

function FF.fmt(sec)
    if sec < 0 then sec = 0 end
    sec = math.floor(sec + 0.5)
    return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

function FF.routeKey(a, b)
    return a .. " => " .. b
end

-- --------------------------------------------------------- shared state --

FF.state = {
    origin = nil, dest = nil,
    flying = false, t0 = nil, known = nil,
    testMode = false, catchUp = false, watchStart = nil,
}

FF.features = {}   -- name -> { onLogin, onTakeoff, onLanding, onTaxiMapOpened }
FF.commands = {}   -- slash subcommand -> fn(arg)
FF.DB = nil        -- SavedVariables table, set during PLAYER_LOGIN

function FF.Register(name, feature)
    FF.features[name] = feature
end

function FF.Dispatch(event, ...)
    for _, feature in pairs(FF.features) do
        local fn = feature[event]
        if fn then
            fn(...)
        end
    end
end

-- ------------------------------------------------------------ database ----

local function InitDB()
    ForeverFlightDB = ForeverFlightDB or {}
    local db = ForeverFlightDB
    db.settings = db.settings or {}
    db.routes   = db.routes   or {}
    db.edges    = db.edges    or {}
    db.stats    = db.stats    or {}
    db.stats.dests   = db.stats.dests   or {}
    db.stats.origins = db.stats.origins or {}

    -- one-time import from the old Forever Flight Timer addon
    if not db.migrated and type(ForeverFlightTimerDB) == "table" then
        local old = ForeverFlightTimerDB
        if not next(db.routes) and old.routes then
            db.routes = old.routes
        end
        for _, key in ipairs({ "locked", "sound", "x", "y", "scale" }) do
            if db.settings[key] == nil and old[key] ~= nil then
                db.settings[key] = old[key]
            end
        end
        db.migrated = true
        FF.msg("Imported your settings from the old Forever Flight Timer.")
    end
    db.migrated = db.migrated or false

    if db.settings.locked == nil then db.settings.locked = false end
    if db.settings.sound  == nil then db.settings.sound  = true  end
    FF.DB = db
end

-- -------------------------------------------------------- flight watch ---

local watcher = CreateFrame("Frame")
watcher:Hide()
watcher.wait = 0
watcher:SetScript("OnUpdate", function(self, elapsed)
    self.wait = self.wait + (elapsed or 0)
    if self.wait < 0.25 then return end
    self.wait = 0
    local s = FF.state
    if not s.dest then
        self:Hide()
        return
    end
    if s.flying then
        if not UnitOnTaxi("player") then
            self:Hide()
            local elapsed = GetTime() - s.t0
            local learned = false
            if s.origin and s.dest and not s.testMode and not s.catchUp and elapsed > 3 then
                FF.DB.routes[FF.routeKey(s.origin, s.dest)] = math.floor(elapsed + 0.5)
                learned = true
            end
            if FF.DB.settings.sound then
                pcall(PlaySound, "igPVPUpdate")
            end
            local origin, dest = s.origin, s.dest
            local suppress = s.testMode or s.catchUp
            s.flying, s.origin, s.dest, s.known = false, nil, nil, nil
            s.testMode, s.catchUp, s.watchStart = false, false, nil
            FF.Dispatch("onLanding", origin, dest, elapsed, learned, suppress)
        end
    elseif UnitOnTaxi("player") then
        s.flying = true
        s.t0 = GetTime()
        s.known = FF.DB.routes[FF.routeKey(s.origin, s.dest)]
        FF.Dispatch("onTakeoff", s.origin, s.dest, s.known)
        if s.known then
            FF.msg("Flying to " .. s.dest .. " - about " .. FF.fmt(s.known) .. ".")
        elseif not s.catchUp then
            FF.msg("Flying to " .. s.dest .. " - first flight on this route, timing it.")
        end
    elseif GetTime() - (s.watchStart or 0) > 20 then
        -- clicked a node but never took off (no funds, map closed, etc.)
        self:Hide()
        s.origin, s.dest, s.watchStart = nil, nil, nil
    end
end)

-- Hook the taxi map so clicking a node records the destination. Multi-hop
-- routes key on the final destination; the timer covers the whole trip.
hooksecurefunc("TakeTaxiNode", function(index)
    if TaxiNodeName then
        local name = TaxiNodeName(index)
        if name then
            local s = FF.state
            s.dest = name
            s.origin = s.origin or GetRealZoneText()
            s.watchStart = GetTime()
            watcher:Show()
        end
    end
end)

-- -------------------------------------------------------------- events ---

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("TAXIMAP_OPENED")

eventFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        InitDB()
        FF.Dispatch("onLogin")
        FF.msg("loaded. Type |cffffd100/ffly|r for options.")

        -- logged in / reloaded while already flying: the destination is lost
        -- with the old session and no API exposes it, so count up only
        if type(UnitOnTaxi) == "function" and UnitOnTaxi("player") then
            local s = FF.state
            s.catchUp = true
            s.dest = "In flight"
            s.flying = true
            s.t0 = GetTime()
            watcher:Show()
            FF.Dispatch("onTakeoff", nil, nil, nil)
            FF.msg("Picked up a flight already in progress - counting up (destination unknown after reload).")
        end

    elseif event == "TAXIMAP_OPENED" then
        -- Which flight master are we standing at? Node names are things like
        -- "Kharanos"; try the minimap zone text, then the real zone text.
        -- The value only needs to be CONSISTENT, since routes key on it.
        local best = GetRealZoneText()
        local mm = GetMinimapZoneText()
        local n = NumTaxiNodes and NumTaxiNodes() or 0
        for i = 1, n do
            local name = TaxiNodeName(i)
            if name and mm and name == mm then
                best = name
                break
            end
        end
        FF.state.origin = best
        FF.Dispatch("onTaxiMapOpened", best, n)
    end
end)

-- ------------------------------------------------------------- slash -----

SLASH_FOREVERFLIGHT1 = "/ffly"
SLASH_FOREVERFLIGHT2 = "/fft"
SLASH_FOREVERFLIGHT3 = "/foreverflight"

SlashCmdList["FOREVERFLIGHT"] = function(input)
    if not FF.DB then return end
    local cmd, arg = input:match("^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd)
    local fn = FF.commands[cmd]
    if fn then
        fn(arg)
    else
        FF.msg("ForeverFlight - flight timer, stats and network planner.")
        FF.msg("|cffffd100/ffly test <sec>|r, |cffffd100/ffly status|r - timer tools")
        FF.msg("|cffffd100/ffly stats|r - flight records and milestones")
        FF.msg("|cffffd100/ffly routes|r, |cffffd100/ffly masters|r, |cffffd100/ffly plan A B|r, |cffffd100/ffly export|r")
        FF.msg("|cffffd100/ffly unlock|r, |cffffd100/ffly lock|r, |cffffd100/ffly scale <n>|r, |cffffd100/ffly reset|r, |cffffd100/ffly sound|r")
        FF.msg("|cffffd100/ffly clear|r - forget learned routes, network and stats")
    end
end

FF.commands["clear"] = function()
    local db = FF.DB
    db.routes, db.edges = {}, {}
    db.stats = { dests = {}, origins = {} }
    FF.msg("Cleared learned routes, network and stats.")
end
