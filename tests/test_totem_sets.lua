local stub = require("stub")
local ABW = require("abworld")

-- A shaman's totem sets, each its own row with its own call button
-- (TotemSets.lua), on the fake game's totem sets (stub.MultiCast).

local ALL_CALLS = { 66842, 66843, 66844, 36936 }

local function login(opts)
    opts = opts or {}
    return stub.Load({ actionbars = true, before = function()
        ABW.newWorld({ class = opts.class or "SHAMAN", totemSlots = 4, ab = opts.ab })
        stub.MultiCast({ barIndex = opts.barIndex, spells = opts.spells })
        stub.knownSpells = {}
        for _, id in ipairs(opts.known or ALL_CALLS) do stub.knownSpells[id] = true end
    end })
end
local function Sets() return stub.actionbars.TotemSets end
local function on() DaylightUI:Set("ActionBars", "bars.totem.sets", true) end
local function noBlocked()
    for _, e in ipairs(stub.errors) do T.falsy(string.find(e, "BLOCKED", 1, true), e) end
end
-- Row r's totem in column c (earth, fire, water, air across).
local function totem(r, c) return _G["DaylightUIBarTotemButton" .. ((r - 1) * 4 + c)] end
local function call(r) return _G["DaylightUITotemSetCall" .. r] end
local function shown(f) return f ~= nil and f:IsVisible() end

T.test("totem sets: three rows at once, each on its own set's slots", function()
    login()
    on()
    local ORDER = { 2, 1, 3, 4 }        -- earth, fire, water, air (SHAMAN_TOTEM_PRIORITIES)
    for r = 1, 3 do
        T.truthy(shown(call(r)), "row " .. r .. "'s call button")
        T.eq(call(r):GetAttribute("type"), "spell")
        for c = 1, 4 do
            local b = totem(r, c)
            T.truthy(shown(b), "row " .. r .. " column " .. c)
            -- Slot = the game's button ID ((set - 1) * 4 + totem slot) on page 12.
            T.eq(b:GetAttribute("action"), 11 * 12 + (r - 1) * 4 + ORDER[c], "row " .. r .. " column " .. c .. "'s slot")
        end
    end
    T.truthy(shown(_G.DaylightUITotemSetRecall), "Totemic Recall at the end of row 1")
    -- Set 1 on top, columns lined up.
    local _, _, _, x1, y1 = totem(1, 2):GetPoint(1)
    local _, _, _, x2, y2 = totem(2, 2):GetPoint(1)
    local _, _, _, x3, y3 = totem(3, 2):GetPoint(1)
    T.eq(x1, x2); T.eq(x2, x3)
    T.truthy(y1 > y2 and y2 > y3, "set 1 on top, then 2, then 3")
    local _, _, _, cx = call(1):GetPoint(1)
    T.truthy(cx < x1, "the call button first in its row")
    local _, _, _, rx, ry = _G.DaylightUITotemSetRecall:GetPoint(1)
    local _, _, _, ax = totem(1, 4):GetPoint(1)
    T.truthy(rx > ax, "recall after the air totem"); T.eq(ry, y1, "on row 1")
    -- The game's own bar is parked, under the same unlock handle.
    T.eq(MultiCastActionBarFrame:GetParent(), DaylightUIParkedBars)
    local h = stub.actionbars.Bars.holders.totem
    T.truthy(h:GetHeight() > 2.5 * h:GetWidth() / 6, "the holder fits three rows")
    T.truthy(DaylightUI.Movers.Get("actionbars.totembar").active(), "one handle for all of it")
    noBlocked()
end)

