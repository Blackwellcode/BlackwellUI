-- Offline checks for ability icons (Core.lua), unit kinds and target debuffs
-- (Nameplates.lua) and the level-up chat filter (Chat.lua).
-- Runs under Lua 5.4 with Lua 5.0 / WoW 1.12 polyfills and mocked widgets.
-- Usage: lua tools/harness_kinds.lua <addon dir>

local dir = arg[1] or "."

table.getn = function(t) return #t end
math.mod = math.fmod
getglobal = function(n) return _G[n] end
local now = 1000
GetTime = function() return now end
GetLocale = function() return "enUS" end
GetCVar = function(n) error("Couldn't find CVar named '" .. n .. "'") end

local pass, fail = 0, 0
local function check(name, cond)
    if cond then pass = pass + 1 else fail = fail + 1; print("FAIL: " .. name) end
end

-- Widgets: every call is counted, setters used below keep their values.
local Widget = {}
Widget.__index = function(_, k)
    if Widget[k] then return Widget[k] end
    if type(k) == "string" and string.find(k, "^%u") then return function() end end
    return nil
end
local function New(kind)
    return setmetatable({ kind = kind or "Frame", shown = true, scripts = {}, calls = 0, alpha = 1 }, Widget)
end
function Widget:GetObjectType() return self.kind end
function Widget:SetScript(n, f) self.scripts[n] = f end
function Widget:IsShown() return self.shown end
function Widget:Show() self.shown = true; self.calls = self.calls + 1 end
function Widget:Hide() self.shown = false; self.calls = self.calls + 1 end
function Widget:SetWidth(w) self.width = w; self.calls = self.calls + 1 end
function Widget:SetHeight(h) self.height = h; self.calls = self.calls + 1 end
function Widget:GetWidth() return self.width or 100 end
function Widget:GetHeight() return self.height or 10 end
function Widget:SetPoint(...) self.point = { ... }; self.calls = self.calls + 1 end
function Widget:ClearAllPoints() self.calls = self.calls + 1 end
function Widget:SetText(t) self.text = t; self.calls = self.calls + 1 end
function Widget:GetText() return self.text end
function Widget:SetTexture(t) self.texture = t; self.calls = self.calls + 1 end
function Widget:GetTexture() return self.texture end
function Widget:SetAlpha(a) self.alpha = a end
function Widget:GetAlpha() return self.alpha end
function Widget:GetFrameLevel() return 1 end
function Widget:GetValue() return 80 end
function Widget:GetMinMaxValues() return 0, 100 end
function Widget:GetStatusBarColor() return 1, 0, 0 end
function Widget:GetEffectiveScale() return 1 end
function Widget:CreateTexture() return New("Texture") end
function Widget:CreateFontString() return New("FontString") end
CreateFrame = function(_, name)
    local f = New()
    if name then _G[name] = f end
    return f
end
UIParent = New()
DEFAULT_CHAT_FRAME = { AddMessage = function() end }

-- Chat's original handler, recorded; it has to exist before Chat.lua loads.
local seen = {}
local function StockChat(...) table.insert(seen, { n = select("#", ...), ... }); return "stock" end
ChatFrame_OnEvent = StockChat

for _, f in ipairs({ "Core", "Locale" }) do dofile(dir .. "/" .. f .. ".lua") end
local B = BlackwellUI
local ICONS = "Interface\\Icons\\"
local UNKNOWN = ICONS .. "INV_Misc_QuestionMark"
local function icon(v) return B:GetAbilityIcon(v) end
local function is(name, v, file) check("icon: " .. name, icon(v) == ICONS .. file) end

-- 1. Ability icons ------------------------------------------------------------
check("icon: no data loaded yet", icon("Fireball") == UNKNOWN)
for _, f in ipairs({ "SpellIcons", "GameData", "AbilityNames" }) do dofile(dir .. "/" .. f .. ".lua") end
check("icon: data loaded later is picked up", icon("Fireball") ~= UNKNOWN)
for _, v in ipairs({ "", " ", ":", "::", "a: a: a", ": : :", "()", "%", "[" }) do
    check("icon: odd text '" .. v .. "'", icon(v) == UNKNOWN)
