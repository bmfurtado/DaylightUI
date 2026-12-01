-- The game's windows inside the play area (General > Size > Play area).
--
-- The game lays its panels (character, spellbook, collections, a vendor...)
-- out between two edges, kept as attributes on UIPanelLayoutFrame:
--
--   LEFT_OFFSET (16)          where the first panel starts; the center and
--                             right spots are worked out from it on each layout.
--   RIGHT_OFFSET_BUFFER (80)  kept free at the screen's right edge. Every "does
--                             another panel fit" check measures up to it.
--
-- With a narrower play area both move in by the area's inset, so the game does
-- all of its own layout (spacing, pushing, closing what no longer fits) inside
-- the area. Daylight UI's own windows stand where the game put the window they
-- replace, so they follow, and Win.Room keeps to the same edges (Dock.Span).
--
-- An attribute keeps the taint of whoever wrote it, and the game's next
-- ShowUIPanel would read it back and run tainted. So the two are written by a
-- secure handler's snippet: addon code only sets an attribute on Daylight UI's
-- own handler frame, and the snippet's writes are the game's.
--
-- On Full screen nothing is ever written: the dock is the game's (or another
-- addon's), exactly as without this file. Out of combat only.

local _, DUI = ...
local Movers = DUI.Movers

local Dock = {}
DUI.Dock = Dock

-- The game's own two values (UIPanelLayoutFrame.lua), for telling how far a
-- dock was moved in, by Daylight UI or by anyone else.
Dock.GAME_LEFT, Dock.GAME_BUFFER = 16, 80
Dock.NAME = "DaylightUIDock"

local function plain(v) return type(v) == "number" and v == v and not DUI.IsSecret(v) end

function Dock.Host()
    local host = _G.UIPanelLayoutFrame
    if type(host) == "table" and type(host.GetAttribute) == "function" then return host end
end

-- The dock's two values as the layout frame holds them now.
function Dock.Read()
    local host = Dock.Host()
    if not host then return nil end
    local left, buffer = host:GetAttribute("LEFT_OFFSET"), host:GetAttribute("RIGHT_OFFSET_BUFFER")
    if plain(left) and plain(buffer) then return left, buffer end
end

-- self is the handler; "host" is the layout frame. Names starting with "_"
-- (the snippet itself) never get here.
Dock.SNIPPET = [=[
    if name ~= "dock" or type(value) ~= "string" then return end
    local host = self:GetFrameRef("host")
    local left, buffer = strsplit(",", value)
    left, buffer = tonumber(left), tonumber(buffer)
    if not (host and left and buffer) then return end
    host:SetAttribute("LEFT_OFFSET", left)
    host:SetAttribute("RIGHT_OFFSET_BUFFER", buffer)
]=]

-- Made the first time there is something to write, out of combat.
local function driver(host)
    if Dock.driver then return Dock.driver end
    local ok, d = DUI.SafeReturn(CreateFrame, "Frame", Dock.NAME, nil, "SecureHandlerAttributeTemplate")
    if not (ok and type(d) == "table") then return nil end
    SecureHandlerSetFrameRef(d, "host", host)
    d:SetAttribute("_onattributechanged", Dock.SNIPPET)
    Dock.driver = d
    return d
end

-- What the dock should be: the game's own values (as found before the first
-- write), each moved in by the play area's inset.
function Dock.Wanted()
    local home = Dock.home
    if not home then return nil end
    local inset = Movers.Inset()
    if not plain(inset) then return nil end
    return home[1] + inset, home[2] + inset
end

local function near(a, b) return math.abs(a - b) < 0.05 end

function Dock.Apply()
    if InCombatLockdown() then
        DUI.AfterCombat(Dock.Apply, "dock")
        return
    end
    local left, buffer = Dock.Read()
    if not left then return end
    local inset = Movers.Inset()
    if not plain(inset) then return end
    -- Nothing to do on Full screen until something was written.
    if not Dock.home then
        if inset <= 0 then return end
        Dock.home = { left, buffer }
    end
    local wantLeft, wantBuffer = Dock.Wanted()
    if not wantLeft or (near(left, wantLeft) and near(buffer, wantBuffer)) then return end
    local d = driver(Dock.Host())
    if not d then return end
    d:SetAttribute("dock", string.format("%.2f,%.2f", wantLeft, wantBuffer))
    -- Open panels take their new places now. The game's own entry point: the
    -- layout itself runs in its panel delegate.
    if type(_G.UpdateUIPanelPositions) == "function" then UpdateUIPanelPositions() end
    if DUI.Win and DUI.Win.Room then DUI.Win.Room.Lay() end
end

-- The strip of the screen windows are laid out in: its left and right edges in
-- UIParent units. The play area, and narrower still where the dock was moved in
-- further than that (another addon's doing), so Daylight UI's windows keep to
-- the same edges as the game's whoever set them.
function Dock.Span()
    local w = UIParent:GetWidth()
    if not plain(w) or w <= 0 then return nil end
    local inset = Movers.Inset()
    if not plain(inset) then inset = 0 end
    local lo, hi = inset, inset
    local left, buffer = Dock.Read()
    if left then
        lo = math.max(lo, left - Dock.GAME_LEFT)
        hi = math.max(hi, buffer - Dock.GAME_BUFFER)
    end
    if w - hi - lo <= 0 then return 0, w end
    return lo, w - hi
end

-- UIParent's new size is only settled a frame after the client says so.
local function soon() C_Timer.After(0, Dock.Apply) end

DUI.On("Login", Dock.Apply)
DUI.On("PlayAreaChanged", Dock.Apply)
DUI.On("StyleChanged", soon)   -- Daylight UI's own UI scale
DUI.RegisterEvent("DISPLAY_SIZE_CHANGED", soon)
DUI.RegisterEvent("UI_SCALE_CHANGED", soon)
