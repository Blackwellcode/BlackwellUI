-------------------------------------------------------------------------------
--  BlackwellUI for Azeroth Survivors  -  Pins.lua
--  Copyright (c) 2026 Blackwell Code. All rights reserved. See LICENSE.
--  Treasure caches and guardian lairs as pins on the square, north-up minimap.
--  Update() (10 Hz) reads the game data into reused target records and paints
--  the pins; UpdateRadar() (20 Hz while visible) only moves them.
--  Lua 5.0 / WoW 1.12.1: no '#', no '%', no string methods.
-------------------------------------------------------------------------------

local B = BlackwellUI
local L = B.L
local mod = {}
mod.label = "Radar pins"
mod.hint = "Pins stay on the minimap edge when the target is out of range."
mod.noLook = true

local MEDIA = "Interface\\AddOns\\BlackwellUI\\media\\pins\\"
local ART = { cache = MEDIA .. "cache.tga", lair = MEDIA .. "lair.tga", glow = MEDIA .. "glow.tga" }

-- Yards across the whole minimap for zoom 0..5 (list index = zoom + 1).
local OUTDOOR_YARDS = { 466.67, 400, 333.33, 266.67, 200, 133.33 }
local INDOOR_YARDS = { 300, 240, 180, 120, 80, 50 }

local MOVE_INTERVAL = 0.05
local TIP_INTERVAL = 0.5
local ZONE_MAP_RETRY = 5
local NEW_PULSE_SECONDS = 3
local LAIR_EXTRA = 2
local EDGE_SHRINK = 0.7
local EDGE_MARGIN = 1
local MAP_ASPECT = 2 / 3
-- Pairs closer than this give a map width with too much rounding error.
local MIN_PAIR_YARDS = 20

local DEFAULT_SIZE, DEFAULT_ALPHA, DEFAULT_EDGE_ALPHA = 14, 1, 0.75
local CACHE_COLOR = { r = 1, g = 0.82, b = 0.15 }
local ACTIVE_COLOR = { r = 1, g = 0.25, b = 0.25 }
local DORMANT_COLOR = { r = 0.20, g = 0.70, b = 1 }
local EMPTY_COLOR = { r = 0.55, g = 0.55, b = 0.55 }
local GOLD = { r = 1, g = 0.80, b = 0.25 }

mod.options = {
    { type = "section", label = "Pins" },
    { type = "toggle", db = "pinCaches", label = "Caches", default = true },
    { type = "toggle", db = "pinLairs", label = "Guardian lairs", default = true },
    { type = "toggle", key = "showDormant", label = "Dormant guardians", default = true, depends = "pinLairs" },
    { type = "choice", db = "pinEmpty", label = "Empty lairs", default = "show", depends = "pinLairs",
      values = { { value = "show", label = "Show" }, { value = "hide", label = "Hide" } } },
    { type = "section", label = "Look" },
    { type = "range", key = "pinSize", label = "Pin size", min = 8, max = 24, step = 1, default = DEFAULT_SIZE, format = "%d px" },
    { type = "range", key = "pinAlpha", label = "Pin opacity", min = 0.3, max = 1, step = 0.05, default = DEFAULT_ALPHA, format = "pct" },
    { type = "color", key = "cacheColor", label = "Cache colour", default = CACHE_COLOR, depends = "pinCaches" },
    { type = "color", key = "activeColor", label = "Active guardian colour", default = ACTIVE_COLOR, depends = "pinLairs" },
    { type = "color", key = "dormantColor", label = "Dormant guardian colour", default = DORMANT_COLOR, depends = "pinLairs" },
    { type = "section", label = "Behaviour" },
    { type = "choice", db = "pinEdge", label = "Out of range", default = "clamp",
      values = { { value = "clamp", label = "Keep on the edge" }, { value = "hide", label = "Hide" } } },
    { type = "range", key = "edgeAlpha", label = "Edge pin opacity", min = 0.2, max = 1, step = 0.05, default = DEFAULT_EDGE_ALPHA, format = "pct" },
    { type = "toggle", key = "pulseFlagged", label = "Pulse the objective lair", default = true, depends = "pinLairs" },
    { type = "toggle", key = "pulseNew", label = "Pulse new pins", default = false },
    { type = "toggle", key = "showTooltip", label = "Tooltip on hover", default = true },
}

