-- Flight log: totals, records, milestones and the occasional landing quip.

local ADDON, FF = ...

local QUIPS = {
    "Smooth landing.",
    "The flight master waves you off.",
    "Another one for the logbook.",
    "Not a scratch on the gryphon.",
    "Safely delivered.",
}

local function mostFrequent(counts)
    local best, bestCount = nil, 0
    for name, count in pairs(counts) do
        if count > bestCount then best, bestCount = name, count end
    end
    return best, bestCount
end

-- Sorted top-N entries from a name -> count table.
function FF.TopCounts(counts, limit)
    local list = {}
    for name, count in pairs(counts) do
        list[#list + 1] = { name = name, count = count }
    end
    table.sort(list, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.name < b.name
    end)
    if limit and #list > limit then
        local trimmed = {}
        for i = 1, limit do trimmed[i] = list[i] end
        return trimmed
    end
    return list
end

FF.Register({
    onLanding = function(flight, elapsed)
        local dest = flight.dest
        if not dest or flight.endedEarly then return end

        local st = FF.DB.stats
        st.flights = st.flights + 1
        st.airborne = st.airborne + elapsed
        st.dests[dest] = (st.dests[dest] or 0) + 1
        if flight.origin then
            st.origins[flight.origin] = (st.origins[flight.origin] or 0) + 1
        end

        local record = elapsed > (st.longestTime or 0)
        if record then
            st.longestTime = math.floor(elapsed + 0.5)
            st.longestRoute = FF.routeKey(flight.origin or "?", dest)
        end

        if st.dests[dest] == 1 then
            FF.msg("First landing in " .. dest .. "!")
        elseif record then
            FF.msg("New personal record: " .. FF.fmt(elapsed) .. " in the air!")
        elseif st.flights % 25 == 0 then
            FF.msg("Flight number " .. st.flights .. " - the logbook is filling up.")
        elseif math.random(6) == 1 then
            FF.msg(QUIPS[math.random(#QUIPS)])
        end
    end,
})

FF.commands["stats"] = function()
    local st = FF.DB.stats
    if st.flights == 0 then
        FF.msg("No flights recorded yet. Go see a flight master!")
        return
    end
    FF.msg("Flights: " .. st.flights .. "  |  time airborne: " .. FF.fmt(st.airborne))
    if st.longestRoute then
        FF.msg("Longest flight: " .. st.longestRoute .. " (" .. FF.fmt(st.longestTime) .. ")")
    end
    local dest, landings = mostFrequent(st.dests)
    if dest then FF.msg("Most visited: " .. dest .. " (" .. landings .. " landings)") end
    local origin, departures = mostFrequent(st.origins)
    if origin then FF.msg("Favorite launch point: " .. origin .. " (" .. departures .. " departures)") end
end
