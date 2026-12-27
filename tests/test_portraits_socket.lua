-- The portrait set into the frame (socket), on its own, and with no background.
local stub = require("stub")

local function login(before, game)
    local DUI, ns = stub.Load({ module = true, before = before, game = game })
    return DUI, ns
end

-- Runs the motion kit's tweens a step, or to their end.
local function step(dt)
    local d = DaylightUI.Motion.Driver()
    if d and d:GetScript("OnUpdate") then stub.RunOnUpdate(d, dt or 0.1) end
end

local function settle()
    for _ = 1, 60 do step(1 / 60) end
end

local function wolf(threat)
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = threat }
end

T.test("socket: crop and join math", function()
    local _, ns = login()
    local S = ns.Socket
    -- A circle of 10 at (0, 20), a box from x 4..100, y 4..36.
    local x0, x1, y0, y1, u0, u1, v0, v1 = S.Crop(0, 20, 10, 4, 100, 4, 36)
    T.near(x0, 4, 1e-9); T.near(x1, 10, 1e-9); T.near(y0, 10, 1e-9); T.near(y1, 30, 1e-9)
    T.near(u0, 0.7, 1e-9); T.near(u1, 1, 1e-9); T.near(v0, 0, 1e-9); T.near(v1, 1, 1e-9)
    T.falsy(S.Crop(-50, 20, 10, 4, 100, 4, 36), "no overlap")
    T.near(S.JoinX(10, 6, 3, false), 5, 1e-9)       -- sqrt(100 - 36) - 3
    T.near(S.JoinX(10, 6, 3, true), 7, 1e-9)
    T.falsy(S.JoinX(5, 6, 3, false), "a ring shorter than the bar has no join")
end)

T.test("socket: by default the ring's outer band is part of the frame's border", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    local one, T_ = Pixel.Px(f, 1), Pixel.Px(f, Style.BorderPx(f))
    local j = Style.GetShell(f).join
    T.truthy(f.socketOn)
    T.truthy(j.outline:IsShown() and j.band:IsShown() and j.shadow:IsShown())
    T.eq(j.outline.__texture, DUI.MEDIA .. "socket-disc.png")
    T.near(j.outline:GetWidth(), p:GetWidth(), 1e-6, "as big as the portrait")
    T.near(j.band:GetWidth(), p:GetWidth() - 2 * one, 1e-6, "one pixel of outline round the band")
    T.falsy(p.shadow:IsShown(), "one shadow, under the join")
    -- The mock-up's measurements, built out from the classic ring's radius.
    local S = ns.Socket
    local Rb = DaylightUI.Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE * S.SIZE / 2)
    local outside = (S.PICTURE + S.HAIR) * Rb / S.RING_WIDTHS.normal
    -- Classic's size, 0.755 of its radius, less what keeps the black gap
    -- inside the line whole pixels wide.
    local picture = math.min(S.PICTURE * Rb, (S.PICTURE + S.HAIR) * Rb - Pixel.Px(f, S.GAP_PX))
    T.near(p.mask:GetWidth() / 2, picture, 1e-6, "the picture")
    T.near(p.ring:GetWidth() * S.RING_OUTER / 2, outside, 1e-6, "the line's outside")
    T.near(outside - (S.PICTURE + S.HAIR) * Rb, 0.09 * Rb, 0.002 * Rb, "the line is 0.09 of the radius thick")
    T.near(p:GetWidth() / 2, outside + T_, 1e-6, "then the frame's whole border")
    T.near(p.disc:GetWidth() / 2, outside + one, 1e-6, "one pixel of black between the line and the band")
    T.truthy(p.ring:GetTexture():find("socket-ring-normal", 1, true), "the socket's own thin line")
    T.truthy(f.socket.gap:IsShown(), "the bar is cut back")
    T.truthy(f.socket.gap:GetWidth() <= f:GetWidth() - 2 * T_ + 1e-6, "only inside the border")
    T.truthy(f.socket.gap:GetHeight() <= f:GetHeight() - 2 * T_ + 1e-6)
    T.truthy(p.vignette:IsShown())
    T.truthy(f.__hitRect[1] < 0, "still clickable")
end)

T.test("socket: Classic is the ring as it was", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    T.falsy(f.socketOn)
    T.falsy(j.outline:IsShown() or j.band:IsShown() or j.shadow:IsShown())
    T.falsy(f.socket.gap:IsShown()); T.falsy(p.vignette:IsShown())
    T.truthy(p.shadow:IsShown())
    local R = DaylightUI.Pixel.Snap(f, f:GetHeight() * UF.PORTRAIT_SIZE / 2)
    T.near(p:GetWidth(), 2 * R, 1e-6, "the classic ring's own size")
    T.near(p.ring:GetWidth(), 2 * R / UF.RING_OUTER, 1e-6)
    T.eq(p.ring:GetTexture(), (UF.RingFiles("normal", true)))
    T.near(f.ringReach, R + R * UF.PORTRAIT_OUT, 1e-6)
end)

T.test("socket: a taller frame grows the portrait, the band stays the border's thickness", function()
    local DUI, ns = login()
    local UF, Pixel = ns.UF, DUI.Pixel
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local before = f.portrait:GetWidth()
    DUI:Set("UnitFrames", "player.height", 70)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j, one = DUI.Style.GetShell(f).join, Pixel.Px(f, 1)
    T.truthy(f.portrait:GetWidth() > before)
    T.near(j.outline:GetWidth(), f.portrait:GetWidth(), 1e-6)
    T.near(j.outline:GetWidth() - j.band:GetWidth(), 2 * one, 1e-6)
    T.truthy(f.socket.gap:GetHeight() <= f:GetHeight() + 1e-6)
end)