-- Preview pins: offsets from the player in yards (east, south).
local PREVIEW = {
    { kind = "cache", id = "preview1", east = 34, south = -28 },
    { kind = "lair", id = "preview2", index = 1, name = "Shrine Warden", state = "awake", awake = 1, flag = 1, east = -42, south = -20 },
    { kind = "lair", id = "preview3", index = 2, name = "Bloodmage Thalnos", state = "asleep", east = 22, south = 44 },
    { kind = "lair", id = "preview4", index = 3, name = "Ironspine", state = "empty", left = 102, east = -30, south = 38 },
    { kind = "cache", id = "preview5", east = 900, south = 350 },
}

-- Settings snapshot, so the 20 Hz path does no option lookups.
local cfg = {}

-- targets[1..targetCount] are live; later records are spare. pins[i] draws
-- targets[i].
local targets, targetCount = {}, 0
local pins = {}

-- Time each target was first drawn in this run, by identity key.
local firstSeen = {}

-- Map width in yards per zone, the span it came from and the target places
-- last looked at.
local zoneYards, zoneSpan, zonePlaces = {}, {}, {}

-- Player position: world yards and / or map fractions (nil when unknown).
local heroX, heroY, heroMX, heroMY
local mapYards = nil
local indoors = false
local lastMapSync = nil

local hoverPin, tipKey, tipTime

-------------------------------------------------------------------------------
--  Reading the game data
-------------------------------------------------------------------------------
local function ReadSettings()
    local db = B.db
    cfg.caches = db.pinCaches ~= false
    cfg.lairs = db.pinLairs ~= false
    cfg.empty = db.pinEmpty ~= "hide"
    cfg.clamp = db.pinEdge ~= "hide"
    cfg.dormant = B:ModOpt("pins", "showDormant", true)
    cfg.size = B:ModOpt("pins", "pinSize", DEFAULT_SIZE)
    cfg.alpha = B:ModOpt("pins", "pinAlpha", DEFAULT_ALPHA)
    cfg.edgeAlpha = B:ModOpt("pins", "edgeAlpha", DEFAULT_EDGE_ALPHA)
    cfg.cacheColor = B:ModOpt("pins", "cacheColor", CACHE_COLOR)
    cfg.activeColor = B:ModOpt("pins", "activeColor", ACTIVE_COLOR)
    cfg.dormantColor = B:ModOpt("pins", "dormantColor", DORMANT_COLOR)
    cfg.pulseFlagged = B:ModOpt("pins", "pulseFlagged", true)
    cfg.pulseNew = B:ModOpt("pins", "pulseNew", false)
    cfg.tooltip = B:ModOpt("pins", "showTooltip", true) and true or false
end

local function Pair(a, b)
    a, b = tonumber(a), tonumber(b)
    if a and b then return a, b end
    return nil, nil
end

-- Map position as 0-1 fractions; 0,0 is the client's "not on this map".
local function Fractions(a, b)
    a, b = Pair(a, b)
    if not a or (a == 0 and b == 0) then return nil, nil end
    if a > 1 or b > 1 then return a / 100, b / 100 end
    return a, b
end

local function LocatePlayer()
    heroX, heroY, heroMX, heroMY = nil, nil, nil, nil
    if type(AZS_RUN) == "table" then
        heroX, heroY = Pair(AZS_RUN.px, AZS_RUN.py)
    end
    if type(GetPlayerMapPosition) == "function" then
        heroMX, heroMY = Fractions(GetPlayerMapPosition("player"))
    end
end

local function WorldMapOpen()
    return WorldMapFrame and WorldMapFrame:IsVisible()
end