T.test("totem sets: each call button casts its own Call", function()
    login()
    on()
    local cast = {}
    stub.CastSpell = function(spell) cast[#cast + 1] = tonumber(spell) end
    for r = 1, 3 do stub.SecureClick(call(r), "LeftButton", false) end
    stub.SecureClick(_G.DaylightUITotemSetRecall, "LeftButton", false)
    stub.CastSpell = nil
    T.deq(cast, { 66842, 66843, 66844, 36936 })
end)

T.test("totem sets: a pick from the list changes only that row's slot", function()
    login()
    on()
    -- Row 2's fire totem (column 2, totem slot 1): right-click opens the fire list.
    stub.SecureClick(totem(2, 2), "RightButton", false)
    local fly = _G.DaylightUITotemPick1
    T.truthy(shown(fly), "the fire totems' list opens")
    T.eq(fly:GetAttribute("action"), 132 + 4 + 1)
    T.falsy(shown(_G.DaylightUITotemPick2), "only that element's list")
    -- Its first choice is no totem, then the fire totems.
    stub.SecureClick(_G.DaylightUITotemPick1Button3, "LeftButton", false)
    T.deq(stub.multiCast.set, { [137] = 8190 }, "row 2's fire slot alone")
    T.falsy(shown(fly), "the list closes after a pick")
    stub.SecureClick(totem(3, 2), "RightButton", false)
    stub.SecureClick(_G.DaylightUITotemPick1Button1, "LeftButton", false)
    T.eq(stub.multiCast.set[141], 0, "no totem empties row 3's fire slot")
    T.eq(stub.multiCast.set[137], 8190, "row 2 kept its pick")
    -- Right-click again closes the list without a pick.
    stub.SecureClick(totem(1, 1), "RightButton", false)
    T.truthy(shown(_G.DaylightUITotemPick2))
    stub.SecureClick(totem(1, 1), "RightButton", false)
    T.falsy(shown(_G.DaylightUITotemPick2))
    -- A left click still casts the slot (its action, not the list).
    T.eq(totem(1, 1):GetAttribute("type2"), "")
    noBlocked()
end)

T.test("totem sets: the list opens and picks in a fight, nothing blocked", function()
    login()
    on()
    stub.EnterCombat()
    stub.SecureClick(totem(3, 3), "RightButton", false)
    T.truthy(shown(_G.DaylightUITotemPick3), "the water list opens in a fight")
    stub.SecureClick(_G.DaylightUITotemPick3Button2, "LeftButton", false)
    T.eq(stub.multiCast.set[132 + 8 + 3], 5394)
    T.falsy(shown(_G.DaylightUITotemPick3))
    stub.LeaveCombat()
    noBlocked()
end)

T.test("totem sets: the fake game refuses SetMultiCastSpell from addon code", function()
    login()
    T.errors(function() SetMultiCastSpell(133, 8071) end, "ADDON_ACTION_BLOCKED")
end)

T.test("totem sets: a Call learned in a fight gets its row after the fight", function()
    login({ known = { 66842 } })
    on()
    T.truthy(shown(call(1)))
    T.falsy(shown(call(2)), "Ancestors not known: no row")
    stub.EnterCombat()
    stub.knownSpells[66843] = true
    stub.FireEvent("SPELLS_CHANGED")
    stub.RunTimers()
    T.falsy(shown(call(2)), "nothing protected moves in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.truthy(shown(call(2)), "laid out once the fight ends")
    T.truthy(shown(totem(2, 1)))
    noBlocked()
end)

T.test("totem sets: switched off, the game's totem bar exactly as before", function()
    login()
    local h = stub.actionbars.Bars.holders.totem
    T.eq(MultiCastActionBarFrame:GetParent(), h)
    T.isnil(_G.DaylightUIBarTotemButton1, "nothing made while off")
    T.isnil(_G.DaylightUITotemSetCall1)
    on()
    T.eq(MultiCastActionBarFrame:GetParent(), DaylightUIParkedBars)
    DaylightUI:Set("ActionBars", "bars.totem.sets", false)
    T.eq(MultiCastActionBarFrame:GetParent(), h, "back in the holder")
    T.falsy(shown(call(1))); T.falsy(shown(totem(1, 1)))
    local p, rel = MultiCastActionBarFrame:GetPoint(1)
    T.eq(p, "CENTER"); T.eq(rel, h)
    noBlocked()
end)

T.test("totem sets: not a shaman, nothing is made", function()
    login({ class = "WARRIOR", ab = { bars = { totem = { sets = true } } } })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1)
    T.isnil(_G.DaylightUITotemSetCall1)
    T.isnil(_G.DaylightUITotemPick1)
    T.eq(MultiCastActionBarFrame:GetParent(), UIParent)
end)

T.test("totem sets: a shaman knowing no Call keeps the game's bar, nothing new made", function()
    login({ known = {} })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1)
    T.eq(MultiCastActionBarFrame:GetParent(), stub.actionbars.Bars.holders.totem, "the game's slots as before")
end)