end
check("icon: nil, table, unknown id", icon(nil) == UNKNOWN and icon({}) == UNKNOWN and icon(987654) == UNKNOWN)

-- Weapon words show the weapon instead of the game's icon.
local weaponWords = { auto_shot = true, shoot = true, attack = true, melee = true, wand = true }
local total, wrong = 0, 0
for name, file in pairs(B.GAME_ICONS) do
    if not weaponWords[string.gsub(string.lower(name), " ", "_")] then
        total = total + 1
        if icon(name) ~= ICONS .. file then wrong = wrong + 1; print("  game icon differs: " .. name) end
    end
end
check("icon: every game record", total > 0 and wrong == 0)

is("key", "frost_nova", "Spell_Frost_FrostNova")
is("other case", "fROST nOVA", "Spell_Frost_FrostNova")
is("rank", "Frost Nova (Rank 3)", "Spell_Frost_FrostNova")
is("source prefix", "Water Elemental Pet: Frost Nova", "Spell_Frost_FrostNova")
is("part before the colon", "Frost Nova: zzqx", "Spell_Frost_FrostNova")
is("prefix and rank", "Zzqx: Frost Nova (Rank 2)", "Spell_Frost_FrostNova")
is("own table", "Spirit Wolf", "Ability_Mount_WhiteDireWolf")
is("own table, pets", "pets", B.GAME_ICONS.pets or "Ability_Hunter_BeastCall")
is("Polish name", "Kula Ognia", "Spell_Fire_FlameBolt")
for _, v in ipairs({ "Heroic Leap", "Victory Rush", "Maelstrom Weapon", "Pit Lord", "Protection", "Tiny Gordok", "Ráfaga" }) do
    check("icon: outside the game data, " .. v, icon(v) ~= UNKNOWN)
end
is("lost necklace", "Amulet of the Ancients", "INV_Jewelry_Necklace_07")
is("lost necklace, possessive", "The Reaper's Amulet", "INV_Jewelry_Necklace_07")
is("necklace effect shows the spell", "Pendant of the Plague: Frost Nova", "Spell_Frost_FrostNova")

is("melee without weapon API", "Melee", "INV_Sword_04")
is("bow bare", "Auto Shot", "INV_Weapon_Bow_07")
is("wand bare", "shoot_wand", "INV_Wand_01")
local worn = { [16] = ICONS .. "INV_Axe_01", [18] = ICONS .. "INV_Weapon_Rifle_01" }
local links = {}
local linkCalls = 0
GetInventoryItemTexture = function(_, slot) return worn[slot] end
GetInventoryItemLink = function(_, slot) linkCalls = linkCalls + 1; return links[slot] end
is("melee weapon", "Nahkampf", "INV_Axe_01")
is("ranged weapon", "Automatischer Schuss", "INV_Weapon_Rifle_01")
worn[16] = ICONS .. "INV_Mace_01"
is("weapon change shows at once", "Nahkampf", "INV_Mace_01")

now = now + 5
check("icon: item not worn yet", icon("Zorn der Ahnen") == UNKNOWN)
local callsBefore = linkCalls
links[13] = "|cff0070dd|Hitem:9:0:0:0|h[Zorn der Ahnen]|h|r"
worn[13] = ICONS .. "INV_Trinket_01"
icon("Zorn der Ahnen")
check("icon: one equipment scan per second", linkCalls == callsBefore)
now = now + 1.1
is("item found after a miss", "Zorn der Ahnen", "INV_Trinket_01")
callsBefore = linkCalls
now = now + 5
icon("Zorn der Ahnen")
check("icon: no scan for a known item", linkCalls == callsBefore)
GetContainerNumSlots = function(bag) return bag == 4 and 2 or 0 end
GetContainerItemInfo = function(_, slot) if slot == 2 then return ICONS .. "INV_Potion_51", 1 end end
GetContainerItemLink = function() return "|cffffffff|Hitem:2:0:0:0|h[Trank]|h|r" end
is("bag item", "Trank", "INV_Potion_51")

