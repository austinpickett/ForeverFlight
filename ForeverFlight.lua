-- ForeverFlight core: shared helpers, saved data, events and slash commands.
-- Features live in their own files and share the private addon table `FF`.

local ADDON, FF = ...

FF.commands = {} -- slash subcommand -> fn(arg)

local SCHEMA = 2
local listeners = {}

-- Features register handlers for: onLogin, onTaxiMapOpened, onTakeoff, onLanding.
function FF.Register(feature)
    listeners[#listeners + 1] = feature
end

function FF.Dispatch(event, ...)
    for _, feature in ipairs(listeners) do
        if feature[event] then feature[event](...) end
    end
end

function FF.msg(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99ForeverFlight:|r " .. text)
end

function FF.fmt(seconds)
    seconds = math.max(0, math.floor(seconds + 0.5))
    if seconds >= 3600 then
        return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
    end
    return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

function FF.fmtClock(timestamp)
    if FF.DB and FF.DB.settings and FF.DB.settings.clock12 then
        local h = tonumber(date("%H", timestamp)) or 0
        local m = date("%M", timestamp)
        local suffix = h >= 12 and "PM" or "AM"
        h = h % 12
        if h == 0 then h = 12 end
        return string.format("%d:%s %s", h, m, suffix)
    end
    return date("%H:%M", timestamp)
end

function FF.SetClock12(enabled)
    FF.DB.settings.clock12 = enabled and true or false
    FF.msg("Arrival clock set to " .. (FF.DB.settings.clock12 and "12-hour (AM/PM)." or "24-hour."))
    if FF.RefreshWindow then FF.RefreshWindow() end
end

FF.commands["clock"] = function()
    FF.SetClock12(not FF.DB.settings.clock12)
end

function FF.routeKey(from, to)
    return from .. " => " .. to
end

function FF.splitRoute(key)
    return key:match("^(.-) => (.+)$")
end

function FF.count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

-- ---------------------------------------------------------------- saved data

-- v2.0 saved the departure ZONE ("Silithus") but the arrival NODE
-- ("Cenarion Hold, Silithus"), so legs never joined up. Work out which node a
-- zone meant. Returns nil when several fit, since those times may be mixed.
local function nodeForZone(zone, dest, nodes)
    if nodes[zone] then return zone end
    local match
    for name in pairs(nodes) do
        local place, area = name:match("^(.-), (.+)$")
        if place == zone then return name end
        -- areas are sometimes shortened: "Hillsbrad" for "Hillsbrad Foothills"
        if area and name ~= dest and zone:sub(1, #area) == area then
            if match then return nil end
            match = name
        end
    end
    return match
end

local function upgradeRoutes(db)
    local nodes = {}
    for _, targets in pairs(db.edges) do
        for name in pairs(targets) do
            if not name:find("^zzOLD") and not name:find("^Generic,") then
                nodes[name] = true
            end
        end
    end

    local routes, dropped = {}, 0
    for key, seconds in pairs(db.routes) do
        local zone, dest = FF.splitRoute(key)
        local origin = zone and nodeForZone(zone, dest, nodes)
        if origin then
            routes[FF.routeKey(origin, dest)] = seconds
        else
            dropped = dropped + 1
        end
    end
    db.routes = routes
    db.edges = {} -- v2.0 linked every node to every other; relearned from taxi maps
    if dropped > 0 then
        FF.msg("Upgraded your saved routes. " .. dropped .. " with an unclear starting point will be timed again.")
    end
end

local function emptyStats()
    return { flights = 0, airborne = 0, dests = {}, origins = {} }
end

local function initDB()
    ForeverFlightDB = ForeverFlightDB or {}
    local db = ForeverFlightDB
    db.settings = db.settings or {}
    db.routes = db.routes or {} -- routeKey -> seconds
    db.edges = db.edges or {}   -- node -> { [directly connected node] = true }
    db.minimap = db.minimap or {} -- owned by LibDBIcon
    db.stats = db.stats or {}
    for key, default in pairs(emptyStats()) do
        if db.stats[key] == nil then db.stats[key] = default end
    end
    if db.settings.sound == nil then db.settings.sound = true end

    if (db.schema or 1) < SCHEMA then
        upgradeRoutes(db)
        db.schema = SCHEMA
    end
    FF.DB = db
end

function FF.ClearData()
    FF.DB.routes, FF.DB.edges, FF.DB.stats = {}, {}, emptyStats()
    FF.msg("Cleared learned routes, network and stats.")
    if FF.RefreshWindow then FF.RefreshWindow() end
end

StaticPopupDialogs["FOREVERFLIGHT_CLEAR"] = {
    text = "Forget every learned route, connection and flight stat?",
    button1 = YES,
    button2 = NO,
    OnAccept = FF.ClearData,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
}

FF.commands["clear"] = function()
    StaticPopup_Show("FOREVERFLIGHT_CLEAR")
end

-- -------------------------------------------------------------------- events

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("TAXIMAP_OPENED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        initDB()
        FF.Dispatch("onLogin")
    elseif FF.DB then
        FF.Dispatch("onTaxiMapOpened")
    end
end)

-- --------------------------------------------------------------------- slash

SLASH_FOREVERFLIGHT1 = "/ffly"
SLASH_FOREVERFLIGHT2 = "/fft"
SLASH_FOREVERFLIGHT3 = "/foreverflight"

SlashCmdList["FOREVERFLIGHT"] = function(input)
    if not FF.DB then return end
    local cmd, arg = input:match("^%s*(%S*)%s*(.-)%s*$")
    local fn = FF.commands[cmd:lower()]
    if fn then
        fn(arg)
    else
        FF.msg("Use the minimap button, or |cffffd100/ffly|r with: plan, stats, routes, masters, export, test, status, lock, unlock, scale, reset, sound, clock, minimap, clear.")
    end
end
