-- Flight network: learns connections from taxi maps and plans trips over them.

local ADDON, FF = ...

-- An untimed leg costs this much, so timed legs win when there is a choice.
local UNTIMED_COST = 3600

local function link(from, to)
    local edges = FF.DB.edges
    edges[from] = edges[from] or {}
    if edges[from][to] then return 0 end
    edges[from][to] = true
    return 1
end

-- The taxi map lists every node on the continent, but also knows the hops
-- taken to reach each one. Those hops are the real connections.
local function learnConnections()
    local added = 0
    for i = 1, NumTaxiNodes() do
        if TaxiNodeGetType(i) == "REACHABLE" then
            for hop = 1, GetNumRoutes(i) do
                local fromSlot, toSlot = TaxiGetNodeSlot(i, hop, true), TaxiGetNodeSlot(i, hop, false)
                local from = fromSlot and TaxiNodeName(fromSlot)
                local to = toSlot and TaxiNodeName(toSlot)
                if from and to and from ~= to then added = added + link(from, to) end
            end
        end
    end
    if added > 0 then
        FF.msg("Mapped " .. added .. " new connection" .. (added > 1 and "s" or "") .. ".")
    end
end

FF.Register({ onTaxiMapOpened = learnConnections })

-- node -> { [node] = cost }, from connections plus every flight we have timed.
local function buildGraph()
    local graph = {}
    local function add(from, to, cost)
        graph[from] = graph[from] or {}
        graph[to] = graph[to] or {}
        graph[from][to] = cost
    end
    for from, targets in pairs(FF.DB.edges) do
        for to in pairs(targets) do add(from, to, UNTIMED_COST) end
    end
    for key, seconds in pairs(FF.DB.routes) do
        local from, to = FF.splitRoute(key)
        add(from, to, seconds)
    end
    return graph
end

-- Sorted names of every flight master we know about.
function FF.KnownMasters()
    local names = {}
    for name in pairs(buildGraph()) do names[#names + 1] = name end
    table.sort(names)
    return names
end

-- Fastest known trip (Dijkstra). Returns path, timed seconds, untimed leg
-- count; or nil if the two are not connected by anything we have seen.
function FF.FindRoute(from, to)
    local graph = buildGraph()
    local cost, previous, done = { [from] = 0 }, {}, {}
    while true do
        local node
        for name, c in pairs(cost) do
            if not done[name] and (not node or c < cost[node]) then node = name end
        end
        if not node then return nil end
        if node == to then break end
        done[node] = true
        for neighbor, c in pairs(graph[node] or {}) do
            if not cost[neighbor] or cost[node] + c < cost[neighbor] then
                cost[neighbor] = cost[node] + c
                previous[neighbor] = node
            end
        end
    end

    local path, seconds, untimed = { to }, 0, 0
    while path[1] ~= from do
        local prior = previous[path[1]]
        local leg = FF.DB.routes[FF.routeKey(prior, path[1])]
        if leg then seconds = seconds + leg else untimed = untimed + 1 end
        table.insert(path, 1, prior)
    end
    return path, seconds, untimed
end

-- Leg-by-leg breakdown for a path returned by FindRoute.
function FF.RouteLegs(path)
    local legs = {}
    if not path then return legs end
    for i = 1, #path - 1 do
        local from, to = path[i], path[i + 1]
        legs[i] = {
            from = from,
            to = to,
            seconds = FF.DB.routes[FF.routeKey(from, to)],
        }
    end
    return legs
end

-- Human-readable result, shared by the planner window and /ffly plan.
function FF.DescribeRoute(from, to)
    if from == to then return "You're already there." end
    local path, seconds, untimed = FF.FindRoute(from, to)
    if not path then
        return "No known route yet. Open the map at more flight masters to fill in the network."
    end
    local legs = #path - 1
    local estimate
    if untimed == 0 then
        estimate = "Flight time: " .. FF.fmt(seconds)
    elseif untimed == legs then
        estimate = "Not timed yet"
    else
        estimate = "At least " .. FF.fmt(seconds) .. " (" .. untimed .. " of " .. legs .. " legs not timed yet)"
    end
    return table.concat(path, "  >  "), estimate
end

-- ------------------------------------------------------------------ commands

-- Exact name first, then a unique partial match.
local function matchMaster(query)
    query = query:lower()
    local partial = {}
    for _, name in ipairs(FF.KnownMasters()) do
        if name:lower() == query then return name end
        if name:lower():find(query, 1, true) then partial[#partial + 1] = name end
    end
    if #partial == 1 then return partial[1] end
    if #partial == 0 then
        FF.msg("No known flight master matches \"" .. query .. "\".")
    else
        FF.msg("\"" .. query .. "\" could be: " .. table.concat(partial, "; "))
    end
end

FF.commands["plan"] = function(arg)
    if arg == "" then
        FF.TogglePlanner()
        return
    end
    local from, to = arg:match("^(.-)%s*=>%s*(.+)$")
    if not from then from, to = arg:match("^(%S+)%s+(.+)$") end
    if not from or from == "" then
        FF.msg("Usage: /ffly plan Gadgetzan => Everlook")
        return
    end
    from = matchMaster(from)
    to = from and matchMaster(to)
    if not to then return end
    local route, estimate = FF.DescribeRoute(from, to)
    FF.msg(route)
    if estimate then FF.msg(estimate) end
end

local function printSorted(lines, whenEmpty)
    if #lines == 0 then FF.msg(whenEmpty) end
    table.sort(lines)
    for _, line in ipairs(lines) do FF.msg(line) end
end

FF.commands["masters"] = function()
    local lines = {}
    for name, targets in pairs(FF.DB.edges) do
        lines[#lines + 1] = name .. " - " .. FF.count(targets) .. " direct connections"
    end
    printSorted(lines, "No flight masters mapped yet. Open a taxi map anywhere.")
end

FF.commands["routes"] = function()
    local lines = {}
    for key, seconds in pairs(FF.DB.routes) do lines[#lines + 1] = key .. ": " .. FF.fmt(seconds) end
    printSorted(lines, "No routes timed yet. Fly somewhere!")
end

FF.commands["export"] = function()
    local lines = {}
    for key, seconds in pairs(FF.DB.routes) do
        local from, to = FF.splitRoute(key)
        lines[#lines + 1] = table.concat({ "FFLY", from, to, seconds }, "|")
    end
    printSorted(lines, "Nothing to export yet.")
end