T.test("socket: square and angled use their own shape for every piece", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", health = 5, maxHealth = 10 }
    for _, shape in ipairs({ "square", "angled" }) do
        DUI:Set("UnitFrames", "target.portraitShape", shape)
        stub.RunTimers()
        UF.UpdateAll(f, true)
        local art = UF.ShapeArt(shape, true)
        local j = DUI.Style.GetShell(f).join
        T.eq(j.outline.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png", shape)
        T.eq(j.band.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png")
        T.eq(j.shadow.__texture, DUI.MEDIA .. "portrait-" .. art .. "-shadow.png")
        T.eq(f.socket.gap.__texture, DUI.MEDIA .. "portrait-" .. art .. "-hole.png")
        T.eq(j.side, "right", "the target's portrait is at its right end")
    end
end)

T.test("socket: a thin border has no band; no portrait, no socket", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("general", "borderPx", 2)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    T.truthy(j.outline:IsShown()); T.falsy(j.band:IsShown(), "a plain border is all outline")
    DUI:Set("UnitFrames", "player.portrait", "none")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(f.socketOn); T.falsy(j.outline:IsShown()); T.falsy(f.socket.gap:IsShown())
end)

T.test("socket: a portrait on its own is a whole ring, and leaves its frame whole", function()
    local DUI, ns = login()
    local UF, Style, Pixel = ns.UF, DUI.Style, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    UF.UpdateAll(f, true)
    local s = Style.GetShell(f)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    -- The portrait: the same band, closed, on the portrait itself.
    T.truthy(f.socketOn); T.truthy(f.portraitFree)
    local own = p.own
    T.eq(ns.Socket.Join(f), own)
    T.eq(own.outline:GetParent(), p); T.eq(own.band:GetParent(), p)
    T.truthy(own.outline:IsShown() and own.band:IsShown() and own.shadow:IsShown())
    local one = Pixel.Px(f.portraitHolder, 1)
    T.near(own.outline:GetWidth(), p:GetWidth(), 1e-6)
    T.near(own.band:GetWidth(), p:GetWidth() - 2 * one, 1e-6)
    T.truthy(p.vignette:IsShown())
    T.falsy(p.shadow:IsShown(), "one shadow, its own")
    T.truthy(p.top:GetFrameLevel() > p:GetFrameLevel(), "the inner ring stays over its own band in the holder")
    T.truthy(p.model:GetFrameLevel() > p:GetFrameLevel())
    local r = own.outline:GetVertexColor()
    T.near(r, Style.BORDER[1], 1e-6, "in its frame's border color")
    -- The frame: nothing left behind.
    T.falsy(s.join.outline:IsShown() or s.join.band:IsShown() or s.join.shadow:IsShown(), "no band left on the frame")
    T.falsy(f.socket.gap:IsShown(), "no cut-back")
    T.falsy(f.socket.cast:IsShown(), "no cast shadow")
    T.falsy(s.opts.coveredEnd, "its rounded corners are back")
    T.eq(f.ringInset, 0); T.eq(f.ringReach, 0)
    T.falsy(f.socketJoinX)
    local _, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, p, "the level badge rides at the ring's foot")
    -- And back on the frame, with no reload.
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(own.outline:IsShown() or own.band:IsShown() or own.shadow:IsShown(), "its own ring is put away")
    T.truthy(s.join.outline:IsShown() and f.socket.gap:IsShown(), "the socket is back")
    T.eq(ns.Socket.Join(f), s.join)
end)

T.test("socket: a portrait on its own in Classic is the old ring", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.falsy(f.socketOn); T.truthy(f.portrait.shadow:IsShown())
    T.falsy(f.portrait.own and f.portrait.own.outline:IsShown())
end)

T.test("socket: a 3D model stays inside the inner ring", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    DUI:Set("UnitFrames", "player.portrait", "3d")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    local p = f.portrait
    local inner = p.ring:GetWidth() * UF.RING_OUTER / 2
    T.truthy(p.model:IsShown())
    T.truthy(p.model:GetWidth() * math.sqrt(2) / 2 <= inner + 1e-6, "its corners end under the ring, not over the band")
    local _, _, opening = UF.RingFiles("slim")
    T.truthy(p.rim:GetWidth() / 2 >= inner * (opening - 0.01) - 1e-6, "the bezel reaches the thin ring's opening")
end)

-- Nothing hanging under the player frame, so the socket's level tag has its edge.
local function nothingUnder(DUI)
    DUI:Set("UnitFrames", "playerCastbar.at", "above")
    DUI:Set("UnitFrames", "swing.enabled", false)
    stub.RunTimers()
end

T.test("socket: the level badge sits where the ring meets the bar's bottom edge", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", level = 60, health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    nothingUnder(DUI)
    UF.UpdateAll(f, true)
    local pt, rel, rp, x, y = f.status.icons.level:GetPoint(1)
    T.eq(pt, "CENTER"); T.eq(rel, f); T.eq(rp, "BOTTOMLEFT")
    T.near(x, f.socketJoinX, 1e-6); T.near(y, 0, 1e-6)
    T.truthy(x > 0, "on the bar, past its end")
    local badge = f.status.icons.level
    local R = f.portrait:GetWidth() / 2
    T.eq(badge.__texture, ns.UF.LEVEL_TAG_FILE, "a slanted tag")
    T.near(badge:GetWidth(), 0.7 * R, 1e-6); T.near(badge:GetHeight(), 0.4 * R, 1e-6)
    local Rb = f.portrait.mask:GetWidth() / 2 / ns.Socket.PICTURE
    local off = DUI.Pixel.Snap(f, Rb * ns.UF.PORTRAIT_OUT)
    T.near(x, 0.7 * R - off, 1e-6, "0.7 of the radius past the ring's middle (on a whole pixel)")
    T.rgb(badge.__vertex, { 1, 1, 1 }, "its own colors, untinted")
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    UF.UpdateAll(f, true)
    pt, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, f.portrait, "Classic keeps it at the ring's foot")
    T.eq(f.status.icons.level.__texture, DaylightUI.MEDIA .. "status-level.png", "and round")
end)

T.test("socket: the smallest portrait still meets the bar's edges, the tag on its join", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    nothingUnder(DUI)
    DUI:Set("UnitFrames", "player.portraitScale", 0.6)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(f.socketOn); T.truthy(f.socketJoinX)
    local _, rel = f.status.icons.level:GetPoint(1)
    T.eq(rel, f)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: the level tag stays on the join under a cast bar until moved by choice", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", level = 60, health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    local function spot()
        stub.RunTimers()
        UF.UpdateAll(f, true)
        local _, rel = f.status.icons.level:GetPoint(1)
        return rel
    end
    DUI:Set("UnitFrames", "playerCastbar.at", "below")
    T.eq(spot(), f, "a cast bar under the frame: still the tag on the join")
    T.eq(f.status.icons.level.__texture, UF.LEVEL_TAG_FILE, "the slanted tag, not the round badge")
    DUI:Set("UnitFrames", "player.levelPos", "foot")
    T.eq(spot(), f.portrait, "picked under the portrait")
    T.truthy(f.status.icons.level.__texture ~= UF.LEVEL_TAG_FILE, "round there")
    local t = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, level = 27 }
    DUI:Set("UnitFrames", "targetCastbar.at", "slide")
    stub.RunTimers()
    UF.UpdateAll(t, true)
    local _, trel = t.status.icons.level:GetPoint(1)
    T.eq(trel, t, "the target's sliding cast bar leaves the tag too")
end)

T.test("socket: aggro reddens the whole ring, outer band too, and leaves the bar's border", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    local s = DUI.Style.GetShell(f)
    local red = UF.THREAT_COLORS.aggro
    T.truthy(s.join.color, "the outer band goes red at once")
    T.near(s.join.color[1], red[1], 1e-6)
    T.truthy(f.socket.gapBand:IsShown(), "the band over the bar shows")
    T.rgb(f.socket.gapBand.__vertex, red, "and goes red with the rest of the ring")
    T.falsy(s.opts.bandColor, "the bar's border stays calm")
    wolf(nil)
    UF.UpdateThreat(f)
    T.falsy(s.join.color, "and comes back")
end)

T.test("socket: a secret tanking answer goes to the client for the band too", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    wolf(nil)
    UF.UpdateAll(f, true)
    UF.ApplyThreat(f, nil, stub.Secret(true))
    local j = DUI.Style.GetShell(f).join
    T.truthy(j.band.__vertexFromBoolean); T.truthy(j.flag ~= nil)
    UF.ApplyThreat(f, nil, nil)
    T.isnil(j.flag)
end)

T.test("socket: a portrait on its own goes red on its own ring, never on the frame it left", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.target
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    local s = DUI.Style.GetShell(f)
    T.truthy(f.portrait.own.color, "its own band is red")
    T.falsy(s.join and s.join.color, "nothing on the frame")
    T.falsy(s.opts.bandColor)
end)

T.test("socket: each frame's Portrait card has the look, for a portrait on its own too", function()
    local DUI, ns = login()
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(DUI:Get("UnitFrames", id .. ".portraitLook"), "socket", id)
    end
    DUI.OptionsPanel.Show("UnitFrames.player")
    DUI.OptionsPanel.SetTab("Portrait")   -- a tab's cards are made when it first shows
    local item
    for _, card in ipairs(DUI.OptionsPanel.PageFrame().cards) do
        for _, row in ipairs(card.rows) do
            if row.item.label == "Portrait look" then item = row.item end
        end
    end
    T.truthy(item, "a row on the Player page")
    local get = function(key) return DUI:Get("UnitFrames", key) end
    T.falsy(item.disabled(get))
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    T.falsy(item.disabled(get), "a portrait on its own picks its look too")
    DUI:Set("UnitFrames", "player.portrait", "none")
    T.truthy(item.disabled(get))
end)

T.test("upgrade step 23: a profile from before keeps the classic ring; a new one starts set into the frame", function()
    local _, ns = login()
    local p = { modules = { UnitFrames = { groupFrames = 20, target = { portraitLook = "socket" } } } }
    ns.UpgradeGroupFrames(p)
    local uf = p.modules.UnitFrames
    for _, id in ipairs({ "player", "target", "focus", "party", "arena" }) do
        T.eq(uf[id].portraitLook, "classic", id)
    end
    -- A player from several releases back runs every older step first, then this.
    p = { modules = { UnitFrames = { groupFrames = 12 } } }
    ns.UpgradeGroupFrames(p)
    T.eq(p.modules.UnitFrames.player.portraitLook, "classic")
    p = {}
    ns.UpgradeGroupFrames(p)
    T.isnil(p.modules.UnitFrames.player, "a new profile reads the default")
    local DUI = login()
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "socket")
end)

