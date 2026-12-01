-- The game's panel dock inside the play area (Dock.lua): with a narrower play
-- area the game's two layout edges move in by its inset, written by a secure
-- handler so they stay the game's own, and Win.Room pushes windows no further
-- than the same edges. On Full screen nothing is touched.

local stub = require("stub")

local laidOut

-- The game's layout frame (UIPanelLayoutFrame.lua) with its own values, and
-- the entry point that lays the open panels out again.
local function game()
    local f = CreateFrame("Frame", "UIPanelLayoutFrame", UIParent)
    stub.inSecure = (stub.inSecure or 0) + 1
    f:SetAttribute("LEFT_OFFSET", 16)
    f:SetAttribute("RIGHT_OFFSET_BUFFER", 80)
    stub.inSecure = stub.inSecure - 1
    _G.UIPanelLayoutFrame = f
    laidOut = 0
    _G.UpdateUIPanelPositions = function() laidOut = laidOut + 1 end
end

-- A 32:9 screen (5120x1440) at UI scale 1: 768 units tall, about 2731 wide.
local function login(before)
    local DUI = stub.Load({ before = before or game })
    stub.SetScreen(5120, 1440, 1)
    stub.RunTimers()
    stub.Dismiss()
    return DUI
end

local function inset() return (UIParent:GetWidth() - UIParent:GetHeight() * 16 / 9) / 2 end

local function dock()
    local f = UIPanelLayoutFrame
    return f:GetAttribute("LEFT_OFFSET"), f:GetAttribute("RIGHT_OFFSET_BUFFER")
end

-- Who wrote an attribute, as /dui taint would report it: nil for the game.
local function writer(key)
    local _, by = issecurevariable(UIPanelLayoutFrame.__attrs, key)
    return by
end

local function area(DUI, shape)
    DUI.Movers.SetPlayArea(shape)
    stub.Dismiss()
    stub.RunTimers()
end

T.test("dock: on Full screen the game's edges are never touched", function()
    local DUI = login()
    local left, buffer = dock()
    T.eq(left, 16)
    T.eq(buffer, 80)
    T.isnil(DUI.Dock.driver, "no secure handler made for nothing")
    T.eq(laidOut, 0, "no layout asked of the game")
    stub.FireEvent("DISPLAY_SIZE_CHANGED")
    stub.RunTimers()
    T.isnil(DUI.Dock.driver, "a new screen size on Full screen: still nothing")
end)

T.test("dock: a narrower play area moves both edges in by its inset, as the game's own values", function()
    local DUI = login()
    area(DUI, "16:9")
    local d = inset()
    T.truthy(d > 400, "a lot narrower: " .. d)
    local left, buffer = dock()
    T.near(left, 16 + d, 0.01, "panels start 16 in from the area's left edge")
    T.near(buffer, 80 + d, 0.01, "and keep 80 free at its right edge")
    T.isnil(writer("LEFT_OFFSET"), "written by the snippet: no addon's taint on it")
    T.isnil(writer("RIGHT_OFFSET_BUFFER"))
    T.eq(laidOut, 1, "open panels are laid out again, once")
    DUI.Dock.Apply()
    T.eq(laidOut, 1, "nothing changed: nothing written again")
end)

T.test("dock: back on Full screen the game's own edges return", function()
    local DUI = login()
    area(DUI, "16:9")
    area(DUI, "full")
    local left, buffer = dock()
    T.near(left, 16, 0.01)
    T.near(buffer, 80, 0.01)
    T.isnil(writer("LEFT_OFFSET"))
end)

T.test("dock: a screen no wider than the area gives the edges back", function()
    local DUI = login()
    area(DUI, "16:9")
    stub.SetScreen(2560, 1440, 1)
    stub.FireEvent("DISPLAY_SIZE_CHANGED")
    stub.RunTimers()
    local left, buffer = dock()
    T.near(left, 16, 0.01, "a 16:9 screen: the area is the screen")
    T.near(buffer, 80, 0.01)
end)

