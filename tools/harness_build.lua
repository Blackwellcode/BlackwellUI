-- Offline test for Build.lua: school colours, name and icon lookup, the
-- effect counter and the ability tooltip, against a mocked 1.12 client whose
-- tooltips really store their lines. Runs under Lua 5.4 with Lua 5.0 polyfills.
-- Usage: lua tools/harness_build.lua <addon dir>

local dir = arg[1] or "."
arg = nil

table.getn = function(t) return #t end
table.setn = function() end
math.mod = math.fmod
string.gfind = string.gmatch
getglobal = function(n) return _G[n] end
setglobal = function(n, v) _G[n] = v end
local now = 1000
GetTime = function() return now end
GetCVar = function(n)
    if n == "azsLanguage" then return "en" end
    error("Couldn't find CVar named '" .. tostring(n) .. "'")
end
SetCVar = function() end
GetLocale = function() return "enUS" end
geterrorhandler = function() return function(m) error(m) end end

-- Widgets ------------------------------------------------------------------
local frames = {}
local Widget = {}
local NUMBERS = { GetWidth = 220, GetHeight = 20, GetLeft = 0, GetRight = 220, GetTop = 20, GetBottom = 0,
    GetScale = 1, GetEffectiveScale = 1, GetAlpha = 1, GetFrameLevel = 1, GetStringWidth = 40 }
Widget.__index = function(_, k)
    if Widget[k] then return Widget[k] end
    if NUMBERS[k] then return function() return NUMBERS[k] end end
    if type(k) == "string" and string.find(k, "^%u") then return function() end end
