--=========================================================================
-- ForeverFlight - Flight stats feature (flight bingo)
-- Records every landing, tracks milestones, and occasionally quips.
--=========================================================================

local FF = _G.ForeverFlight_NS

local quips = {
    "Smooth landing.",
    "The flight master waves you off.",
    "Another one for the logbook.",
    "Not a scratch on the gryphon.",
    "Safely delivered.",
}

FF.Register("Stats", {
    onLanding = function(origin, dest, elapsed, learned, suppress)
        if suppress or not dest or dest == "In flight" then
            return
        end
        local st = FF.DB.stats
        st.flights = (st.flights or 0) + 1
        st.airborne = (st.airborne or 0) + elapsed
        st.dests[dest] = (st.dests[dest] or 0) + 1
        if origin then
            st.origins[origin] = (st.origins[origin] or 0) + 1
        end

        local record = false
        if not st.longestTime or elapsed > st.longestTime then
            st.longestTime = math.floor(elapsed + 0.5)
            st.longestRoute = FF.routeKey(origin or "?", dest)
            record = st.flights > 1
        end

        if st.dests[dest] == 1 then
            FF.msg("First landing in " .. dest .. "!")
        elseif record then
            FF.msg("New personal record: " .. FF.fmt(elapsed) .. " in the air!")
        elseif st.flights % 25 == 0 then
            FF.msg("Flight number " .. st.flights .. " - the logbook is filling up.")
        elseif math.random(6) == 1 then
            FF.msg(quips[math.random(#quips)])
        end
    end,
})

FF.commands["stats"] = function()
    local db = FF.DB
    local st = db.stats
    if not st.flights or st.flights == 0 then
        FF.msg("No flights recorded yet. Go see a flight master!")
        return
    end
    FF.msg("Flights: " .. st.flights .. "  |  time airborne: " .. FF.fmt(st.airborne or 0))
    if st.longestTime then
        FF.msg("Longest flight: " .. (st.longestRoute or "?") .. " (" .. FF.fmt(st.longestTime) .. ")")
    end
    local bestName, bestCount = nil, 0
    for name, count in pairs(st.dests) do
        if count > bestCount then bestName, bestCount = name, count end
    end
    if bestName then
        FF.msg("Most visited destination: " .. bestName .. " (" .. bestCount .. " landings)")
    end
    local bestOrigin, bestOCount = nil, 0
    for name, count in pairs(st.origins) do
        if count > bestOCount then bestOrigin, bestOCount = name, count end
    end
    if bestOrigin then
        FF.msg("Favorite launch point: " .. bestOrigin .. " (" .. bestOCount .. " departures)")
    end
    local routes, edges = 0, 0
    for _ in pairs(db.routes) do routes = routes + 1 end
    for _, targets in pairs(db.edges) do
        for _ in pairs(targets) do edges = edges + 1 end
    end
    FF.msg("Network: " .. routes .. " timed routes, " .. edges .. " known connections.")
end
