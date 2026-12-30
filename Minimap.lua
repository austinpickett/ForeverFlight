-- Minimap button and its menu. LibDBIcon handles the round border, the
-- position on the ring, dragging and saving.

local ADDON, FF = ...

local LDBIcon = LibStub("LibDBIcon-1.0")

local function openMenu(owner)
    local settings = FF.DB.settings
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("ForeverFlight")
        root:CreateButton("Plan a route", FF.TogglePlanner)

        root:CreateDivider()
        root:CreateTitle("Timer")
        root:CreateButton("Preview", function() FF.commands["test"]() end)
        root:CreateCheckbox("Lock position",
            function() return settings.locked end,
            function() FF.SetLocked(not settings.locked) end)
        root:CreateCheckbox("Landing sound",
            function() return settings.sound end,
            function() FF.commands["sound"]() end)
        root:CreateCheckbox("12-hour clock (AM/PM)",
            function() return settings.clock12 and true or false end,
            function() FF.SetClock12(not settings.clock12) end)
        local size = root:CreateButton("Size")
        for _, scale in ipairs({ 0.75, 1, 1.25, 1.5, 2 }) do
            size:CreateRadio(scale * 100 .. "%",
                function() return (settings.scale or 1) == scale end,
                function() FF.SetScale(scale) end)
        end
        root:CreateButton("Reset position and size", function() FF.commands["reset"]() end)

        root:CreateDivider()
        root:CreateButton("Clear all data", function() FF.commands["clear"]() end)
    end)
end

local launcher = LibStub("LibDataBroker-1.1"):NewDataObject("ForeverFlight", {
    type = "launcher",
    label = "ForeverFlight",
    icon = [[Interface\AddOns\ForeverFlight\Assets\icon]],
    OnClick = function(self, button)
        if button == "RightButton" then openMenu(self) else FF.TogglePlanner() end
    end,
    OnTooltipShow = function(tooltip)
        tooltip:SetText("ForeverFlight")
        tooltip:AddLine("Click: open planner, log, routes and settings", 1, 1, 1)
        tooltip:AddLine("Right-click: quick timer settings", 1, 1, 1)
    end,
})

FF.Register({
    onLogin = function()
        LDBIcon:Register("ForeverFlight", launcher, FF.DB.minimap)
    end,
})

function FF.SetMinimapHidden(hidden)
    local db = FF.DB.minimap
    db.hide = hidden and true or false
    LDBIcon:Refresh("ForeverFlight", db)
    FF.msg(db.hide and "Minimap button hidden. /ffly minimap brings it back." or "Minimap button shown.")
    if FF.RefreshWindow then FF.RefreshWindow() end
end

FF.commands["minimap"] = function()
    FF.SetMinimapHidden(not FF.DB.minimap.hide)
end