end
local function New(name)
    local w = setmetatable({ scripts = {}, events = {}, shown = true, name = name }, Widget)
    frames[#frames + 1] = w
    if name then _G[name] = w end
    return w
end
function Widget:SetScript(n, f) self.scripts[n] = f end
function Widget:GetScript(n) return self.scripts[n] end
function Widget:RegisterEvent(e) self.events[e] = true end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown end
function Widget:Show() self.shown = true end
function Widget:Hide() self.shown = false end
function Widget:SetText(t) self.text = t end
function Widget:GetText() return self.text end
function Widget:GetName() return self.name end
function Widget:SetTexture(t) self.texture = t end
function Widget:SetWidth(w) self.width = w end
function Widget:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function Widget:CreateTexture() return New() end
function Widget:CreateFontString() return New() end

-- Tooltip: hidden lines keep their old text, as in the client.
local function MakeTooltip(tip)
    tip.count = 0
    for i = 1, 40 do
        New(tip.name .. "TextLeft" .. i).shown = false
        New(tip.name .. "TextRight" .. i).shown = false
    end
    function tip:NumLines() return self.count end
    function tip:ClearLines()
        for i = 1, 40 do
            _G[self.name .. "TextLeft" .. i].shown = false
            _G[self.name .. "TextRight" .. i].shown = false
        end
        self.count = 0
    end
    function tip:AddDoubleLine(l, r)
        self:AddLine(l)
        local fs = _G[self.name .. "TextRight" .. self.count]
        fs.text, fs.shown = r, true
    end
    function tip:AddLine(l)
        assert(type(l) == "string", "AddLine without text")
        self.count = self.count + 1
        local fs = _G[self.name .. "TextLeft" .. self.count]
        fs.text, fs.shown = l, true
    end
end
CreateFrame = function(kind, name)
    local w = New(name)
    if kind == "GameTooltip" then MakeTooltip(w) end
    return w
end
UIParent = New("UIParent")
WorldFrame = New("WorldFrame")
Minimap = New("Minimap")
GameTooltip = New("GameTooltip")
MakeTooltip(GameTooltip)
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
StaticPopupDialogs = {}
SlashCmdList = {}
RAID_CLASS_COLORS = {}
UnitName = function() return "Tester" end
UnitExists = function() return nil end
UnitAffectingCombat = function() return nil end
local spellbook = { { "Homebrew Spell", "Interface\\Icons\\Own" } }
GetSpellName = function(i) return spellbook[i] and spellbook[i][1] end
GetSpellTexture = function(i) return spellbook[i] and spellbook[i][2] end

-- Checks -------------------------------------------------------------------
local pass, fail = 0, 0
local function check(name, ok, got)
    if ok then pass = pass + 1 return end
    fail = fail + 1
    print("FAIL: " .. name .. (got ~= nil and ("  got: " .. tostring(got)) or ""))
end
local function equal(name, got, want) check(name, got == want, got) end

local mod
for _, file in ipairs({ "Core", "Locale", "AbilityNames", "GameStrings", "GameData", "SpellIcons", "Locales/de" }) do
    dofile(dir .. "/" .. file .. ".lua")
end
local B = BlackwellUI
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
B.GetAbilityIcon = function(_, name) return name == "Fireball" and "Interface\\Icons\\Core" or QUESTION end
B.RegisterModule = function(_, key, m) m.key = key; mod = m end
B.RegisterMover = function() end
B.db = B.db or {}
dofile(dir .. "/Build.lua")

-- File locals are reached through the functions that use them.
local function Local(fn, wanted, seen)
    seen = seen or {}
    if seen[fn] then return nil end
    seen[fn] = true
    local i = 1
    while true do
        local name, value = debug.getupvalue(fn, i)
        if not name then return nil end
        if name == wanted then return value end
        if type(value) == "function" and debug.getinfo(value, "S").source == debug.getinfo(mod.Update, "S").source then
            local found = Local(value, wanted, seen)
            if found ~= nil then return found end
        end
        i = i + 1
    end
end
local function MaxUpvalues(fn, seen)
    if seen[fn] then return 0 end
    seen[fn] = true
    local most, i = debug.getinfo(fn, "u").nups, 1
    while true do
        local name, value = debug.getupvalue(fn, i)
        if not name then return most end
        if type(value) == "function" then most = math.max(most, MaxUpvalues(value, seen)) end
        i = i + 1
    end
end
check("Lua 5.0 upvalue limit", math.max(MaxUpvalues(mod.Create, {}), MaxUpvalues(mod.Update, {})) <= 32)

-- Schools
local colors = Local(mod.Create, "SCHOOL_COLORS")
local seenColors = {}
for _, school in ipairs({ "Holy", "Fire", "Frost", "Nature", "Shadow", "Arcane", "Physical" }) do
    local c = colors[school]
    check("school colour " .. school, c and #c == 3 and not seenColors[table.concat(c, "/")])
    seenColors[table.concat(c, "/")] = true
end
local AbilitySchool = Local(mod.Create, "AbilitySchool")
equal("school by English name", AbilitySchool("Fireball"), "Fire")
equal("school by localized name", AbilitySchool("Feuerball"), "Fire")
equal("school missing", AbilitySchool("Cleave"), "Physical")

-- Names
local Resolve = Local(mod.Update, "ResolveSpellKeyToName")
equal("name: spell wins", Resolve("sw_pain", "Custom"), "Custom")
equal("name: id in spell", Resolve("", "845"), "Cleave")
equal("name: numeric id", Resolve("", 845), "Cleave")
equal("name: id in key", Resolve("845", ""), "Cleave")
equal("name: game key", Resolve("sw_pain", ""), "Shadow Word: Pain")
equal("name: title case", Resolve("the_wrath_of_the_moon", nil), "The Wrath of the Moon")
equal("name: unknown id", Resolve("", "999999"), "999999")
equal("name: other key", Resolve("Some Thing", ""), "Some Thing")

-- Icons
mod:Create()
local Icon = Local(mod.Update, "GetAbilityIcon")
equal("icon: core", Icon("Fireball"), "Interface\\Icons\\Core")
equal("icon: by key", Icon("fireball"), "Interface\\Icons\\Core")
equal("icon: spellbook", Icon("homebrew_spell"), "Interface\\Icons\\Own")
equal("icon: buff list", Icon("shrine_of_haste"), "Interface\\Icons\\Spell_Nature_BloodLust")
equal("icon: unknown", Icon("no such thing"), QUESTION)
equal("icon: nil", Icon(nil), QUESTION)
equal("icon: empty", Icon(""), QUESTION)

-- Effect counter
local Count = Local(mod.Update, "GetActiveDotCount")
local counterFrame
for _, f in ipairs(frames) do
    if f.events.CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE then counterFrame = f end
end
local function Log(ev, text)
    event, arg1 = ev, text
    counterFrame.scripts.OnEvent()
end
local PERIODIC, SELF = "CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE", "CHAT_MSG_SPELL_SELF_DAMAGE"
local function Ticks(n, spell)
    for _ = 1, n do Log(PERIODIC, "Kobold suffers 12 Fire damage from your " .. spell .. ".") end
end
equal("dots: nil", Count(nil), 0)
equal("dots: empty", Count(""), 0)
-- Every enemy ticks once a second, so twice inside the 2 s window.
Ticks(10, "Immolate")
equal("dots: ten ticks, five enemies", Count("immolate"), 5)
equal("dots: other spell", Count("corruption"), 0)
now = now + 1.9
equal("dots: still inside 2 s", Count("immolate"), 5)
now = now + 0.2
equal("dots: window over", Count("immolate"), 0)
AZS_STATS = { doth = 0.5 }
Ticks(12, "Immolate")
equal("dots: haste", Count("immolate"), 4)
AZS_STATS.doth = -0.5
equal("dots: negative haste", Count("immolate"), 6)
AZS_STATS.doth = 30
equal("dots: at least one", Count("immolate"), 1)
AZS_STATS = nil
Log("CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE", "Bob suffers 3 Shadow damage from your Shadow Word: Pain. (2 resisted)")
equal("dots: hostile player, colon", Count("shadow_word_pain"), 1)
Log(PERIODIC, "Kobold suffers 12 Fire damage from Bob's Corruption.")
equal("dots: other casters ignored", Count("corruption"), 0)
Log(SELF, "Your Immolate hits Kobold for 40 Fire damage.")
Log(PERIODIC, nil)
equal("dots: direct hit is no tick", Count("immolate"), 6)
Log("PLAYER_REGEN_ENABLED")
equal("dots: combat end clears", Count("immolate"), 0)
for _ = 1, 3 do Log(SELF, "Your Fear hits Kobold for 0.") end
Log(SELF, "Your Fear crits Kobold for 0.")
now = now + 3.4
equal("fear: hits and crits", Count("fear"), 4)
now = now + 0.2
equal("fear: over after 3.5 s", Count("fear"), 0)
for _ = 1, 3 do Log(SELF, "Your Demoralizing Shout hits Kobold for 0."); now = now + 0.1 end
equal("shout: one cast", Count("demoralizing_shout"), 3)
equal("shout: shared key", Count("demo_shout"), 3)
now = now + 1
Log(SELF, "Your Demoralizing Shout hits Kobold for 0.")
equal("shout: new cast", Count("demo_shout"), 1)
now = now + 6.1
equal("shout: over", Count("demo_shout"), 0)
-- Steady load: each of 7 enemies ticks once a second, evenly spread; read between
-- two ticks, so none sits exactly on the edge of the window.
for _ = 1, 70 do now = now + 1 / 7; Ticks(1, "Corruption") end
now = now + 0.07
equal("dots: steady ticks", Count("corruption"), 7)
-- Bounded memory: known names allocate nothing, unknown names are capped.
Ticks(1, "Immolate")
local line = "Kobold suffers 12 Fire damage from your Immolate."
collectgarbage() collectgarbage("stop")
local before = collectgarbage("count")
for _ = 1, 5000 do now = now + 0.003; Log(PERIODIC, line) end
check("dots: no garbage per hit", collectgarbage("count") - before < 4, collectgarbage("count") - before)
collectgarbage("restart")
for i = 1, 5000 do now = now + 0.001; Ticks(1, "Spell" .. i) end
local byName, n = Local(mod.Update, "counterByName"), 0
for _ in pairs(byName) do n = n + 1 end
check("dots: spell names capped", n <= 32, n)
equal("dots: latest name still counted", Count("spell5000"), 1)
mod:OnRunStart()
equal("dots: run start clears", Count("spell5000"), 0)

-- Comma lists
local Split = Local(mod.Create, "SplitCommaList")
local function Joined(text) return table.concat(Split(text), "|") end
equal("list: plain", Joined(" a, b ,, c"), "a|b|c")
equal("list: number and parentheses", Joined("1,200 armor, Pain (2, 3), x"), "1,200 armor|Pain (2, 3)|x")
equal("list: signed values", Joined("+5% a,+3% b"), "+5% a|+3% b")
equal("list: nil", Joined(nil), "")

-- Tooltip
local tip = GameTooltip
local Format = Local(mod.Create, "FormatBlackwellAbilityTooltip")
local Fallback = Local(mod.Create, "RenderFallbackTooltip")
local Lines = Local(mod.Create, "GetTooltipNumLines")
local Signature = Local(mod.Create, "Signature")
local function Left(i) return _G["GameTooltipTextLeft" .. i]:GetText() end
local function Right(i)
    local fs = _G["GameTooltipTextRight" .. i]
    return fs.shown and fs:GetText() or nil
end
local function Plain(t) return t and (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Game(rows)
    tip:ClearLines()
    for _, row in ipairs(rows) do
        if type(row) == "table" then tip:AddDoubleLine(row[1], row[2]) else tip:AddLine(row) end
    end
end
local function Page()
    local out = {}
    for i = 1, tip.count do out[i] = Plain(Left(i)) .. (Right(i) and (" >> " .. Plain(Right(i))) or "") end
    return table.concat(out, "\n")
end
local function Balanced()
    for i = 1, tip.count do
        local open = false
        for code in Left(i):gmatch("|[cr]") do
            if (code == "|c") == open then return false end
            open = code == "|c"
        end
        if open then return false end
    end
    return true
end
local function ShownRules()
    local shown = 0
    for _, r in ipairs(tip.buiRules or {}) do if r.shown then shown = shown + 1 end end
    return shown
end

equal("lines: nil", Lines(nil), 0)
local noCount = New("BUI_TestTip")
noCount.NumLines = false
New("BUI_TestTipTextLeft1").text = "a"
New("BUI_TestTipTextLeft2").text = "b"
New("BUI_TestTipTextLeft3").shown = false
equal("lines: counted without NumLines", Lines(noCount), 2)

tip:ClearLines()
equal("signature: empty", Signature(), "")
Game({ "Fireball" })
equal("format: one line only", Format(tip, 0, 0, "fireball"), false)
equal("format: left untouched", Left(1), "Fireball")
Game({ "", "x" })
equal("format: no title", Format(tip, 0, 0, "fireball"), false)

local FIREBALL = {
    { "Fireball", "Rank 2" },
    { "30 Mana", "35 yd range" },
    "84 Fire damage",
    "13% chance to crit for 228% damage",
    { "Automatic", "1.5 sec cooldown" },
    "Hurls a ball for 10 to 84 Fire damage, 50% weapon damage.\nHeals you for 20 over 8 sec within 10 yards. 100%s %1.",
    "Upgrades: +12% damage, Pierce (1, 2), +2 sec duration",
    "Your bonuses: +1,200 power",
    "Talents: Ignite",
}
Game(FIREBALL)
equal("format: done", Format(tip, 0.75, 1.5, "fireball"), true)
equal("format: layout", Page(), table.concat({
    "Fireball >> Rank 2",
    "Fire damage \194\183 Automatic >> 1.5 sec cooldown",
    "30 Mana \194\183 35 yd range \194\183 84 Fire damage \194\183 13% crit \194\183 228% dmg",
    " ",
    "Hurls a ball for 10 to 84 Fire damage, 50% weapon damage.",
    "Heals you for 20 over 8 sec within 10 yards. 100%s %1.",
    " ",
    "Upgrades",
    "damage >> +12%",
    "Pierce (1, 2)",
    "duration >> +2 sec",
    " ",
    "Your bonuses",
    "power >> +1,200",
    " ",
    "Talents",
    "Ignite",
    "Cooldown remaining: 0.8s",
}, "\n"))
check("format: colour codes balanced", Balanced())
check("format: damage in school colour", Left(5):find("|cffff7738" .. "10 to 84 Fire damage|r", 1, true), Left(5))
check("format: percentage, heal, time, distance", select(2, Left(6):gsub("|c", "")) == 5, Left(6))
equal("format: rules", ShownRules(), 4)
check("format: rule width", tip.buiRules[1].width == 200)
check("format: signature kept", Local(mod.Create, "writtenSignature") == Signature() and Signature() ~= "")
equal("format: already ours", Format(tip, 0, 0, "fireball"), false)
local textures = #tip.buiRules
Game(FIREBALL)
Format(tip, 0, 1.5, "fireball")
equal("format: rules reused", #tip.buiRules, textures)
equal("format: ready cooldown", Plain(Left(tip.count)), "Cooldown: 1.5s")
local signature = Signature()
_G.GameTooltipTextRight1.text = "Rank 3"
check("signature: sees right texts", Signature() ~= signature)
Local(mod.Create, "HideRules")()
equal("rules: hidden", ShownRules(), 0)

Game({ "Odd Spell", "Passive" })
Format(tip, 0, 0, "")
equal("format: no gaps", Page(), "Odd Spell\nPhysical damage \194\183 Passive")
Game({ "Fireball", "Instant", "Deals weapon damage and 5 Frost damage." })
Format(tip, nil, nil, "fireball")
equal("format: described school wins", Plain(Left(2)), "Frost damage \194\183 Instant")

-- Game in German, BlackwellUI in German, then every other language for errors
B.GAME_LANG = "de"
B.db.language = "auto"
GetCVar = function() return "de" end
B:ApplyLocale()
Game({ { "Feuerball", "Rang 2" }, "13% Chance auf kritischen Treffer f\195\188r 228% Schaden",
    { "Automatisch", "1.5 Sek. Abklingzeit" }, "Trifft den Feind f\195\188r 84 Schaden (Feuer).",
    "Verbesserungen: +12% Schaden, Funke" })
Format(tip, 0, 0, "fireball")
equal("format: German", Page(), table.concat({
    "Feuerball >> Rang 2",
    "Schaden (Feuer) \194\183 Automatisch >> 1.5 Sek. Abklingzeit",
    "13% Krit \194\183 228% Schaden",
    " ",
    "Trifft den Feind f\195\188r 84 Schaden (Feuer).",
    " ",
    "Aufwertungen",
    "Schaden >> +12%",
    "Funke",
}, "\n"))
check("format: German damage phrase coloured", Left(5):find("84 Schaden (Feuer)|r.", 1, true), Left(5))
for _, entry in ipairs(B.LANGUAGES) do
    local code = entry.code
    GetCVar = function() return code end
    B:ApplyLocale()
    local sep = B:GameString("list_sep", code)
    local phrase = B:GameFormat("damage", code, { dmg = 84, school = B:GameString("school_Frost", code) })
    Game({ B:AbilityName("fireball"),
        B:GameFormat("crit", code, { p = 13, crit = 228 }),
        { B:GameString("automatic", code), B:GameFormat("cooldown", code, { s = "1.5" }) },
        phrase .. ". 12%",
        B:GameString("upgrades", code) .. "+12% A" .. sep .. "B",
        B:GameString("talents", code) .. "C" })
    Format(tip, 0, 0, "fireball")
    check(code .. ": whole tooltip read", tip.count == 12 and Right(8) == "+12%" and Plain(Left(9)) == "B", Page())
    check(code .. ": damage phrase coloured", Left(5):find("^|cff6bccff" .. phrase:gsub("%p", "%%%0") .. "|r%. "), Left(5))
    check(code .. ": codes balanced", Balanced())
end
GetCVar = function() return "en" end
B:ApplyLocale()

-- Fallback
Fallback(tip, "Fireball", 3, 0, 8, "fireball")
equal("fallback: known ability", Page(), table.concat({
    "Fireball >> Rank 3",
    "Fire damage \194\183 3 sec cast",
    "Mana \194\183 35 yd range",
    " ",
    "Hurls a fiery ball that causes Fire damage and burns the target for additional Fire damage over 8 sec.",
    "Cooldown: 8.0s",
}, "\n"))
Fallback(tip, "Mystery", 0, 2, 0, "")
equal("fallback: unknown ability", Page(), "Mystery\nCooldown remaining: 2.0s")
Fallback(tip, nil, nil, nil, nil, nil)
equal("fallback: nothing known", Page(), "Ability")

-- Tile scripts end to end
AZS_GetStoredLevels = nil
mod:Update({ spells = { { key = "fireball", spell = "Fireball", rank = 2, cd = 0, cdmax = 4 } } })
this = mod.frame.tiles[1]
this.scripts.OnEnter()
equal("tile: tooltip title", Plain(Left(1)), "Fireball")
this.scripts.OnLeave()
equal("tile: rules gone", ShownRules(), 0)

print(string.format("PASS %d  FAIL %d", pass, fail))
os.exit(fail == 0 and 0 or 1)