GetItemInfo = function(q)
    if q == 4711 then return "n", "l", 1, 1, "t", "s", 1, "INVTYPE_HEAD", ICONS .. "Nine" end
    if q == "Ten" then return "n", "l", 1, 1, 1, "t", "s", 1, "INVTYPE_HEAD", ICONS .. "Ten" end
    if q == "Slot only" then return "n", "l", 1, 1, 1, "t", "s", 1, "INVTYPE_HEAD" end
    if q == "Number" then return "n", "l", 1, 1, 1, "t", "s", 1, 5, 6 end
end
is("GetItemInfo value 9, by id", 4711, "Nine")
is("GetItemInfo value 10", "Ten", "Ten")
check("icon: GetItemInfo without a texture", icon("Slot only") == UNKNOWN and icon("Number") == UNKNOWN)
GetItemInfo = nil

now = now + 10
check("icon: spell not learned", icon("Zzqx Schlag") == UNKNOWN)
GetNumSpellTabs = function() return 2 end
GetSpellTabInfo = function(tab) if tab == 1 then return "A", "", 0, 1 end return "B", "", 1, 1 end
GetSpellName = function(i) return i == 2 and "Zzqx Schlag" or "Zzqx Other" end
GetSpellTexture = function(i) return ICONS .. "Book" .. i end
check("icon: spellbook waits two seconds", icon("Zzqx Schlag") == UNKNOWN)
now = now + 2.1
is("spellbook", "Zzqx Schlag", "Book2")
GetNumTalentTabs = function() return 1 end
GetNumTalents = function() return 1 end
GetTalentInfo = function() return "Zzqx Talent", ICONS .. "Talent" end
now = now + 2.1
is("talent", "Zzqx Talent (Rank 1)", "Talent")

local realIcons = B.GAME_ICONS
B.GAME_ICONS = { quuxstorm = "Q1", ["Quuxstorm"] = "Q1", ["Quux Bolt"] = "Q2", quux_lance = "Q3" }
is("short key", "quuxs", "Q1")
is("short key over a space", "quux_bo", "Q2")
check("icon: ambiguous short key", icon("quux") == UNKNOWN)
check("icon: too short", icon("quu") == UNKNOWN)
B.GAME_ICONS = realIcons

-- 2. Nameplates -----------------------------------------------------------------
BlackwellUIDB = nil
B.GetOptimalScale = function() return 1 end
B:InitDB()
B.db.modules.nameplates = true
B.db.uiStyle = "sharp"
NAMEPLATES_ON = 1
local target, debuffs = nil, {}
UnitExists = function() return target ~= nil end
UnitName = function() return target end
UnitDebuff = function(_, i) if debuffs[i] then return debuffs[i][1], debuffs[i][2] end end

dofile(dir .. "/Nameplates.lua")
local np = B.modules.nameplates
local plates = {}
WorldFrame = New()
WorldFrame.GetChildren = function() return table.unpack(plates) end
WorldFrame.GetNumChildren = function() return #plates end
np:Create()
local function Scan()
    arg1 = 1
    np.scanner.scripts.OnUpdate()
end
local function Plate(name)
    local p, border, title, level, bar = New(), New("Texture"), New("FontString"), New("FontString"), New("StatusBar")
    border.texture = "Interface\\Tooltips\\Nameplate-Border"
    title.text = name
    local skull = New("Texture")
    skull.texture = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
    skull.shown = false
    bar.GetStatusBarTexture = function() return New("Texture") end
    p.GetRegions = function() return border, title, level, skull end
    p.GetChildren = function() return bar end
    table.insert(plates, p)
    return p, skull