T.test("totem sets: an element with no totem known hides in every row", function()
    login({ spells = { [1] = { 3599 }, [2] = { 8071 }, [3] = { 5394 } } })
    on()
    for r = 1, 3 do
        T.truthy(shown(totem(r, 3)), "water shows")
        T.falsy(shown(totem(r, 4)), "no air totem known: row " .. r .. "'s air slot hides")
    end
    local _, _, _, rx = _G.DaylightUITotemSetRecall:GetPoint(1)
    local _, _, _, wx = totem(1, 3):GetPoint(1)
    local _, _, _, fx = totem(1, 2):GetPoint(1)
    T.near(rx - wx, wx - fx, nil, "recall takes air's place, no gap")
end)

T.test("totem sets: a totem page that would land on a Daylight UI bar is refused", function()
    -- Page 13 is Action Bar 6's: showing it would cast bar 6's spells.
    login({ barIndex = 13 })
    on()
    T.isnil(_G.DaylightUIBarTotemButton1, "nothing made on a page of a bar")
    T.eq(MultiCastActionBarFrame:GetParent(), stub.actionbars.Bars.holders.totem, "the game's bar stays")
end)

T.test("totem sets: the option sits with the totem bar's rows", function()
    local DUI = login()
    local page = DUI.Options.GetPage("ActionBars.barlayout")
    local found
    for _, g in ipairs(page.groups) do
        for _, it in ipairs(g.items) do
            if it.key == "bars.totem.sets" then found = it end
        end
    end
    T.truthy(found, "a row for it")
    T.eq(found.label, "Show every totem set")
    T.eq(stub.actionbars.DEFAULTS.bars.totem.sets, false)
    T.eq(#DUI.Options.ValidatePage(page), 0)
end)

-- The game's own bar (every totem set off), sized to the buttons it shows. Laid out
-- as in MultiCastActionBarFrame.xml, with each frame's edges worked out from its
-- anchors, which the fake game doesn't do.
local AT = { TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 },
             RIGHT = { 1, 0.5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 } }
-- Left, bottom, width and height on the screen, from the frame's first anchor.
local function rect(f)
    local e = f:GetEffectiveScale()
    local w, h = f:GetWidth() * e, f:GetHeight() * e
    if f == UIParent then return 0, 0, w, h end
    local p, rel, rp, x, y = f:GetPoint(1)
    if not p then return nil end
    local l, b, rw, rh = rect(rel or f:GetParent())
    if not l then return nil end
    local from, to = AT[p], AT[rp or p]
    return l + to[1] * rw + (x or 0) * e - from[1] * w, b + to[2] * rh + (y or 0) * e - from[2] * h, w, h
end
local function measured(f)
    function f:GetLeft() local l = rect(self); return l and l / self:GetEffectiveScale() end
    function f:GetRight() local l, _, w = rect(self); return l and (l + w) / self:GetEffectiveScale() end
    function f:GetBottom() local _, b = rect(self); return b and b / self:GetEffectiveScale() end
    function f:GetTop() local _, b, _, h = rect(self); return b and (b + h) / self:GetEffectiveScale() end
end