-- A player updating from before Socket portraits: their profile has run the
-- unit frames' upgrade steps up to 20.
local function returning(player)
    local DUI, ns = stub.Load({ module = true, before = function()
        DaylightUIDB = { version = "1.9.6", notesSeen = "1.9.6", installerSeen = true,
                         profileData = { ["DPS/Tank"] = { general = {}, positions = {},
                                         modules = { UnitFrames = { groupFrames = 20, player = player } } } } }
    end })
    stub.Dismiss()
    return DUI, ns
end

T.test("new portrait mode: a returning player is asked once, sees both looks, and keeps what they pick", function()
    local DUI, ns = returning()
    local S = ns.Socket
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic", "the upgrade kept the classic ring")
    T.truthy(S.ShouldAsk())
    S.Ask()
    local asking = DUI.Widgets.Asking()
    T.eq(asking.key, S.ASK_KEY)
    T.eq(asking.title, "New portrait mode")
    T.truthy(DaylightUIAsk.preview:IsShown(), "the box shows the two looks")
    local box = S.askBox
    T.truthy(box.frames.socket.socketOn, "one sample is set into its frame")
    T.falsy(box.frames.classic.socketOn, "the other is the classic ring")
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic", "showing it changes nothing")
    stub.Answer(true)
    for _, id in ipairs({ "player", "target", "focus", "party" }) do
        T.eq(DUI:Get("UnitFrames", id .. ".portraitLook"), "socket", id)
    end
    T.truthy(DUI.DB.Root().portraitLookAsked)
    T.falsy(S.ShouldAsk(), "never again on this account")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("new portrait mode: Keep Classic changes nothing; a new player is never asked; not in a fight", function()
    local DUI, ns = returning()
    ns.Socket.Ask()
    stub.Answer(false)
    T.eq(DUI:Get("UnitFrames", "player.portraitLook"), "classic")
    T.falsy(ns.Socket.ShouldAsk())
    local _, fresh = login()
    T.falsy(fresh.Socket.ShouldAsk(), "a new profile starts set into the frame")
    DUI, ns = returning()
    stub.EnterCombat()
    ns.Socket.Ask()
    T.isnil(stub.Asked(), "nothing opens in a fight")
    stub.LeaveCombat()
    stub.RunTimers()
    T.eq(stub.Asked(), ns.Socket.ASK_KEY, "it comes once the fight ends")
end)

T.test("socket: aggro stays on the ring when it detaches or re-attaches, and through a repaint", function()
    local DUI, ns = login()
    local UF, Style = ns.UF, DUI.Style
    local f = ns.frames.target
    wolf(3)
    UF.UpdateAll(f, true)
    UF.UpdateThreat(f)
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    T.truthy(f.portrait.own.color, "the ring on its own is still red")
    DUI:Set("UnitFrames", "target.portraitAt", "frame")
    stub.RunTimers()
    local s = Style.GetShell(f)
    T.truthy(s.join.color, "and red again back on the frame")
    UF.ApplyThreat(f, nil, stub.Secret(true))
    local picks = 0
    local pick = s.join.band.SetVertexColorFromBoolean
    s.join.band.SetVertexColorFromBoolean = function(...) picks = picks + 1; return pick(...) end
    Style.PaintShellColors(s)
    T.eq(picks, 1, "a repaint hands the secret flag to the client again")
end)

T.test("a light made on the portrait after it was first placed keeps its place over it", function()
    local DUI, ns = login()
    local UF = ns.UF
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local late = CreateFrame("Frame", nil, f.portrait)
    late:SetFrameLevel(f.portrait:GetFrameLevel() + 4)
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.eq(late:GetFrameLevel(), f.portrait:GetFrameLevel() + 4)
end)

T.test("new portrait mode: the two samples show a portrait even with the player's off", function()
    local _, ns = returning({ portrait = "none" })
    ns.Socket.Ask()
    T.eq(stub.Asked(), ns.Socket.ASK_KEY, "the target's classic ring still asks")
    T.truthy(ns.Socket.askBox.frames.socket.portrait:IsShown())
    T.truthy(ns.Socket.askBox.frames.classic.portrait:IsShown())
end)

T.test("socket: the border curves on into the bar the same at the top and the bottom", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local j = DUI.Style.GetShell(f).join
    for i = 1, 2 do
        T.truthy(j.bands[i]:IsShown(), "a fillet at the top and the bottom edge, one piece with its own edge")
        T.falsy(j.outlines[i]:IsShown())
        T.eq(j.bands[i].__texture, DUI.MEDIA .. "socket-fillet.png")
    end
    local s = DUI.Style.GetShell(f)
    T.falsy(s.lit:IsShown(), "no lit line on top that the bottom doesn't have")
    local _, _, _, _, top = j.bands[1]:GetPoint(1)
    local _, _, _, _, bottom = j.bands[2]:GetPoint(2)
    T.near(top, f:GetHeight() - bottom, 1e-6, "the same at the top and the bottom")
    T.truthy(f.socket.gapBand:IsShown(), "inside the bar the ring keeps its band")
    T.eq(f.socket.gapBand:GetVertexColor(), (j.band:GetVertexColor()), "in the band's color")
    DUI:Set("UnitFrames", "player.portraitShape", "square")
    stub.RunTimers()
    T.falsy(j.bands[1]:IsShown() or j.bands[2]:IsShown(), "square: a clean right angle, no fillet")
    T.truthy(f.socket.gapBand:IsShown(), "and its band all the way round")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.falsy(j.outlines[1]:IsShown() or j.bands[1]:IsShown(), "on its own, nothing left on the frame")
    T.truthy(DUI.Style.GetShell(f).lit:IsShown(), "and the frame's lit line is back")
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: a fillet's box follows the ring and the bar's edge", function()
    local _, ns = login()
    local S = ns.Socket
    local x0, x1, y0, y1 = S.FilletBox(1, 0.75)
    T.near(x0, 0.3735, 1e-3); T.near(x1, 1.0614, 1e-3); T.near(y0, 0.75, 1e-9); T.near(y1, 0.9276, 1e-3)
    T.falsy(S.FilletBox(0.7, 0.75), "no fillet without a join")
end)

T.test("socket: with a border as thin as the mock-up's the measurements are its own", function()
    local DUI, ns = login()
    DUI:Set("general", "borderPx", 5)
    stub.RunTimers()
    local f = ns.frames.player
    ns.UF.UpdateAll(f, true)
    local p, S = f.portrait, ns.Socket
    local Rb = DUI.Pixel.Snap(f, f:GetHeight() * ns.UF.PORTRAIT_SIZE * S.SIZE / 2)
    local one = DUI.Pixel.Px(f, 1)
    T.near(p.mask:GetWidth() / 2, math.min(0.755 * Rb, 0.785 * Rb - DUI.Pixel.Px(f, S.GAP_PX)), 1e-6, "the picture")
    T.near(p.ring:GetWidth() * S.RING_OUTER / 2, 0.875 * Rb, 0.002 * Rb, "the line's outside")
    local T_ = DUI.Pixel.Px(f, DUI.Style.BorderPx(f))
    T.near(p:GetWidth() / 2, 0.875 * Rb + T_, 0.002 * Rb, "the line, then the frame's whole border")
end)

T.test("new portrait mode: the two samples are the standard frame, not the player's own setup", function()
    local DUI, ns = returning({ portrait = "3d", portraitRing = "light", height = 60, nameOnBar = true })
    local box = ns.Sample.Looks(UIParent)
    box.Refresh(340)
    for _, key in ipairs({ "socket", "classic" }) do
        local f = box.frames[key]
        T.eq(f.portraitMode, ns.DEFAULTS.player.portrait, key .. ": the default picture")
        T.near(f:GetHeight(), ns.DEFAULTS.player.height, 1, key .. ": the default height, not the player's 60")
    end
    T.eq(DUI:Get("UnitFrames", "player.height"), 60, "the player's own settings untouched")
    T.falsy(box.frames.socket.status.icons.pvp:IsShown(), "no PvP badge on the looks")
    for _, key in ipairs({ "socket", "classic" }) do
        local f = box.frames[key]
        T.falsy((f.heals and f.heals:IsShown()) or (f.absorbs and f.absorbs:IsShown())
            or (f.overshield and f.overshield:IsShown()), key .. ": no heal or shield bars at the health's end")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: no bar of the frame draws over the ring, and it holds still while the portrait pops in", function()
    local DUI, ns = login()
    local f = ns.frames.target
    stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, threat = 3 }
    ns.UF.UpdateAll(f, true)
    local p = f.portrait
    for _, bar in ipairs({ f.health, f.power }) do
        if bar then T.truthy(bar:GetFrameLevel() < f.socket:GetFrameLevel(), "the bars sit under the ring's part over the bar") end
    end
    T.truthy(f.socket:GetFrameLevel() < p:GetFrameLevel(), "and the portrait, with its glow, over it")
    local _, _, _, x = f.socket.gap:GetPoint(1)
    ns.UF.PlacePortrait(f, 0.5)
    local _, _, _, x2 = f.socket.gap:GetPoint(1)
    T.eq(f.socket.gap:GetParent(), f.socket, "not on the portrait, which pops")
    T.near(x2, x, 1e-9, "unmoved mid-pop")
    ns.UF.PlacePortrait(f, 1)
end)