-- The client reports 0,0 while its map points at another zone.
local function SyncZoneMap()
    if heroMX or WorldMapOpen() or type(SetMapToCurrentZone) ~= "function" then return end
    local now = GetTime()
    if lastMapSync and now - lastMapSync < ZONE_MAP_RETRY then return end
    lastMapSync = now
    SetMapToCurrentZone()
    LocatePlayer()
end

local function ZoomCVar(name)
    if type(GetCVar) ~= "function" then return nil end
    -- GetCVar throws for a CVar this client does not have.
    local ok, value = pcall(GetCVar, name)
    if ok then return tonumber(value) end
    return nil
end

local function DetectIndoors()
    local zoom = Minimap:GetZoom()
    local outside, inside = ZoomCVar("minimapZoom"), ZoomCVar("minimapInsideZoom")
    if zoom and outside and inside and outside ~= inside then
        if zoom == inside then
            indoors = true
            return
        elseif zoom == outside then
            indoors = false
            return
        end
    end
    -- An open world map shows any zone, so its 0,0 proves nothing.
    if type(GetPlayerMapPosition) == "function" and not WorldMapOpen() then
        indoors = (heroMX == nil)
    end
end

local function SourceList(getter, fallback)
    local list = nil
    if type(getter) == "function" then list = getter() end
    if type(list) ~= "table" then list = fallback end
    if type(list) == "table" then return list end
    return nil
end

local function IdentityOf(kind, src, wx, wy, mx, my)
    if src.id ~= nil then return kind .. ":id:" .. tostring(src.id) end
    if src.index ~= nil then return kind .. ":index:" .. tostring(src.index) end
    if wx then
        return kind .. ":at:" .. math.floor(wx + 0.5) .. ":" .. math.floor(wy + 0.5)
    end
    return kind .. ":map:" .. math.floor((mx or 0) * 1000 + 0.5) .. ":" .. math.floor((my or 0) * 1000 + 0.5)
end

local function LairMood(src)
    local awake = src.awake
    local count = tonumber(awake) or 0
    if src.state == "awake" or awake == true or count > 0 then return "active" end
    if src.state == "asleep" then return "dormant" end
    if src.active and src.active ~= 0 then return "active" end
    return "empty"
end

local function AddTarget(kind, src, position)
    targetCount = targetCount + 1
    local t = targets[targetCount]
    if not t then
        t = {}
        targets[targetCount] = t
    end
    t.kind = kind
    t.wx, t.wy = Pair(src.x, src.y)
    t.mx, t.my = Fractions(src.mx, src.my)
    t.east, t.south = src.east, src.south
    t.key = IdentityOf(kind, src, t.wx, t.wy, t.mx, t.my)
    t.dist = nil
    if kind == "lair" then
        t.mood = LairMood(src)
        t.name = src.name
        if t.name == "" then t.name = nil end
        t.number = src.index or src.id or position
        t.flagged = (tonumber(src.flag) == 1) or src.flag == true
        t.left = tonumber(src.left) or tonumber(src.respawn)
        t.wanted = cfg.lairs and (t.mood == "active"
            or (t.mood == "dormant" and cfg.dormant)
            or (t.mood == "empty" and cfg.empty))
    else
        t.mood, t.name, t.number, t.left = nil, nil, nil, nil
        t.flagged = false
        t.wanted = cfg.caches
    end
end

local function AddList(kind, list)
    if not list then return end
    for i = 1, table.getn(list) do
        if type(list[i]) == "table" then AddTarget(kind, list[i], i) end
    end
end

