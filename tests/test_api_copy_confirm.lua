local stub = require("stub")

-- The API's copy box and two-click buttons (1.31), and the menu and options
-- rows that were already there and are now promised: a menu row that asks
-- twice, a button's text, rows with their own get and set.
-- The game's encoder is faked with a store behind a token, as in test_profiles.

local function fakeEncoding()
    local store, n = {}, 0
    local function deep(v)
        if type(v) ~= "table" then return v end
        local o = {}
        for k, x in pairs(v) do o[k] = deep(x) end
        return o
    end
    _G.C_EncodingUtil = {
        SerializeCBOR = function(v) n = n + 1; store[n] = deep(v); return "cbor" .. n end,
        DeserializeCBOR = function(s)
            local i = tonumber(string.match(s, "^cbor(%d+)$"))
            if not i or not store[i] then error("bad cbor") end
            return deep(store[i])
        end,
        CompressString = function(s) return "z" .. s end,
        DecompressString = function(s)
            if string.sub(s, 1, 1) ~= "z" then error("bad deflate") end
            return string.sub(s, 2)
        end,
        EncodeBase64 = function(s) return "b" .. s end,
        DecodeBase64 = function(s) return string.sub(s, 2) end,
    }
end

-- A character past the setup guide, on a saved profile.
local function login()
    _G.GetNumSpecGroups = function() return 1 end
    _G.C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end }
    stub.units.player = { name = "Kaladin", isPlayer = true, class = "WARRIOR" }
    local DUI = stub.Load({ module = true, before = fakeEncoding })
    stub.RunTimers()
    DUI.DB.Active().unsaved = nil
    return DUI, DUI.API, DUI.API.For("Keeper")
end

T.test("api copy and confirm: the copy box shows a plugin's text, an export wrapped to it", function()
    local DUI, API = login()
    local P = DUI.Profiles
    local text = API.ExportProfile()
    stub.Dismiss()
    T.eq(API.CopyText("Backup of Main", "Ctrl+C to copy.", "two words"), true)
    local box = _G.DaylightUIProfileBox
    T.truthy(box:IsShown())
    T.eq(box.edit:GetText(), "two words", "text with spaces as it is")
    T.falsy(box.go:IsShown(), "nothing to import from here")
    local long = string.rep("x", P.WRAP * 2 + 5)
    T.eq(API.CopyText("Backup", "Hint", long), true)
    T.eq(box.edit:GetText(), P.Wrap(long), "one long run is wrapped")
    T.eq((string.gsub(box.edit:GetText(), "%s", "")), long, "and reads back the same")
    T.eq(API.CopyText("Backup", "Hint", nil), false, "text is needed")
    T.eq(API.CopyText(nil, nil, text), true, "a title and a hint aren't")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api copy and confirm: a confirm button acts on the second click only", function()
    local DUI, API = login()
    local parent = CreateFrame("Frame", nil, UIParent)
    local b = API.Button(parent, "", 22)
    local deleted, other = 0, 0
    T.eq(API.Confirm(b, "Delete", function() deleted = deleted + 1 end), true)
    T.eq(b.text:GetText(), "Delete")
    local click = b:GetScript("OnClick")
    click(b)
    T.eq(deleted, 0, "the first click only asks")
    T.eq(b.text:GetText(), "Click again")
    stub.Advance(DUI.Widgets.CONFIRM_GAP + 0.1)
    click(b)
    T.eq(deleted, 1)
    T.eq(b.text:GetText(), "Delete", "and it's a plain button again")
    -- Left alone, it stops asking.
    click(b)
    stub.Advance(DUI.Widgets.CONFIRM + 0.1)
    stub.RunTimers()
    T.eq(b.text:GetText(), "Delete")
    click(b)
    T.eq(deleted, 1, "that click asked again")
    -- A row reused for something else: other words, another action, not armed.
    T.eq(API.Confirm(b, function() return "Remove" end, function() other = other + 1 end), true)
    T.eq(b.text:GetText(), "Remove")
    click(b)
    stub.Advance(DUI.Widgets.CONFIRM_GAP + 0.1)
    click(b)
    T.eq(other, 1)
    T.eq(deleted, 1)
    -- An action that errors is reported, and the button still works.
    API.Confirm(b, "Delete", function() error("plugin broke") end)
    click(b)
    stub.Advance(DUI.Widgets.CONFIRM_GAP + 0.1)
    click(b)
    T.eq(#stub.errors, 1)
    T.eq(b.text:GetText(), "Delete")
    T.eq(API.Confirm({}, "Delete", function() end), false, "only Daylight UI's buttons")
    T.eq(API.Confirm(b, nil, function() end), false)
    T.eq(API.Confirm(b, "Delete"), false)
end)

T.test("api copy and confirm: a menu row can ask for a second click, and a row can keep its value outside the profile", function()
    local DUI, API = login()
    local W = DUI.Widgets
    local parent = CreateFrame("Frame", nil, UIParent)
    local owner = API.Button(parent, "Actions", 22)
    local picked = {}
    API.Menu(owner, { "restore", "copy" }, { restore = "Restore", copy = "Copy" }, nil,
        function(key) picked[#picked + 1] = key end, 200, { confirm = { restore = true } })
    local H = require("helpers")
    local row = H.menuRowOf(W, "restore")
    T.truthy(row, "the menu's row")
    row:GetScript("OnClick")(row)
    T.deq(picked, {}, "the first click only asks")
    row = H.menuRowOf(W, "restore")
    stub.Advance(W.CONFIRM_GAP + 0.1)
    row:GetScript("OnClick")(row)
    T.deq(picked, { "restore" })

    -- An options row with its own get and set: the value never enters the profile.
    DUI.RegisterPlugin("Keeper", {})
    local kept = { hours = 24 }
    DUI:RegisterModule("KeeperBits", { plugin = "Keeper", label = "Keeper", defaults = {},
        options = { pages = { { id = "main", label = "Keeper", groups = { { label = "Schedule", items = {
            { type = "slider", label = "Hours kept", min = 0, max = 72, step = 1,
              get = function() return kept.hours end, set = function(v) kept.hours = v end,
              default = function() return 24 end },
        } } } } } } })
    local page = DUI.Options.GetPage("KeeperBits.main")
    T.truthy(page, "the plugin's page")
    local item = page.groups[1].items[1]
    T.eq(DUI.Options.Get(page, item), 24)
    DUI.Options.Set(page, item, 12)
    T.eq(kept.hours, 12, "written through set")
    T.isnil(DUI.DB.Active().modules.KeeperBits and DUI.DB.Active().modules.KeeperBits.hours, "not in the profile")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api copy and confirm: the copy box stays shut before login and in a fight", function()
    local DUI = stub.Load({ module = true, login = false, before = fakeEncoding })
    T.eq(DUI.API.CopyText("Title", "Hint", "text"), false, "before login")
    local DUI2, API = login()
    stub.EnterCombat()
    T.eq(API.CopyText("Title", "Hint", "text"), false, "in a fight")
    stub.LeaveCombat()
    T.eq(API.CopyText("Title", "Hint", "text"), true)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)