T.test("socket: square, no lit line on the bar to end at the square's side", function()
    local DUI, ns = login()
    DUI:Set("UnitFrames", "player.portraitShape", "square")
    stub.RunTimers()
    local f = ns.frames.player
    T.falsy(DUI.Style.GetShell(f).lit:IsShown())
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    stub.RunTimers()
    T.truthy(DUI.Style.GetShell(f).lit:IsShown(), "Classic keeps the frame's lit line")
end)

T.test("target of target, focus target and pet: a portrait when picked, off by default", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "HUNTER", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Stabby", isPlayer = true, class = "HUNTER", health = 5, maxHealth = 10 }
        stub.units.pet = { name = "Cat", isPlayer = false, reaction = 5, health = 5, maxHealth = 10 }
    end)
    for _, unit in ipairs({ "targettarget", "focustarget", "pettarget", "pet" }) do
        local f = ns.frames[unit]
        T.truthy(f.portrait, unit .. " has the pieces")
        T.eq(DUI:Get("UnitFrames", unit .. ".portrait"), "none", unit .. " off by default")
        T.falsy(DUI:Get("UnitFrames", unit .. ".showLevel"), "no level badge out of the blue")
    end
    local tot, pet = ns.frames.targettarget, ns.frames.pet
    ns.UF.UpdateAll(tot, true); ns.UF.UpdateAll(pet, true)
    T.falsy(tot.portrait:IsShown()); T.falsy(pet.portrait:IsShown())
    DUI:Set("UnitFrames", "targettarget.portrait", "class")
    DUI:Set("UnitFrames", "pet.portrait", "2d")
    stub.RunTimers()
    ns.UF.UpdateAll(tot, true); ns.UF.UpdateAll(pet, true)
    T.truthy(tot.portrait:IsShown(), "the class icon ring on the target of target")
    T.eq(tot.portrait.icon.__texture, DUI.MEDIA .. "class\\hunter.tga")
    T.truthy(pet.portrait:IsShown(), "the pet's face")
    T.truthy(tot.__hitRect[1] < 0 or tot.__hitRect[2] < 0, "the ring is clickable")
end)