-- Yards per map width from the two targets farthest apart that carry both
-- kinds of position. A longer pair later on replaces a shorter one.
local function LearnMapWidth()
    local zone = (type(AZS_ZONE) == "table" and AZS_ZONE.zname) or ""
    -- The weighted sum changes when a target is replaced by another one.
    local both, places = 0, 0
    for i = 1, targetCount do
        local t = targets[i]
        if t.wx and t.mx then
            both = both + 1
            places = places + t.wx + t.wy * 3
        end
    end
    if both >= 2 and (not zoneYards[zone] or zonePlaces[zone] ~= places) then
        local best, width = zoneSpan[zone] or 0, nil
        for i = 1, targetCount - 1 do
            local a = targets[i]
            if a.wx and a.mx then
                for j = i + 1, targetCount do
                    local b = targets[j]
                    if b.wx and b.mx then
                        local dx, dy = a.wx - b.wx, a.wy - b.wy
                        local yards = math.sqrt(dx * dx + dy * dy)
                        if yards >= MIN_PAIR_YARDS and yards > best then
                            local mx, my = a.mx - b.mx, (a.my - b.my) * MAP_ASPECT
                            local widths = math.sqrt(mx * mx + my * my)
                            if widths > 0 then
                                best, width = yards, yards / widths
                            end
                        end
                    end
                end
            end
        end
        if width then
            zoneYards[zone], zoneSpan[zone] = width, best
        end
        zonePlaces[zone] = places
    end
    mapYards = zoneYards[zone]
end

-- Offset from the player in yards (east, south); nil when it cannot be known.
local function OffsetTo(t)
    if t.east then return t.east, t.south end
    if heroX and t.wx then
        -- World x grows to the north and y to the west.
        return heroY - t.wy, heroX - t.wx
    end
    if heroMX and t.mx and mapYards then
        return (t.mx - heroMX) * mapYards, (t.my - heroMY) * mapYards * MAP_ASPECT
    end
    return nil, nil
end

local function CollectTargets(preview)
    targetCount = 0
    AddList("cache", SourceList(AZS_GetChests, AZS_CHESTS))
    AddList("lair", SourceList(AZS_GetLairs, AZS_LAIRS))
    LearnMapWidth()
    if not preview then return end
    for i = 1, targetCount do
        if OffsetTo(targets[i]) then return end
    end
    -- Nothing real to draw: show the invented pins instead.
    targetCount = 0
    for i = 1, table.getn(PREVIEW) do
        AddTarget(PREVIEW[i].kind, PREVIEW[i], i)
    end
end

-------------------------------------------------------------------------------
--  Tooltip
-------------------------------------------------------------------------------
local function OwnsTooltip(pin)
    if type(GameTooltip.IsOwned) == "function" then return GameTooltip:IsOwned(pin) end
    return true
end

local function CloseTooltip()
    if hoverPin and OwnsTooltip(hoverPin) then GameTooltip:Hide() end
    hoverPin, tipKey = nil, nil
end

-- The respawn countdown stands still unless the game is playing.
local function RespawnLeft(t)
    if not t.left then return 0 end
    local left = t.left
    local stamp = tonumber(AZS_LAIRS_UPDATED)
    if mod.phase == "playing" and stamp and not t.east then
        local age = GetTime() - stamp
        if age > 0 then left = left - age end
    end
    return left
end

local function FillTooltip(pin)
    local t = pin.target
    tipKey, tipTime = t.key, GetTime()
    GameTooltip:SetOwner(pin, "ANCHOR_LEFT")
    GameTooltip:ClearLines()
    if t.kind == "cache" then
        local c = cfg.cacheColor
        GameTooltip:AddLine(L["Cache of Wealth"], c.r, c.g, c.b)
        GameTooltip:AddLine(L["Break open for gold, stats & card upgrades."], 0.85, 0.85, 0.85)
    else
        local name = t.name or L["Target"]
        GameTooltip:AddLine(t.name or string.format(L["Guardian Lair %s"], tostring(t.number)), 1, 1, 1)
        if t.flagged then
            GameTooltip:AddLine(L["Primary Objective"], GOLD.r, GOLD.g, GOLD.b)
        end
        if t.mood == "active" then
            local c = cfg.activeColor
            GameTooltip:AddLine(string.format(L["BOSS / GUARDIAN ACTIVE: %s"], name), c.r, c.g, c.b)
        elseif t.mood == "dormant" then
            local c = cfg.dormantColor
            GameTooltip:AddLine(string.format(L["Dormant Guardian: %s (Approach to awaken)"], name), c.r, c.g, c.b)
        else
            local left = RespawnLeft(t)
            if left > 0 then
                GameTooltip:AddLine(string.format(L["Empty lair (Respawns in %s)"], B:Clock(left)), 0.7, 0.7, 0.7)
            else
                GameTooltip:AddLine(L["Empty lair"], 0.7, 0.7, 0.7)
            end
        end
    end
    if t.dist then
        GameTooltip:AddLine(string.format(L["%d yards away"], math.floor(t.dist + 0.5)), 0.75, 0.85, 1)
    end
    GameTooltip:Show()
