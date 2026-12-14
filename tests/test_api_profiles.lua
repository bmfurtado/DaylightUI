local stub = require("stub")

-- The API's profile calls (1.29): a plugin lists the saved profiles, takes
-- them as export text, sees what two exports differ in, hears before one is
-- replaced, and puts an export back over a profile or beside the others.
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

local function keys(list)
    local out = {}
    for i, part in ipairs(list) do out[i] = part.key end
    return out
end

T.test("api profiles: the saved profiles and the one in use", function()
    local DUI, API = login()
    local P = DUI.Profiles
    P.Create("Healer")
    P.Create("alt")
    local names, active = API.Profiles()
    T.deq(names, P.Names(), "the Profiles page's order")
    T.eq(active, P.Current())
    T.truthy(#names == 3, "all three")
    names[1] = "mine now"
    T.truthy(API.Profiles()[1] ~= "mine now", "a fresh list each time")
    T.eq(API.PROFILE_NAME_MAX, P.MAX_NAME)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: nothing to list or export before login", function()
    local DUI = stub.Load({ module = true, login = false, before = fakeEncoding })
    local API = DUI.API
    local names, active = API.Profiles()
    T.deq(names, {})
    T.isnil(active)
    local text, why = API.ExportProfile()
    T.isnil(text)
    T.eq(type(why), "string", "said why")
    T.isnil((API.ProfileChanges("!DUI1_a", "!DUI1_b")))
    T.eq(API.For("Keeper").RestoreProfile("Any", "!DUI1_a"), false)
    T.isnil((API.For("Keeper").AddProfile("Any", "!DUI1_a")))
    T.eq(API.CopyText("Title", "Hint", "text"), false)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a profile exports as the text the Profiles page makes", function()
    local DUI, API = login()
    local P = DUI.Profiles
    DUI:Set("general", "borderPx", 3)
    DUI:Set("UnitFrames", "swing.height", 30)
    local text = API.ExportProfile()
    T.eq(string.sub(text, 1, #P.PREFIX), P.PREFIX, "marked as a profile")
    local p = P.Decode(text)
    T.eq(p.general.borderPx, 3)
    T.eq(p.modules.UnitFrames.swing.height, 30)
    -- Another profile, by name: its own settings, not the ones in use.
    P.Create("Healer")
    DUI:Set("general", "borderPx", 5)
    T.eq(P.Decode(API.ExportProfile("Healer")).general.borderPx, 3, "as it was when copied")
    T.eq(P.Decode(API.ExportProfile(P.Current())).general.borderPx, 5)
    local none, why = API.ExportProfile("Nobody")
    T.isnil(none)
    T.truthy(string.find(why, "Nobody", 1, true), "named the one it couldn't find")
    T.isnil((API.ExportProfile(42)), "a name is text")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a profile on its stand-in isn't one to export", function()
    local DUI, API = login()
    DUI.DB.Active().unsaved = true
    T.isnil((API.ExportProfile()), "nothing saved yet")
    T.deq(API.Profiles(), {})
end)

T.test("api profiles: an export whose layout can't be read keeps the earlier export's", function()
    local DUI, API = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local data = DUI.DB.Root().profileData[name]
    local export = DUI.EditMode.Export
    DUI.EditMode.Export = function() return nil end
    data.pendingLayout = "LAYOUT-ONE"
    local first = API.ExportProfile(name)
    T.eq(P.Unpack(first, P.PREFIX).layout, "LAYOUT-ONE")
    data.pendingLayout = nil
    T.isnil(P.Unpack(API.ExportProfile(name), P.PREFIX).layout, "unreadable alone: none")
    T.eq(P.Unpack(API.ExportProfile(name, first), P.PREFIX).layout, "LAYOUT-ONE", "the earlier one's")
    T.deq(keys(API.ProfileChanges(first, API.ExportProfile(name, first))), {}, "so nothing reads as changed")
    data.pendingLayout = "LAYOUT-TWO"
    T.eq(P.Unpack(API.ExportProfile(name, first), P.PREFIX).layout, "LAYOUT-TWO", "one that reads wins")
    data.pendingLayout = nil
    T.isnil(P.Unpack(API.ExportProfile(name, "not a profile"), P.PREFIX).layout, "junk for like is ignored")
    T.isnil(P.Unpack(API.ExportProfile(name, P.Encode({ v = 1 })), P.PREFIX).layout, "and so is one with no layout")
    DUI.EditMode.Export = export
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: what two exports differ in, by part", function()
    local DUI, API = login()
    local P = DUI.Profiles
    local a = API.ExportProfile()
    T.deq(API.ProfileChanges(a, API.ExportProfile()), {}, "two exports of the same settings")
    DUI:Set("general", "borderPx", 3)
    local b = API.ExportProfile()
    local list = API.ProfileChanges(a, b)
    T.deq(keys(list), { "general" })
    T.eq(list[1].label, "Appearance", "named as the import box names it")
    T.deq(keys(API.ProfileChanges(b, a)), { "general" }, "either way round")
    DUI:Set("UnitFrames", "swing.height", 30)
    DUI.DB.Positions()["unitframes.player"] = { 10, 20 }
    local c = API.ExportProfile()
    list = API.ProfileChanges(b, c)
    T.deq(keys(list), { "UnitFrames", "positions" })
    T.eq(list[1].label, DUI.L[DUI:GetModule("UnitFrames").label], "a module by its label")
    T.deq(keys(API.ProfileChanges(a, c)), { "general", "UnitFrames", "positions" }, "in the import box's order")
    local none, why = API.ProfileChanges(a, "hello")
    T.isnil(none)
    T.truthy(string.find(why, "isn't a DaylightUI profile", 1, true), "said which wasn't one")
    T.isnil((API.ProfileChanges(nil, a)))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: the screen, a window's worked-out center and an empty part aren't changes", function()
    local DUI = login()
    local P = DUI.Profiles
    local a = { v = 1, general = { borderPx = 3 }, modules = { UnitFrames = { swing = { height = 30 } }, Bags = {} },
        positions = { ["bags.bag"] = { 100, 200, at = "TOPLEFT", ax = 5, ay = 6 }, ["unitframes.player"] = { 1, 2 } },
        screen = { 1705, 1066 }, layout = "L" }
    local b = { v = 1, general = { borderPx = 3 }, modules = { UnitFrames = { swing = { height = 30 } } },
        positions = { ["bags.bag"] = { 140, 260, at = "TOPLEFT", ax = 5, ay = 6 }, ["unitframes.player"] = { 1, 2 } },
        screen = { 2560, 1440 }, full = { 3440, 1440 }, layout = "L" }
    T.deq(P.Changes(a, b), {}, "the same profile, exported with the bags another size on another screen")
    b.positions["bags.bag"].ax = 9
    T.deq(keys(P.Changes(a, b)), { "positions" }, "the point a window hangs from is its spot")
    b.positions["bags.bag"].ax = 5
    b.positions["unitframes.player"][1] = 7
    T.deq(keys(P.Changes(a, b)), { "positions" }, "any other frame counts whole")
    b.positions["unitframes.player"][1] = 1
    b.layout = nil
    T.deq(keys(P.Changes(a, b)), { "layout" }, "a layout gone is a change")
    b.layout = "L"
    b.modules.SomeoneElses = { on = true }
    local list = P.Changes(a, b)
    T.deq(keys(list), { "SomeoneElses" })
    T.eq(list[1].label, "SomeoneElses", "a module this player doesn't have, under its own name")
    T.deq(P.Changes({ v = 1 }, { v = 1, general = {}, modules = {}, positions = {} }), {}, "nothing and empty are the same")
end)

T.test("api profiles: ProfileChanging comes before each replace, while the old one still exports", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local heard = {}
    API.On("ProfileChanging", function(profile, why, by)
        local old = P.Decode(API.ExportProfile(profile))
        heard[#heard + 1] = { profile, why, by, old.general.borderPx }
    end, "Keeper")
    DUI:Set("general", "borderPx", 3)
    local three = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    stub.Dismiss()
    P.ImportInto(P.Decode(three), { general = true })
    T.deq(heard[1], { name, "import", nil, 5 }, "the import box's Into: as it was before")
    T.eq(DUI:Get("general", "borderPx"), 3)

    DUI:Set("general", "borderPx", 7)
    T.eq(me.RestoreProfile(name, three), true)
    T.deq(heard[2], { name, "restore", "Keeper", 7 }, "a plugin's restore names the plugin")

    P.Create("Spare")
    T.truthy(P.Delete("Spare"))
    T.eq(heard[3][1], "Spare")
    T.eq(heard[3][2], "delete", "a delete, while it can still be exported")
    T.eq(heard[3][4], 3)

    P.Replace(name, P.Build(nil))
    T.eq(heard[4][2], "change", "anything else is a change")
    T.eq(#heard, 4, "and nothing more: making a profile replaces none")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a reset and the setup guide say so too", function()
    local DUI, API = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local why = {}
    API.On("ProfileChanging", function(_, reason) why[#why + 1] = reason end, "Keeper")
    T.truthy(P.ResetPreset(name))
    T.eq(why[1], "reset")
    T.falsy(P.ResetPreset("Nobody"))
    T.falsy(P.Delete(name), "the one in use isn't deleted")
    T.eq(#why, 1, "a change that didn't happen isn't announced")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a listener that errors doesn't stop the change", function()
    local DUI, API, me = login()
    local name = DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 3)
    local three = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    API.On("ProfileChanging", function() error("keeper broke") end, "Keeper")
    stub.Dismiss()
    T.eq(me.RestoreProfile(name, three), true)
    T.eq(DUI:Get("general", "borderPx"), 3, "put back all the same")
    T.eq(#stub.errors, 1, "reported once")
    T.truthy(string.find(stub.errors[1], "Keeper", 1, true), "under the plugin's name")
end)

T.test("api profiles: ProfileRenamed follows a rename that happened", function()
    local DUI, API = login()
    local P = DUI.Profiles
    P.Create("Tank")
    local heard = {}
    API.On("ProfileRenamed", function(old, new) heard[#heard + 1] = { old, new } end, "Keeper")
    T.truthy(P.Rename("Tank", "  Prot "))
    T.deq(heard[1], { "Tank", "Prot" }, "the name as it was tidied")
    T.truthy(P.Rename("Prot", "Prot"))
    T.falsy(P.Rename("Prot", ""))
    T.falsy(P.Rename("Nobody", "Somebody"))
    T.eq(#heard, 1, "the same name, a refused one and a missing profile say nothing")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: restoring over the profile in use brings it back whole and asks to reload", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local mods = DUI.DB.Active().modules
    DUI:Set("general", "borderPx", 3)
    DUI:Set("UnitFrames", "swing.height", 30)
    DUI.DB.Positions()["unitframes.player"] = { 10, 20 }
    mods.Book.spot = { 100, 200 }
    local text = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    DUI:Set("general", "softness", 0.9)
    DUI:Set("UnitFrames", "swing.height", 12)
    DUI.DB.Positions()["unitframes.player"] = { -50, -60 }
    DUI.DB.Active().modules.Book.spot = { 7, 8 }
    DUI.DB.Root().profileData[name].fromPack = { id = "x", name = "y", version = 1 }
    stub.Dismiss()
    local before = #P.Names()
    local ok, what = me.RestoreProfile(name, text)
    T.eq(ok, true)
    T.eq(what, "reload", "it's the one in use")
    T.eq(#P.Names(), before, "no new profile")
    T.eq(DUI:Get("general", "borderPx"), 3)
    T.eq(DUI:Get("general", "softness"), DUI.DB.GENERAL_DEFAULTS.softness, "a setting changed since is back at what the export had")
    T.eq(DUI:Get("UnitFrames", "swing.height"), 30)
    T.deq(DUI.DB.Positions()["unitframes.player"], { 10, 20 })
    T.eq(DUI.DB.Active().modules.Book.spot[1], 7, "what an export leaves out stays yours")
    T.eq(DUI.DB.Root().profileData[name].fromPack.id, "x", "and what the profile carries besides its settings")
    -- Changes made before the reload go into the restored profile.
    DUI:Set("UnitFrames", "swing.height", 31)
    T.eq(DUI.DB.Root().profileData[name].modules.UnitFrames.swing.height, 31)
    DUI.Installer.Done()
    T.eq(stub.Asked(), "profileReload", "asked to reload")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: restoring the one in use puts its Edit Mode layout back too", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    local shared = P.Snapshot(name)
    shared.layout = "LAYOUT-ONE"
    local text = P.Encode(shared)
    local wrote = {}
    local replace = DUI.EditMode.Replace
    DUI.EditMode.Replace = function(layout, profile) wrote[#wrote + 1] = { layout, profile } return true end
    stub.Dismiss()
    T.eq(me.RestoreProfile(name, text), true)
    stub.RunTimers()
    T.deq(wrote, { { "LAYOUT-ONE", name } }, "written under the profile's name")
    DUI.EditMode.Replace = function() return false, "the game said no" end
    T.eq(me.RestoreProfile(name, text), true, "the settings are back either way")
    stub.RunTimers()
    local said = false
    for _, m in ipairs(stub.chat) do
        if string.find(tostring(m), "the game said no", 1, true) then said = true end
    end
    T.truthy(said, "a layout the game refuses is one line in chat, never an error")
    DUI.EditMode.Replace = replace
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: restoring over another profile leaves the one in use alone", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 3)
    P.Create("Healer")
    local healer = API.ExportProfile("Healer")
    local data = DUI.DB.Root().profileData
    data.Healer.general.borderPx = 9
    DUI:Set("general", "borderPx", 5)
    stub.Dismiss()
    local ok, what = me.RestoreProfile("Healer", healer)
    T.eq(ok, true)
    T.isnil(what, "nothing else to say")
    T.eq(data.Healer.general.borderPx, 3, "back in that profile")
    T.eq(DUI:Get("general", "borderPx"), 5, "the one in use untouched")
    T.eq(P.Current(), name)
    T.isnil(stub.Asked(), "no reload to ask for")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: another profile keeps the Edit Mode layout it has, and takes one along when it has none", function()
    local DUI, API, me = login()
    local P = DUI.Profiles
    P.Create("Healer")
    local data = DUI.DB.Root().profileData
    local shared = P.Snapshot("Healer")
    shared.layout = "LAYOUT-ONE"
    local text = P.Encode(shared)
    local exists, replace = DUI.EditMode.Exists, DUI.EditMode.Replace
    local wrote = 0
    DUI.EditMode.Replace = function() wrote = wrote + 1 return true end
    -- It has a layout of its own in the game: that one stays.
    DUI.EditMode.Exists = function(profile) return profile == "Healer" end
    data.Healer.pendingLayout = nil
    local ok, what = me.RestoreProfile("Healer", text)
    T.eq(ok, true)
    T.eq(what, "layout", "said its layout was kept")
    T.isnil(data.Healer.pendingLayout, "nothing waiting to overwrite it")
    -- No layout in the game yet: the export's waits for when the profile is first used.
    DUI.EditMode.Exists = function() return false end
    ok, what = me.RestoreProfile("Healer", text)
    T.eq(ok, true)
    T.isnil(what)
    T.eq(data.Healer.pendingLayout, "LAYOUT-ONE")
    stub.RunTimers()
    T.eq(wrote, 0, "never written: that would make it this character's layout")
    DUI.EditMode.Exists, DUI.EditMode.Replace = exists, replace
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: restoring a profile that's gone makes it again", function()
    local DUI, API, me = login()
    local P = DUI.Profiles
    DUI:Set("general", "borderPx", 3)
    P.Create("Healer")
    local text = API.ExportProfile("Healer")
    T.truthy(P.Delete("Healer"))
    local heard = 0
    API.On("ProfileChanging", function() heard = heard + 1 end, "Keeper")
    local ok, what = me.RestoreProfile("Healer", text)
    T.eq(ok, true)
    T.eq(what, "new")
    T.eq(DUI.DB.Root().profileData.Healer.general.borderPx, 3)
    T.eq(heard, 0, "nothing was replaced")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a new profile from an export, beside the others", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 3)
    local text = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    local made = me.AddProfile("  Before the raid ", text)
    T.eq(made, "Before the raid", "its name, tidied")
    T.eq(DUI.DB.Root().profileData[made].general.borderPx, 3)
    T.eq(DUI:Get("general", "borderPx"), 5, "the one in use untouched")
    T.eq(P.Current(), name)
    local again, why = me.AddProfile("before the RAID", text)
    T.isnil(again)
    T.truthy(string.find(why, "Before the raid", 1, true), "the name is taken, whatever the case")
    again, why = me.AddProfile(string.rep("x", API.PROFILE_NAME_MAX + 1), text)
    T.isnil(again)
    T.eq(type(why), "string", "too long")
    T.truthy(me.AddProfile(string.rep("x", API.PROFILE_NAME_MAX), text), "the longest name allowed")
    T.isnil((me.AddProfile("", text)))
    T.isnil((me.AddProfile(nil, text)))
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: an export from another screen is fitted, as an import is", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    stub.SetScreen(1920, 1080, 768 / 1080)
    DUI.DB.Positions()["unitframes.player"] = { -300, -200 }
    local text = API.ExportProfile()
    stub.SetScreen(2560, 1440, 768 / 1440)
    stub.Dismiss()
    T.eq(me.RestoreProfile(name, text), true)
    local p = DUI.DB.Root().profileData[name]
    T.near(p.positions["unitframes.player"][1], -400, 1e-6, "as far from the middle, for the screen")
    local made = me.AddProfile("Fitted", text)
    T.near(DUI.DB.Root().profileData[made].positions["unitframes.player"][1], -400, 1e-6)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: text that isn't a profile is refused with why, and nothing changes", function()
    local DUI, API, me = login()
    local P, name = DUI.Profiles, DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 5)
    local heard = 0
    API.On("ProfileChanging", function() heard = heard + 1 end, "Keeper")
    for _, bad in ipairs({ "hello", "", "!DUI1_bxnope", false }) do
        local ok, why = me.RestoreProfile(name, bad)
        T.eq(ok, false, tostring(bad))
        T.eq(type(why), "string", "said why")
        local made
        made, why = me.AddProfile("New", bad)
        T.isnil(made)
        T.eq(type(why), "string")
    end
    T.eq(me.RestoreProfile("", API.ExportProfile()), false, "a profile needs a name")
    T.eq(me.RestoreProfile(nil, API.ExportProfile()), false)
    T.eq(DUI:Get("general", "borderPx"), 5)
    T.eq(heard, 0)
    T.isnil(DUI.DB.Root().profileData.New)
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: no profile is replaced or made in a fight", function()
    local DUI, API, me = login()
    local name = DUI.Profiles.Current()
    DUI:Set("general", "borderPx", 3)
    local text = API.ExportProfile()
    DUI:Set("general", "borderPx", 5)
    stub.EnterCombat()
    T.truthy(API.ExportProfile(), "an export is only a read")
    T.deq(API.ProfileChanges(text, text), {})
    local ok, why = me.RestoreProfile(name, text)
    T.eq(ok, false)
    T.eq(type(why), "string")
    T.isnil((me.AddProfile("Mid fight", text)))
    T.eq(API.CopyText("Title", "Hint", text), false)
    T.eq(DUI:Get("general", "borderPx"), 5)
    stub.LeaveCombat()
    stub.Dismiss()
    T.eq(me.RestoreProfile(name, text), true, "afterwards it goes through")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: a character still on its stand-in is sent to the setup guide", function()
    local DUI, API, me = login()
    local name = DUI.Profiles.Current()
    local text = API.ExportProfile()
    local active = DUI.DB.Active()
    active.unsaved = true
    local ok, why = me.RestoreProfile(name, text)
    T.eq(ok, false)
    T.truthy(string.find(why, "setup guide", 1, true))
    T.eq(DUI.DB.Active(), active, "the settings in use are still the same table")
    T.eq(#stub.errors, 0, tostring(stub.errors[1]))
end)

T.test("api profiles: the copy box shows a plugin's text, an export wrapped to it", function()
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

T.test("api profiles: a confirm button acts on the second click only", function()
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

T.test("api profiles: a menu row can ask for a second click, and a row can keep its value outside the profile", function()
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