-- Mid-fight the target and target of target showed the focus's face (a tank)
-- or the player's own. The client redraws its portrait images and says so
-- with PORTRAITS_UPDATED; a face not drawn again keeps what it left behind.
T.test("in a fight, every frame draws its own face again when the client redraws portraits", function()
    local TANK, HEAL, OGRE = "Player-1-TANK", "Player-1-HEAL", "Creature-0-OGRE"
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.focus = { name = "Tanky", guid = TANK, isPlayer = true, class = "WARRIOR", reaction = 5, health = 5, maxHealth = 10 }
        stub.units.target = { name = "Ogre", guid = OGRE, isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Healy", guid = HEAL, isPlayer = true, class = "PRIEST", reaction = 5, health = 5, maxHealth = 10 }
    end)
    -- The target keeps its default (an NPC's face, with NPC portraits off); the others show faces too.
    DUI:Set("UnitFrames", "portraits.npc", false)
    DUI:Set("UnitFrames", "focus.portrait", "2d")
    DUI:Set("UnitFrames", "targettarget.portrait", "2d")
    stub.RunTimers()
    local target, tot, focus = ns.frames.target, ns.frames.targettarget, ns.frames.focus
    stub.EnterCombat()
    -- Out of order, as a fight sends them.
    stub.FireEvent("UNIT_TARGET", "target")
    stub.FireEvent("PLAYER_FOCUS_CHANGED")
    stub.FireEvent("PLAYER_TARGET_CHANGED")
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "focus")
    stub.FireEvent("UNIT_PORTRAIT_UPDATE", "player")
    for _, f in ipairs({ target, tot, focus }) do T.truthy(f:IsShown() and f.portrait:IsShown(), f.unitToken .. " shows a portrait") end
    local function own(why)
        T.eq(target.portrait.icon.__portraitWho, OGRE, "the target's face " .. why)
        T.eq(tot.portrait.icon.__portraitWho, HEAL, "the target of target's face " .. why)
        T.eq(focus.portrait.icon.__portraitWho, TANK, "the focus's face " .. why)
    end
    own("after the swaps")
    for _, who in ipairs({ TANK, stub.PLAYER_GUID }) do
        stub.PortraitsReused(who)
        stub.FireEvent("PORTRAITS_UPDATED")
        own("once the client redrew portraits")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- At a UI scale like 0.71 on a 1080-line screen, the ring's middle sat half a
-- pixel off and its picture an odd number of pixels wide at some Portrait
-- sizes (100, 105, 110 %), so one side drew a pixel wider than the other.
T.test("the ring's middle and picture land on whole pixels at any portrait size and UI scale", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel = ns.UF, DUI.Pixel
    Pixel.Refresh()
    UIParent:SetScale(0.71)
    local f = ns.frames.player
    local p = f.portrait
    local function whole(v, what)
        local px = v / Pixel.Unit(f)
        T.near(px, math.floor(px + 0.5), 1e-3, what .. " is " .. px .. " px")
    end
    for _, look in ipairs({ "classic", "socket" }) do
        DUI:Set("UnitFrames", "player.portraitLook", look)
        for _, scale in ipairs({ 0.95, 1, 1.05, 1.1, 1.15, 1.2 }) do
            DUI:Set("UnitFrames", "player.portraitScale", scale)
            stub.RunTimers()
            UF.UpdateAll(f, true)
            local _, _, _, x, y = p:GetPoint(1)
            local label = look .. " at " .. scale
            whole(x, label .. ": the middle across")
            whole(y, label .. ": the middle up")
            -- Centered on a whole pixel, the ring's picture draws the same on both sides.
            local rp, rrel, rrp, rx, ry = p.ring:GetPoint(1)
            T.eq(rp, "CENTER"); T.eq(rrel, p); T.eq(rrp, "CENTER"); T.eq(rx, 0); T.eq(ry, 0)
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game on elites, rares and bosses: a thin sliver of the dragon showed
-- between the portrait ring and its glow on one side. The dragon's opening
-- must sit exactly on the ring's outer edge, on the same whole pixels, at any
-- Portrait size and UI scale. Rounding the dragon's own size moves its opening
-- off the ring by a fraction of a pixel.
T.test("the dragon's opening lands on the ring's own whole pixels at any size and UI scale", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel = ns.UF, DUI.Pixel
    local f = ns.frames.player
    local p = f.portrait
    DUI:Set("UnitFrames", "player.portraitDragon", true)
    for _, ui in ipairs({ 0.64, 0.71, 0.8, 0.9, 1 }) do
        UIParent:SetScale(ui)
        Pixel.Refresh()
        for _, look in ipairs({ "classic", "socket" }) do
            DUI:Set("UnitFrames", "player.portraitLook", look)
            for _, scale in ipairs({ 0.8, 0.9, 0.95, 1, 1.05, 1.1, 1.15, 1.2, 1.3 }) do
                DUI:Set("UnitFrames", "player.portraitScale", scale)
                stub.RunTimers()
                UF.UpdateAll(f, true)
                local label = look .. " at " .. scale .. ", UI scale " .. ui
                T.truthy(p.elite:IsShown(), label .. ": the dragon shows")
                -- Both pictures are centered on the portrait's middle.
                local ep, erel, erp, ex, ey = p.elite:GetPoint(1)
                T.eq(ep, "CENTER"); T.eq(erel, p); T.eq(erp, "CENTER"); T.eq(ex, 0); T.eq(ey, 0)
                local u = Pixel.Unit(f)
                local ring = p.ring:GetWidth() * UF.RING_OUTER / 2 / u
                local opening = p.elite:GetWidth() * UF.DRAGON_RING * UF.RING_OUTER / 2 / u
                T.near(opening, ring, 1e-3, label .. ": the dragon's opening is " .. opening
                    .. " px from the middle, the ring's edge " .. ring .. " px")
                if look == "classic" then
                    T.near(ring, math.floor(ring + 0.5), 1e-3, label .. ": the ring's edge on a whole pixel")
                end
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- Seen in game on elites and rares with the 2.0 look, at every Portrait size:
-- a thin light line between the ring and the dragon's dark outline. The 2.0
-- line ends right at the dragon's opening with no dark edge of its own, so
-- the dragon's metal just past the opening sat beside it, and the client's
-- texture filtering drew it as a line of its own. The classic band has a
-- dark outline out to a little further, which hid it there. So the dragon
-- must be dark outline from its opening to a pixel past the thinnest ring's
-- edge: whichever ring sits on top, only outline shows beside it.
T.test("the dragon is dark outline wherever it meets any portrait ring", function()
    local _, ns = login()
    local UF, Socket = ns.UF, ns.Socket
    local png = require("png")
    local function file(path) return "Media/" .. path:match("([^\\/]+)$") end
    -- How far out a picture's opaque part reaches, as a share of its half-size.
    local function reach(img, scale)
        local c, far = img.width / 2, 0
        for y = 0, img.height - 1 do
            for x = 0, img.width - 1 do
                local _, _, _, a = img:get(x, y)
                if a >= 128 then
                    local r = math.sqrt((x + 0.5 - c) ^ 2 + (y + 0.5 - c) ^ 2) / (c * scale)
                    if r > far then far = r end
                end
            end
        end
        return far
    end
    local edges, thinnest = {}, math.huge
    for _, width in ipairs({ "thin", "normal", "thick" }) do
        for _, line in ipairs({ true, false }) do
            local band = UF.RingFiles(width, line)
            edges[#edges + 1] = file(band)
        end
        edges[#edges + 1] = file((Socket.RingFiles(width)))
    end
    for _, path in ipairs(edges) do
        local e = reach(png.read(path), 1)
        T.truthy(e >= UF.RING_OUTER - 0.01, path .. " covers the dragon's opening (reaches " .. e .. ")")
        thinnest = math.min(thinnest, e)
    end
    -- The 2.0 line's outer edge is about 30 screen pixels from the middle at
    -- 100%, where it is 0.6 of the art's half-size: 0.02 more is a whole pixel.
    local dark = thinnest + 0.02
    local dragon = png.read(file(UF.DRAGON_FILE))
    local c = dragon.width / 2
    local bad, first = 0, nil
    for y = 0, dragon.height - 1 do
        for x = 0, dragon.width - 1 do
            local r, g, b, a = dragon:get(x, y)
            -- In the ring's terms: the ring fills DRAGON_RING of the dragon.
            local at = math.sqrt((x + 0.5 - c) ^ 2 + (y + 0.5 - c) ^ 2) / (c * UF.DRAGON_RING)
            if a >= 40 and at < dark and r + g + b >= 240 then
                bad = bad + 1
                first = first or string.format("(%d, %d) at %.3f: %d %d %d", x, y, at, r, g, b)
            end
        end
    end
    T.eq(bad, 0, "light dragon pixels inside " .. dark .. " of the ring's half-size, first " .. tostring(first))
end)

-- Seen in game: specks of bright color sat in the socket's black gap round
-- many class icons. The gap was a share of the ring's size, under one screen
-- pixel at normal sizes, so the picture's soft cut edge lay over it and the
-- bright parts of the art showed there. The gap must be whole pixels wide.
T.test("socket: the picture keeps two screen pixels of black from the ring's line", function()
    local DUI, ns = login(function()
        stub.physW, stub.physH = 2560, 1080
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Pixel, Socket = ns.UF, DUI.Pixel, ns.Socket
    Pixel.Refresh()
    local function gapPx(f, what)
        local p = f.portrait
        T.truthy(f.socketOn, what .. ": the socket look is on")
        local s = p.shapeArt and UF.SQUARE or 1
        local ratio = Socket.RING_WIDTHS[DUI:Get("UnitFrames", "player.portraitRingWidth")]
        local lineInside = p.ring:GetWidth() / 2 * UF.RING_OUTER * ratio * s
        local picture = p.mask:GetWidth() / 2
        local gap = (lineInside - picture) / Pixel.Unit(f)
        T.truthy(gap >= 2 - 1e-3, what .. ": the black gap is " .. gap .. " px")
        -- Seen in game after that: a ring of bright specks still sat on the
        -- picture's edge. The dark shading over the picture was cut by the
        -- same round mask, so the picture's soft edge pixels were shaded
        -- less than the pixels just inside them. The shading reaches past the
        -- picture's edge into the black, and never onto the line.
        local shade = p.vignetteMask:GetWidth() / 2
        T.near(p.vignette:GetWidth() / 2, shade, 1e-6, what .. ": the shading fills its mask")
        local past = (shade - picture) / Pixel.Unit(f)
        T.truthy(past >= 2 - 1e-3, what .. ": the shading reaches " .. past .. " px past the picture")
        T.truthy(shade <= lineInside + 1e-6, what .. ": the shading stays inside the line")
    end
    for _, ui in ipairs({ 0.71, 1 }) do
        UIParent:SetScale(ui)
        for _, shape in ipairs({ "round", "square" }) do
            for _, width in ipairs({ "thin", "normal", "thick" }) do
                for _, size in ipairs({ 0.6, 1, 1.5 }) do
                    DUI:Set("UnitFrames", "player.portraitShape", shape)
                    DUI:Set("UnitFrames", "player.portraitRingWidth", width)
                    DUI:Set("UnitFrames", "player.portraitScale", size)
                    stub.RunTimers()
                    local f = ns.frames.player
                    UF.UpdateAll(f, true)
                    gapPx(f, "player, " .. shape .. ", " .. width .. " at " .. size .. ", UI scale " .. ui)
                end
            end
        end
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- A player's ask: with the portrait on its own, a right click on it opened
-- nothing; only the health bar opened the unit's menu.
T.test("a portrait on its own targets and opens the unit's menu, and follows its holder", function()
    local DUI, ns = login()
    stub.RunTimers()
    local f = ns.frames.target
    T.isnil(f.portraitClick, "nothing made while the portrait sits on the frame")
    DUI:Set("UnitFrames", "target.portraitAt", "free")
    stub.RunTimers()
    local b, h = f.portraitClick, f.portraitHolder
    T.truthy(b, "a click button over the portrait")
    T.eq(b:GetParent(), f, "inside the secure frame, so it shows with the unit")
    T.truthy(b:IsProtected())
    T.eq(b:GetAttribute("useparent-unit"), true)
    T.eq(b:GetAttribute("*type1"), "target")
    T.eq(b:GetAttribute("*type2"), "togglemenu")
    local _, rel = b:GetPoint(1)
    T.truthy(rel ~= h, "never anchored to the holder")
    T.near(b:GetWidth() * b:GetEffectiveScale(), h:GetWidth() * h:GetEffectiveScale())
    -- Moved in unlock mode: the click goes along.
    DUI.DB.Positions()[ns.UF.PORTRAIT_FREE.target] = { 300, -50 }
    DUI.Movers.Apply(ns.UF.PORTRAIT_FREE.target)
    stub.RunTimers()
    local hp, hrel, hrp, hx, hy = h:GetPoint(1)
    local bp, brel, brp, bx, by = b:GetPoint(1)
    T.eq(bp, hp); T.eq(brel, hrel); T.eq(brp, hrp)
    local k = h:GetEffectiveScale() / b:GetEffectiveScale()
    T.near(bx, hx * k); T.near(by, hy * k)
    -- In a fight a move waits, nothing protected is touched.
    stub.EnterCombat()
    DUI.DB.Positions()[ns.UF.PORTRAIT_FREE.target] = { 100, 0 }
    DUI.Movers.Apply(ns.UF.PORTRAIT_FREE.target)
    stub.LeaveCombat()
    stub.RunTimers()
    _, _, _, bx = b:GetPoint(1)
    T.near(bx, (select(4, h:GetPoint(1))) * k)  -- caught up after the fight
    DUI:Set("UnitFrames", "target.portraitAt", "frame")
    stub.RunTimers()
    T.falsy(b:IsShown(), "back on the frame, the frame's own click is enough")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- How far in from the frame's outer end a bar's side starts, following its
-- anchors back to the frame (the target's health hangs off the separator).
local function sideGap(f, region, side)
    for i = 1, region:GetNumPoints() do
        local pt, rel, rp, x = region:GetPoint(i)
        if pt:find(side) and rp:find(side) then
            local gap = side == "LEFT" and x or -x
            if rel == f then return gap end
            return gap + sideGap(f, rel, side)
        end
    end
    error("no " .. side .. " point")
end

-- The ring's outline, measured from the frame's outer end, on the row y up from
-- the frame's bottom. A square or angled portrait has a straight inner side.
local function ringEdge(f, y, square)
    local half = (f.ringInset + f.ringReach) / 2
    local off = (f.ringReach - f.ringInset) / 2
    local dy = math.abs(y - (f:GetHeight() / 2 + (f.portraitY or 0)))
    if dy >= half then return 0 end
    if square then return half - off end
    return math.sqrt(half * half - dy * dy) - off
end

T.test("a portrait never hides the end of the health or power bar", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", reaction = 2, health = 5, maxHealth = 10, power = 1, maxPower = 2 }
        stub.units.focus = { name = "Wolf", reaction = 2, health = 5, maxHealth = 10, power = 1, maxPower = 2 }
    end)
    for _, look in ipairs({ "socket", "classic" }) do
        for _, shape in ipairs({ "round", "square", "angled" }) do
            for _, id in ipairs({ "player", "target", "focus" }) do
                DUI:Set("UnitFrames", id .. ".portraitLook", look)
                DUI:Set("UnitFrames", id .. ".portraitShape", shape)
                DUI:Set("UnitFrames", id .. ".healthTextPos", "center")
                stub.RunTimers()
                local f = ns.frames[id]
                local what = look .. " " .. shape .. " " .. id
                T.truthy(f.portrait:IsShown() and f.ringInset > 0, what .. ": the ring sits on the frame")
                local side = f.spec.slant == "left" and "RIGHT" or "LEFT"
                local H, T0 = f:GetHeight(), -select(5, f.health:GetPoint(1))
                local ph = f.power:GetHeight() + f.separator:GetHeight()
                -- Each bar starts where the ring's outline crosses the bar's
                -- edge farthest from the ring's middle: its empty end is the
                -- first thing past the ring, and a full bar still meets it.
                local sq = shape ~= "round"
                local function starts(y0, y1)
                    return math.max(T0, math.min(ringEdge(f, y0, sq), ringEdge(f, y1, sq)))
                end
                T.near(sideGap(f, f.health, side), starts(T0 + ph, H - T0), 0.6,
                    what .. ": the health bar starts at the ring")
                T.near(sideGap(f, f.power, side), starts(T0, T0 + f.power:GetHeight()), 0.6,
                    what .. ": the power bar starts at the ring")
                -- Less than a few pixels of either bar is left under the ring.
                T.truthy(ringEdge(f, (T0 + ph + H - T0) / 2, sq) - sideGap(f, f.health, side) < 4.5,
                    what .. ": next to nothing of the health bar hides under the ring")
                -- Centered health text sits on the bar, so it is centered on
                -- what shows.
                local pt, rel = f.percentText:GetPoint(1)
                T.eq(pt, "CENTER"); T.eq(rel, f.health)
                -- The empty part still reaches the border under the ring, so
                -- the frame looks as it did.
                T.near(sideGap(f, DUI.Style.BarBack(f.health), side), T0, 0.01,
                    what .. ": the health bar's empty part runs on under the ring")
                T.near(sideGap(f, f.separator, side), T0, 0.01, what .. ": the line between the bars runs on under the ring")
            end
        end
    end
    -- Ribbon: the ring covers the power line under the frame too.
    DUI:Set("UnitFrames", "player.portraitLook", "socket")
    DUI:Set("UnitFrames", "player.portraitShape", "round")
    ns.SetStyle("look.style", "ribbon")
    stub.RunTimers()
    local f = ns.frames.player
    local line = f.line
    T.truthy(line:IsShown(), "Ribbon hangs the power line")
    local _, _, _, lx, ly = line.set.power:GetPoint(1)
    -- The line hangs gap below the frame: its top and bottom rows in the frame's terms.
    local gap = -select(5, line:GetPoint(1))
    local edge = math.min(ringEdge(f, -gap + ly, false), ringEdge(f, -gap - line:GetHeight() - ly, false))
    T.truthy(edge > -ly, "the ring reaches over the line's end")
    T.near(lx, edge, 0.6, "Ribbon's power line starts at the ring")
    local T0 = -select(5, f.health:GetPoint(1))
    T.near(sideGap(f, f.health, "LEFT"), math.min(ringEdge(f, f:GetHeight() - T0, false), ringEdge(f, T0, false)), 0.6,
        "Ribbon's health starts at the ring")
    T.near(sideGap(f, DUI.Style.BarBack(line.set.power), "LEFT"), -ly, 0.01, "the line's empty part runs on under the ring")
    ns.SetStyle("look.style", "daylight")
    stub.RunTimers()
    -- On its own, the portrait leaves the bars their whole length.
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers()
    T.near(sideGap(f, f.health, "LEFT"), -select(5, f.health:GetPoint(1)), 0.01, "a portrait on its own")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("socket: the ring's join and its cut in the bar wear General's border color", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF, Style = ns.UF, DUI.Style
    local red, blue = { 0.9, 0.1, 0.1 }, { 0.1, 0.2, 0.9 }
    DUI:Set("general", "borderColor", "custom")
    DUI:Set("general", "borderCustom", red)
    DUI:Set("general", "shadowColor", "custom")
    DUI:Set("general", "shadowCustom", blue)
    stub.RunTimers()
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local j = Style.GetShell(f).join
    T.truthy(f.socketOn)
    T.rgb({ j.outline:GetVertexColor() }, red, "the join's outline")
    T.rgb({ j.shadow:GetVertexColor() }, blue, "the join's shadow")
    T.rgb({ f.socket.gap:GetVertexColor() }, red, "the ring's cut inside the bar")
end)

T.test("socket: the picture's edge shading can be switched off, on every frame with a portrait", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
        stub.units.target = { name = "Wolf", isPlayer = false, reaction = 2, health = 5, maxHealth = 10 }
        stub.units.targettarget = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    -- Every frame that can wear the 2.0 look has the switch, on by default,
    -- so a profile that never touched it keeps the shading.
    local frames = 0
    for key, d in pairs(ns.DEFAULTS) do
        if type(d) == "table" and d.portraitLook ~= nil then
            T.eq(d.portraitShade, true, key .. " has the switch, on")
            frames = frames + 1
        end
    end
    T.truthy(frames >= 8, "player, target, focus, party, the small frames")
    DUI:Set("UnitFrames", "targettarget.portrait", "class")
    stub.RunTimers()
    local f, tgt, tot = ns.frames.player, ns.frames.target, ns.frames.targettarget
    for _, x in ipairs({ f, tgt, tot }) do UF.UpdateAll(x, true) end
    for _, x in ipairs({ f, tgt, tot }) do
        T.truthy(x.socketOn and x.portrait.vignette:IsShown(), x.unitToken .. " shaded as before")
    end
    -- One frame off leaves the others alone.
    DUI:Set("UnitFrames", "player.portraitShade", false)
    DUI:Set("UnitFrames", "targettarget.portraitShade", false)
    stub.RunTimers()
    for _, x in ipairs({ f, tgt, tot }) do UF.UpdateAll(x, true) end
    T.falsy(f.portrait.vignette:IsShown(), "the player's picture unshaded")
    T.falsy(tot.portrait.vignette:IsShown(), "the target of target's too")
    T.truthy(tgt.portrait.vignette:IsShown(), "the target keeps its own")
    T.truthy(f.socketOn and f.socket.gap:IsShown(), "the rest of the 2.0 look stays")
    -- A portrait on its own, and back on the frame, keeps the pick.
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    stub.RunTimers(); UF.UpdateAll(f, true)
    T.truthy(f.portraitFree and f.socketOn)
    T.falsy(f.portrait.vignette:IsShown(), "on its own too")
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    DUI:Set("UnitFrames", "player.portraitShade", true)
    stub.RunTimers(); UF.UpdateAll(f, true)
    T.truthy(f.portrait.vignette:IsShown(), "switched back on, it returns")
    -- The party's tiles take theirs.
    DUI:Set("UnitFrames", "party.portraitShade", false)
    stub.RunTimers()
    local h = ns.Party.group.header
    local b = CreateFrame("Button", "DaylightUIPartyHeaderUnitButton1", h)
    b:SetAttribute("unit", "party1")
    stub.units.party1 = { name = "Funs", isPlayer = true, class = "WARRIOR", health = 5, maxHealth = 10 }
    h.initialConfigFunction(h, b:GetName())
    UF.UpdateAll(b, true)
    T.truthy(b.portrait:IsShown() and b.socketOn, "a party tile in the 2.0 look")
    T.falsy(b.portrait.vignette:IsShown(), "unshaded")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own can have its own fade", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local function run() for _ = 1, 120 do stub.RunOnUpdate(DUI.Fade.driver, 1 / 60) end end
    local function settle(secs)
        stub.Advance(secs or 3)
        stub.RunTimers()
        DUI.Fade.Step()
        run()
    end
    local function alpha(fr) return fr:GetAlpha() end
    local f = ns.frames.player
    local h = f.portraitHolder
    T.eq(DUI:Get("UnitFrames", "player.portraitOwnFade"), false, "off by default: it fades with the frame, as before")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.alpha", 0)
    DUI:Set("UnitFrames", "player.fade.delay", 0)
    settle()
    T.eq(alpha(f), 0, "the frame fades")
    T.eq(alpha(h), 0, "its own fade off: the portrait goes with it")

    -- Its own fade on, set to never fade: it stays while the frame is faded.
    DUI:Set("UnitFrames", "player.portraitOwnFade", true)
    settle()
    T.eq(alpha(f), 0, "the frame still fades")
    T.eq(alpha(h), 1, "the portrait keeps its own fade")

    -- The other way round: the frame stays, the portrait fades by its own rules.
    DUI:Set("UnitFrames", "player.fade.mode", "never")
    DUI:Set("UnitFrames", "player.portraitFade.mode", "always")
    DUI:Set("UnitFrames", "player.portraitFade.alpha", 0.3)
    DUI:Set("UnitFrames", "player.portraitFade.delay", 0)
    settle()
    T.eq(alpha(f), 1, "the frame stays")
    T.near(alpha(h), 0.3, 0.01, "the portrait rests at its own faded opacity")

    -- The frame's full health wait is the frame's: it doesn't hold the portrait.
    DUI:Set("UnitFrames", "player.fade.mode", "always")
    DUI:Set("UnitFrames", "player.fade.fullHealth", true)
    settle()
    T.near(alpha(h), 0.3, 0.01, "hurt, the frame waits; the portrait follows its own fade")

    -- Off again: back with the frame.
    DUI:Set("UnitFrames", "player.fade.fullHealth", false)
    DUI:Set("UnitFrames", "player.portraitOwnFade", false)
    settle()
    T.eq(alpha(h), alpha(f), "back to fading with the frame")

    -- On the frame, its own fade does nothing: the portrait is part of the frame.
    DUI:Set("UnitFrames", "player.portraitOwnFade", true)
    DUI:Set("UnitFrames", "player.portraitAt", "frame")
    settle()
    T.eq(f.portrait:GetParent(), f)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait's own fade card shows only while the portrait is on its own", function()
    local DUI, ns = login()
    stub.RunTimers()
    for _, unit in ipairs({ "player", "target", "focus" }) do
        local page = DUI.Options.FindRow("UnitFrames", unit .. ".portraitAt").page
        local row, card
        for _, g in ipairs(page.groups) do
            for _, item in ipairs(g.items or {}) do
                if item.key == unit .. ".portraitOwnFade" then row, card = item, g end
            end
        end
        T.truthy(row, unit .. ": the switch is there")
        T.eq(card.label, "Portrait fade")
        local function anyShown()
            for _, item in ipairs(card.items) do
                if not DUI.Options.IsHidden(page, item) then return true end
            end
            return false
        end
        T.falsy(anyShown(), unit .. ": hidden while the portrait sits on the frame")
        DUI:Set("UnitFrames", unit .. ".portraitAt", "free")
        T.truthy(anyShown(), unit .. ": shown once it's on its own")
    end
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("a portrait on its own can join a fade group, own fade switch on or off", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 10, maxHealth = 10, level = 20 }
    end)
    stub.RunTimers()
    local F = DUI.Fade
    local function run() for _ = 1, 120 do stub.RunOnUpdate(F.driver, 1 / 60) end end
    local function settle()
        stub.Advance(3)
        stub.RunTimers()
        F.Step()
        run()
    end
    local f, h = ns.frames.player, ns.frames.player.portraitHolder
    local id = F.NewGroup("Faces")
    local member = "UnitFrames:player.portraitFade"
    local function offered() for _, k in ipairs((F.AddMenu(id))) do if k == member then return true end end return false end
    T.falsy(offered(), "on the frame: not offered")
    DUI:Set("UnitFrames", "player.portraitAt", "free")
    T.truthy(offered(), "on its own: offered, its own fade switch still off")
    T.eq(select(2, F.AddMenu(id))[member], "Player portrait")

    -- The frame never fades; the group fades away.
    settle()
    F.JoinGroup(id, member)
    local list = DUI:Get("general", "fadeGroups")
    for _, g in ipairs(list) do
        if g.id == id then g.fade.mode, g.fade.alpha, g.fade.delay, g.fade.mouseover = "always", 0, 0, false end
    end
    DUI:Set("general", "fadeGroups", list)
    settle()
    T.eq(f:GetAlpha(), 1, "the frame keeps its own fade")
    T.eq(h:GetAlpha(), 0, "the portrait fades with its group")

    F.LeaveGroup(id, member)
    settle()
    T.eq(h:GetAlpha(), 1, "out of the group: back with its frame")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("classic ring on a thick border: the corner caps it covers don't draw over it, its glow sits centered", function()
    local DUI, ns = login()
    local UF, Style = ns.UF, DUI.Style
    -- A player's party: a hairline classic ring on a 7 px border rounded 10 px,
    -- its own soft glow. The caps sit inside the border, so the ring covered
    -- them, yet they drew over the class icon at the frame's end.
    DUI:Set("UnitFrames", "player.portraitLook", "classic")
    DUI:Set("UnitFrames", "player.portraitRingWidth", "hairline")
    DUI:Set("UnitFrames", "player.portraitScale", 0.95)
    DUI:Set("UnitFrames", "player.portraitX", -1)
    DUI:Set("UnitFrames", "player.height", 36)
    DUI:Set("UnitFrames", "player.shell.own", true)
    DUI:Set("UnitFrames", "player.shell.borderPx", 7)
    DUI:Set("UnitFrames", "player.shell.cornerPx", 10)
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "soft")
    stub.RunTimers()
    local f = ns.frames.player
    UF.UpdateAll(f, true)
    local s = Style.GetShell(f)
    T.truthy(s.over and s.over:GetFrameLevel() > f.portrait:GetFrameLevel(), "the caps are over the ring")
    local inner = f.spec.slant == "left" and "RIGHT" or "LEFT"
    for key, cap in pairs(s.fillet) do
        if string.find(key, inner) then T.falsy(cap:IsShown(), key .. ": hidden under the ring") end
    end
    -- The glow reaches as far past the ring at the top as at the bottom.
    local p = f.portrait
    T.truthy(p.shadow:IsShown())
    local _, _, _, x, y = p.shadow:GetPoint(1)
    T.eq(x, 0); T.eq(y, 0, "centered on the ring")
    -- Its dark shadow keeps the drop.
    DUI:Set("UnitFrames", "player.glowPortrait.glowPart", "off")
    DUI:Set("UnitFrames", "player.portraitShadowFixed", true)
    stub.RunTimers()
    UF.UpdateAll(f, true)
    T.truthy(p.shadow:IsShown())
    _, _, _, x, y = p.shadow:GetPoint(1)
    T.eq(y, -1, "a shadow falls a pixel down")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

-- No background: the picture floats on its own, no ring, backing or crop.
local function bare(DUI, extra)
    DUI:Set("UnitFrames", "player.portraitLook", "bare")
    for key, v in pairs(extra or {}) do DUI:Set("UnitFrames", "player." .. key, v) end
    stub.RunTimers()
end

T.test("no background: icon floats, no ring, backing or crop", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local f, p = ns.frames.player, ns.frames.player.portrait
    bare(DUI)
    ns.UF.UpdateAll(f, true)
    T.truthy(p:IsShown())
    T.falsy(f.socketOn, "not set into the frame's border")
    T.falsy(p.ring:IsShown(), "no ring")
    T.falsy(p.disc:IsShown(), "no dark backing")
    T.falsy(p.shadow:IsShown(), "no ring shadow")
    T.eq(p.icon:GetNumMaskTextures(), 0, "not cropped")
    T.truthy(p.noRing, "aggro goes to the frame's border")
    T.near(p.icon:GetWidth(), p:GetWidth(), 0.01, "as big as the ring was")
    T.truthy(p.drop and p.drop:IsShown(), "a drop shadow by default")
    T.eq(p.drop.__texture, p.icon.__texture)
    T.falsy(p.backGlow and p.backGlow:IsShown(), "no glow by default")
    -- Back to 2.0 brings everything back.
    DUI:Set("UnitFrames", "player.portraitLook", "socket")
    stub.RunTimers()
    ns.UF.UpdateAll(f, true)
    T.truthy(f.socketOn)
    T.truthy(p.disc:IsShown())
    T.eq(p.icon:GetNumMaskTextures(), 1, "cropped again")
    T.falsy(p.drop:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no background: Portrait size and nudges still size and move it", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local f, p = ns.frames.player, ns.frames.player.portrait
    bare(DUI)
    ns.UF.UpdateAll(f, true)
    local w = p.icon:GetWidth()
    local _, _, _, x0, y0 = p:GetPoint(1)
    bare(DUI, { portraitScale = 1.5, portraitX = -10, portraitY = 6 })
    ns.UF.UpdateAll(f, true)
    T.truthy(p.icon:GetWidth() > w * 1.4, "bigger with the slider")
    local _, _, _, x1, y1 = p:GetPoint(1)
    T.truthy(x1 ~= x0 and y1 > y0, "nudged")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no background: the glow switch shows a glow in the ring color, the shadow switch hides the shadow", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local f, p = ns.frames.player, ns.frames.player.portrait
    bare(DUI, { portraitGlow = true, portraitDrop = false, portraitRing = "light" })
    ns.UF.UpdateAll(f, true)
    T.truthy(p.backGlow and p.backGlow:IsShown(), "glow on")
    T.falsy(p.drop and p.drop:IsShown(), "shadow off")
    local r, g, b = p.backGlow:GetVertexColor()
    local rr, rg, rb = p.ring:GetVertexColor()
    T.near(r, rr, 0.01); T.near(g, rg, 0.01); T.near(b, rb, 0.01)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("no background: a 2D face keeps its crop, a 3D model has no bezel", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local f, p = ns.frames.player, ns.frames.player.portrait
    bare(DUI, { portrait = "2d" })
    ns.UF.UpdateAll(f, true)
    T.eq(p.icon:GetNumMaskTextures(), 1, "the game's face has its background baked in")
    T.falsy(p.disc:IsShown())
    T.falsy(p.drop and p.drop:IsShown(), "no icon-shaped shadow on a square face")
    bare(DUI, { portrait = "3d" })
    ns.UF.UpdateAll(f, true)
    T.truthy(p.model:IsShown())
    T.falsy(p.rim:IsShown())
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("DaylightUI no background: its own class icon style, with no circle behind the art", function()
    local DUI, ns = login(function()
        stub.units.player = { name = "Stabby", isPlayer = true, class = "ROGUE", health = 5, maxHealth = 10 }
    end)
    local UF = ns.UF
    local _, order = UF.IconStyleChoices()
    local found
    for _, k in ipairs(order) do if k == "daylightbare" then found = true end end
    T.truthy(found, "in the menu with no icon pack installed")
    T.eq(UF.ClassIconName("daylightbare"), "DaylightUI no background")
    T.eq((UF.ClassIcon("ROGUE", "daylightbare")), DUI.MEDIA .. "class\\bare\\rogue.tga")
    T.eq((UF.ClassIcon("ROGUE", "daylight")), DUI.MEDIA .. "class\\rogue.tga", "the old set is untouched")
    T.eq((UF.ClassIcon("ROGUE", "daylight", { ROGUE = "daylightbare" })), DUI.MEDIA .. "class\\bare\\rogue.tga", "a per-class pick")
    DUI:Set("UnitFrames", "player.portrait", "class")
    DUI:Set("UnitFrames", "portraits.icons", "daylightbare")
    local f = ns.frames.player
    ns.UF.UpdateAll(f, true)
    T.eq(f.portrait.icon.__texture, DUI.MEDIA .. "class\\bare\\rogue.tga", "the frame draws it")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("DaylightUI no background: its own NPC icon set, mirrored sheet too", function()
    local DUI, ns = login()
    local UF = ns.UF
    local values, order = UF.NpcLookChoices()
    T.eq(values.daylightbare, "DaylightUI no background")
    T.eq(order[2], "daylightbare")
    local set = UF.NpcIconSet("daylightbare")
    T.eq(set.friendly, DUI.MEDIA .. "npc\\bare\\friendly.png")
    T.eq(set.foes, DUI.MEDIA .. "npc\\bare\\sheet.png")
    T.eq(set.foesMirror, DUI.MEDIA .. "npc\\bare\\sheet-flip.png")
    T.eq(UF.NpcIconSet("daylight").foes, DUI.MEDIA .. "npc\\sheet.png", "the old set is untouched")
end)