end

local function PinEnter()
    if not cfg.tooltip then return end
    hoverPin = this
    FillTooltip(this)
end

local function PinLeave()
    if hoverPin == this then CloseTooltip() end
end

-- The hovered frame may show another target now, or none.
local function RefreshTooltip()
    if not hoverPin then return end
    if not cfg.tooltip or not hoverPin:IsShown() or not OwnsTooltip(hoverPin) then
        CloseTooltip()
    elseif hoverPin.target.key ~= tipKey or GetTime() - tipTime >= TIP_INTERVAL then
        FillTooltip(hoverPin)
    end
end

-------------------------------------------------------------------------------
--  Drawing
-------------------------------------------------------------------------------
local function NewPin()
    local pin = CreateFrame("Frame", nil, mod.frame)
    pin:SetWidth(DEFAULT_SIZE)
    pin:SetHeight(DEFAULT_SIZE)

    local halo = pin:CreateTexture(nil, "BACKGROUND")
    halo:SetTexture(ART.glow)
    halo:SetBlendMode("ADD")
    halo:SetPoint("CENTER", pin, "CENTER", 0, 0)
    pin.halo = halo

    local icon = pin:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(pin)
    pin.icon = icon

    pin:EnableMouse(false)
    pin.mouse = false
    pin:SetScript("OnEnter", PinEnter)
    pin:SetScript("OnLeave", PinLeave)
    pin:Hide()
    return pin
end

local function TintOf(t)
    if t.kind == "cache" then return cfg.cacheColor end
    if t.mood == "active" then return cfg.activeColor end
    if t.mood == "dormant" then return cfg.dormantColor end
    return EMPTY_COLOR
end

-- What changes with the data or the settings, not with movement.
local function PaintPins()
    for i = 1, targetCount do
        local t = targets[i]
        local pin = pins[i]
        if not pin then
            pin = NewPin()
            pins[i] = pin
        end
        pin.target = t
        if pin.art ~= t.kind then
            pin.art = t.kind
            pin.icon:SetTexture(ART[t.kind])
        end
        local c = TintOf(t)
        pin.icon:SetVertexColor(c.r, c.g, c.b)
        if t.flagged and cfg.pulseFlagged then c = GOLD end
        pin.halo:SetVertexColor(c.r, c.g, c.b)
        -- A pin that takes the mouse blocks map clicks, so only when needed.
        if pin.mouse ~= cfg.tooltip then
            pin.mouse = cfg.tooltip
            pin:EnableMouse(cfg.tooltip)
        end
    end
    local i = targetCount + 1
    while pins[i] do
        pins[i]:Hide()
        i = i + 1
    end
end

local function PlaceHalo(pin, t, size, now)
    local strength, spread
    if t.flagged and cfg.pulseFlagged then
        local wave = 0.5 + 0.5 * math.sin(now * 3.5)
        strength, spread = 0.40 + 0.55 * wave, 2.0 + 0.5 * wave
    elseif cfg.pulseNew and now - firstSeen[t.key] < NEW_PULSE_SECONDS then
        local wave = 0.5 + 0.5 * math.sin(now * 8)
        strength, spread = 0.25 + 0.65 * wave, 1.8 + 0.7 * wave
    else
        pin.halo:Hide()
        return
    end
    pin.halo:SetWidth(size * spread)
    pin.halo:SetHeight(size * spread)
    pin.halo:SetAlpha(strength)
    pin.halo:Show()
end