T.test("dock: a change in a fight waits until it's over", function()
    local DUI = login()
    stub.EnterCombat()
    DUI.Movers.SetPlayArea("16:9")
    T.eq(select(1, dock()), 16, "not in the fight")
    stub.LeaveCombat()
    stub.Dismiss()
    stub.RunTimers()
    T.near(select(1, dock()), 16 + inset(), 0.01, "once it's over")
end)

T.test("dock: a client without the layout frame is left alone", function()
    local DUI = login(function() _G.UIPanelLayoutFrame = nil end)
    area(DUI, "16:9")
    T.isnil(DUI.Dock.driver)
    local lo, hi = DUI.Dock.Span()
    T.near(lo, inset(), 0.01, "windows still keep to the play area")
    T.near(hi, UIParent:GetWidth() - inset(), 0.01)
end)

T.test("dock: the span is the play area, or a dock another addon moved in further", function()
    local DUI = login()
    local lo, hi = DUI.Dock.Span()
    T.eq(lo, 0, "Full screen and the game's own dock: the whole screen")
    T.eq(hi, UIParent:GetWidth())
    stub.inSecure = (stub.inSecure or 0) + 1
    UIPanelLayoutFrame:SetAttribute("LEFT_OFFSET", 516)
    UIPanelLayoutFrame:SetAttribute("RIGHT_OFFSET_BUFFER", 680)
    stub.inSecure = stub.inSecure - 1
    lo, hi = DUI.Dock.Span()
    T.near(lo, 500, 0.01, "as far in as that dock's left edge was moved")
    T.near(hi, UIParent:GetWidth() - 600, 0.01, "and its right edge")
    T.isnil(DUI.Dock.driver, "reading it writes nothing")
end)

-- Win.Room: windows placed by their TOPLEFT on UIParent. The fake game has no
-- layout, so each reads its left/top back from its anchor.
local function settle(Win)
    for _ = 1, 60 do
        local d = Win.Feel.Driver()
        if d then stub.RunOnUpdate(d, 1 / 30) end
        local m = DaylightUI.Motion.Driver()
        if m then stub.RunOnUpdate(m, 1 / 30) end
    end
end
local function roomWindow(Win, x, w)
    local f = Win.New({ w = w, h = 300 })
    Win.AddPage(f, "a", { Build = function() end })
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, -100)
    f.GetLeft = function(self) local _, _, _, px = self:GetPoint(1); return px end
    f.GetTop = function(self) local _, _, _, _, py = self:GetPoint(1); return 800 + py end
    f.GetHeight = function() return 300 end
    Win.ShowPage(f, "a")
    return f
end
local function leftOf(f) local _, _, _, x = f:GetPoint(1); return x end

T.test("dock: a window pushed aside stops at the play area's edge, not the screen's", function()
    local DUI = login()
    local Win = DUI.Win
    area(DUI, "16:9")
    local d, w = inset(), UIParent:GetWidth()
    -- b covers a and leaves less than a's width free on either side of it.
    local a = roomWindow(Win, w - d - 700, 400)
    local b = roomWindow(Win, d + 300, w - 2 * d - 500)
    Win.Open(a); Win.Open(b); settle(Win)
    T.near(leftOf(a), d + Win.Room.EDGE, 0.01, "against the area's left edge, more room there")
    T.truthy(leftOf(a) > 400, "inside the area, with the screen's edge far beyond")
end)

T.test("dock: on Full screen a pushed window still goes as far as the screen lets it", function()
    local DUI = login()
    local Win = DUI.Win
    local w = UIParent:GetWidth()
    local a = roomWindow(Win, w - 700, 400)
    local b = roomWindow(Win, 300, w - 500)
    Win.Open(a); Win.Open(b); settle(Win)
    T.near(leftOf(a), Win.Room.EDGE, 0.01, "against the screen's left edge")
end)