end
-- Plates are never removed: the scanner collects again only for a new count.
local function KindOf(name)
    local p = Plate(name)
    Scan()
    return p.buiKind, p
end

local kind, plain = KindOf("Nobody")
check("kind: normal", kind == "normal" and plain.healthBar.width == 100 and plain.healthBar.height == 9)
check("kind: boss name", KindOf("Alta Inquisidora Cristalva") == "boss")
check("kind: elite name", KindOf((next(B.ELITE_NAMES))) ~= "normal")

AZS_UNITS = { nil, "junk", { kind = "elite", name = "Dual" }, { "guardian", 7, "Dual" }, { "final", 1, "Last" },
    { kind = "mob", name = "Mob" }, { kind = "elite" }, { kind = "guardian", name = "Guard" }, { kind = "elite", name = "El" } }
AZS_UNITS_UPDATED = 1
check("kind: highest wins", KindOf("Dual") == "guardian")
check("kind: final is a boss, list form", KindOf("Last") == "boss")
check("kind: mob stays normal", KindOf("Mob") == "normal")
local widths = {}
for _, n in ipairs({ "Nobody", "El", "Guard", "Last" }) do
    local _, p = KindOf(n)
    table.insert(widths, p.healthBar.width)
end
check("kind: sizes grow", widths[1] < widths[2] and widths[2] < widths[3] and widths[3] < widths[4] and widths[4] == 172)
AZS_SCHEDULE = { nil, { name = "Soon" }, 5, { 1, 2, "Later" } }
check("kind: schedule read once per stamp", KindOf("Soon") == "normal")
AZS_SCHEDULE_UPDATED = 1
check("kind: schedule", KindOf("Soon") == "boss" and KindOf("Later") == "boss")
np:OnRunStart()
check("kind: read again after a run start", KindOf("Soon") == "boss" and KindOf("Guard") == "guardian")
AZS_UNITS, AZS_SCHEDULE = nil, nil
np:OnRunStart()
check("kind: old names gone", KindOf("Soon") == "normal" and KindOf("Guard") == "normal")

local skulled, skull = Plate("Unheard Of")
skull.shown = true
Scan()
check("kind: skull is a boss", skulled.buiKind == "boss")

target = "Marked"
check("kind: target without any API", KindOf("Marked") == "normal")
UnitClassification = function() return "rareelite" end
check("kind: target classification", KindOf("Marked") == "elite")
UnitClassification = function() return "worldboss" end
check("kind: target world boss", KindOf("Marked") == "boss" and KindOf("Other") == "normal")
AZS_UnitKind = function() return "guardian" end
check("kind: engine before classification", KindOf("Marked") == "guardian")
AZS_UnitKind = function() return "mob" end
UnitClassification = function() return "normal" end
AZS_UNITS, AZS_UNITS_UPDATED = { { kind = "elite", name = "Marked" } }, 2
check("kind: live list after the target APIs", KindOf("Marked") == "elite")
AZS_UnitKind, UnitClassification = nil, nil

-- 3. Target debuffs -------------------------------------------------------------
local mine, other = Plate("Marked"), Plate("Other")
debuffs = { { "d1", 1 }, { "d2", 5 }, { "d3" } }
Scan(); Scan()
local d = mine.debuffs
check("debuffs: three on the target", d[1].shown and d[2].shown and d[3].shown and not d[4].shown)
check("debuffs: none elsewhere", not other.debuffs[1].shown)
check("debuffs: texture", d[2].icon.texture == "d2")
check("debuffs: counts from two up", d[1].count.text == "" and d[2].count.text == "5" and d[3].count.text == "")
check("debuffs: row above the bar", d[1].point[1] == "BOTTOMLEFT" and d[1].point[2] == mine.healthBar
    and d[1].point[4] == 0 and d[2].point[4] == 17 and d[1].point[5] > 0)