local function PlacePin(pin, t, halfYards, halfW, halfH, now)
    local east, south
    if t.wanted then east, south = OffsetTo(t) end
    if not east then
        t.dist = nil
        pin:Hide()
        return
    end
    t.dist = math.sqrt(east * east + south * south)

    local outside = math.abs(east) > halfYards or math.abs(south) > halfYards
    if outside and not cfg.clamp then
        pin:Hide()
        return
    end

    local size, alpha = cfg.size, cfg.alpha
    if t.kind == "lair" then size = size + LAIR_EXTRA end
    if outside then
        size = math.floor(size * EDGE_SHRINK + 0.5)
        alpha = alpha * cfg.edgeAlpha
    end

    -- Pull the pin back along its direction until all of it is on the map.
    local x, y = east / halfYards * halfW, -south / halfYards * halfH
    local limitX = halfW - size / 2 - EDGE_MARGIN
    local limitY = halfH - size / 2 - EDGE_MARGIN
    local pull = 1
    if math.abs(x) > limitX then pull = limitX / math.abs(x) end
    if math.abs(y) * pull > limitY then pull = limitY / math.abs(y) end

    if not firstSeen[t.key] then firstSeen[t.key] = now end
    pin:SetWidth(size)
    pin:SetHeight(size)
    pin:SetAlpha(alpha)
    pin:ClearAllPoints()
    pin:SetPoint("CENTER", mod.frame, "CENTER", x * pull, y * pull)
    PlaceHalo(pin, t, size, now)
    pin:Show()
end

-- Runs 20 times a second: must not create tables or closures.
function mod:UpdateRadar()
    if not self.frame then return end
    self.sinceMove = 0
    LocatePlayer()
    local ranges = indoors and INDOOR_YARDS or OUTDOOR_YARDS
    local yards = ranges[(Minimap:GetZoom() or 0) + 1] or ranges[1]
    local w, h = B:FrameSize(Minimap)
    -- No layout yet: nowhere to put a pin.
    local ready = w and h and w > 0 and h > 0
    local now = GetTime()
    for i = 1, targetCount do
        local pin = pins[i]
        if pin then
            if ready then
                PlacePin(pin, targets[i], yards / 2, w / 2, h / 2, now)
            else
                pin:Hide()
            end
        end
    end
end

-------------------------------------------------------------------------------
--  Module interface
-------------------------------------------------------------------------------
local function OnMoveTimer()
    mod.sinceMove = (mod.sinceMove or 0) + (arg1 or 0)
    if mod.sinceMove < MOVE_INTERVAL then return end
    mod.sinceMove = 0
    -- ReportError speaks once per message; a raw error would repeat at 20 Hz.
    local ok, err = pcall(mod.UpdateRadar, mod)
    if not ok then B:ReportError("pins", err) end
end

function mod:Create()
    if not Minimap then return end
    local f = CreateFrame("Frame", "BUI_RadarWatcher", Minimap)
    self.frame = f
    self.watcher = f
    f:SetAllPoints(Minimap)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(25)
    f:SetScript("OnUpdate", OnMoveTimer)
    f:SetScript("OnHide", CloseTooltip)
    ReadSettings()
    f:Hide()
end

function mod:Update(state)
    local f = self.frame
    if not f then return end
    local preview = (B.unlocked or B.db.demo) and true or false
    local phase = state and state.active and state.phase
    self.phase = phase
    local inRun = phase == "playing" or phase == "choosing" or phase == "paused"
    if not B:IsEnabled("pins") or not (preview or inRun) then
        f:Hide()
        return
    end

    ReadSettings()
    LocatePlayer()
    SyncZoneMap()
    DetectIndoors()
    CollectTargets(preview)
    PaintPins()
    self:UpdateRadar()
    f:Show()
    RefreshTooltip()
end

function mod:ApplyOptions()
    if not self.frame then return end
    -- The core ticks after every settings change; that Update repaints the pins.
    ReadSettings()
    if not cfg.tooltip then CloseTooltip() end
end

function mod:OnRunStart()
    for key in pairs(firstSeen) do firstSeen[key] = nil end
    -- Without a zone name the learned width belonged to the last run's map.
    zoneYards[""], zoneSpan[""], zonePlaces[""] = nil, nil, nil
end

B:RegisterModule("pins", mod)
