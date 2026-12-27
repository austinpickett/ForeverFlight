--=========================================================================
-- ForeverFlight - Network mapper feature
-- Every taxi map you open reveals that master's direct connections; every
-- flight you take adds a measured time to that edge. /ffly plan then finds
-- the best route across everything you've discovered.
--=========================================================================

local FF = _G.ForeverFlight_NS

-- Resolve a user-typed name against every node the network has seen.
-- Exact (case-insensitive) match first, then unique substring.
local function nodeNameMatch(query)
    local db = FF.DB
    local names = {}
    for origin in pairs(db.edges) do
        names[origin] = true
        for target in pairs(db.edges[origin]) do
            names[target] = true
        end
    end
    local q = string.lower(query or "")
    if q == "" then
        return nil, "Name a master: /ffly plan Kharanos Stormwind"
    end
    local exact, partials = nil, {}
    for name in pairs(names) do
        local lower = string.lower(name)
        if lower == q then
            exact = name
        elseif string.find(lower, q, 1, true) then
            partials[#partials + 1] = name
        end
    end
    if exact then return exact end
    if #partials == 1 then return partials[1] end
    if #partials == 0 then
        return nil, "No known master matches \"" .. query .. "\". The network only knows what you've seen."
    end
    table.sort(partials)
    return nil, "Ambiguous match for \"" .. query .. "\": " .. table.concat(partials, ", ")
end

-- Dijkstra over observed edges. Unlearned legs get a big penalty so known
-- routes are preferred; we count how many legs are still unmeasured.
local function plan(fromName, toName)
    local db = FF.DB
    local UNKNOWN = 3600
    local dist, prev, seen = {}, {}, {}
    dist[fromName] = 0
    while true do
        local u, ud = nil, math.huge
        for node, d in pairs(dist) do
            if not seen[node] and d < ud then
                u, ud = node, d
            end
        end
        if not u then break end
        seen[u] = true
        if u == toName then break end
        local targets = db.edges[u]
        if targets then
            for v in pairs(targets) do
                local w = db.routes[FF.routeKey(u, v)] or UNKNOWN
                if not dist[v] or ud + w < dist[v] then
                    dist[v] = ud + w
                    prev[v] = u
                end
            end
        end
    end
    if not dist[toName] then return nil end
    local hops = {}
    local node = toName
    while node and node ~= fromName do
        hops[#hops + 1] = node
        node = prev[node]
    end
    if node ~= fromName then return nil end
    local path = { fromName }
    for i = #hops, 1, -1 do
        path[#path + 1] = hops[i]
    end
    local total, unknown = 0, 0
    for i = 1, #path - 1 do
        local t = db.routes[FF.routeKey(path[i], path[i + 1])]
        if t then
            total = total + t
        else
            unknown = unknown + 1
        end
    end
    return path, total, unknown
end

FF.Register("Mapper", {
    onTaxiMapOpened = function(origin)
        if not origin then return end
        -- every node on the taxi map is a direct connection from origin
        local db = FF.DB
        db.edges[origin] = db.edges[origin] or {}
        local targets = db.edges[origin]
        local added = 0
        local n = NumTaxiNodes and NumTaxiNodes() or 0
        for i = 1, n do
            local name = TaxiNodeName(i)
            if name and name ~= origin and not targets[name] then
                targets[name] = true
                added = added + 1
            end
        end
        if added > 0 then
            FF.msg("Mapped " .. added .. " new connection" .. (added > 1 and "s" or "") .. " from " .. origin .. ".")
        end
    end,
})

-- ---------------------------------------------------------- commands ----

FF.commands["masters"] = function()
    local count = 0
    for origin, targets in pairs(FF.DB.edges) do
        local n = 0
        for _ in pairs(targets) do n = n + 1 end
        FF.msg(origin .. " - " .. n .. " connections")
        count = count + 1
    end
    if count == 0 then
        FF.msg("No flight masters discovered yet. Open a taxi map anywhere.")
    end
end

FF.commands["routes"] = function()
    local count = 0
    for key, t in pairs(FF.DB.routes) do
        FF.msg(key .. ": " .. FF.fmt(t))
        count = count + 1
    end
    if count == 0 then
        FF.msg("No routes timed yet. Fly somewhere!")
    end
end

FF.commands["plan"] = function(arg)
    local fromName, toName = arg:match("^(.-)%s*=>%s*(.+)$")
    if not fromName then
        fromName, toName = arg:match("^(%S+)%s+(.+)$")
    end
    if not fromName or not toName then
        FF.msg("Usage: /ffly plan Kharanos Stormwind  (or: /ffly plan Kharanos => Stormwind)")
        return
    end
    local from, err1 = nodeNameMatch(fromName)
    if not from then FF.msg(err1) return end
    local to, err2 = nodeNameMatch(toName)
    if not to then FF.msg(err2) return end
    if from == to then
        FF.msg("You're already at " .. from .. ".")
        return
    end
    local path, total, unknown = plan(from, to)
    if not path then
        FF.msg("No known route from " .. from .. " to " .. to .. " yet. Discover more masters and the network grows.")
        return
    end
    FF.msg("Route: " .. table.concat(path, " > "))
    if unknown == 0 then
        FF.msg("Estimated flight time: " .. FF.fmt(total) .. " (" .. (#path - 1) .. " legs)")
    else
        FF.msg("About " .. FF.fmt(total) .. " of known time (" .. (#path - 1) .. " legs, " .. unknown .. " unlearned - fly those to refine)")
    end
end

FF.commands["export"] = function()
    local count = 0
    for key, t in pairs(FF.DB.routes) do
        local a, b = key:match("^(.*) => (.*)$")
        if a and b then
            FF.msg("FFLY|" .. a .. "|" .. b .. "|" .. t)
            count = count + 1
        end
    end
    if count == 0 then
        FF.msg("Nothing to export yet.")
    else
        FF.msg("Exported " .. count .. " routes (copy them from chat).")
    end
end
