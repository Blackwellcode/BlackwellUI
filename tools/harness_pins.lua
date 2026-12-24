-- Offline harness for Pins.lua: loads the module against a small strict mock of
-- the 1.12 client. Unknown widget methods raise an error, and every L[...] key
-- must exist in Locales/de.lua.
-- Usage: lua tools/harness_pins.lua <addon dir>

local dir = arg[1] or "."

local pass, fail = 0, 0
local function check(name, cond, got)
    if cond then
        pass = pass + 1
    else
        fail = fail + 1
        print("FAIL: " .. name .. (got ~= nil and ("  (got " .. tostring(got) .. ")") or ""))
    end
end
local function near(a, b, tol) return a ~= nil and math.abs(a - b) <= (tol or 0.01) end

-- Lua 5.0 names -------------------------------------------------------------
table.getn = function(t) return #t end
math.mod = math.fmod

-- Client mock ---------------------------------------------------------------
local now = 100
GetTime = function() return now end
local cvars = {}
GetCVar = function(n)
    if cvars[n] == nil then error("Couldn't find CVar named '" .. n .. "'") end
    return cvars[n]
end
local mapX, mapY, mapSyncs = 0.5, 0.5, 0
GetPlayerMapPosition = function() return mapX, mapY end
SetMapToCurrentZone = function() mapSyncs = mapSyncs + 1 end