local function gameBar()
    local mc = MultiCastActionBarFrame
    mc:SetSize(230, 38)
    mc:Hide()
    local page = CreateFrame("Frame", "MultiCastActionPage1", mc)
    page:SetSize(144, 30)
    page:SetPoint("BOTTOMLEFT", mc, "BOTTOMLEFT", 36, 3)
    for i = 1, 4 do
        local b = _G["MultiCastActionButton" .. i]
        b:SetParent(page)
        local slot = CreateFrame("CheckButton", "MultiCastSlotButton" .. i, mc)
        slot:SetSize(30, 30)
        if i == 1 then
            b:SetPoint("LEFT", page, "LEFT", 0, 0)
            slot:SetPoint("BOTTOMLEFT", mc, "BOTTOMLEFT", 36, 3)
        else
            b:SetPoint("LEFT", _G["MultiCastActionButton" .. (i - 1)], "RIGHT", 8, 0)
            slot:SetPoint("LEFT", _G["MultiCastSlotButton" .. (i - 1)], "RIGHT", 8, 0)
        end
        b.__protected = true
        measured(b)
    end
    local recall = CreateFrame("CheckButton", "MultiCastRecallSpellButton", mc)
    recall:SetSize(30, 30)
    recall:SetPoint("LEFT", MultiCastActionButton4, "RIGHT", 8, 0)
    recall.__protected, MultiCastSummonSpellButton.__protected = true, true
    measured(recall)
    measured(MultiCastSummonSpellButton)
end

-- MultiCastActionBarFrame_Update: n elements with a totem known; calls = the summon
-- and recall spells known too.
local function gameUpdate(n, calls)
    stub.inSecure = (stub.inSecure or 0) + 1
    local mc = MultiCastActionBarFrame
    for i = 1, 12 do _G["MultiCastActionButton" .. i]:SetShown((i - 1) % 4 < n) end
    for i = 1, 4 do _G["MultiCastSlotButton" .. i]:SetShown(i <= n) end
    mc.numActiveSlots = n
    local was = mc:IsShown()
    mc:SetShown(n > 0)
    if was ~= mc:IsShown() then EventRegistry:TriggerEvent("EditModeManager.UpdateBottomActionBarPositions") end
    if mc:IsShown() then
        local x = calls and 41 or 3
        MultiCastActionPage1:SetPoint("BOTTOMLEFT", mc, "BOTTOMLEFT", x, 3)
        MultiCastSlotButton1:SetPoint("BOTTOMLEFT", mc, "BOTTOMLEFT", x, 3)
        MultiCastSummonSpellButton:SetShown(calls == true)
        if calls then MultiCastRecallSpellButton:SetPoint("LEFT", _G["MultiCastSlotButton" .. n], "RIGHT", 8, 0) end
        MultiCastRecallSpellButton:SetShown(calls == true)
    end
    stub.inSecure = stub.inSecure - 1
end

-- Up to the end of PLAYER_LOGIN: the game hasn't filled its bar yet.
local function loginFit(opts)
    opts = opts or {}
    stub.Load({ actionbars = true, login = false, before = function()
        ABW.newWorld({ class = "SHAMAN", ab = opts.ab, positions = opts.positions })
        stub.MultiCast()
        stub.knownSpells = {}
        gameBar()
    end })
    measured(stub.actionbars.Totems.stand)
    stub.FireEvent("PLAYER_LOGIN")
    DaylightUI.Fade.SkipIntro()
    stub.RunTimers()
    return stub.actionbars.Bars.holders.totem
end
local function spot(h)
    local p, rel, rp, x, y = h:GetPoint(1)
    return table.concat({ p, rel:GetName(), rp, x, y }, " ")
end
-- The bar's default size is 60%.
local function fits(h, w, tall, first, last, why)
    T.near(h:GetWidth(), w * 0.6, 0.01, why .. ": as wide as the buttons")
    T.near(h:GetHeight(), tall * 0.6, 0.01, why .. ": as tall as the buttons")
    local l, b, bw, bh = rect(h)
    local fl, fb, _, fh = rect(first)
    local ll, lb, lw = rect(last)
    T.near(fl, l, 0.01, why .. ": the first button at the left edge")
    T.near(fb + fh, b + bh, 0.01, why .. ": the first button at the top edge")
    T.near(ll + lw, l + bw, 0.01, why .. ": the last button at the right edge")
    T.near(lb, b, 0.01, why .. ": the last button at the bottom edge")