local before = d[1].calls + d[2].calls + d[2].icon.calls + d[2].count.calls
Scan()
check("debuffs: idle scan touches nothing", d[1].calls + d[2].calls + d[2].icon.calls + d[2].count.calls == before)
debuffs = { { "d2", 1 } }
Scan()
check("debuffs: expired ones hide", d[1].icon.texture == "d2" and not d[2].shown)
debuffs = { { "a" }, { "b" }, { "c" }, { "d" }, { "e" }, { "f" }, { "g" } }
B:SetModOpt("nameplates", "maxDebuffs", 2)
B:SetModOpt("nameplates", "debuffSize", 20)
Scan()
check("debuffs: options", d[2].shown and not d[3].shown and d[2].width == 20 and d[2].point[4] == 22)
B:SetModOpt("nameplates", "maxDebuffs", 6)
Scan()
check("debuffs: six at most", d[6].shown)
B:SetModOpt("nameplates", "showDebuffs", false)
Scan()
check("debuffs: switched off", not d[1].shown and not d[6].shown)
B:SetModOpt("nameplates", "showDebuffs", true)
Scan()
target = "Other"
Scan()
check("debuffs: follow the target", not d[1].shown and other.debuffs[1].shown)
other.debuffs = nil
check("debuffs: plate without icons", pcall(Scan))

-- 4. Chat filter ------------------------------------------------------------------
local db = B.db
B.db = nil
dofile(dir .. "/Chat.lua")
check("chat: wrapped", ChatFrame_OnEvent ~= StockChat and B.modules.chat.hookedChatEvent == true)
local wrapped = ChatFrame_OnEvent
dofile(dir .. "/Chat.lua")
check("chat: second load does not wrap again", ChatFrame_OnEvent == wrapped and B.modules.chat.hookedChatEvent == true)

-- How many of three chat frames get the event through.
local function Send(ev, text)
    seen = {}
    event, arg1 = ev, text
    for _ = 1, 3 do ChatFrame_OnEvent(ev) end
    return #seen
end
check("chat: nothing dropped before the settings exist", Send("PLAYER_LEVEL_UP", 5) == 3 and Send("CHAT_MSG_SYSTEM", "+2 Str") == 3)
B.db = db
now = now + 60
check("chat: plus text without a level-up", Send("CHAT_MSG_SYSTEM", "+2 Str") == 3)
check("chat: level-up dropped for every frame", Send("PLAYER_LEVEL_UP", 5) == 0)
now = now + 1.4
check("chat: gains dropped for every frame", Send("CHAT_MSG_SYSTEM", "Strength +2") == 0)
check("chat: other system text passes", Send("CHAT_MSG_SYSTEM", "a + b") == 3 and Send("CHAT_MSG_SYSTEM", nil) == 3)
check("chat: player chat passes", Send("CHAT_MSG_SAY", "+2 please") == 3)
now = now + 0.2
check("chat: window over", Send("CHAT_MSG_SYSTEM", "Strength +2") == 3)
check("chat: boss emote with banners", Send("CHAT_MSG_RAID_BOSS_EMOTE", "x") == 3)
B.db.hideBanners = true
check("chat: boss emote without banners", Send("CHAT_MSG_RAID_BOSS_EMOTE", "x") == 0)
B.db.filterChatSpam = false
check("chat: filter off", Send("CHAT_MSG_RAID_BOSS_EMOTE", "x") == 3 and Send("PLAYER_LEVEL_UP", 6) == 3
    and Send("CHAT_MSG_SYSTEM", "+1") == 3)
seen = {}
local result = ChatFrame_OnEvent("CHAT_MSG_SAY", "a", nil, "c")
check("chat: arguments and result kept", result == "stock" and seen[1][1] == "CHAT_MSG_SAY" and seen[1][2] == "a"
    and seen[1][3] == nil and seen[1][4] == "c")

print(string.format("PASS %d  FAIL %d", pass, fail))
if fail > 0 then os.exit(1) end