local Widget = {}
Widget.__index = Widget
local created = {}
local function NewWidget(kind, name, parent, layer)
    local w = setmetatable({ kind = kind, name = name, parent = parent, layer = layer,
        shown = true, scripts = {}, alpha = 1, w = 0, h = 0 }, Widget)
    if name then _G[name] = w end
    created[#created + 1] = w
    return w
end
function Widget:SetWidth(v) self.w = v end
function Widget:SetHeight(v) self.h = v end
function Widget:GetWidth() return self.w end
function Widget:GetHeight() return self.h end
function Widget:SetAlpha(v) self.alpha = v end
function Widget:SetPoint(p, rel, rp, x, y) self.x, self.y = x, y end
function Widget:SetAllPoints() end
function Widget:ClearAllPoints() self.x, self.y = nil, nil end
function Widget:SetFrameStrata(v) self.strata = v end
function Widget:SetFrameLevel(v) self.level = v end
function Widget:SetScript(n, f) self.scripts[n] = f end
function Widget:EnableMouse(v) self.mouseOn = v end
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown end
function Widget:Show() self.shown = true end
function Widget:Hide()
    local was = self.shown
    self.shown = false
    if was and self.scripts.OnHide then
        this = self
        self.scripts.OnHide()
    end
end
function Widget:CreateTexture(name, layer) return NewWidget("Texture", name, self, layer) end
function Widget:SetTexture(v) self.texture = v end
function Widget:SetBlendMode(mode) self.blend = mode end
function Widget:SetVertexColor(r, g, b) self.r, self.g, self.b = r, g, b end
CreateFrame = function(kind, name, parent) return NewWidget(kind, name, parent) end

Minimap = NewWidget("Minimap")
Minimap.w, Minimap.h = 140, 140
local zoom = 0
function Minimap:GetZoom() return zoom end
WorldMapFrame = NewWidget("Frame")
WorldMapFrame.shown = false

local tip = { lines = {}, shown = false }
GameTooltip = tip
function tip:SetOwner(o) self.owner = o end
function tip:IsOwned(o) return self.owner == o end
function tip:ClearLines() self.lines = {} end
function tip:AddLine(t) self.lines[#self.lines + 1] = t end
function tip:Show() self.shown = true end
function tip:Hide() self.shown, self.owner = false, nil end
local function tipHas(text)
    for _, l in ipairs(tip.lines) do if l == text then return true end end
    return false
end

-- Core mock -----------------------------------------------------------------
local german = {}
local errors = {}
BlackwellUI = {
    db = { modules = {}, mod = {} },
    modules = {},
    RegisterLocale = function(_, _, t) german = t end,
}
local B = BlackwellUI
dofile(dir .. "/Locales/de.lua")
check("setup: German keys loaded", next(german) ~= nil)
local badKeys = {}
B.L = setmetatable({}, { __index = function(_, k)
    if german[k] == nil then badKeys[#badKeys + 1] = k end
    return k
end })
function B:RegisterModule(key, m) m.key = key; self.modules[key] = m end
function B:ModOpt(m, k, d)
    local t = self.db.mod[m]
    if t and t[k] ~= nil then return t[k] end
    return d
end
function B:IsEnabled(k) return self.db.modules[k] ~= false end
function B:Clock(s)
    s = math.floor(s)
    return string.format("%d:%02d", math.floor(s / 60), math.mod(s, 60))
end
function B:FrameSize(f) return f:GetWidth(), f:GetHeight() end
function B:ReportError(k, e) errors[#errors + 1] = k .. ": " .. tostring(e) end

dofile(dir .. "/Pins.lua")
local mod = B.modules.pins
local GLOW = "Interface\\AddOns\\BlackwellUI\\media\\pins\\glow.tga"

local function Opt(k, v)
    B.db.mod.pins = B.db.mod.pins or {}
    B.db.mod.pins[k] = v
end
local function Shown()
    local list = {}
    for _, w in ipairs(created) do
        if w.kind == "Frame" and w.parent == mod.frame and mod.frame and w.shown then list[#list + 1] = w end
    end
    return list
end
local play = { active = true, phase = "playing" }
local function Tick(state) mod:Update(state or play) end
local function Reset()
    B.db = { modules = {}, mod = {} }
    B.unlocked = nil
    AZS_GetChests, AZS_CHESTS, AZS_GetLairs, AZS_LAIRS = nil, nil, nil, nil
    AZS_LAIRS_UPDATED = nil
    AZS_RUN = { px = 1000, py = 2000 }
    AZS_ZONE = { zname = "Testzone" }
    mapX, mapY, zoom, cvars = 0.5, 0.5, 0, {}
    WorldMapFrame.shown = false
    mod:OnRunStart()
end
local function Hover(pin) this = pin; pin.scripts.OnEnter() end

-- 1. Module table and options ----------------------------------------------
check("module: label, hint, noLook", mod.label == "Radar pins" and mod.noLook == true
    and mod.hint == "Pins stay on the minimap edge when the target is out of range.")
local expected = {
    { "section", "Pins" }, { "toggle", "Caches", "db", "pinCaches", true },
    { "toggle", "Guardian lairs", "db", "pinLairs", true }, { "toggle", "Dormant guardians", "key", "showDormant", true },
    { "choice", "Empty lairs", "db", "pinEmpty", "show" }, { "section", "Look" },
    { "range", "Pin size", "key", "pinSize", 14 }, { "range", "Pin opacity", "key", "pinAlpha", 1 },
    { "color", "Cache colour", "key", "cacheColor" }, { "color", "Active guardian colour", "key", "activeColor" },
    { "color", "Dormant guardian colour", "key", "dormantColor" }, { "section", "Behaviour" },
    { "choice", "Out of range", "db", "pinEdge", "clamp" }, { "range", "Edge pin opacity", "key", "edgeAlpha", 0.75 },
    { "toggle", "Pulse the objective lair", "key", "pulseFlagged", true },
    { "toggle", "Pulse new pins", "key", "pulseNew", false }, { "toggle", "Tooltip on hover", "key", "showTooltip", true },
}
check("options: count", #mod.options == #expected, #mod.options)
for i, e in ipairs(expected) do
    local o = mod.options[i] or {}
    check("options: " .. e[2], o.type == e[1] and o.label == e[2] and (not e[3] or o[e[3]] == e[4])
        and (e[5] == nil or o.default == e[5]))
    check("options: translated " .. e[2], german[e[2]] ~= nil)
    for _, v in ipairs(o.values or {}) do
        check("options: translated value " .. v.label, german[v.label] ~= nil)
    end
end
check("options: hint and label translated", german[mod.hint] ~= nil and german[mod.label] ~= nil)

-- 2. Holder -----------------------------------------------------------------
mod:Create()
mod:ApplyOptions()
check("holder: name, parent, strata, level", mod.frame == BUI_RadarWatcher and mod.watcher == mod.frame
    and mod.frame.parent == Minimap and mod.frame.strata == "HIGH" and mod.frame.level == 25)

-- 3. Visibility -------------------------------------------------------------
Reset()
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
for _, p in ipairs({ "playing", "choosing", "paused" }) do
    Tick({ active = true, phase = p })
    check("visible: " .. p, mod.frame.shown)
end
for _, p in ipairs({ "ready", "dead", "victory" }) do
    Tick({ active = true, phase = p })
    check("hidden: " .. p, not mod.frame.shown)
end
Tick({ active = false, phase = "playing" })
check("hidden: no active run", not mod.frame.shown)
B.db.modules.pins = false
Tick()
check("hidden: module off", not mod.frame.shown)

-- 4. Directions and scale: 466.67 yards on 140 px, so 0.3 px per yard ----------
Reset()
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
Tick()
local p = Shown()[1]
check("place: smaller y is east", p and near(p.x, 30) and near(p.y, 0), p and p.x)
check("place: cache size and opacity", p.w == 14 and p.h == 14 and p.alpha == 1)
AZS_CHESTS = { { id = 1, x = 1100, y = 2000 } }
Tick()
check("place: larger x is north", near(p.x, 0) and near(p.y, 30), p.y)
zoom = 5
AZS_CHESTS = { { id = 1, x = 1000, y = 1980 } }
Tick()
check("place: zoom 5 outdoors", near(p.x, 20 * 140 / 133.33), p.x)
cvars = { minimapZoom = "0", minimapInsideZoom = "5" }
Tick()
check("place: indoors by CVars", near(p.x, 20 * 140 / 50), p.x)
cvars = { minimapZoom = "5", minimapInsideZoom = "0" }
mapX, mapY = 0, 0
Tick()
check("place: outdoors by CVars without a map position", near(p.x, 20 * 140 / 133.33), p.x)
cvars = {}
Tick()
check("place: indoors when no map position exists", near(p.x, 20 * 140 / 50), p.x)
mapX, mapY = 0.5, 0.5
Minimap.w, Minimap.h = 200, 200
zoom = 0
Tick()
check("place: real minimap size", near(p.x, 20 * 200 / 466.67), p.x)
Minimap.w, Minimap.h = 140, 140

-- 5. Movement between ticks ----------------------------------------------------
Reset()
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
Tick()
AZS_RUN.py = 1950
arg1 = 0.02
mod.frame.scripts.OnUpdate()
check("move: throttled", near(p.x, 30), p.x)
arg1 = 0.04
mod.frame.scripts.OnUpdate()
check("move: follows the player between ticks", near(p.x, 15), p.x)

-- 6. Out of range -----------------------------------------------------------
Reset()
AZS_CHESTS = { { id = 1, x = 1500, y = 1000 } }
Tick()
check("edge: smaller and fainter", p.w == 10 and near(p.alpha, 0.75), p.w)
check("edge: direction kept", near(p.x / p.y, 2), p.x / p.y)
check("edge: at the edge, fully on the map", p.x + p.w / 2 <= 70 and p.x > 60, p.x)
Opt("pinAlpha", 0.5)
Tick()
check("edge: opacity multiplies", near(p.alpha, 0.375), p.alpha)
B.db.pinEdge = "hide"
Tick()
check("edge: hidden on request", #Shown() == 0)
B.db.pinEdge = "clamp"
AZS_CHESTS = { { id = 1, x = 1000, y = 1770 } }
Tick()
check("edge: near pin full size but not cut", p.w == 14 and p.x + 7 <= 70, p.x)

-- 7. Lairs: size, colours, filters --------------------------------------------
Reset()
AZS_GetLairs = function()
    return {
        { index = 1, name = "A", x = 1000, y = 1990, state = "awake", awake = 1 },
        { index = 2, name = "B", x = 1000, y = 1980, state = "asleep", awake = 0 },
        { index = 3, name = "C", x = 1000, y = 1970, state = "empty", left = 90 },
        { index = 4, name = "D", x = 1000, y = 1960, active = 1 },
    }
end
Tick()
local s = Shown()
check("lairs: four pins, 2 px larger", #s == 4 and s[1].w == 16, #s)
check("lairs: awake colour", s[1].icon.r == 1 and s[1].icon.g == 0.25)
check("lairs: dormant colour", s[2].icon.r == 0.20 and s[2].icon.b == 1)
check("lairs: empty is grey", s[3].icon.r == s[3].icon.g and s[3].icon.g == s[3].icon.b)
check("lairs: active flag counts as active", s[4].icon.g == 0.25)
Opt("showDormant", false)
Tick()
check("lairs: dormant hidden", #Shown() == 3)
B.db.pinEmpty = "hide"
Tick()
check("lairs: empty hidden", #Shown() == 2)
B.db.pinLairs = false
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
Tick()
check("lairs: all off leaves the cache", #Shown() == 1)
B.db.pinCaches = false
Tick()
check("caches: off", #Shown() == 0)

-- 8. Map fractions ------------------------------------------------------------
Reset()
AZS_RUN = {}
AZS_CHESTS = {
    { id = 1, x = 0, y = 0, mx = 0.60, my = 0.50 },
    -- 300 yards west and 200 north: 0.30 of a 1000 yard width, 0.30 of its height
    { id = 2, x = 200, y = 300, mx = 0.30, my = 0.20 },
}
Tick()
s = Shown()
check("fractions: offset east", s[1] and near(s[1].x, 100 * 0.3), s[1] and s[1].x)
AZS_CHESTS = { { id = 3, mx = 50, my = 60 } }
Tick()
check("fractions: percent, 3:2 height, width remembered", near(Shown()[1].y, -0.10 * 1000 * 2 / 3 * 0.3), Shown()[1].y)
AZS_ZONE = { zname = "Elsewhere" }
Tick()
check("fractions: unknown zone width draws nothing", #Shown() == 0)
-- A farther pair with the same number of targets replaces a rough width.
AZS_CHESTS = { { id = 4, x = 0, y = 0, mx = 0.50, my = 0.50 }, { id = 5, x = 0, y = 30, mx = 0.45, my = 0.50 } }
Tick()
AZS_CHESTS = { { id = 4, x = 0, y = 0, mx = 0.50, my = 0.50 }, { id = 6, x = 0, y = 400, mx = 0.10, my = 0.50 } }
Tick()
AZS_CHESTS = { { id = 7, mx = 0.60, my = 0.50 } }
Tick()
check("fractions: longer pair replaces width", Shown()[1] and near(Shown()[1].x, 100 * 0.3), Shown()[1] and Shown()[1].x)

-- 9. SetMapToCurrentZone ---------------------------------------------------------
Reset()
now = now + 100
mapX, mapY, mapSyncs = 0, 0, 0
WorldMapFrame.shown = true
Tick()
check("map sync: not while the world map is open", mapSyncs == 0)
WorldMapFrame.shown = false
Tick(); Tick()
check("map sync: once, then throttled", mapSyncs == 1, mapSyncs)
now = now + 10
Tick()
check("map sync: again later", mapSyncs == 2, mapSyncs)

-- 10. Pulses --------------------------------------------------------------------
local function HaloMoves(pin)
    local lo, hi = 9, -9
    for _ = 1, 20 do
        now = now + 0.05
        mod:UpdateRadar()
        lo, hi = math.min(lo, pin.halo.alpha), math.max(hi, pin.halo.alpha)
    end
    return hi - lo > 0.05
end
Reset()
AZS_LAIRS = { { id = 7, x = 1000, y = 1990, state = "asleep", flag = 1 } }
Tick()
p = Shown()[1]
check("pulse: objective breathes in gold", HaloMoves(p) and p.halo.r == 1 and p.halo.g == 0.80)
check("pulse: halo behind the icon", p.halo.layer == "BACKGROUND" and p.halo.texture == GLOW)
Opt("pulseFlagged", false)
Tick()
check("pulse: objective pulse off", not HaloMoves(p) and not p.halo:IsShown())
Reset()
Opt("pulseNew", true)
AZS_CHESTS = { { id = 1, x = 1000, y = 1990 } }
Tick()
check("pulse: new pin", HaloMoves(p))
now = now + 3
check("pulse: ends after 3 s", not HaloMoves(p))
AZS_CHESTS = { { id = 2, x = 1000, y = 1980 }, { id = 1, x = 1000, y = 1990 } }
Tick()
s = Shown()
check("pulse: seen survives reordering", HaloMoves(s[1]) and not HaloMoves(s[2]))
now = now + 5
mod:OnRunStart()
Tick()
check("pulse: run start forgets", HaloMoves(s[2]))

-- 11. Tooltip -------------------------------------------------------------------
Reset()
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
AZS_LAIRS = {
    { index = 1, name = "Vishas", x = 1000, y = 1950, state = "awake", flag = 1 },
    { index = 2, x = 1000, y = 1960, state = "asleep" },
    { index = 3, name = "Ironspine", x = 1000, y = 1970, state = "empty", left = 102 },
    { index = 4, name = "Thalnos", x = 1000, y = 1970, state = "empty" },
}
AZS_LAIRS_UPDATED = now
Tick()
s = Shown()
check("tooltip: pins take the mouse", s[1].mouseOn == true)
Hover(s[1])
check("tooltip: cache", tip.shown and tip.owner == s[1] and tip.lines[1] == "Cache of Wealth"
    and tip.lines[2] == "Break open for gold, stats & card upgrades." and tipHas("100 yards away"))
Hover(s[2])
check("tooltip: active objective", tip.lines[1] == "Vishas" and tipHas("Primary Objective")
    and tipHas("BOSS / GUARDIAN ACTIVE: Vishas") and tipHas("50 yards away"))
Hover(s[3])
check("tooltip: nameless dormant lair", tip.lines[1] == "Guardian Lair 2"
    and tipHas("Dormant Guardian: Target (Approach to awaken)") and not tipHas("Primary Objective"))
Hover(s[5])
check("tooltip: empty without a time", tipHas("Empty lair"))
Hover(s[4])
check("tooltip: respawn time", tipHas("Empty lair (Respawns in 1:42)"))
now = now + 10
Tick()
check("tooltip: countdown runs", tipHas("Empty lair (Respawns in 1:32)"))
Tick({ active = true, phase = "paused" })
now = now + 1
Tick({ active = true, phase = "paused" })
check("tooltip: countdown frozen while paused", tipHas("Empty lair (Respawns in 1:42)"))
AZS_LAIRS[3] = { index = 9, name = "Azshir", x = 1000, y = 1970, state = "asleep" }
Tick()
check("tooltip: refreshed for a reused pin", tip.lines[1] == "Azshir")
AZS_LAIRS = nil
Tick()
check("tooltip: hidden with its pin", not tip.shown)
Hover(Shown()[1])
this = Shown()[1]
this.scripts.OnLeave()
check("tooltip: hidden on leave", not tip.shown)
Hover(Shown()[1])
Tick({ active = true, phase = "dead" })
check("tooltip: hidden with the radar", not tip.shown)
Tick()
Hover(Shown()[1])
Opt("showTooltip", false)
mod:ApplyOptions()
Tick()
check("tooltip: option off", not tip.shown and Shown()[1].mouseOn == false)
Hover(Shown()[1])
check("tooltip: stays off", not tip.shown)

-- 12. Preview ---------------------------------------------------------------------
Reset()
AZS_RUN = nil
B.unlocked = true
Tick(nil)
s = Shown()
local edge = 0
for _, w in ipairs(s) do if w.alpha < 1 then edge = edge + 1 end end
check("preview: a few pins, one at the edge", mod.frame.shown and #s >= 3 and edge == 1, #s)
AZS_RUN = { px = 1000, py = 2000 }
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 } }
Tick()
check("preview: real data wins", #Shown() == 1)
B.unlocked, B.db.demo, AZS_CHESTS = nil, true, nil
Tick({ active = false })
check("preview: demo mode", mod.frame.shown and #Shown() >= 3)
B.db.demo = nil
Tick()
check("preview: gone in a run without data", #Shown() == 0)

-- 13. Missing globals ---------------------------------------------------------------
Reset()
AZS_RUN, AZS_ZONE = nil, nil
AZS_GetLairs = function() return nil end
AZS_LAIRS = { "junk", { index = 1 }, { index = 2, x = "10", y = "20" } }
local savedPos, savedCVar, savedSync, savedMap = GetPlayerMapPosition, GetCVar, SetMapToCurrentZone, WorldMapFrame
GetPlayerMapPosition, GetCVar, SetMapToCurrentZone, WorldMapFrame = nil, nil, nil, nil
local ok, err = pcall(Tick)
check("robust: nothing available", ok and #Shown() == 0, err)
AZS_RUN = { px = "10", py = "20" }
ok, err = pcall(Tick)
check("robust: numbers as strings", ok and #Shown() == 1, err)
GetPlayerMapPosition, GetCVar, SetMapToCurrentZone, WorldMapFrame = savedPos, savedCVar, savedSync, savedMap

-- 14. The 20 Hz path allocates nothing -------------------------------------------------
Reset()
AZS_CHESTS = { { id = 1, x = 1000, y = 1900 }, { id = 2, x = 3000, y = 1900 } }
AZS_LAIRS = { { index = 1, x = 1000, y = 1950, state = "awake", flag = 1 } }
Tick()
arg1 = 0.06
collectgarbage()
collectgarbage("stop")
local before = collectgarbage("count")
for _ = 1, 1000 do
    now = now + 0.05
    mod.frame.scripts.OnUpdate()
end
local grown = collectgarbage("count") - before
collectgarbage("restart")
check("memory: 1000 position passes allocate nothing", grown < 1, string.format("%.1f KB", grown))

-- 15. Whole run ---------------------------------------------------------------------------
for _, e in ipairs(errors) do print("  reported: " .. e) end
check("run: no reported errors", #errors == 0)
check("run: every text key is translated", #badKeys == 0, table.concat(badKeys, " | "))
local highlight = false
for _, w in ipairs(created) do if w.layer == "HIGHLIGHT" then highlight = true end end
check("run: no HIGHLIGHT layer", not highlight)

print(string.format("PASS %d  FAIL %d", pass, fail))
if fail > 0 then os.exit(1) end