end

T.test("totem bar fit: a shaman with two totems gets a box for two at login", function()
    local h = loginFit()
    T.near(h:GetWidth(), 197 * 0.6, 0.01, "before the game fills its bar all six buttons count")
    local was = spot(h)
    -- Daylight UI can hear the event before the game's bar does.
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(2)
    stub.RunTimers()
    fits(h, 62, 30, MultiCastActionButton1, MultiCastActionButton2, "after login")
    T.eq(spot(h), was, "the bar's spot stays")
    noBlocked()
end)

T.test("totem bar fit: totems the game lists only after the login events", function()
    local h = loginFit()
    gameUpdate(0)
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    stub.RunTimers()
    gameUpdate(2)
    stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    stub.RunTimers()
    fits(h, 62, 30, MultiCastActionButton1, MultiCastActionButton2, "filled late")
    noBlocked()
end)

T.test("totem bar fit: grows as totems and Calls are learned, a saved spot stays", function()
    local h = loginFit({ positions = { ["actionbars.totembar"] = { 100, -200 } } })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(1)
    stub.RunTimers()
    fits(h, 30, 30, MultiCastActionButton1, MultiCastActionButton1, "one totem")
    local was = spot(h)
    gameUpdate(3)
    stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    stub.RunTimers()
    fits(h, 94, 30, MultiCastActionButton1, MultiCastActionButton3, "three totems")
    gameUpdate(4, true)
    stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    stub.RunTimers()
    fits(h, 202, 30, MultiCastSummonSpellButton, MultiCastRecallSpellButton, "every button")
    T.eq(spot(h), was, "the bar's spot stays")
    T.deq(DaylightUI.DB.Positions()["actionbars.totembar"], { 100, -200 }, "the saved spot is untouched")
end)

T.test("totem bar fit: a vertical bar, and every totem set on before the first Call", function()
    local h = loginFit({ ab = { bars = { totem = { vertical = true } } } })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(2)
    stub.RunTimers()
    fits(h, 30, 62, MultiCastActionButton1, MultiCastActionButton2, "vertical")
    h = loginFit({ ab = { bars = { totem = { sets = true } } } })
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(2)
    stub.RunTimers()
    T.falsy(stub.actionbars.TotemSets.Holding(), "no Call known: the game's bar stands in")
    fits(h, 62, 30, MultiCastActionButton1, MultiCastActionButton2, "sets on, no Call")
end)

T.test("totem bar fit: a login or a new totem in a fight waits for its end, nothing blocked", function()
    local h = loginFit()
    stub.EnterCombat()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(2)
    stub.RunTimers()
    noBlocked()
    stub.LeaveCombat()
    stub.RunTimers()
    fits(h, 62, 30, MultiCastActionButton1, MultiCastActionButton2, "after the login fight")
    stub.EnterCombat()
    gameUpdate(3)
    stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    stub.RunTimers()
    T.near(h:GetWidth(), 62 * 0.6, 0.01, "not resized in the fight")
    noBlocked()
    stub.LeaveCombat()
    stub.RunTimers()
    fits(h, 94, 30, MultiCastActionButton1, MultiCastActionButton3, "after the fight")
end)

-- The game hangs its first buttons back on its own bar on every update.
T.test("totem bar fit: the buttons don't jump when the game updates its bar in a fight", function()
    loginFit()
    stub.FireEvent("PLAYER_ENTERING_WORLD")
    gameUpdate(2)
    stub.RunTimers()
    local l, b = rect(MultiCastActionButton1)
    stub.EnterCombat()
    gameUpdate(2)
    stub.FireEvent("UPDATE_MULTI_CAST_ACTIONBAR")
    stub.RunTimers()
    local l2, b2 = rect(MultiCastActionButton1)
    T.near(l2, l, 0.01, "same spot across"); T.near(b2, b, 0.01, "same height")
    noBlocked()
    stub.LeaveCombat()
end)
