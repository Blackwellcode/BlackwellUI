-------------------------------------------------------------------------------
--  BlackwellUI for Azeroth Survivors  -  Build.lua
--  Copyright (c) 2026 Blackwell Code. All rights reserved. See LICENSE.
--  Cooldown Manager / Active Build Spells & Aura Buff Tracker.
--  - Centered layout between Hero and Target frames
--  - 36x36 crisp square tiles with 1px black border
--  - Trimmed icons (0.08, 0.92, 0.08, 0.92) eliminating Blizzard borders
--  - Dark swipe cooldown overlay with a bold countdown timer in the centre
--  - Stack / Rank number in bottom-right corner
--  - Full dictionary matching all Azeroth Survivors abilities
--  - Aura Buff Bars with square spell icons and full spell-color matching bars
--  Lua 5.0 / WoW 1.12.1: no '#', no '%', no string methods.
-------------------------------------------------------------------------------

local B = BlackwellUI
local L = B.L
local mod = {}
mod.label = "Build & Cooldowns"

local MAX_TILES = 8
local TILE_SIZE = 32
local TILE_GAP = 2
local MAX_BUFFS = 5
local BUFF_WIDTH = 220
local BUFF_HEIGHT = 16
-- Buff rows built once; the "Max buff bars" option shows up to this many.
local BUFF_POOL = 10
local BUFF_GAP = 2

mod.hint = "Your spells with cooldowns, ranks and upgrade tooltips."
mod.options = {
    { type = "section", label = "Spell tiles" },
    { type = "range",  key = "tileSize", label = "Tile size", min = 24, max = 48, step = 2, default = 32, format = "%d px" },
    { type = "range",  key = "tileGap", label = "Tile spacing", min = 0, max = 12, step = 1, default = 2, format = "%d px" },
    { type = "range",  key = "tilesPerRow", label = "Tiles per row", min = 1, max = 8, step = 1, default = 8, format = "%d" },
    { type = "choice", key = "rowGrowth", label = "Extra rows", default = "up",
      values = { { value = "up", label = "Above the first row" }, { value = "down", label = "Below the first row" } } },
    { type = "toggle", key = "showRank", label = "Show rank badge", default = true },
    { type = "toggle", key = "showDots", label = "Show DoT counter", hint = "Active damage-over-time effects of the spell.", default = true },
    { type = "toggle", key = "showSwipe", label = "Show cooldown swipe", default = true },
    { type = "toggle", key = "showCdText", label = "Show cooldown numbers", default = true },
    { type = "range",  key = "cdTextSize", label = "Cooldown text size", min = 8, max = 18, step = 1, default = 11, format = "%d", depends = "showCdText" },
    { type = "section", label = "Buff bars" },
    { type = "toggle", db = "showBuffBars", label = "Buff bars above the tiles", default = true },
    { type = "range",  key = "maxBuffs", label = "Max buff bars", min = 1, max = 10, step = 1, default = 5, format = "%d" },
    { type = "range",  key = "buffWidth", label = "Buff bar width", min = 120, max = 360, step = 10, default = 220, format = "%d px" },
    { type = "range",  key = "buffHeight", label = "Buff bar height", min = 10, max = 28, step = 1, default = 16, format = "%d px", reload = true },
    { type = "toggle", key = "showBuffIcons", label = "Show buff icons", default = true },
    { type = "toggle", key = "showBuffTimers", label = "Show buff timers", default = true },
    { type = "section", label = "Level-up button" },
    { type = "toggle", key = "showLevelUp", label = "Show level-up button", hint = "Appears while level-up choices are stored.", default = true },
}

local spellIcons = {}
local buffMax = {}
local SPELL_BUFF_DB -- assigned below; forward-declared so GetAbilityIcon binds the local

local function NormalizeName(str)
    if not str or str == "" then return "" end
    local s = string.lower(str)
    s = string.gsub(s, "^%d+%.%s*", "")
    s = string.gsub(s, "%s*%(.-%)", "")
    s = string.gsub(s, "%s+", "_")
    s = string.gsub(s, "%-+", "_")
    s = string.gsub(s, ":+", "")
    s = string.gsub(s, "'+", "")
    return s
end

-------------------------------------------------------------------------------
--  Damage Schools
-------------------------------------------------------------------------------
-- Light, saturated tones: each one stays readable as text on a dark tooltip.
local SCHOOL_COLORS = {
    Physical = { 0.86, 0.80, 0.70 },
    Holy     = { 1.00, 0.91, 0.45 },
    Fire     = { 1.00, 0.47, 0.22 },
    Frost    = { 0.42, 0.80, 1.00 },
    Nature   = { 0.45, 0.88, 0.36 },
    Shadow   = { 0.72, 0.50, 0.98 },
    Arcane   = { 0.98, 0.52, 0.86 },
}

-- School listed for an ability name in any game language, or nil.
local function ListedSchool(name)
    local schools = B.SPELL_SCHOOLS
    if type(schools) ~= "table" or not name or name == "" then return nil end
    local school = schools[name]
    if not school then
        local english = B:EnglishAbilityName(name)
        school = english and schools[english]
    end
    return school and SCHOOL_COLORS[school] and school or nil
end

-- The generated list leaves out physical abilities.
local function AbilitySchool(name)
    return ListedSchool(name) or "Physical"
end

-------------------------------------------------------------------------------
--  Azeroth Survivors & Vanilla Spell ID to Canonical Name Master Lookup
-------------------------------------------------------------------------------
local SPELL_ID_TO_NAME = {
    -- Warrior
    ["845"] = "Cleave",
    ["1680"] = "Whirlwind",
    ["6343"] = "Thunder Clap",
    ["8198"] = "Thunder Clap",
    ["8204"] = "Thunder Clap",
    ["8205"] = "Thunder Clap",
    ["11580"] = "Thunder Clap",
    ["11581"] = "Thunder Clap",
    ["12294"] = "Mortal Strike",
    ["21551"] = "Mortal Strike",
    ["21552"] = "Mortal Strike",
    ["21553"] = "Mortal Strike",
    ["5308"] = "Execute",
    ["20658"] = "Execute",
    ["20660"] = "Execute",
    ["20661"] = "Execute",
    ["20662"] = "Execute",
    ["772"] = "Rend",
    ["6546"] = "Rend",
    ["6547"] = "Rend",
    ["6548"] = "Rend",
    ["11572"] = "Rend",
    ["11573"] = "Rend",
    ["11574"] = "Rend",
    ["100"] = "Charge",
    ["6178"] = "Charge",
    ["11578"] = "Charge",
    ["20252"] = "Intercept",
    ["6544"] = "Heroic Leap",
    ["46924"] = "Bladestorm",
    ["1719"] = "Recklessness",
    ["12292"] = "Death Wish",
    ["12328"] = "Sweeping Strikes",
    ["2687"] = "Bloodrage",
    ["6673"] = "Battle Shout",
    ["5242"] = "Battle Shout",
    ["6192"] = "Battle Shout",
    ["11549"] = "Battle Shout",
    ["11550"] = "Battle Shout",
    ["11551"] = "Battle Shout",
    ["25289"] = "Battle Shout",
    ["1160"] = "Demoralizing Shout",
    ["6190"] = "Demoralizing Shout",
    ["11554"] = "Demoralizing Shout",
    ["11555"] = "Demoralizing Shout",
    ["11556"] = "Demoralizing Shout",
    ["871"] = "Shield Wall",
    ["12975"] = "Last Stand",
    ["12880"] = "Enrage",
    ["12966"] = "Flurry",
    ["12967"] = "Flurry",
    ["12968"] = "Flurry",
    ["12969"] = "Flurry",
    ["12970"] = "Flurry",
    ["7384"] = "Overpower",
    ["7887"] = "Overpower",
    ["11584"] = "Overpower",
    ["11585"] = "Overpower",
    ["1464"] = "Slam",
    ["8820"] = "Slam",
    ["11604"] = "Slam",
    ["11605"] = "Slam",
    ["1715"] = "Hamstring",
    ["7372"] = "Hamstring",
    ["7373"] = "Hamstring",
    ["694"] = "Mocking Blow",
    ["355"] = "Taunt",
    ["676"] = "Disarm",
    ["6552"] = "Pummel",
    ["72"] = "Shield Bash",
    ["18499"] = "Berserker Rage",
    ["23881"] = "Bloodthirst",
    ["23892"] = "Bloodthirst",
    ["23893"] = "Bloodthirst",
    ["23894"] = "Bloodthirst",
    ["23922"] = "Shield Slam",
    ["12721"] = "Deep Wounds",

    -- Paladin
    ["26573"] = "Consecration",
    ["20116"] = "Consecration",
    ["20922"] = "Consecration",
    ["20923"] = "Consecration",
    ["20924"] = "Consecration",
    ["24239"] = "Consecration",
    ["879"] = "Exorcism",
    ["5614"] = "Exorcism",
    ["5615"] = "Exorcism",
    ["10312"] = "Exorcism",
    ["10313"] = "Exorcism",
    ["10314"] = "Exorcism",
    ["24275"] = "Hammer of Wrath",
    ["24274"] = "Hammer of Wrath",
    ["20473"] = "Holy Shock",
    ["20929"] = "Holy Shock",
    ["20930"] = "Holy Shock",
    ["2812"] = "Holy Wrath",
    ["10318"] = "Holy Wrath",
    ["20271"] = "Judgement",
    ["853"] = "Hammer of Justice",
    ["5588"] = "Hammer of Justice",
    ["5589"] = "Hammer of Justice",
    ["10308"] = "Hammer of Justice",
    ["635"] = "Holy Light",
    ["639"] = "Holy Light",
    ["647"] = "Holy Light",
    ["1026"] = "Holy Light",
    ["1042"] = "Holy Light",
    ["3472"] = "Holy Light",
    ["10328"] = "Holy Light",
    ["10329"] = "Holy Light",
    ["25292"] = "Holy Light",
    ["19750"] = "Flash of Light",
    ["19939"] = "Flash of Light",
    ["19940"] = "Flash of Light",
    ["19941"] = "Flash of Light",
    ["19942"] = "Flash of Light",
    ["19943"] = "Flash of Light",
    ["642"] = "Divine Shield",
    ["1020"] = "Divine Shield",
    ["20925"] = "Holy Shield",
    ["20927"] = "Holy Shield",
    ["20928"] = "Holy Shield",
    ["1044"] = "Blessing of Freedom",
    ["1022"] = "Blessing of Protection",

    -- Hunter
    ["75"] = "Auto Shot",
    ["3044"] = "Arcane Shot",
    ["14281"] = "Arcane Shot",
    ["14282"] = "Arcane Shot",
    ["14283"] = "Arcane Shot",
    ["14284"] = "Arcane Shot",
    ["14285"] = "Arcane Shot",
    ["14286"] = "Arcane Shot",
    ["14287"] = "Arcane Shot",
    ["2643"] = "Multi-Shot",
    ["14288"] = "Multi-Shot",
    ["14289"] = "Multi-Shot",
    ["14290"] = "Multi-Shot",
    ["25294"] = "Multi-Shot",
    ["1978"] = "Serpent Sting",
    ["13549"] = "Serpent Sting",
    ["13550"] = "Serpent Sting",
    ["13551"] = "Serpent Sting",
    ["13552"] = "Serpent Sting",
    ["13553"] = "Serpent Sting",
    ["13554"] = "Serpent Sting",
    ["13555"] = "Serpent Sting",
    ["25295"] = "Serpent Sting",
    ["1510"] = "Volley",
    ["14294"] = "Volley",
    ["14295"] = "Volley",
    ["13813"] = "Explosive Trap",
    ["14316"] = "Explosive Trap",
    ["14317"] = "Explosive Trap",
    ["5116"] = "Concussive Shot",
    ["19434"] = "Aimed Shot",
    ["20900"] = "Aimed Shot",
    ["20901"] = "Aimed Shot",
    ["20902"] = "Aimed Shot",
    ["20903"] = "Aimed Shot",
    ["20904"] = "Aimed Shot",
    ["1130"] = "Hunter's Mark",
    ["14323"] = "Distracting Shot",
    ["13809"] = "Frost Trap",
    ["14311"] = "Freezing Trap",
    ["13795"] = "Immolation Trap",
    ["19263"] = "Deterrence",
    ["19574"] = "Bestial Wrath",

    -- Rogue
    ["1752"] = "Sinister Strike",
    ["1757"] = "Sinister Strike",
    ["1758"] = "Sinister Strike",
    ["1759"] = "Sinister Strike",
    ["1760"] = "Sinister Strike",
    ["8621"] = "Sinister Strike",
    ["11293"] = "Sinister Strike",
    ["11294"] = "Sinister Strike",
    ["2098"] = "Eviscerate",
    ["6715"] = "Eviscerate",
    ["6716"] = "Eviscerate",
    ["6717"] = "Eviscerate",
    ["6718"] = "Eviscerate",
    ["8623"] = "Eviscerate",
    ["8624"] = "Eviscerate",
    ["11299"] = "Eviscerate",
    ["11300"] = "Eviscerate",
    ["13877"] = "Blade Flurry",
    ["1943"] = "Rupture",
    ["2077"] = "Rupture",
    ["2078"] = "Rupture",
    ["11267"] = "Rupture",
    ["11268"] = "Rupture",
    ["11269"] = "Rupture",
    ["1776"] = "Gouge",
    ["1777"] = "Gouge",
    ["8629"] = "Gouge",
    ["11285"] = "Gouge",
    ["11286"] = "Gouge",
    ["13750"] = "Adrenaline Rush",
    ["53"] = "Backstab",
    ["2589"] = "Backstab",
    ["2590"] = "Backstab",
    ["2591"] = "Backstab",
    ["8721"] = "Backstab",
    ["11279"] = "Backstab",
    ["11280"] = "Backstab",
    ["11281"] = "Backstab",
    ["5171"] = "Slice and Dice",
    ["6774"] = "Slice and Dice",
    ["8676"] = "Ambush",
    ["8724"] = "Ambush",
    ["8725"] = "Ambush",
    ["11265"] = "Ambush",
    ["11266"] = "Ambush",
    ["14177"] = "Cold Blood",
    ["11305"] = "Sprint",
    ["1856"] = "Vanish",

    -- Priest
    ["585"] = "Smite",
    ["591"] = "Smite",
    ["598"] = "Smite",
    ["984"] = "Smite",
    ["1004"] = "Smite",
    ["6060"] = "Smite",
    ["10933"] = "Smite",
    ["10934"] = "Smite",
    ["589"] = "Shadow Word: Pain",
    ["594"] = "Shadow Word: Pain",
    ["970"] = "Shadow Word: Pain",
    ["992"] = "Shadow Word: Pain",
    ["2767"] = "Shadow Word: Pain",
    ["10892"] = "Shadow Word: Pain",
    ["10893"] = "Shadow Word: Pain",
    ["10894"] = "Shadow Word: Pain",
    ["8092"] = "Mind Blast",
    ["8102"] = "Mind Blast",
    ["8103"] = "Mind Blast",
    ["8104"] = "Mind Blast",
    ["8105"] = "Mind Blast",
    ["8106"] = "Mind Blast",
    ["10945"] = "Mind Blast",
    ["10946"] = "Mind Blast",
    ["10947"] = "Mind Blast",
    ["15237"] = "Holy Nova",
    ["15430"] = "Holy Nova",
    ["15431"] = "Holy Nova",
    ["27799"] = "Holy Nova",
    ["27800"] = "Holy Nova",
    ["27801"] = "Holy Nova",
    ["17"] = "Power Word: Shield",
    ["592"] = "Power Word: Shield",
    ["600"] = "Power Word: Shield",
    ["3747"] = "Power Word: Shield",
    ["6065"] = "Power Word: Shield",
    ["6066"] = "Power Word: Shield",
    ["10898"] = "Power Word: Shield",
    ["10899"] = "Power Word: Shield",
    ["10900"] = "Power Word: Shield",
    ["10901"] = "Power Word: Shield",
    ["139"] = "Renew",
    ["6074"] = "Renew",
    ["6075"] = "Renew",
    ["6076"] = "Renew",
    ["6077"] = "Renew",
    ["6078"] = "Renew",
    ["10927"] = "Renew",
    ["10928"] = "Renew",
    ["10929"] = "Renew",
    ["25315"] = "Renew",
    ["15407"] = "Mind Flay",
    ["17311"] = "Mind Flay",
    ["17312"] = "Mind Flay",
    ["17313"] = "Mind Flay",
    ["17314"] = "Mind Flay",
    ["18807"] = "Mind Flay",
    ["8122"] = "Psychic Scream",
    ["14914"] = "Holy Fire",

    -- Shaman
    ["403"] = "Lightning Bolt",
    ["529"] = "Lightning Bolt",
    ["548"] = "Lightning Bolt",
    ["915"] = "Lightning Bolt",
    ["943"] = "Lightning Bolt",
    ["6041"] = "Lightning Bolt",
    ["10391"] = "Lightning Bolt",
    ["10392"] = "Lightning Bolt",
    ["15207"] = "Lightning Bolt",
    ["15208"] = "Lightning Bolt",
    ["421"] = "Chain Lightning",
    ["930"] = "Chain Lightning",
    ["2860"] = "Chain Lightning",
    ["10605"] = "Chain Lightning",
    ["8042"] = "Earth Shock",
    ["8044"] = "Earth Shock",
    ["8045"] = "Earth Shock",
    ["8046"] = "Earth Shock",
    ["10412"] = "Earth Shock",
    ["10413"] = "Earth Shock",
    ["10414"] = "Earth Shock",
    ["8024"] = "Flame Shock",
    ["8027"] = "Flame Shock",
    ["8030"] = "Flame Shock",
    ["10447"] = "Flame Shock",
    ["10448"] = "Flame Shock",
    ["29228"] = "Flame Shock",
    ["8056"] = "Frost Shock",
    ["8058"] = "Frost Shock",
    ["10472"] = "Frost Shock",
    ["10473"] = "Frost Shock",
    ["324"] = "Lightning Shield",
    ["325"] = "Lightning Shield",
    ["905"] = "Lightning Shield",
    ["945"] = "Lightning Shield",
    ["8134"] = "Lightning Shield",
    ["10431"] = "Lightning Shield",
    ["10432"] = "Lightning Shield",
    ["8004"] = "Healing Wave",
    ["8008"] = "Healing Wave",
    ["8010"] = "Healing Wave",
    ["10395"] = "Healing Wave",
    ["10396"] = "Healing Wave",
    ["1064"] = "Chain Heal",
    ["10622"] = "Chain Heal",
    ["10623"] = "Chain Heal",
    ["3599"] = "Searing Totem",
    ["8190"] = "Magma Totem",
    ["1535"] = "Fire Nova Totem",

    -- Mage
    ["133"] = "Fireball",
    ["143"] = "Fireball",
    ["145"] = "Fireball",
    ["3140"] = "Fireball",
    ["8400"] = "Fireball",
    ["8401"] = "Fireball",
    ["8402"] = "Fireball",
    ["10148"] = "Fireball",
    ["10149"] = "Fireball",
    ["10150"] = "Fireball",
    ["10151"] = "Fireball",
    ["116"] = "Frostbolt",
    ["205"] = "Frostbolt",
    ["837"] = "Frostbolt",
    ["7322"] = "Frostbolt",
    ["8406"] = "Frostbolt",
    ["8407"] = "Frostbolt",
    ["8408"] = "Frostbolt",
    ["10179"] = "Frostbolt",
    ["10180"] = "Frostbolt",
    ["10181"] = "Frostbolt",
    ["5143"] = "Arcane Missiles",
    ["5144"] = "Arcane Missiles",
    ["5145"] = "Arcane Missiles",
    ["8416"] = "Arcane Missiles",
    ["8417"] = "Arcane Missiles",
    ["10211"] = "Arcane Missiles",
    ["10212"] = "Arcane Missiles",
    ["122"] = "Frost Nova",
    ["865"] = "Frost Nova",
    ["6131"] = "Frost Nova",
    ["10230"] = "Frost Nova",
    ["1449"] = "Arcane Explosion",
    ["8437"] = "Arcane Explosion",
    ["8438"] = "Arcane Explosion",
    ["8439"] = "Arcane Explosion",
    ["10201"] = "Arcane Explosion",
    ["10202"] = "Arcane Explosion",
    ["10"] = "Blizzard",
    ["6141"] = "Blizzard",
    ["8427"] = "Blizzard",
    ["10185"] = "Blizzard",
    ["10186"] = "Blizzard",
    ["10187"] = "Blizzard",
    ["2120"] = "Flamestrike",
    ["2121"] = "Flamestrike",
    ["8422"] = "Flamestrike",
    ["8423"] = "Flamestrike",
    ["10215"] = "Flamestrike",
    ["10216"] = "Flamestrike",
    ["11366"] = "Pyroblast",
    ["12505"] = "Pyroblast",
    ["12522"] = "Pyroblast",
    ["12523"] = "Pyroblast",
    ["12524"] = "Pyroblast",
    ["12525"] = "Pyroblast",
    ["12526"] = "Pyroblast",
    ["18809"] = "Pyroblast",
    ["2136"] = "Fire Blast",
    ["2137"] = "Fire Blast",
    ["2138"] = "Fire Blast",
    ["8412"] = "Fire Blast",
    ["8413"] = "Fire Blast",
    ["10197"] = "Fire Blast",
    ["10199"] = "Fire Blast",
    ["120"] = "Cone of Cold",
    ["8492"] = "Cone of Cold",
    ["10159"] = "Cone of Cold",
    ["10160"] = "Cone of Cold",
    ["10161"] = "Cone of Cold",
    ["11426"] = "Ice Barrier",
    ["13031"] = "Ice Barrier",
    ["13032"] = "Ice Barrier",
    ["13033"] = "Ice Barrier",
    ["118"] = "Polymorph",

    -- Warlock
    ["686"] = "Shadow Bolt",
    ["695"] = "Shadow Bolt",
    ["705"] = "Shadow Bolt",
    ["1088"] = "Shadow Bolt",
    ["1106"] = "Shadow Bolt",
    ["7641"] = "Shadow Bolt",
    ["11659"] = "Shadow Bolt",
    ["11660"] = "Shadow Bolt",
    ["11661"] = "Shadow Bolt",
    ["25307"] = "Shadow Bolt",
    ["172"] = "Corruption",
    ["6222"] = "Corruption",
    ["6223"] = "Corruption",
    ["7648"] = "Corruption",
    ["11671"] = "Corruption",
    ["11672"] = "Corruption",
    ["25311"] = "Corruption",
    ["348"] = "Immolate",
    ["707"] = "Immolate",
    ["1094"] = "Immolate",
    ["2941"] = "Immolate",
    ["11665"] = "Immolate",
    ["11667"] = "Immolate",
    ["11668"] = "Immolate",
    ["25309"] = "Immolate",
    ["980"] = "Curse of Agony",
    ["1014"] = "Curse of Agony",
    ["6217"] = "Curse of Agony",
    ["11711"] = "Curse of Agony",
    ["11712"] = "Curse of Agony",
    ["11713"] = "Curse of Agony",
    ["5740"] = "Rain of Fire",
    ["6219"] = "Rain of Fire",
    ["11677"] = "Rain of Fire",
    ["11678"] = "Rain of Fire",
    ["1949"] = "Hellfire",
    ["11683"] = "Hellfire",
    ["11684"] = "Hellfire",
    ["6789"] = "Death Coil",
    ["17925"] = "Death Coil",
    ["17926"] = "Death Coil",
    ["689"] = "Drain Life",
    ["699"] = "Drain Life",
    ["709"] = "Drain Life",
    ["7651"] = "Drain Life",
    ["11699"] = "Drain Life",
    ["11700"] = "Drain Life",
    ["5782"] = "Fear",
    ["6215"] = "Fear",
    ["17877"] = "Shadowburn",
    ["17962"] = "Conflagrate",
    ["6353"] = "Soul Fire",

    -- Druid
    ["8921"] = "Moonfire",
    ["8924"] = "Moonfire",
    ["8925"] = "Moonfire",
    ["8926"] = "Moonfire",
    ["8927"] = "Moonfire",
    ["8928"] = "Moonfire",
    ["8929"] = "Moonfire",
    ["9833"] = "Moonfire",
    ["9834"] = "Moonfire",
    ["9835"] = "Moonfire",
    ["2912"] = "Starfire",
    ["8949"] = "Starfire",
    ["8950"] = "Starfire",
    ["8951"] = "Starfire",
    ["9875"] = "Starfire",
    ["9876"] = "Starfire",
    ["25298"] = "Starfire",
    ["5176"] = "Wrath",
    ["5177"] = "Wrath",
    ["5178"] = "Wrath",
    ["5179"] = "Wrath",
    ["5180"] = "Wrath",
    ["6780"] = "Wrath",
    ["8905"] = "Wrath",
    ["9912"] = "Wrath",
    ["774"] = "Rejuvenation",
    ["1058"] = "Rejuvenation",
    ["1430"] = "Rejuvenation",
    ["2090"] = "Rejuvenation",
    ["2091"] = "Rejuvenation",
    ["3627"] = "Rejuvenation",
    ["8910"] = "Rejuvenation",
    ["9839"] = "Rejuvenation",
    ["9840"] = "Rejuvenation",
    ["9841"] = "Rejuvenation",
    ["25299"] = "Rejuvenation",
    ["8936"] = "Regrowth",
    ["8938"] = "Regrowth",
    ["8939"] = "Regrowth",
    ["8940"] = "Regrowth",
    ["8941"] = "Regrowth",
    ["9750"] = "Regrowth",
    ["9856"] = "Regrowth",
    ["9857"] = "Regrowth",
    ["9858"] = "Regrowth",
    ["5185"] = "Healing Touch",
    ["467"] = "Thorns",
    ["339"] = "Entangling Roots",
    ["6807"] = "Maul",
    ["5221"] = "Shred",
    ["1079"] = "Rip",
    ["779"] = "Swipe",

    -- Racials
    ["20600"] = "Perception",
    ["20598"] = "Perception",
    ["20550"] = "Perception",
    ["20572"] = "Blood Fury",
    ["20573"] = "Blood Fury",
    ["20574"] = "Blood Fury",
    ["23234"] = "Blood Fury",
    ["20594"] = "Stoneform",
    ["20549"] = "War Stomp",
    ["7744"]  = "Will of the Forsaken",
    ["20577"] = "Will of the Forsaken",
    ["20575"] = "Will of the Forsaken",
    ["20578"] = "Cannibalize",
    ["20579"] = "Cannibalize",
    ["20580"] = "Shadowmeld",
    ["21008"] = "Shadowmeld",
    ["20554"] = "Berserking",
    ["26297"] = "Berserking",
    ["26296"] = "Berserking",
    ["26669"] = "Berserking",
    ["28730"] = "Arcane Torrent",
    ["25046"] = "Arcane Torrent",
    ["28734"] = "Arcane Torrent",
    ["20589"] = "Escape Artist",
    ["20552"] = "Escape Artist",
    ["2481"]  = "Find Treasure",
}

-- English name of a game ability key ("sw_pain" -> "Shadow Word: Pain").
-- Read on every call: the generated table may load after this file.
local function EnglishNameOfKey(key)
    local row = key and B.ABILITY_NAMES and B.ABILITY_NAMES[key]
    return row and row[1] or nil
end

local SMALL_WORDS = { of = true, the = true, ["and"] = true }

local function TitleFromKey(key)
    local position = 0
    return (string.gsub(string.gsub(key, "_+", " "), "%w+", function(word)
        position = position + 1
        if position > 1 and SMALL_WORDS[word] then return word end
        return string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
    end))
end

-- English display name for an AZS_SPELLS entry. `spell` is usually the name
-- already, but the game also sends bare spell ids there.
local function ResolveSpellKeyToName(key, spell)
    local id = spell ~= nil and tostring(spell) or ""
    local short = key ~= nil and tostring(key) or ""
    if id ~= "" and not tonumber(id) then return id end

    local known = SPELL_ID_TO_NAME[id] or SPELL_ID_TO_NAME[short] or EnglishNameOfKey(short)
    if known then return known end
    if string.find(short, "^%l[%l%d_]*$") then return TitleFromKey(short) end
    if id ~= "" then return id end
    return short
end

local ABILITY_DESCRIPTIONS = {
    ["cleave"] = { name = "Cleave", cost = "20 Rage", range = "Melee Range", cast = "Instant", desc = "A sweeping attack that strikes the target and an additional nearby ally, dealing weapon damage plus bonus damage." },
    ["whirlwind"] = { name = "Whirlwind", cost = "25 Rage", range = "8 yd radius", cast = "Instant", desc = "In a whirlwind of steel, attacks up to 4 nearby enemies, dealing weapon damage." },
    ["mortal_strike"] = { name = "Mortal Strike", cost = "30 Rage", range = "Melee Range", cast = "Instant", desc = "A vicious strike that deals weapon damage and wounds the target, reducing healing received by 50% for 10 sec." },
    ["thunder_clap"] = { name = "Thunder Clap", cost = "20 Rage", range = "8 yd radius", cast = "Instant", desc = "Blasts nearby enemies with thunder, increasing the time between their attacks by 10% and dealing Nature damage." },
    ["demo_shout"] = { name = "Demoralizing Shout", cost = "10 Rage", range = "10 yd radius", cast = "Instant", desc = "Reduces the melee attack power of all nearby enemies for 30 sec." },
    ["demoralizing_shout"] = { name = "Demoralizing Shout", cost = "10 Rage", range = "10 yd radius", cast = "Instant", desc = "Reduces the melee attack power of all nearby enemies for 30 sec." },
    ["battle_shout"] = { name = "Battle Shout", cost = "10 Rage", range = "20 yd radius", cast = "Instant", desc = "Increases the melee attack power of party members within 20 yards for 2 min." },
    ["bloodthirst"] = { name = "Bloodthirst", cost = "30 Rage", range = "Melee Range", cast = "Instant", desc = "Instantly attack the target for damage. In addition, the next 5 successful melee attacks restore health." },
    ["rend"] = { name = "Rend", cost = "10 Rage", range = "Melee Range", cast = "Instant", desc = "Wounds the target causing them to bleed for physical damage over 15 sec." },
    ["shield_slam"] = { name = "Shield Slam", cost = "20 Rage", range = "Melee Range", cast = "Instant", desc = "Slams the target with your shield, dealing damage modified by shield block value and dispelling 1 magic effect." },
    ["execute"] = { name = "Execute", cost = "15 Rage", range = "Melee Range", cast = "Instant", desc = "Attempts to finish off a wounded enemy, dealing massive physical damage. Only usable on enemies with less than 20% health." },
    ["bloodrage"] = { name = "Bloodrage", cost = "Health", range = "Self", cast = "Instant", desc = "Generates Rage immediately and over time at the cost of health." },
    ["charge"] = { name = "Charge", cost = "None", range = "8-25 yd range", cast = "Instant", desc = "Charges an enemy, generating Rage and stunning it for 1 sec." },
    ["rampage"] = { name = "Rampage", cost = "20 Rage", range = "Self", cast = "Instant", desc = "Goes on a rampage, increasing attack power and causing successful melee attacks to increase attack power further." },
    ["flurry"] = { name = "Flurry", cost = "Passive", range = "Self", cast = "Passive", desc = "Increases attack speed by 30% for your next 3 swings after dealing a critical strike." },
    ["sweeping_strikes"] = { name = "Sweeping Strikes", cost = "30 Rage", range = "Self", cast = "Instant", desc = "Your next 5 melee attacks strike an additional nearby opponent." },
    ["consecration"] = { name = "Consecration", cost = "Mana", range = "8 yd radius", cast = "Instant", desc = "Consecrates the land beneath the caster, dealing Holy damage over 8 sec to all enemies who enter the area." },
    ["exorcism"] = { name = "Exorcism", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Causes Holy damage to an Undead or Demon target." },
    ["hammer_of_wrath"] = { name = "Hammer of Wrath", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Hurls a hammer that strikes an enemy for Holy damage. Only usable on enemies with less than 20% health." },
    ["holy_shock"] = { name = "Holy Shock", cost = "Mana", range = "20 yd range", cast = "Instant", desc = "Blasts the target with Holy energy, causing Holy damage to an enemy or healing an ally." },
    ["holy_wrath"] = { name = "Holy Wrath", cost = "Mana", range = "10 yd radius", cast = "Instant", desc = "Sends bolts of holy power in all directions, causing Holy damage to all Undead and Demon targets and stunning them." },
    ["judgement"] = { name = "Judgement", cost = "Mana", range = "10 yd range", cast = "Instant", desc = "Unleashes the energy of a Seal upon an enemy, dealing damage or applying a debilitating judgement." },
    ["hammer_of_justice"] = { name = "Hammer of Justice", cost = "Mana", range = "10 yd range", cast = "Instant", desc = "Stuns the target for up to 6 sec." },
    ["divine_shield"] = { name = "Divine Shield", cost = "Mana", range = "Self", cast = "Instant", desc = "Protects the paladin from all damage and spells for 12 sec, but reduces attack speed by 50%." },
    ["auto_shot"] = { name = "Auto Shot", cost = "None", range = "8-35 yd range", cast = "Ranged", desc = "Continuously shoots the target with the equipped ranged weapon." },
    ["arcane_shot"] = { name = "Arcane Shot", cost = "Mana", range = "8-35 yd range", cast = "Instant", desc = "An instant shot that causes Arcane damage." },
    ["multi_shot"] = { name = "Multi-Shot", cost = "Mana", range = "8-35 yd range", cast = "Instant", desc = "Fires several missiles, hitting up to 3 targets for physical damage." },
    ["serpent_sting"] = { name = "Serpent Sting", cost = "Mana", range = "8-35 yd range", cast = "Instant", desc = "Stings the target, causing Nature damage over 15 sec." },
    ["volley"] = { name = "Volley", cost = "Mana", range = "35 yd range", cast = "Channeled", desc = "Continuously fires a volley of ammo into the target area, dealing damage to all targets every second for 6 sec." },
    ["explosive_trap"] = { name = "Explosive Trap", cost = "Mana", range = "Melee Range", cast = "Instant", desc = "Places a fire trap that explodes when an enemy approaches, causing Fire damage and burning nearby enemies." },
    ["concussive_shot"] = { name = "Concussive Shot", cost = "Mana", range = "8-35 yd range", cast = "Instant", desc = "Dazes the target, slowing movement speed by 50% for 4 sec." },
    ["aimed_shot"] = { name = "Aimed Shot", cost = "Mana", range = "8-35 yd range", cast = "3 sec cast", desc = "An aimed shot that increases ranged damage and reduces healing done to the target by 50%." },
    ["sinister_strike"] = { name = "Sinister Strike", cost = "45 Energy", range = "Melee Range", cast = "Instant", desc = "A vicious strike that deals physical weapon damage to the target." },
    ["eviscerate"] = { name = "Eviscerate", cost = "35 Energy", range = "Melee Range", cast = "Instant", desc = "Finishing move that causes damage per combo point." },
    ["blade_flurry"] = { name = "Blade Flurry", cost = "25 Energy", range = "Self", cast = "Instant", desc = "Increases attack speed by 20%. In addition, attacks strike an additional nearby opponent." },
    ["rupture"] = { name = "Rupture", cost = "25 Energy", range = "Melee Range", cast = "Instant", desc = "Finishing move that causes damage over time based on combo points." },
    ["gouge"] = { name = "Gouge", cost = "45 Energy", range = "Melee Range", cast = "Instant", desc = "Causes damage and incapacitates the opponent for up to 4 sec. Must be facing target." },
    ["adrenaline_rush"] = { name = "Adrenaline Rush", cost = "None", range = "Self", cast = "Instant", desc = "Increases energy regeneration rate by 100% for 15 sec." },
    ["backstab"] = { name = "Backstab", cost = "60 Energy", range = "Melee Range", cast = "Instant", desc = "Backstab the target, causing 150% weapon damage plus additional damage. Must be behind the target." },
    ["slice_and_dice"] = { name = "Slice and Dice", cost = "25 Energy", range = "Self", cast = "Instant", desc = "Finishing move that increases melee attack speed by 30%." },
    ["smite"] = { name = "Smite", cost = "Mana", range = "30 yd range", cast = "2.5 sec cast", desc = "Smites an enemy for Holy damage." },
    ["sw_pain"] = { name = "Shadow Word: Pain", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "A word of darkness that causes Shadow damage over 18 sec." },
    ["shadow_word_pain"] = { name = "Shadow Word: Pain", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "A word of darkness that causes Shadow damage over 18 sec." },
    ["mind_blast"] = { name = "Mind Blast", cost = "Mana", range = "30 yd range", cast = "1.5 sec cast", desc = "Blasts the target with shadowy energy for Shadow damage." },
    ["holy_nova"] = { name = "Holy Nova", cost = "Mana", range = "10 yd radius", cast = "Instant", desc = "Causes an explosion of holy light, dealing Holy damage to all nearby enemies and healing nearby party members." },
    ["pw_shield"] = { name = "Power Word: Shield", cost = "Mana", range = "40 yd range", cast = "Instant", desc = "Draws on the soul of the friendly target to shield them, absorbing damage for 30 sec." },
    ["renew"] = { name = "Renew", cost = "Mana", range = "40 yd range", cast = "Instant", desc = "Heals the target for health over 15 sec." },
    ["mind_flay"] = { name = "Mind Flay", cost = "Mana", range = "20 yd range", cast = "Channeled", desc = "Assaults the target's mind with Shadow energy, causing Shadow damage over 3 sec and slowing movement speed by 50%." },
    ["lightning_bolt"] = { name = "Lightning Bolt", cost = "Mana", range = "30 yd range", cast = "3 sec cast", desc = "Casts a bolt of lightning at the target for Nature damage." },
    ["chain_lightning"] = { name = "Chain Lightning", cost = "Mana", range = "30 yd range", cast = "2.5 sec cast", desc = "Hurls a lightning bolt at the enemy, dealing Nature damage and then jumping to nearby enemies." },
    ["earth_shock"] = { name = "Earth Shock", cost = "Mana", range = "20 yd range", cast = "Instant", desc = "Instantly shocks the target with concussive force, causing Nature damage and interrupting spellcasting." },
    ["flame_shock"] = { name = "Flame Shock", cost = "Mana", range = "20 yd range", cast = "Instant", desc = "Instantly burns the enemy with Fire damage and additional Fire damage over 12 sec." },
    ["frost_shock"] = { name = "Frost Shock", cost = "Mana", range = "20 yd range", cast = "Instant", desc = "Instantly shocks the target with frost, dealing Frost damage and slowing movement speed by 50% for 8 sec." },
    ["lightning_shield"] = { name = "Lightning Shield", cost = "Mana", range = "Self", cast = "Instant", desc = "Surrounds the caster with 3 balls of lightning that damage attackers." },
    ["fireball"] = { name = "Fireball", cost = "Mana", range = "35 yd range", cast = "3 sec cast", desc = "Hurls a fiery ball that causes Fire damage and burns the target for additional Fire damage over 8 sec." },
    ["frostbolt"] = { name = "Frostbolt", cost = "Mana", range = "30 yd range", cast = "2.5 sec cast", desc = "Launches a bolt of frost at the enemy, causing Frost damage and slowing movement speed by 40% for 9 sec." },
    ["arcane_missiles"] = { name = "Arcane Missiles", cost = "Mana", range = "30 yd range", cast = "Channeled", desc = "Launches magical missiles at the enemy, dealing Arcane damage every second for 5 sec." },
    ["frost_nova"] = { name = "Frost Nova", cost = "Mana", range = "10 yd radius", cast = "Instant", desc = "Blasts enemies near the caster for Frost damage and freezes them in place for up to 8 sec." },
    ["arcane_explosion"] = { name = "Arcane Explosion", cost = "Mana", range = "10 yd radius", cast = "Instant", desc = "Causes an explosion of arcane magic around the caster, dealing Arcane damage to all targets within 10 yds." },
    ["blizzard"] = { name = "Blizzard", cost = "Mana", range = "30 yd range", cast = "Channeled", desc = "Ice shards pelt the target area, dealing Frost damage over 8 sec and slowing movement speed by 30%." },
    ["flamestrike"] = { name = "Flamestrike", cost = "Mana", range = "30 yd range", cast = "3 sec cast", desc = "Calls down a pillar of fire, burning all enemies in the area for Fire damage and additional Fire damage over 8 sec." },
    ["pyroblast"] = { name = "Pyroblast", cost = "Mana", range = "35 yd range", cast = "6 sec cast", desc = "Hurls an immense fiery boulder that causes huge Fire damage and burns the target over 12 sec." },
    ["shadow_bolt"] = { name = "Shadow Bolt", cost = "Mana", range = "30 yd range", cast = "3 sec cast", desc = "Sends a shadowy bolt at the enemy, causing Shadow damage." },
    ["corruption"] = { name = "Corruption", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Corrupts the target, causing Shadow damage over 18 sec." },
    ["immolate"] = { name = "Immolate", cost = "Mana", range = "30 yd range", cast = "2 sec cast", desc = "Burns the enemy for Fire damage and an additional Fire damage over 15 sec." },
    ["curse_of_agony"] = { name = "Curse of Agony", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Curses the target with agony, causing Shadow damage over 24 sec." },
    ["rain_of_fire"] = { name = "Rain of Fire", cost = "Mana", range = "30 yd range", cast = "Channeled", desc = "Calls down a fiery rain to burn enemies in the area of effect for Fire damage over 8 sec." },
    ["hellfire"] = { name = "Hellfire", cost = "Mana", range = "Self", cast = "Channeled", desc = "Ignites the area surrounding the caster, dealing Fire damage to both enemies and the caster every second for 15 sec." },
    ["death_coil"] = { name = "Death Coil", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Causes the enemy target to flee in terror for 3 sec and deals Shadow damage, healing the caster for 100% of damage dealt." },
    ["drain_life"] = { name = "Drain Life", cost = "Mana", range = "20 yd range", cast = "Channeled", desc = "Drains health from the target over 5 sec, transferring health to the caster." },
    ["moonfire"] = { name = "Moonfire", cost = "Mana", range = "30 yd range", cast = "Instant", desc = "Burns the enemy for Arcane damage and then an additional Arcane damage over 12 sec." },
    ["starfire"] = { name = "Starfire", cost = "Mana", range = "30 yd range", cast = "3.5 sec cast", desc = "Causes Arcane damage to the target." },
    ["hurricane"] = { name = "Hurricane", cost = "Mana", range = "30 yd range", cast = "Channeled", desc = "Creates a violent storm in the target area, dealing Nature damage to enemies every second for 10 sec." },
    ["swipe"] = { name = "Swipe", cost = "20 Rage", range = "Melee Range", cast = "Instant", desc = "Swipes nearby enemies, dealing physical damage to up to 3 targets." },
}

-------------------------------------------------------------------------------
--  Ability Icons
-------------------------------------------------------------------------------
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- The core lookup answers with the question mark instead of nil.
local function KnownIcon(texture)
    if texture and texture ~= "" and texture ~= UNKNOWN_ICON then return texture end
    return nil
end

-- What this file knows on its own: the player's spellbook, then the buff list.
local function LocalIcon(name)
    local norm = NormalizeName(name)
    local buff = SPELL_BUFF_DB[name] or SPELL_BUFF_DB[norm]
    return KnownIcon(spellIcons[name] or spellIcons[norm]) or KnownIcon(buff and buff.icon)
end

local function GetAbilityIcon(nameOrId)
    if nameOrId == nil or nameOrId == "" then return UNKNOWN_ICON end
    local name = tostring(nameOrId)
    local icon = KnownIcon(B:GetAbilityIcon(nameOrId))
    if icon then return icon end
    local resolved = ResolveSpellKeyToName(name, nil)
    return KnownIcon(B:GetAbilityIcon(resolved)) or LocalIcon(name) or LocalIcon(resolved) or UNKNOWN_ICON
end

-------------------------------------------------------------------------------
--  Aura Buff Master Database (Spell IDs, Names, Icons, and Matching Colors)
-------------------------------------------------------------------------------
SPELL_BUFF_DB = {
    -- Shrines
    ["shrine_of_haste"] = { name = "Shrine of Haste", icon = "Interface\\Icons\\Spell_Nature_BloodLust", color = { r = 1.00, g = 0.82, b = 0.00 } },
    ["shrine of haste"] = { name = "Shrine of Haste", icon = "Interface\\Icons\\Spell_Nature_BloodLust", color = { r = 1.00, g = 0.82, b = 0.00 } },
    ["shrine_of_damage"] = { name = "Shrine of Damage", icon = "Interface\\Icons\\Spell_Fire_FlameBolt", color = { r = 1.00, g = 0.40, b = 0.10 } },
    ["shrine of damage"] = { name = "Shrine of Damage", icon = "Interface\\Icons\\Spell_Fire_FlameBolt", color = { r = 1.00, g = 0.40, b = 0.10 } },
    ["shrine_of_power"] = { name = "Shrine of Power", icon = "Interface\\Icons\\Spell_Fire_FlameBolt", color = { r = 1.00, g = 0.40, b = 0.10 } },
    ["shrine of power"] = { name = "Shrine of Power", icon = "Interface\\Icons\\Spell_Fire_FlameBolt", color = { r = 1.00, g = 0.40, b = 0.10 } },
    ["shrine_of_protection"] = { name = "Shrine of Protection", icon = "Interface\\Icons\\INV_Shield_05", color = { r = 0.20, g = 0.60, b = 1.00 } },
    ["shrine of protection"] = { name = "Shrine of Protection", icon = "Interface\\Icons\\INV_Shield_05", color = { r = 0.20, g = 0.60, b = 1.00 } },
    ["shrine_of_healing"] = { name = "Shrine of Healing", icon = "Interface\\Icons\\Spell_Nature_MagicImmunity", color = { r = 0.20, g = 0.90, b = 0.35 } },
    ["shrine of healing"] = { name = "Shrine of Healing", icon = "Interface\\Icons\\Spell_Nature_MagicImmunity", color = { r = 0.20, g = 0.90, b = 0.35 } },

    -- Warrior Buffs & Shouts (Spell IDs 6673, 5242, 6192, 11549, 11550, 11551, 25289)
    ["6673"]  = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["5242"]  = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["6192"]  = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["11549"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["11550"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["11551"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["25289"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["battle_shout"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["battle shout"] = { name = "Battle Shout", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", color = { r = 0.85, g = 0.50, b = 0.18 } },

    ["18499"] = { name = "Berserker Rage", icon = "Interface\\Icons\\Spell_Nature_AncestralGuardian", color = { r = 0.90, g = 0.25, b = 0.15 } },
    ["berserker_rage"] = { name = "Berserker Rage", icon = "Interface\\Icons\\Spell_Nature_AncestralGuardian", color = { r = 0.90, g = 0.25, b = 0.15 } },
    ["berserker rage"] = { name = "Berserker Rage", icon = "Interface\\Icons\\Spell_Nature_AncestralGuardian", color = { r = 0.90, g = 0.25, b = 0.15 } },

    ["1719"]  = { name = "Recklessness", icon = "Interface\\Icons\\Ability_CriticalStrike", color = { r = 1.00, g = 0.15, b = 0.15 } },
    ["recklessness"] = { name = "Recklessness", icon = "Interface\\Icons\\Ability_CriticalStrike", color = { r = 1.00, g = 0.15, b = 0.15 } },

    ["12292"] = { name = "Death Wish", icon = "Interface\\Icons\\Spell_Shadow_DeathPact", color = { r = 0.80, g = 0.10, b = 0.20 } },
    ["death_wish"] = { name = "Death Wish", icon = "Interface\\Icons\\Spell_Shadow_DeathPact", color = { r = 0.80, g = 0.10, b = 0.20 } },
    ["death wish"] = { name = "Death Wish", icon = "Interface\\Icons\\Spell_Shadow_DeathPact", color = { r = 0.80, g = 0.10, b = 0.20 } },

    ["12328"] = { name = "Sweeping Strikes", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.88, g = 0.40, b = 0.12 } },
    ["sweeping_strikes"] = { name = "Sweeping Strikes", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.88, g = 0.40, b = 0.12 } },
    ["sweeping strikes"] = { name = "Sweeping Strikes", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.88, g = 0.40, b = 0.12 } },

    ["2687"]  = { name = "Bloodrage", icon = "Interface\\Icons\\Ability_Racial_BloodRage", color = { r = 0.80, g = 0.15, b = 0.15 } },
    ["bloodrage"] = { name = "Bloodrage", icon = "Interface\\Icons\\Ability_Racial_BloodRage", color = { r = 0.80, g = 0.15, b = 0.15 } },

    ["871"]   = { name = "Shield Wall", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall", color = { r = 0.45, g = 0.55, b = 0.70 } },
    ["shield_wall"] = { name = "Shield Wall", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall", color = { r = 0.45, g = 0.55, b = 0.70 } },
    ["shield wall"] = { name = "Shield Wall", icon = "Interface\\Icons\\Ability_Warrior_ShieldWall", color = { r = 0.45, g = 0.55, b = 0.70 } },

    ["12975"] = { name = "Last Stand", icon = "Interface\\Icons\\Spell_Holy_AshesToAshes", color = { r = 0.90, g = 0.75, b = 0.25 } },
    ["last_stand"] = { name = "Last Stand", icon = "Interface\\Icons\\Spell_Holy_AshesToAshes", color = { r = 0.90, g = 0.75, b = 0.25 } },
    ["last stand"] = { name = "Last Stand", icon = "Interface\\Icons\\Spell_Holy_AshesToAshes", color = { r = 0.90, g = 0.75, b = 0.25 } },

    ["12880"] = { name = "Enrage", icon = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy", color = { r = 0.95, g = 0.20, b = 0.10 } },
    ["enrage"] = { name = "Enrage", icon = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy", color = { r = 0.95, g = 0.20, b = 0.10 } },

    ["12966"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },
    ["12967"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },
    ["12968"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },
    ["12969"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },
    ["12970"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },
    ["flurry"] = { name = "Flurry", icon = "Interface\\Icons\\Ability_GhoulFrenzy", color = { r = 0.90, g = 0.35, b = 0.10 } },

    -- Racials
    ["20600"] = { name = "Perception", icon = "Interface\\Icons\\Spell_Nature_Sleep", color = { r = 0.90, g = 0.75, b = 0.30 } },
    ["20598"] = { name = "Perception", icon = "Interface\\Icons\\Spell_Nature_Sleep", color = { r = 0.90, g = 0.75, b = 0.30 } },
    ["20550"] = { name = "Perception", icon = "Interface\\Icons\\Spell_Nature_Sleep", color = { r = 0.90, g = 0.75, b = 0.30 } },
    ["perception"] = { name = "Perception", icon = "Interface\\Icons\\Spell_Nature_Sleep", color = { r = 0.90, g = 0.75, b = 0.30 } },

    ["23234"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },
    ["20572"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },
    ["20573"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },
    ["20574"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },
    ["blood_fury"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },
    ["blood fury"] = { name = "Blood Fury", icon = "Interface\\Icons\\Racial_Orc_BerserkerStrength", color = { r = 0.90, g = 0.15, b = 0.15 } },

    ["20554"] = { name = "Berserking", icon = "Interface\\Icons\\Racial_Troll_Berserk", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["26297"] = { name = "Berserking", icon = "Interface\\Icons\\Racial_Troll_Berserk", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["26296"] = { name = "Berserking", icon = "Interface\\Icons\\Racial_Troll_Berserk", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["26669"] = { name = "Berserking", icon = "Interface\\Icons\\Racial_Troll_Berserk", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["berserking"] = { name = "Berserking", icon = "Interface\\Icons\\Racial_Troll_Berserk", color = { r = 0.95, g = 0.40, b = 0.10 } },

    ["20594"] = { name = "Stoneform", icon = "Interface\\Icons\\Spell_Shadow_UnholyStrength", color = { r = 0.65, g = 0.65, b = 0.65 } },
    ["stoneform"] = { name = "Stoneform", icon = "Interface\\Icons\\Spell_Shadow_UnholyStrength", color = { r = 0.65, g = 0.65, b = 0.65 } },

    ["7744"]  = { name = "Will of the Forsaken", icon = "Interface\\Icons\\Spell_Shadow_RaiseDead", color = { r = 0.55, g = 0.25, b = 0.70 } },
    ["20577"] = { name = "Will of the Forsaken", icon = "Interface\\Icons\\Spell_Shadow_RaiseDead", color = { r = 0.55, g = 0.25, b = 0.70 } },
    ["20575"] = { name = "Will of the Forsaken", icon = "Interface\\Icons\\Spell_Shadow_RaiseDead", color = { r = 0.55, g = 0.25, b = 0.70 } },
    ["will_of_the_forsaken"] = { name = "Will of the Forsaken", icon = "Interface\\Icons\\Spell_Shadow_RaiseDead", color = { r = 0.55, g = 0.25, b = 0.70 } },
    ["will of the forsaken"] = { name = "Will of the Forsaken", icon = "Interface\\Icons\\Spell_Shadow_RaiseDead", color = { r = 0.55, g = 0.25, b = 0.70 } },

    ["20578"] = { name = "Cannibalize", icon = "Interface\\Icons\\Ability_Racial_Cannibalize", color = { r = 0.60, g = 0.20, b = 0.20 } },
    ["20579"] = { name = "Cannibalize", icon = "Interface\\Icons\\Ability_Racial_Cannibalize", color = { r = 0.60, g = 0.20, b = 0.20 } },
    ["cannibalize"] = { name = "Cannibalize", icon = "Interface\\Icons\\Ability_Racial_Cannibalize", color = { r = 0.60, g = 0.20, b = 0.20 } },

    ["20549"] = { name = "War Stomp", icon = "Interface\\Icons\\Ability_WarStomp", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["war_stomp"] = { name = "War Stomp", icon = "Interface\\Icons\\Ability_WarStomp", color = { r = 0.85, g = 0.50, b = 0.18 } },
    ["war stomp"] = { name = "War Stomp", icon = "Interface\\Icons\\Ability_WarStomp", color = { r = 0.85, g = 0.50, b = 0.18 } },

    ["20580"] = { name = "Shadowmeld", icon = "Interface\\Icons\\Ability_Ambush", color = { r = 0.40, g = 0.30, b = 0.70 } },
    ["21008"] = { name = "Shadowmeld", icon = "Interface\\Icons\\Ability_Ambush", color = { r = 0.40, g = 0.30, b = 0.70 } },
    ["shadowmeld"] = { name = "Shadowmeld", icon = "Interface\\Icons\\Ability_Ambush", color = { r = 0.40, g = 0.30, b = 0.70 } },

    ["20589"] = { name = "Escape Artist", icon = "Interface\\Icons\\Ability_Rogue_Trip", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["20552"] = { name = "Escape Artist", icon = "Interface\\Icons\\Ability_Rogue_Trip", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["escape_artist"] = { name = "Escape Artist", icon = "Interface\\Icons\\Ability_Rogue_Trip", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["escape artist"] = { name = "Escape Artist", icon = "Interface\\Icons\\Ability_Rogue_Trip", color = { r = 0.30, g = 0.80, b = 0.90 } },

    ["28730"] = { name = "Arcane Torrent", icon = "Interface\\Icons\\Spell_Holy_SilencingStrike", color = { r = 0.40, g = 0.65, b = 1.00 } },
    ["25046"] = { name = "Arcane Torrent", icon = "Interface\\Icons\\Spell_Holy_SilencingStrike", color = { r = 0.40, g = 0.65, b = 1.00 } },
    ["28734"] = { name = "Arcane Torrent", icon = "Interface\\Icons\\Spell_Holy_SilencingStrike", color = { r = 0.40, g = 0.65, b = 1.00 } },
    ["arcane_torrent"] = { name = "Arcane Torrent", icon = "Interface\\Icons\\Spell_Holy_SilencingStrike", color = { r = 0.40, g = 0.65, b = 1.00 } },
    ["arcane torrent"] = { name = "Arcane Torrent", icon = "Interface\\Icons\\Spell_Holy_SilencingStrike", color = { r = 0.40, g = 0.65, b = 1.00 } },

    ["2481"]  = { name = "Find Treasure", icon = "Interface\\Icons\\Racial_Dwarf_FindTreasure", color = { r = 0.95, g = 0.82, b = 0.20 } },
    ["find_treasure"] = { name = "Find Treasure", icon = "Interface\\Icons\\Racial_Dwarf_FindTreasure", color = { r = 0.95, g = 0.82, b = 0.20 } },
    ["find treasure"] = { name = "Find Treasure", icon = "Interface\\Icons\\Racial_Dwarf_FindTreasure", color = { r = 0.95, g = 0.82, b = 0.20 } },

    -- Shaman / Bloodlust
    ["2825"]  = { name = "Bloodlust", icon = "Interface\\Icons\\Spell_Nature_BloodLust", color = { r = 0.95, g = 0.20, b = 0.05 } },
    ["bloodlust"] = { name = "Bloodlust", icon = "Interface\\Icons\\Spell_Nature_BloodLust", color = { r = 0.95, g = 0.20, b = 0.05 } },
    ["32182"] = { name = "Heroism", icon = "Interface\\Icons\\Ability_Shaman_Heroism", color = { r = 0.95, g = 0.20, b = 0.05 } },
    ["heroism"] = { name = "Heroism", icon = "Interface\\Icons\\Ability_Shaman_Heroism", color = { r = 0.95, g = 0.20, b = 0.05 } },
    ["324"]   = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["325"]   = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["905"]   = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["945"]   = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["8134"]  = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["10431"] = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["10432"] = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["lightning_shield"] = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["lightning shield"] = { name = "Lightning Shield", icon = "Interface\\Icons\\Spell_Nature_LightningShield", color = { r = 0.30, g = 0.75, b = 1.00 } },
    ["24398"] = { name = "Water Shield", icon = "Interface\\Icons\\Ability_Shaman_WaterShield", color = { r = 0.25, g = 0.80, b = 0.95 } },
    ["33736"] = { name = "Water Shield", icon = "Interface\\Icons\\Ability_Shaman_WaterShield", color = { r = 0.25, g = 0.80, b = 0.95 } },
    ["water_shield"] = { name = "Water Shield", icon = "Interface\\Icons\\Ability_Shaman_WaterShield", color = { r = 0.25, g = 0.80, b = 0.95 } },
    ["water shield"] = { name = "Water Shield", icon = "Interface\\Icons\\Ability_Shaman_WaterShield", color = { r = 0.25, g = 0.80, b = 0.95 } },
    ["16166"] = { name = "Elemental Mastery", icon = "Interface\\Icons\\Spell_Nature_WispHeal", color = { r = 0.95, g = 0.50, b = 0.10 } },
    ["elemental_mastery"] = { name = "Elemental Mastery", icon = "Interface\\Icons\\Spell_Nature_WispHeal", color = { r = 0.95, g = 0.50, b = 0.10 } },
    ["16164"] = { name = "Elemental Focus", icon = "Interface\\Icons\\Spell_Shadow_ManaBurn", color = { r = 0.30, g = 0.70, b = 0.95 } },
    ["elemental_focus"] = { name = "Elemental Focus", icon = "Interface\\Icons\\Spell_Shadow_ManaBurn", color = { r = 0.30, g = 0.70, b = 0.95 } },

    -- Rogue
    ["13750"] = { name = "Adrenaline Rush", icon = "Interface\\Icons\\Spell_Shadow_ShadowWordDominate", color = { r = 0.95, g = 0.80, b = 0.15 } },
    ["adrenaline_rush"] = { name = "Adrenaline Rush", icon = "Interface\\Icons\\Spell_Shadow_ShadowWordDominate", color = { r = 0.95, g = 0.80, b = 0.15 } },
    ["adrenaline rush"] = { name = "Adrenaline Rush", icon = "Interface\\Icons\\Spell_Shadow_ShadowWordDominate", color = { r = 0.95, g = 0.80, b = 0.15 } },
    ["13877"] = { name = "Blade Flurry", icon = "Interface\\Icons\\Ability_Warrior_PunishingBlow", color = { r = 0.90, g = 0.70, b = 0.20 } },
    ["blade_flurry"] = { name = "Blade Flurry", icon = "Interface\\Icons\\Ability_Warrior_PunishingBlow", color = { r = 0.90, g = 0.70, b = 0.20 } },
    ["blade flurry"] = { name = "Blade Flurry", icon = "Interface\\Icons\\Ability_Warrior_PunishingBlow", color = { r = 0.90, g = 0.70, b = 0.20 } },
    ["5171"]  = { name = "Slice and Dice", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.85, g = 0.85, b = 0.25 } },
    ["6774"]  = { name = "Slice and Dice", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.85, g = 0.85, b = 0.25 } },
    ["slice_and_dice"] = { name = "Slice and Dice", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.85, g = 0.85, b = 0.25 } },
    ["slice and dice"] = { name = "Slice and Dice", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", color = { r = 0.85, g = 0.85, b = 0.25 } },
    ["2983"]  = { name = "Sprint", icon = "Interface\\Icons\\Ability_Rogue_Sprint", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["8696"]  = { name = "Sprint", icon = "Interface\\Icons\\Ability_Rogue_Sprint", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["11305"] = { name = "Sprint", icon = "Interface\\Icons\\Ability_Rogue_Sprint", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["sprint"] = { name = "Sprint", icon = "Interface\\Icons\\Ability_Rogue_Sprint", color = { r = 0.30, g = 0.80, b = 0.90 } },
    ["5277"]  = { name = "Evasion", icon = "Interface\\Icons\\Spell_Shadow_ShadowWard", color = { r = 0.40, g = 0.75, b = 0.40 } },
    ["evasion"] = { name = "Evasion", icon = "Interface\\Icons\\Spell_Shadow_ShadowWard", color = { r = 0.40, g = 0.75, b = 0.40 } },
    ["1784"]  = { name = "Stealth", icon = "Interface\\Icons\\Ability_Stealth", color = { r = 0.40, g = 0.40, b = 0.60 } },
    ["stealth"] = { name = "Stealth", icon = "Interface\\Icons\\Ability_Stealth", color = { r = 0.40, g = 0.40, b = 0.60 } },

    -- Hunter
    ["3045"]  = { name = "Rapid Fire", icon = "Interface\\Icons\\Ability_Hunter_RunningShot", color = { r = 0.95, g = 0.60, b = 0.15 } },
    ["rapid_fire"] = { name = "Rapid Fire", icon = "Interface\\Icons\\Ability_Hunter_RunningShot", color = { r = 0.95, g = 0.60, b = 0.15 } },
    ["rapid fire"] = { name = "Rapid Fire", icon = "Interface\\Icons\\Ability_Hunter_RunningShot", color = { r = 0.95, g = 0.60, b = 0.15 } },
    ["19574"] = { name = "Bestial Wrath", icon = "Interface\\Icons\\Ability_Druid_FerociousBite", color = { r = 0.95, g = 0.20, b = 0.10 } },
    ["bestial_wrath"] = { name = "Bestial Wrath", icon = "Interface\\Icons\\Ability_Druid_FerociousBite", color = { r = 0.95, g = 0.20, b = 0.10 } },
    ["bestial wrath"] = { name = "Bestial Wrath", icon = "Interface\\Icons\\Ability_Druid_FerociousBite", color = { r = 0.95, g = 0.20, b = 0.10 } },
    ["19263"] = { name = "Deterrence", icon = "Interface\\Icons\\Ability_Whirlwind", color = { r = 0.35, g = 0.70, b = 0.90 } },
    ["deterrence"] = { name = "Deterrence", icon = "Interface\\Icons\\Ability_Whirlwind", color = { r = 0.35, g = 0.70, b = 0.90 } },
    ["19506"] = { name = "Trueshot Aura", icon = "Interface\\Icons\\Ability_TrueShot", color = { r = 0.85, g = 0.75, b = 0.20 } },
    ["20905"] = { name = "Trueshot Aura", icon = "Interface\\Icons\\Ability_TrueShot", color = { r = 0.85, g = 0.75, b = 0.20 } },
    ["20906"] = { name = "Trueshot Aura", icon = "Interface\\Icons\\Ability_TrueShot", color = { r = 0.85, g = 0.75, b = 0.20 } },
    ["trueshot_aura"] = { name = "Trueshot Aura", icon = "Interface\\Icons\\Ability_TrueShot", color = { r = 0.85, g = 0.75, b = 0.20 } },
    ["trueshot aura"] = { name = "Trueshot Aura", icon = "Interface\\Icons\\Ability_TrueShot", color = { r = 0.85, g = 0.75, b = 0.20 } },
    ["13165"] = { name = "Aspect of the Hawk", icon = "Interface\\Icons\\Spell_Nature_RavenForm", color = { r = 0.80, g = 0.60, b = 0.20 } },
    ["aspect_of_the_hawk"] = { name = "Aspect of the Hawk", icon = "Interface\\Icons\\Spell_Nature_RavenForm", color = { r = 0.80, g = 0.60, b = 0.20 } },
    ["aspect of the hawk"] = { name = "Aspect of the Hawk", icon = "Interface\\Icons\\Spell_Nature_RavenForm", color = { r = 0.80, g = 0.60, b = 0.20 } },
    ["13163"] = { name = "Aspect of the Monkey", icon = "Interface\\Icons\\Ability_Hunter_AspectOfTheMonkey", color = { r = 0.50, g = 0.75, b = 0.40 } },
    ["aspect_of_the_monkey"] = { name = "Aspect of the Monkey", icon = "Interface\\Icons\\Ability_Hunter_AspectOfTheMonkey", color = { r = 0.50, g = 0.75, b = 0.40 } },
    ["aspect of the monkey"] = { name = "Aspect of the Monkey", icon = "Interface\\Icons\\Ability_Hunter_AspectOfTheMonkey", color = { r = 0.50, g = 0.75, b = 0.40 } },
    ["5118"]  = { name = "Aspect of the Cheetah", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.85, g = 0.70, b = 0.30 } },
    ["aspect_of_the_cheetah"] = { name = "Aspect of the Cheetah", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.85, g = 0.70, b = 0.30 } },
    ["aspect of the cheetah"] = { name = "Aspect of the Cheetah", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.85, g = 0.70, b = 0.30 } },

    -- Priest
    ["17"]    = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["592"]   = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["600"]   = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["3747"]  = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["6065"]  = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["6066"]  = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["10898"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["10899"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["10900"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["10901"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["pw_shield"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["power_word_shield"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },
    ["power word: shield"] = { name = "Power Word: Shield", icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", color = { r = 0.95, g = 0.85, b = 0.45 } },

    ["1243"]  = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["1244"]  = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["1245"]  = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["2791"]  = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["10937"] = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["10938"] = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["21562"] = { name = "Prayer of Fortitude", icon = "Interface\\Icons\\Spell_Holy_PrayerOfFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["21564"] = { name = "Prayer of Fortitude", icon = "Interface\\Icons\\Spell_Holy_PrayerOfFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["power_word_fortitude"] = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },
    ["power word: fortitude"] = { name = "Power Word: Fortitude", icon = "Interface\\Icons\\Spell_Holy_WordFortitude", color = { r = 0.90, g = 0.80, b = 0.50 } },

    ["10060"] = { name = "Power Infusion", icon = "Interface\\Icons\\Spell_Holy_PowerInfusion", color = { r = 1.00, g = 0.85, b = 0.20 } },
    ["power_infusion"] = { name = "Power Infusion", icon = "Interface\\Icons\\Spell_Holy_PowerInfusion", color = { r = 1.00, g = 0.85, b = 0.20 } },
    ["power infusion"] = { name = "Power Infusion", icon = "Interface\\Icons\\Spell_Holy_PowerInfusion", color = { r = 1.00, g = 0.85, b = 0.20 } },

    ["139"]   = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["6074"]  = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["6075"]  = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["6076"]  = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["6077"]  = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["6078"]  = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["10927"] = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["10928"] = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["10929"] = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["25315"] = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },
    ["renew"] = { name = "Renew", icon = "Interface\\Icons\\Spell_Holy_Renew", color = { r = 0.40, g = 0.90, b = 0.50 } },

    ["588"]   = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["7128"]  = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["602"]   = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["1006"]  = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["10951"] = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["10952"] = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["10953"] = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["inner_fire"] = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },
    ["inner fire"] = { name = "Inner Fire", icon = "Interface\\Icons\\Spell_Holy_InnerFire", color = { r = 0.95, g = 0.50, b = 0.20 } },

    ["6346"]  = { name = "Fear Ward", icon = "Interface\\Icons\\Spell_Holy_Excorcism", color = { r = 0.70, g = 0.60, b = 0.90 } },
    ["fear_ward"] = { name = "Fear Ward", icon = "Interface\\Icons\\Spell_Holy_Excorcism", color = { r = 0.70, g = 0.60, b = 0.90 } },
    ["fear ward"] = { name = "Fear Ward", icon = "Interface\\Icons\\Spell_Holy_Excorcism", color = { r = 0.70, g = 0.60, b = 0.90 } },
    ["15473"] = { name = "Shadowform", icon = "Interface\\Icons\\Spell_Shadow_Shadowform", color = { r = 0.50, g = 0.20, b = 0.75 } },
    ["shadowform"] = { name = "Shadowform", icon = "Interface\\Icons\\Spell_Shadow_Shadowform", color = { r = 0.50, g = 0.20, b = 0.75 } },

    -- Mage
    ["1459"]  = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["1460"]  = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["1461"]  = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["10156"] = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["10157"] = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["23028"] = { name = "Arcane Brilliance", icon = "Interface\\Icons\\Spell_Holy_ArcaneIntellect", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["arcane_intellect"] = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["arcane intellect"] = { name = "Arcane Intellect", icon = "Interface\\Icons\\Spell_Holy_MagicalSentry", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["arcane_brilliance"] = { name = "Arcane Brilliance", icon = "Interface\\Icons\\Spell_Holy_ArcaneIntellect", color = { r = 0.35, g = 0.75, b = 1.00 } },
    ["arcane brilliance"] = { name = "Arcane Brilliance", icon = "Interface\\Icons\\Spell_Holy_ArcaneIntellect", color = { r = 0.35, g = 0.75, b = 1.00 } },

    ["12042"] = { name = "Arcane Power", icon = "Interface\\Icons\\Spell_Nature_Lightning", color = { r = 0.40, g = 0.60, b = 1.00 } },
    ["arcane_power"] = { name = "Arcane Power", icon = "Interface\\Icons\\Spell_Nature_Lightning", color = { r = 0.40, g = 0.60, b = 1.00 } },
    ["arcane power"] = { name = "Arcane Power", icon = "Interface\\Icons\\Spell_Nature_Lightning", color = { r = 0.40, g = 0.60, b = 1.00 } },

    ["11426"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },
    ["13031"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },
    ["13032"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },
    ["13033"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },
    ["ice_barrier"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },
    ["ice barrier"] = { name = "Ice Barrier", icon = "Interface\\Icons\\Spell_Ice_Lament", color = { r = 0.30, g = 0.70, b = 1.00 } },

    ["1463"]  = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["8494"]  = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["8495"]  = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["10191"] = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["10192"] = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["10193"] = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["mana_shield"] = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },
    ["mana shield"] = { name = "Mana Shield", icon = "Interface\\Icons\\Spell_Shadow_DetectLesserInvisibility", color = { r = 0.30, g = 0.65, b = 0.95 } },

    ["168"]   = { name = "Frost Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["7300"]  = { name = "Frost Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["7301"]  = { name = "Frost Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["7320"]  = { name = "Ice Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["10219"] = { name = "Ice Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["10220"] = { name = "Ice Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["frost_armor"] = { name = "Frost Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["frost armor"] = { name = "Frost Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["ice_armor"] = { name = "Ice Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },
    ["ice armor"] = { name = "Ice Armor", icon = "Interface\\Icons\\Spell_Frost_FrostArmor02", color = { r = 0.25, g = 0.75, b = 1.00 } },

    ["6117"]  = { name = "Mage Armor", icon = "Interface\\Icons\\Spell_MageArmor", color = { r = 0.40, g = 0.55, b = 0.95 } },
    ["22782"] = { name = "Mage Armor", icon = "Interface\\Icons\\Spell_MageArmor", color = { r = 0.40, g = 0.55, b = 0.95 } },
    ["22783"] = { name = "Mage Armor", icon = "Interface\\Icons\\Spell_MageArmor", color = { r = 0.40, g = 0.55, b = 0.95 } },
    ["mage_armor"] = { name = "Mage Armor", icon = "Interface\\Icons\\Spell_MageArmor", color = { r = 0.40, g = 0.55, b = 0.95 } },
    ["mage armor"] = { name = "Mage Armor", icon = "Interface\\Icons\\Spell_MageArmor", color = { r = 0.40, g = 0.55, b = 0.95 } },

    ["11129"] = { name = "Combustion", icon = "Interface\\Icons\\Spell_Fire_SealOfFire", color = { r = 1.00, g = 0.35, b = 0.05 } },
    ["combustion"] = { name = "Combustion", icon = "Interface\\Icons\\Spell_Fire_SealOfFire", color = { r = 1.00, g = 0.35, b = 0.05 } },

    ["12051"] = { name = "Evocation", icon = "Interface\\Icons\\Spell_Nature_Purge", color = { r = 0.30, g = 0.85, b = 0.95 } },
    ["evocation"] = { name = "Evocation", icon = "Interface\\Icons\\Spell_Nature_Purge", color = { r = 0.30, g = 0.85, b = 0.95 } },
    ["12043"] = { name = "Presence of Mind", icon = "Interface\\Icons\\Spell_Nature_EnchantArmor", color = { r = 0.60, g = 0.40, b = 0.95 } },
    ["presence_of_mind"] = { name = "Presence of Mind", icon = "Interface\\Icons\\Spell_Nature_EnchantArmor", color = { r = 0.60, g = 0.40, b = 0.95 } },
    ["presence of mind"] = { name = "Presence of Mind", icon = "Interface\\Icons\\Spell_Nature_EnchantArmor", color = { r = 0.60, g = 0.40, b = 0.95 } },

    -- Paladin
    ["19740"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["19834"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["19835"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["19836"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["19837"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["19838"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["25291"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["25782"] = { name = "Greater Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["25916"] = { name = "Greater Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofKings", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["blessing_of_might"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },
    ["blessing of might"] = { name = "Blessing of Might", icon = "Interface\\Icons\\Spell_Holy_FistOfJustice", color = { r = 0.95, g = 0.65, b = 0.20 } },

    ["20217"] = { name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_MageArmor", color = { r = 0.90, g = 0.85, b = 0.30 } },
    ["25898"] = { name = "Greater Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_GreaterMageArmor", color = { r = 0.90, g = 0.85, b = 0.30 } },
    ["blessing_of_kings"] = { name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_MageArmor", color = { r = 0.90, g = 0.85, b = 0.30 } },
    ["blessing of kings"] = { name = "Blessing of Kings", icon = "Interface\\Icons\\Spell_Magic_MageArmor", color = { r = 0.90, g = 0.85, b = 0.30 } },

    ["19742"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["19850"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["19852"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["19853"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["19854"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["25290"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["25894"] = { name = "Greater Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["25918"] = { name = "Greater Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_GreaterBlessingofWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["blessing_of_wisdom"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },
    ["blessing of wisdom"] = { name = "Blessing of Wisdom", icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom", color = { r = 0.40, g = 0.70, b = 0.95 } },

    ["1044"]  = { name = "Blessing of Freedom", icon = "Interface\\Icons\\Spell_Holy_SealOfValor", color = { r = 0.95, g = 0.75, b = 0.15 } },
    ["blessing_of_freedom"] = { name = "Blessing of Freedom", icon = "Interface\\Icons\\Spell_Holy_SealOfValor", color = { r = 0.95, g = 0.75, b = 0.15 } },
    ["blessing of freedom"] = { name = "Blessing of Freedom", icon = "Interface\\Icons\\Spell_Holy_SealOfValor", color = { r = 0.95, g = 0.75, b = 0.15 } },

    ["1022"]  = { name = "Blessing of Protection", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.90, g = 0.80, b = 0.30 } },
    ["5599"]  = { name = "Blessing of Protection", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.90, g = 0.80, b = 0.30 } },
    ["10278"] = { name = "Blessing of Protection", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.90, g = 0.80, b = 0.30 } },
    ["blessing_of_protection"] = { name = "Blessing of Protection", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.90, g = 0.80, b = 0.30 } },
    ["blessing of protection"] = { name = "Blessing of Protection", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.90, g = 0.80, b = 0.30 } },

    ["642"]   = { name = "Divine Shield", icon = "Interface\\Icons\\Spell_Holy_DivineIntervention", color = { r = 1.00, g = 0.92, b = 0.40 } },
    ["1020"]  = { name = "Divine Shield", icon = "Interface\\Icons\\Spell_Holy_DivineIntervention", color = { r = 1.00, g = 0.92, b = 0.40 } },
    ["divine_shield"] = { name = "Divine Shield", icon = "Interface\\Icons\\Spell_Holy_DivineIntervention", color = { r = 1.00, g = 0.92, b = 0.40 } },
    ["divine shield"] = { name = "Divine Shield", icon = "Interface\\Icons\\Spell_Holy_DivineIntervention", color = { r = 1.00, g = 0.92, b = 0.40 } },

    ["498"]   = { name = "Divine Protection", icon = "Interface\\Icons\\Spell_Holy_Restoration", color = { r = 0.95, g = 0.85, b = 0.35 } },
    ["5573"]  = { name = "Divine Protection", icon = "Interface\\Icons\\Spell_Holy_Restoration", color = { r = 0.95, g = 0.85, b = 0.35 } },
    ["divine_protection"] = { name = "Divine Protection", icon = "Interface\\Icons\\Spell_Holy_Restoration", color = { r = 0.95, g = 0.85, b = 0.35 } },
    ["divine protection"] = { name = "Divine Protection", icon = "Interface\\Icons\\Spell_Holy_Restoration", color = { r = 0.95, g = 0.85, b = 0.35 } },

    ["20925"] = { name = "Holy Shield", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["20927"] = { name = "Holy Shield", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["20928"] = { name = "Holy Shield", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["holy_shield"] = { name = "Holy Shield", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["holy shield"] = { name = "Holy Shield", icon = "Interface\\Icons\\Spell_Holy_BlessingOfProtection", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["25780"] = { name = "Righteous Fury", icon = "Interface\\Icons\\Spell_Holy_SealOfFury", color = { r = 0.95, g = 0.70, b = 0.20 } },
    ["righteous_fury"] = { name = "Righteous Fury", icon = "Interface\\Icons\\Spell_Holy_SealOfFury", color = { r = 0.95, g = 0.70, b = 0.20 } },
    ["righteous fury"] = { name = "Righteous Fury", icon = "Interface\\Icons\\Spell_Holy_SealOfFury", color = { r = 0.95, g = 0.70, b = 0.20 } },

    -- Warlock
    ["687"]   = { name = "Demon Skin", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["696"]   = { name = "Demon Skin", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["706"]   = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["1086"]  = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["11733"] = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["11734"] = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["11735"] = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["demon_armor"] = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["demon armor"] = { name = "Demon Armor", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["demon_skin"] = { name = "Demon Skin", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["demon skin"] = { name = "Demon Skin", icon = "Interface\\Icons\\Spell_Shadow_RagingScream", color = { r = 0.65, g = 0.25, b = 0.85 } },
    ["28176"] = { name = "Fel Armor", icon = "Interface\\Icons\\Spell_Shadow_FelMending", color = { r = 0.40, g = 0.85, b = 0.25 } },
    ["28189"] = { name = "Fel Armor", icon = "Interface\\Icons\\Spell_Shadow_FelMending", color = { r = 0.40, g = 0.85, b = 0.25 } },
    ["fel_armor"] = { name = "Fel Armor", icon = "Interface\\Icons\\Spell_Shadow_FelMending", color = { r = 0.40, g = 0.85, b = 0.25 } },
    ["fel armor"] = { name = "Fel Armor", icon = "Interface\\Icons\\Spell_Shadow_FelMending", color = { r = 0.40, g = 0.85, b = 0.25 } },
    ["19028"] = { name = "Soul Link", icon = "Interface\\Icons\\Spell_Shadow_GatherShadows", color = { r = 0.70, g = 0.25, b = 0.90 } },
    ["soul_link"] = { name = "Soul Link", icon = "Interface\\Icons\\Spell_Shadow_GatherShadows", color = { r = 0.70, g = 0.25, b = 0.90 } },
    ["soul link"] = { name = "Soul Link", icon = "Interface\\Icons\\Spell_Shadow_GatherShadows", color = { r = 0.70, g = 0.25, b = 0.90 } },
    ["6229"]  = { name = "Shadow Ward", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", color = { r = 0.60, g = 0.20, b = 0.80 } },
    ["11739"] = { name = "Shadow Ward", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", color = { r = 0.60, g = 0.20, b = 0.80 } },
    ["11740"] = { name = "Shadow Ward", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", color = { r = 0.60, g = 0.20, b = 0.80 } },
    ["shadow_ward"] = { name = "Shadow Ward", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", color = { r = 0.60, g = 0.20, b = 0.80 } },
    ["shadow ward"] = { name = "Shadow Ward", icon = "Interface\\Icons\\Spell_Shadow_AntiShadow", color = { r = 0.60, g = 0.20, b = 0.80 } },
    ["6307"]  = { name = "Blood Pact", icon = "Interface\\Icons\\Spell_Shadow_BloodBoil", color = { r = 0.85, g = 0.25, b = 0.25 } },
    ["blood_pact"] = { name = "Blood Pact", icon = "Interface\\Icons\\Spell_Shadow_BloodBoil", color = { r = 0.85, g = 0.25, b = 0.25 } },
    ["blood pact"] = { name = "Blood Pact", icon = "Interface\\Icons\\Spell_Shadow_BloodBoil", color = { r = 0.85, g = 0.25, b = 0.25 } },

    -- Druid
    ["1126"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["5232"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["6756"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["5234"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["8907"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["9884"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["9885"]  = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["21849"] = { name = "Gift of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["21850"] = { name = "Gift of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["mark_of_the_wild"] = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["mark of the wild"] = { name = "Mark of the Wild", icon = "Interface\\Icons\\Spell_Nature_Regeneration", color = { r = 0.35, g = 0.85, b = 0.30 } },

    ["467"]   = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["782"]   = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["1075"]  = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["8914"]  = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["9756"]  = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["9910"]  = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },
    ["thorns"] = { name = "Thorns", icon = "Interface\\Icons\\Spell_Nature_Thorns", color = { r = 0.50, g = 0.80, b = 0.25 } },

    ["22812"] = { name = "Barkskin", icon = "Interface\\Icons\\Spell_Nature_StoneClawTotem", color = { r = 0.60, g = 0.45, b = 0.25 } },
    ["barkskin"] = { name = "Barkskin", icon = "Interface\\Icons\\Spell_Nature_StoneClawTotem", color = { r = 0.60, g = 0.45, b = 0.25 } },

    ["29166"] = { name = "Innervate", icon = "Interface\\Icons\\Spell_Nature_Lightning", color = { r = 0.30, g = 0.85, b = 0.95 } },
    ["innervate"] = { name = "Innervate", icon = "Interface\\Icons\\Spell_Nature_Lightning", color = { r = 0.30, g = 0.85, b = 0.95 } },

    ["774"]   = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["1058"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["1430"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["2090"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["2091"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["3627"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["8910"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["9839"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["9840"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["9841"]  = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["25299"] = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },
    ["rejuvenation"] = { name = "Rejuvenation", icon = "Interface\\Icons\\Spell_Nature_Rejuvenation", color = { r = 0.35, g = 0.85, b = 0.30 } },

    ["8936"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["8938"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["8939"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["8940"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["8941"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["9750"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["9856"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["9857"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["9858"]  = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },
    ["regrowth"] = { name = "Regrowth", icon = "Interface\\Icons\\Spell_Nature_ResistNature", color = { r = 0.40, g = 0.90, b = 0.35 } },

    ["5217"]  = { name = "Tiger's Fury", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.95, g = 0.50, b = 0.15 } },
    ["tigers_fury"] = { name = "Tiger's Fury", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.95, g = 0.50, b = 0.15 } },
    ["tigers fury"] = { name = "Tiger's Fury", icon = "Interface\\Icons\\Ability_Mount_JungleTiger", color = { r = 0.95, g = 0.50, b = 0.15 } },
    ["5229"]  = { name = "Enrage", icon = "Interface\\Icons\\Ability_Druid_Enrage", color = { r = 0.90, g = 0.20, b = 0.10 } },
    ["22842"] = { name = "Frenzied Regeneration", icon = "Interface\\Icons\\Ability_BullRush", color = { r = 0.40, g = 0.85, b = 0.30 } },
    ["frenzied_regeneration"] = { name = "Frenzied Regeneration", icon = "Interface\\Icons\\Ability_BullRush", color = { r = 0.40, g = 0.85, b = 0.30 } },

    -- Consumables & Potions
    ["2379"]  = { name = "Swiftness Potion", icon = "Interface\\Icons\\INV_Potion_19", color = { r = 0.30, g = 0.80, b = 0.95 } },
    ["swiftness_potion"] = { name = "Swiftness Potion", icon = "Interface\\Icons\\INV_Potion_19", color = { r = 0.30, g = 0.80, b = 0.95 } },
    ["6615"]  = { name = "Free Action", icon = "Interface\\Icons\\INV_Potion_04", color = { r = 0.20, g = 0.70, b = 1.00 } },
    ["free_action"] = { name = "Free Action", icon = "Interface\\Icons\\INV_Potion_04", color = { r = 0.20, g = 0.70, b = 1.00 } },
    ["free action"] = { name = "Free Action", icon = "Interface\\Icons\\INV_Potion_04", color = { r = 0.20, g = 0.70, b = 1.00 } },
    ["24364"] = { name = "Living Action", icon = "Interface\\Icons\\INV_Potion_07", color = { r = 0.95, g = 0.85, b = 0.20 } },
    ["living_action"] = { name = "Living Action", icon = "Interface\\Icons\\INV_Potion_07", color = { r = 0.95, g = 0.85, b = 0.20 } },
    ["17538"] = { name = "Elixir of the Mongoose", icon = "Interface\\Icons\\INV_Potion_32", color = { r = 0.85, g = 0.75, b = 0.25 } },
    ["mongoose"] = { name = "Elixir of the Mongoose", icon = "Interface\\Icons\\INV_Potion_32", color = { r = 0.85, g = 0.75, b = 0.25 } },
    ["11405"] = { name = "Elixir of Giants", icon = "Interface\\Icons\\INV_Potion_61", color = { r = 0.90, g = 0.40, b = 0.15 } },
    ["giants"] = { name = "Elixir of Giants", icon = "Interface\\Icons\\INV_Potion_61", color = { r = 0.90, g = 0.40, b = 0.15 } },
    ["17539"] = { name = "Greater Arcane Elixir", icon = "Interface\\Icons\\INV_Potion_25", color = { r = 0.40, g = 0.65, b = 1.00 } },
    ["17626"] = { name = "Flask of the Titans", icon = "Interface\\Icons\\INV_Potion_62", color = { r = 0.95, g = 0.80, b = 0.25 } },
    ["17628"] = { name = "Flask of Supreme Power", icon = "Interface\\Icons\\INV_Potion_41", color = { r = 0.95, g = 0.35, b = 0.15 } },
    ["17627"] = { name = "Flask of Distilled Wisdom", icon = "Interface\\Icons\\INV_Potion_76", color = { r = 0.35, g = 0.75, b = 0.95 } },

    -- World Buffs
    ["22888"] = { name = "Rallying Cry of the Dragonslayer", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", color = { r = 1.00, g = 0.45, b = 0.10 } },
    ["dragonslayer"] = { name = "Rallying Cry of the Dragonslayer", icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", color = { r = 1.00, g = 0.45, b = 0.10 } },
    ["15366"] = { name = "Songflower Serenade", icon = "Interface\\Icons\\Spell_Holy_MindVision", color = { r = 0.95, g = 0.85, b = 0.30 } },
    ["songflower"] = { name = "Songflower Serenade", icon = "Interface\\Icons\\Spell_Holy_MindVision", color = { r = 0.95, g = 0.85, b = 0.30 } },
    ["24425"] = { name = "Spirit of Zandalar", icon = "Interface\\Icons\\Ability_Creature_Poison_05", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["zandalar"] = { name = "Spirit of Zandalar", icon = "Interface\\Icons\\Ability_Creature_Poison_05", color = { r = 0.95, g = 0.40, b = 0.10 } },
    ["16609"] = { name = "Warchief's Blessing", icon = "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar", color = { r = 0.90, g = 0.25, b = 0.15 } },
    ["warchiefs_blessing"] = { name = "Warchief's Blessing", icon = "Interface\\Icons\\Spell_Arcane_TeleportOrgrimmar", color = { r = 0.90, g = 0.25, b = 0.15 } },
    ["22817"] = { name = "Fengus' Ferocity", icon = "Interface\\Icons\\Spell_Nature_UndyingStrength", color = { r = 0.85, g = 0.45, b = 0.15 } },
    ["22818"] = { name = "Mol'dar's Moxie", icon = "Interface\\Icons\\Spell_Nature_MassTeleport", color = { r = 0.35, g = 0.80, b = 0.40 } },
    ["22820"] = { name = "Slip'kik's Savvy", icon = "Interface\\Icons\\Spell_Holy_LesserHeal02", color = { r = 0.95, g = 0.75, b = 0.20 } },
}

local COLOR_PALETTES = {
    { r = 0.85, g = 0.50, b = 0.18 }, -- Amber / Warrior
    { r = 0.90, g = 0.15, b = 0.15 }, -- Crimson / Berserk
    { r = 1.00, g = 0.40, b = 0.05 }, -- Fire Orange
    { r = 0.20, g = 0.70, b = 1.00 }, -- Frost Cyan
    { r = 0.20, g = 0.90, b = 0.35 }, -- Nature Emerald
    { r = 0.70, g = 0.30, b = 0.95 }, -- Shadow Purple
    { r = 0.95, g = 0.85, b = 0.35 }, -- Holy Gold
    { r = 0.30, g = 0.80, b = 0.90 }, -- Arcane Blue
}

local function GetSpellColor(name)
    local s = string.lower(name or "")
    if string.find(s, "haste") or string.find(s, "holy") or string.find(s, "light") or string.find(s, "divine") or string.find(s, "blessing") or string.find(s, "might") then
        return { r = 0.95, g = 0.82, b = 0.20 }
    elseif string.find(s, "blood") or string.find(s, "fury") or string.find(s, "rage") or string.find(s, "berserk") or string.find(s, "death") or string.find(s, "reckless") then
        return { r = 0.90, g = 0.15, b = 0.15 }
    elseif string.find(s, "damage") or string.find(s, "power") or string.find(s, "fire") or string.find(s, "flame") or string.find(s, "burn") then
        return { r = 1.00, g = 0.40, b = 0.05 }
    elseif string.find(s, "protection") or string.find(s, "defense") or string.find(s, "shield") or string.find(s, "wall") or string.find(s, "iron") or string.find(s, "armor") then
        return { r = 0.25, g = 0.60, b = 1.00 }
    elseif string.find(s, "healing") or string.find(s, "regen") or string.find(s, "nature") or string.find(s, "life") or string.find(s, "renew") or string.find(s, "growth") then
        return { r = 0.20, g = 0.90, b = 0.35 }
    elseif string.find(s, "frost") or string.find(s, "ice") or string.find(s, "cold") or string.find(s, "chill") or string.find(s, "barrier") then
        return { r = 0.25, g = 0.75, b = 1.00 }
    elseif string.find(s, "shadow") or string.find(s, "dark") or string.find(s, "curse") or string.find(s, "plague") or string.find(s, "void") then
        return { r = 0.65, g = 0.25, b = 0.85 }
    elseif string.find(s, "arcane") or string.find(s, "intellect") or string.find(s, "mana") or string.find(s, "mind") or string.find(s, "evo") then
        return { r = 0.40, g = 0.65, b = 1.00 }
    elseif string.find(s, "shout") or string.find(s, "strike") or string.find(s, "slam") or string.find(s, "flurry") or string.find(s, "enrage") then
        return { r = 0.85, g = 0.50, b = 0.18 }
    elseif string.find(s, "perception") or string.find(s, "sight") or string.find(s, "stealth") or string.find(s, "detect") or string.find(s, "track") then
        return { r = 0.90, g = 0.75, b = 0.30 }
    end

    local hash = 0
    for idx = 1, string.len(s) do
        hash = hash + string.byte(s, idx)
    end
    local palIdx = math.mod(hash, table.getn(COLOR_PALETTES)) + 1
    return COLOR_PALETTES[palIdx]
end

local scanTooltip = nil
local function ResolveBuffInfo(rawSpell, timeLeft)
    local key = tostring(rawSpell or "")

    -- 1. Exact match in SPELL_BUFF_DB
    if SPELL_BUFF_DB[key] then
        local entry = SPELL_BUFF_DB[key]
        return entry.name, entry.icon, entry.color
    end

    -- 2. Normalized match in SPELL_BUFF_DB
    local norm = NormalizeName(key)
    if SPELL_BUFF_DB[norm] then
        local entry = SPELL_BUFF_DB[norm]
        return entry.name, entry.icon, entry.color
    end

    -- 3. Spell ID to canonical name lookup (SPELL_ID_TO_NAME / ability keys)
    local idResolved = SPELL_ID_TO_NAME[key] or SPELL_ID_TO_NAME[norm] or EnglishNameOfKey(key) or EnglishNameOfKey(norm)
    if idResolved then
        local idNorm = NormalizeName(idResolved)
        if SPELL_BUFF_DB[idResolved] then
            local entry = SPELL_BUFF_DB[idResolved]
            return entry.name, entry.icon, entry.color
        end
        if SPELL_BUFF_DB[idNorm] then
            local entry = SPELL_BUFF_DB[idNorm]
            return entry.name, entry.icon, entry.color
        end
        local rIcon = GetAbilityIcon(idResolved)
        local rColor = GetSpellColor(idResolved)
        return idResolved, rIcon, rColor
    end

    -- 4. Check active run abilities (AZS_SPELLS) for matching spell ID
    if type(AZS_SPELLS) == "table" then
        local numId = tonumber(key)
        if numId then
            for idx = 1, table.getn(AZS_SPELLS) do
                local spEntry = AZS_SPELLS[idx]
                if type(spEntry) == "table" then
                    local spId = tonumber(spEntry.spell or spEntry[2])
                    if spId == numId then
                        local spKey = spEntry.key or spEntry[1] or ""
                        local spName = spEntry.spell or ""
                        local resolved = ResolveSpellKeyToName(spKey, spName)
                        if resolved and resolved ~= "" and not tonumber(resolved) then
                            local rNorm = NormalizeName(resolved)
                            if SPELL_BUFF_DB[resolved] then
                                local entry = SPELL_BUFF_DB[resolved]
                                return entry.name, entry.icon, entry.color
                            end
                            if SPELL_BUFF_DB[rNorm] then
                                local entry = SPELL_BUFF_DB[rNorm]
                                return entry.name, entry.icon, entry.color
                            end
                            return resolved, GetAbilityIcon(resolved), GetSpellColor(resolved)
                        end
                    end
                end
            end
        end
    end

    -- 5. Dynamic client spell query (if client supports GetSpellInfo)
    if type(GetSpellInfo) == "function" then
        local numId = tonumber(key)
        if numId then
            local ok, sName, _, sIcon = pcall(GetSpellInfo, numId)
            if ok and sName and sName ~= "" then
                local sCol = GetSpellColor(sName)
                local sIc = sIcon or GetAbilityIcon(sName)
                return sName, sIc, sCol
            end
        end
    end

    -- 6. Dynamic in-game player aura scan. A name match wins; a match by
    -- remaining time alone is only trusted for numeric keys (no name to
    -- compare) and only when exactly one aura fits, otherwise the bar would
    -- take the name and icon of an unrelated buff with a similar duration.
    if type(GetPlayerBuff) == "function" then
        local timeHits, timeName, timeTex = 0, nil, nil
        for bi = 0, 31 do
            local bIdx = GetPlayerBuff(bi, "HELPFUL")
            if bIdx and bIdx >= 0 then
                local dur = GetPlayerBuffTimeLeft(bIdx) or 0
                local tex = GetPlayerBuffTexture(bIdx)
                if not scanTooltip then
                    scanTooltip = CreateFrame("GameTooltip", "BUI_BuffScanTooltip", UIParent, "GameTooltipTemplate")
                    scanTooltip:SetOwner(UIParent, "ANCHOR_NONE")
                end
                scanTooltip:ClearLines()
                scanTooltip:SetPlayerBuff(bIdx)
                local scannedName = BUI_BuffScanTooltipTextLeft1 and BUI_BuffScanTooltipTextLeft1:GetText()
                if scannedName and scannedName ~= "" then
                    local normScanned = NormalizeName(scannedName)
                    if normScanned == norm or scannedName == key then
                        local col = GetSpellColor(scannedName)
                        return scannedName, tex, col
                    end
                    if timeLeft and dur > 0 and math.abs(dur - timeLeft) <= 3.0 then
                        timeHits = timeHits + 1
                        timeName, timeTex = scannedName, tex
                    end
                end
            end
        end
        if timeHits == 1 and tonumber(key) then
            return timeName, timeTex, GetSpellColor(timeName)
        end
    end

    -- 7. Spell icon table generated from the client's Spell.dbc (SpellIcons.lua)
    local dbIcon = B:SpellIconPath(key)
    if dbIcon then
        return key, dbIcon, GetSpellColor(key)
    end

    -- 8. Ability icon lookup fallback
    local icon = GetAbilityIcon(key)
    if not icon or icon == "Interface\\Icons\\INV_Misc_QuestionMark" then
        icon = GetAbilityIcon(norm)
    end
    if not icon then icon = "Interface\\Icons\\INV_Misc_QuestionMark" end

    local displayName = key
    if tonumber(key) then
        displayName = "Spell " .. key
    else
        displayName = B:PrettyName(key)
    end

    local color = GetSpellColor(displayName)
    return displayName, icon, color
end

-------------------------------------------------------------------------------
--  Live Spellbook Scanner
-------------------------------------------------------------------------------
-- spellIcons is the file-level table from the top: GetAbilityIcon reads it.
local spellBookIds = {}

local function ScanSpellbook()
    spellIcons = {}
    spellBookIds = {}
    local book = BOOKTYPE_SPELL or "spell"
    local i = 1
    while true do
        local name, rank = GetSpellName(i, book)
        if not name then break end
        local tex = GetSpellTexture(i, book)
        if tex and tex ~= "" then
            spellIcons[name] = tex
            local norm = NormalizeName(name)
            spellIcons[norm] = tex
            spellBookIds[name] = i
            spellBookIds[norm] = i
            spellBookIds[string.lower(name)] = i
        end
        i = i + 1
    end
end

local spellbookWatcher = CreateFrame("Frame")
spellbookWatcher:RegisterEvent("SPELLS_CHANGED")
spellbookWatcher:RegisterEvent("PLAYER_ENTERING_WORLD")
spellbookWatcher:SetScript("OnEvent", function()
    ScanSpellbook()
end)

-------------------------------------------------------------------------------
--  Effect Counter (how many enemies carry a spell's effect)
-------------------------------------------------------------------------------
-- The combat log has no unit ids, so the number is estimated from how many log
-- lines arrive. Lines are summed in short time bins instead of being stored one
-- by one: memory and cost stay the same at ten or a thousand hits a second.
local BIN_SECONDS = 0.05
local DOT_BINS = 40           -- 2 s
local TICKS_PER_ENEMY = 2     -- in those 2 s: the game ticks once a second
local FEAR_BINS = 70          -- 3.5 s
local MAX_COUNTERS = 32       -- spells followed at once, the stalest gives way
local MAX_LOG_NAMES = 100

local FEAR_SPELLS = { psychic_scream = true, intimidating_shout = true, howl_of_terror = true, fear = true }
local SHOUT_SPELLS = { demoralizing_shout = true, demo_shout = true }
local SHOUT_CAST_GAP = 0.6
local SHOUT_SHOWN = 6

local counters = {}           -- array of counters, reused when it is full
local counterCount = 0
local counterByName = {}
local logNames = {}           -- spell name in the log -> normalized name
local logNameCount = 0
local shoutHits, shoutLast = 0, nil

local function EmptyCounter(c)
    c.sum = 0
    for i = 1, FEAR_BINS do c[i] = 0 end
end

local function NewCounter(norm)
    local c
    if counterCount < MAX_COUNTERS then
        counterCount = counterCount + 1
        c = {}
        counters[counterCount] = c
    else
        c = counters[1]
        for i = 2, counterCount do
            if counters[i].newest < c.newest then c = counters[i] end
        end
        counterByName[c.name] = nil
    end
    c.name = norm
    c.bins = FEAR_SPELLS[norm] and FEAR_BINS or DOT_BINS
    c.newest = math.floor(GetTime() / BIN_SECONDS)
    EmptyCounter(c)
    counterByName[norm] = c
    return c
end

-- Moves the window up to now; bins that fall out leave the sum.
local function AdvanceCounter(c)
    local bin = math.floor(GetTime() / BIN_SECONDS)
    local steps = bin - c.newest
    if steps <= 0 then return end
    if steps >= c.bins then
        EmptyCounter(c)
    else
        for i = c.newest + 1, bin do
            local slot = math.mod(i, c.bins) + 1
            c.sum = c.sum - c[slot]
            c[slot] = 0
        end
    end
    c.newest = bin
end

local function CountHit(norm)
    local c = counterByName[norm] or NewCounter(norm)
    AdvanceCounter(c)
    local slot = math.mod(c.newest, c.bins) + 1
    c[slot] = c[slot] + 1
    c.sum = c.sum + 1
end

local function CountShoutHit()
    local now = GetTime()
    if not shoutLast or now - shoutLast > SHOUT_CAST_GAP then shoutHits = 0 end
    shoutHits = shoutHits + 1
    shoutLast = now
end

-- Normalizing takes several gsubs, so each name in the log pays for it once.
local function NormalizeLogName(name)
    local norm = logNames[name]
    if not norm then
        if logNameCount >= MAX_LOG_NAMES then
            logNames = {}
            logNameCount = 0
        end
        norm = NormalizeName(name)
        logNames[name] = norm
        logNameCount = logNameCount + 1
    end
    return norm
end

local function ResetEffectCounter()
    for i = 1, counterCount do counters[i] = nil end
    counterCount = 0
    for name in pairs(counterByName) do counterByName[name] = nil end
    shoutHits, shoutLast = 0, nil
end

local function GetActiveDotCount(normSpell)
    if not normSpell or normSpell == "" then return 0 end
    if SHOUT_SPELLS[normSpell] then
        if shoutLast and GetTime() - shoutLast <= SHOUT_SHOWN then return shoutHits end
        return 0
    end
    local c = counterByName[normSpell]
    if not c then return 0 end
    AdvanceCounter(c)
    if c.sum == 0 or FEAR_SPELLS[normSpell] then return c.sum end

    local haste = type(AZS_STATS) == "table" and tonumber(AZS_STATS.doth) or 0
    if haste < 0 then haste = 0 end
    local enemies = math.floor(c.sum / (TICKS_PER_ENEMY * (1 + haste)) + 0.5)
    if enemies < 1 then enemies = 1 end
    return enemies
end

local effectWatcher = CreateFrame("Frame")
effectWatcher:RegisterEvent("CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE")
effectWatcher:RegisterEvent("CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE")
effectWatcher:RegisterEvent("CHAT_MSG_SPELL_SELF_DAMAGE")
effectWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
effectWatcher:SetScript("OnEvent", function()
    if event == "PLAYER_REGEN_ENABLED" then
        ResetEffectCounter()
        return
    end
    if type(arg1) ~= "string" then return end
    if event == "CHAT_MSG_SPELL_SELF_DAMAGE" then
        -- Direct hits only matter for spells that leave no ticks behind.
        local _, _, name = string.find(arg1, "^Your (.-) [hc]r?its ")
        if not name then return end
        local norm = NormalizeLogName(name)
        if SHOUT_SPELLS[norm] then
            CountShoutHit()
        elseif FEAR_SPELLS[norm] then
            CountHit(norm)
        end
    else
        local _, _, name = string.find(arg1, " from your ([^%.]+)")
        if not name then return end
        local norm = NormalizeLogName(name)
        if norm ~= "" and not FEAR_SPELLS[norm] and not SHOUT_SPELLS[norm] then
            CountHit(norm)
        end
    end
end)

-------------------------------------------------------------------------------
--  Action Bar Slot Scanner & Ability Tooltips
-------------------------------------------------------------------------------
local actionScan = CreateFrame("GameTooltip", "BUI_BuildScanTooltip", UIParent, "GameTooltipTemplate")
actionScan:SetOwner(WorldFrame, "ANCHOR_NONE")

local function GetActionSlotInfo(slot)
    if not (HasAction and HasAction(slot)) then
        return nil, nil, nil
    end
    actionScan:SetOwner(WorldFrame, "ANCHOR_NONE")
    actionScan:ClearLines()
    actionScan:SetAction(slot)
    local name = BUI_BuildScanTooltipTextLeft1 and BUI_BuildScanTooltipTextLeft1:GetText() or nil
    local rank = BUI_BuildScanTooltipTextRight1 and BUI_BuildScanTooltipTextRight1:GetText() or nil
    local tex = GetActionTexture and GetActionTexture(slot) or nil
    actionScan:Hide()
    return name, rank, tex
end

local function FindSpellActionSlot(index, spKey, spName, totalSpells)
    -- In Azeroth Survivors:
    -- Slotted spells occupy action slots 1 to 6.
    -- The racial spell occupies action slot 12.
    if totalSpells and index == totalSpells and totalSpells > 1 then
        if HasAction and HasAction(12) then
            return 12
        end
    end
    if HasAction and HasAction(index) then
        return index
    end
    -- Fallback: scan slots 1..12 to find matching name or texture
    local normTarget = NormalizeName(spName or spKey or "")
    if normTarget ~= "" and HasAction then
        for s = 1, 12 do
            if HasAction(s) then
                local aName = GetActionSlotInfo(s)
                if aName and NormalizeName(aName) == normTarget then
                    return s
                end
            end
        end
    end
    if index <= 6 then
        return index
    elseif totalSpells and index == totalSpells then
        return 12
    end
    return index
end

-------------------------------------------------------------------------------
--  Tooltip Basics
-------------------------------------------------------------------------------
local activeBuildTile = nil     -- tile under the mouse
local writtenSignature = nil    -- fingerprint of what we wrote last
local tooltipRulesUsed = 0

-- Text of one tooltip line, "" when the line is not in use: the engine keeps
-- old texts in hidden font strings.
local function TooltipText(tipName, side, index)
    local fs = getglobal(tipName .. "Text" .. side .. index)
    if not fs then return "", false end
    if type(fs.IsShown) == "function" and not fs:IsShown() then return "", true end
    return fs:GetText() or "", true
end

local function CountTextLines(tip)
    local tipName = type(tip.GetName) == "function" and tip:GetName()
    if not tipName then return 0 end
    local count, index = 0, 1
    while true do
        local text, exists = TooltipText(tipName, "Left", index)
        if not exists then return count end
        if text ~= "" then count = count + 1 end
        index = index + 1
    end
end

local function GetTooltipNumLines(tip)
    if not tip then return 0 end
    if type(tip.NumLines) == "function" then
        local lines = tip:NumLines()
        if lines and lines > 0 then return lines end
    end
    return CountTextLines(tip)
end

if GameTooltip and type(GameTooltip.NumLines) ~= "function" then
    GameTooltip.NumLines = CountTextLines
end

local signatureParts = {}
local function Signature()
    local lines = GetTooltipNumLines(GameTooltip)
    local tipName = GameTooltip:GetName()
    if lines == 0 or not tipName then return "" end
    local hasText = false
    for i = 1, lines do
        local left = TooltipText(tipName, "Left", i)
        local right = TooltipText(tipName, "Right", i)
        if left ~= "" or right ~= "" then hasText = true end
        signatureParts[2 * i - 1] = left
        signatureParts[2 * i] = right
    end
    if not hasText then return "" end
    return table.concat(signatureParts, "\n", 1, 2 * lines)
end

local function HideRules()
    local pool = GameTooltip.buiRules
    for i = 1, tooltipRulesUsed do
        pool[i]:Hide()
    end
    tooltipRulesUsed = 0
end

local function Trim(text)
    local _, _, inner = string.find(text, "^%s*(.-)%s*$")
    return inner
end

-- "a, b (c, d), 1,200 e" -> { "a", "b (c, d)", "1,200 e" }
local function SplitCommaList(text)
    local parts, count = {}, 0
    if not text then return parts end
    local length = string.len(text)
    local depth, from = 0, 1
    for i = 1, length + 1 do
        local char = string.sub(text, i, i)
        local ends = i > length
        if char == "(" then
            depth = depth + 1
        elseif char == ")" and depth > 0 then
            depth = depth - 1
        elseif char == "," and depth == 0 then
            local inNumber = i > 1 and string.find(string.sub(text, i - 1, i + 1), "^%d,%d$")
            ends = not inNumber
        end
        if ends then
            local part = Trim(string.sub(text, from, i - 1))
            if part ~= "" then
                count = count + 1
                parts[count] = part
            end
            from = i + 1
        end
    end
    return parts
end

-- The game writes its tooltips in the game language (B:TooltipLanguages):
-- markers are compared in that language and in English.
local function IsGameWord(id, text)
    local langs = B:TooltipLanguages()
    for i = 1, table.getn(langs) do
        if text == B:GameString(id, langs[i]) then return true end
    end
    return false
end

local function MatchGame(id, text, fixed, anchored)
    local langs = B:TooltipLanguages()
    for i = 1, table.getn(langs) do
        local values, pos = B:GameMatch(id, text, langs[i], fixed, anchored)
        if values then return values, pos end
    end
    return nil
end

-- "Talents: a, b" -> "a, b" for a section prefix in any tooltip language.
local function StripGamePrefix(id, text)
    local langs = B:TooltipLanguages()
    for i = 1, table.getn(langs) do
        local prefix = B:GameString(id, langs[i])
        if prefix then
            prefix = string.gsub(prefix, "%s+$", "")
            local len = string.len(prefix)
            if len > 0 and string.sub(text, 1, len) == prefix then
                return (string.gsub(string.sub(text, len + 1), "^%s+", ""))
            end
        end
    end
    return nil
end

-- Lists use the game's separator ("、" in Chinese and Japanese).
local function SplitGameList(text)
    local langs = B:TooltipLanguages()
    for i = 1, table.getn(langs) do
        local sep = B:GameString("list_sep", langs[i])
        sep = sep and string.gsub(sep, "%s+", "")
        if sep and sep ~= "" and sep ~= "," then
            text = string.gsub(text, sep, ",")
        end
    end
    return SplitCommaList(text)
end

local SCHOOL_NAMES = { "Physical", "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" }

-- Damage school named in a description line ("84 Fire damage"), as the
-- English school key, or nil. The earliest mention in the line wins.
local function FindDamageSchool(text)
    local _, _, word = string.find(text, "(%a+) damage")
    if word and SCHOOL_COLORS[word] then
        return word
    end
    local game = B.GAME_LANG
    if not game or game == "en" then return nil end
    local best, bestPos = nil, nil
    for i = 1, table.getn(SCHOOL_NAMES) do
        local localized = B:GameString("school_" .. SCHOOL_NAMES[i], game)
        if localized then
            local values, pos = B:GameMatch("damage", text, game, { school = localized })
            if values and (not bestPos or pos < bestPos) then
                best, bestPos = SCHOOL_NAMES[i], pos
            end
        end
    end
    return best
end

-- Colours "30 yd" (or the game's own unit, e.g. "30 m") in a stats line.
local function ColorDistances(text)
    text = string.gsub(text, "([%d%.]+ yd)", "|cff99f2bf%1|r")
    local unitTemplate = B:GameString("yards", B.GAME_LANG)
    local unit = unitTemplate and string.gsub(string.gsub(unitTemplate, "{n}", ""), "^%s+", "")
    if unit and unit ~= "" and unit ~= "yd" then
        unit = string.gsub(unit, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
        text = string.gsub(text .. " ", "([%d%.]+ " .. unit .. ")(%A)", "|cff99f2bf%1|r%2")
        text = string.sub(text, 1, string.len(text) - 1)
    end
    return text
end


-- Ability name in the active game language (AbilityNames.lua) for display;
-- lookups and matching keep using the English name. The game's tooltip title
-- is in the game language, so this also applies when BlackwellUI is English.
local function LocalizedAbilityName(key, fallback)
    if key and key ~= "" and type(B.AbilityName) == "function" then
        local localized = B:AbilityName(key)
        if localized and localized ~= "" then
            return localized
        end
    end
    return fallback
end

-------------------------------------------------------------------------------
--  Tooltip Text Colouring
-------------------------------------------------------------------------------
local DOT = " \194\183 "
local CODE_VALUE = "|cffffd86b"     -- percentages
local CODE_TIME = "|cff9fd8ff"
local CODE_DISTANCE = "|cff99f2bf"
local CODE_HEAL = "|cff66e08a"
local CODE_CRIT = "|cffffcc33"

local function SchoolCode(school)
    local c = SCHOOL_COLORS[school]
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end

-- Units as the game's languages write them after a number, long forms first.
-- The bare letters are only taken when no other letter follows.
local TIME_UNITS = { "seconds", "second", "sec", "minutes", "minute", "min", "Sekunden", "Sekunde", "Sek", "sn",
    "\209\129\208\181\208\186", "s", "\209\129", "\231\167\146", "\236\180\136" }
local DISTANCE_UNITS = { "yards", "yard", "yds", "yd", "jd", "m", "\208\188", "\231\160\129",
    "\227\131\164\227\131\188\227\131\137", "\235\175\184\237\132\176" }

-- End position of a unit from `units` at `pos` (one space allowed), or nil.
local function UnitEnd(text, pos, units)
    if string.sub(text, pos, pos) == " " then pos = pos + 1 end
    for i = 1, table.getn(units) do
        local unit = units[i]
        local stop = pos + string.len(unit) - 1
        if string.sub(text, pos, stop) == unit then
            -- Chinese, Japanese and Korean write on without a space.
            local lead = string.byte(unit)
            local following = string.byte(text, stop + 1)
            if lead >= 227 or not following or (following < 128 and not string.find(string.char(following), "%a")) then
                return stop
            end
        end
    end
    return nil
end

-- First "<n> <School> damage" at or after `from`, in any tooltip language:
-- start, end and school, or nil.
local function NextDamage(text, from)
    local rest = string.sub(text, from)
    local langs = B:TooltipLanguages()
    local first, last, found = nil, nil, nil
    for l = 1, table.getn(langs) do
        for i = 1, table.getn(SCHOOL_NAMES) do
            local school = SCHOOL_NAMES[i]
            local word = B:GameString("school_" .. school, langs[l])
            local values, pos
            if word then
                values, pos = B:GameMatch("damage", rest, langs[l], { school = word })
            end
            if values and string.find(values.dmg, "%d") and (not first or pos < first) then
                -- GameMatch gives no end: write the phrase again and measure it.
                -- A number at the end of a sentence has swallowed the full stop.
                local amount = string.gsub(values.dmg, "[%.,]+$", "")
                local phrase = B:GameFormat("damage", langs[l], { dmg = amount, school = word })
                first, last, found = pos, pos + string.len(phrase) - 1, school
            end
        end
    end
    if not first then return nil end
    -- "10 to 14 Fire damage", "10-14 Fire damage": the range belongs to it.
    local before = string.sub(rest, 1, first - 1)
    local rangeStart = string.find(before, "%d+ to $") or string.find(before, "%d+ ?%- ?$")
    return from + (rangeStart or first) - 1, from + last - 1, found
end

-- Word stems that make the number behind them an amount healed or absorbed.
local function IsHealContext(before)
    before = string.gsub(string.lower(before), "^.*[%.!] ", "")     -- same sentence only
    return string.find(before, "heal", 1, true) or string.find(before, "heil", 1, true)
        or string.find(before, "absor", 1, true) or string.find(before, "restor", 1, true)
end

-- Colours the plain numbers of a text without damage phrases. Works from left
-- to right and never looks at its own output, so codes cannot nest.
local function ColorNumbers(text)
    local out = ""
    local length = string.len(text)
    local copied, pos = 1, 1
    while pos <= length do
        local first, last = string.find(text, "%d[%d%.,]*", pos)
        if not first then break end
        while string.find(string.sub(text, last, last), "[%.,]") do last = last - 1 end
        local code, from, to = nil, first, last
        local _, percentEnd = string.find(text, "^ ?%%", last + 1)
        if percentEnd then
            code, to = CODE_VALUE, percentEnd
        elseif first > copied and string.sub(text, first - 1, first - 1) == "%" then
            code, from = CODE_VALUE, first - 1      -- Turkish: "%12"
        else
            local timeEnd = UnitEnd(text, last + 1, TIME_UNITS)
            local distanceEnd = not timeEnd and UnitEnd(text, last + 1, DISTANCE_UNITS)
            if timeEnd then
                code, to = CODE_TIME, timeEnd
            elseif distanceEnd then
                code, to = CODE_DISTANCE, distanceEnd
            else
                local _, healEnd = string.find(text, "^ heal%a*", last + 1)
                if healEnd then
                    code, to = CODE_HEAL, healEnd
                elseif IsHealContext(string.sub(text, copied, first - 1)) then
                    code = CODE_HEAL
                end
            end
        end
        if code then
            out = out .. string.sub(text, copied, from - 1) .. code .. string.sub(text, from, to) .. "|r"
            copied = to + 1
        end
        pos = to + 1
    end
    return out .. string.sub(text, copied)
end

local function ColorDescription(text)
    local out = ""
    local pos = 1
    while pos <= string.len(text) do
        local first, last, school = NextDamage(text, pos)
        if not first then break end
        out = out .. ColorNumbers(string.sub(text, pos, first - 1))
            .. SchoolCode(school) .. string.sub(text, first, last) .. "|r"
        pos = last + 1
    end
    return out .. ColorNumbers(string.sub(text, pos))
end

-------------------------------------------------------------------------------
--  Tooltip Writer
-------------------------------------------------------------------------------
-- One page of tooltip content. The reader and the fallback fill it, the writer
-- shows it; the tables are reused, the counters say how much is valid.
local page = { stats = {}, desc = {}, sections = {} }

local SECTION_IDS = { "upgrades", "bonuses", "talents" }

local function SectionHeading(id)
    if id == "upgrades" then return L["Upgrades"] end
    if id == "bonuses" then return L["Your bonuses"] end
    return L["Talents"]
end

local function StartPage(title, rank)
    page.title, page.rank = title, rank
    page.school, page.cast, page.cooldown, page.crit = nil, nil, nil, nil
    page.statCount, page.descCount, page.sectionCount = 0, 0, 0
end

local function AddStat(text)
    if not text or text == "" then return end
    page.statCount = page.statCount + 1
    page.stats[page.statCount] = text
end

local function AddDescription(text)
    page.descCount = page.descCount + 1
    page.desc[page.descCount] = text
end

local function AddSection(id, text)
    local n = page.sectionCount + 1
    page.sectionCount = n
    if not page.sections[n] then page.sections[n] = {} end
    page.sections[n].id = id
    page.sections[n].text = text
end

-- What stands between number and school in the game's damage phrase and makes
-- no sense without the number ("84 de dano" -> "dano").
local COUNTING_WORDS = { es = "de ", pt = "de ", fr = "points de ", ru = "\208\181\208\180. ",
    zh = "\231\130\185", ja = "\227\129\174" }

local function SchoolDamageLabel(school)
    local lang = B.LANG or "en"
    local name = school
    if lang ~= "en" then
        name = B:GameString("school_" .. school, lang) or school
    end
    local label = B:GameFormat("damage", lang, { dmg = "", school = name })
    if not label then return name .. " damage" end
    label = Trim(label)
    local lead = COUNTING_WORDS[lang]
    if lead and string.sub(label, 1, string.len(lead)) == lead then
        label = string.sub(label, string.len(lead) + 1)
    end
    return label
end

-- Thin line across the tooltip, drawn over a blank text line.
local function AddRule(tip, color)
    tip:AddLine(" ")
    local anchor = getglobal((tip:GetName() or "") .. "TextLeft" .. GetTooltipNumLines(tip))
    if not anchor then return end
    local pool = tip.buiRules
    if not pool then
        pool = {}
        tip.buiRules = pool
    end
    tooltipRulesUsed = tooltipRulesUsed + 1
    local rule = pool[tooltipRulesUsed]
    if not rule then
        rule = tip:CreateTexture(nil, "ARTWORK")
        rule:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
        rule:SetHeight(1)
        pool[tooltipRulesUsed] = rule
    end
    rule:SetVertexColor(color[1], color[2], color[3])
    rule:SetAlpha(0.5)
    rule:ClearAllPoints()
    rule:SetPoint("LEFT", anchor, "LEFT", 0, 0)
    rule:Show()
end

-- The text width is only known once the tooltip has laid itself out.
local TOOLTIP_PADDING = 10
local function StretchRules(tip)
    local width = (tip:GetWidth() or 0) - 2 * TOOLTIP_PADDING
    if width < 1 then width = 1 end
    for i = 1, tooltipRulesUsed do
        tip.buiRules[i]:SetWidth(width)
    end
end

-- "+12% damage" -> "+12%", "damage"; nil when the entry starts with no value.
local function SplitEntry(entry)
    local _, _, value, label = string.find(entry, "^([%+%-]?%d[%d%.,]* ?%%)%s*(.+)$")
    if not value then
        _, _, value, label = string.find(entry, "^([%+%-]?%%%d[%d%.,]*)%s*(.+)$")
    end
    if value then return value, label end

    local _, numberEnd = string.find(entry, "^[%+%-]?%d[%d%.,]*")
    if not numberEnd then return nil end
    local valueEnd = UnitEnd(entry, numberEnd + 1, TIME_UNITS)
        or UnitEnd(entry, numberEnd + 1, DISTANCE_UNITS) or numberEnd
    _, _, label = string.find(string.sub(entry, valueEnd + 1), "^%.?%s+(.+)$")
    if not label then return nil end
    return string.sub(entry, 1, valueEnd), label
end

local function WriteSection(tip, section, color)
    AddRule(tip, color)
    tip:AddLine(SectionHeading(section.id), color[1], color[2], color[3])
    local entries = SplitGameList(section.text)
    for i = 1, table.getn(entries) do
        local value, label = SplitEntry(entries[i])
        if value then
            tip:AddDoubleLine(label, value, 0.80, 0.82, 0.86, 1.00, 0.85, 0.42)
        else
            tip:AddLine(entries[i], 0.80, 0.82, 0.86, 1)
        end
    end
end

local function WriteStats(tip)
    local line = ""
    if page.statCount > 0 then
        line = ColorDistances(table.concat(page.stats, DOT, 1, page.statCount))
    end
    if page.crit then
        if line ~= "" then line = line .. DOT end
        line = line .. CODE_CRIT .. page.crit .. "|r"
    end
    if line ~= "" then tip:AddLine(line, 0.72, 0.75, 0.80) end
end

local function WriteCooldown(tip, cdRest, cdMax)
    local rest = tonumber(cdRest) or 0
    local full = tonumber(cdMax) or 0
    if rest > 0 then
        tip:AddLine(string.format(L["Cooldown remaining: %.1fs"], rest), 0.25, 0.88, 1.00)
    elseif full > 0 then
        tip:AddLine(string.format(L["Cooldown: %.1fs"], full), 0.58, 0.60, 0.64)
    end
end

-- Replaces the tooltip's content with `page`.
local function WritePage(tip, cdRest, cdMax)
    local color = SCHOOL_COLORS[page.school or "Physical"]
    HideRules()
    tip:ClearLines()
    -- The colour code in the title also marks the tooltip as ours.
    local title = SchoolCode(page.school or "Physical") .. page.title .. "|r"
    if page.rank and page.rank ~= "" then
        tip:AddDoubleLine(title, page.rank, 1, 1, 1, 0.58, 0.60, 0.64)
    else
        tip:AddLine(title, 1, 1, 1)
    end
    if page.school then
        local kind = SchoolDamageLabel(page.school)
        if page.cast and page.cast ~= "" then kind = kind .. DOT .. page.cast end
        if page.cooldown and page.cooldown ~= "" then
            tip:AddDoubleLine(kind, page.cooldown, color[1], color[2], color[3], 0.72, 0.75, 0.80)
        else
            tip:AddLine(kind, color[1], color[2], color[3])
        end
    end
    WriteStats(tip)
    if page.descCount > 0 then
        AddRule(tip, color)
        for i = 1, page.descCount do
            tip:AddLine(ColorDescription(page.desc[i]), 0.90, 0.91, 0.94, 1)
        end
    end
    for i = 1, page.sectionCount do
        WriteSection(tip, page.sections[i], color)
    end
    WriteCooldown(tip, cdRest, cdMax)
    tip:Show()
    StretchRules(tip)
    writtenSignature = Signature()
end

-------------------------------------------------------------------------------
--  Tooltip Reader
-------------------------------------------------------------------------------
local function WithoutCodes(text)
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    return (string.gsub(text, "|r", ""))
end

local function IsCastKind(text)
    if IsGameWord("automatic", text) or IsGameWord("passive", text) then return true end
    return text == "Instant" or text == "Channeled" or text == "Ranged"
        or text == "Instant cast" or text == "Next melee"
        or string.find(text, "^[%d%.]+ sec cast$") ~= nil
end

-- A sentence ends the block of short stat lines even when the cast line was
-- not recognised. Abbreviated units ("1.5 sec.") are shorter than this.
local function IsSentence(text)
    if string.len(text) < 15 then return false end
    return string.find(text, "[%.!]$") ~= nil or string.sub(text, -3) == "\227\128\130"
end

local function SectionStart(text)
    for i = 1, table.getn(SECTION_IDS) do
        local list = StripGamePrefix(SECTION_IDS[i], text)
        if list then return SECTION_IDS[i], list end
    end
    return nil
end

-- Files one piece of game text on the page. The game's order is stats, cast
-- line, description, sections; `inStats` is true until the cast line or the
-- description was seen. Returns the new value of inStats.
local function ReadPiece(left, right, inStats)
    local id, list = SectionStart(left)
    if id then
        if right ~= "" then list = list .. " " .. right end
        AddSection(id, list)
        return false
    end
    if page.sectionCount > 0 then
        -- A heading alone on its line has its list on the next one.
        local section = page.sections[page.sectionCount]
        if section.text == "" then
            section.text = left
            return false
        end
    end
    if page.descCount == 0 then
        local crit = MatchGame("crit", left, nil, true)
        if crit and crit.p and crit.crit then
            page.crit = string.format(L["%s crit · %s dmg"], crit.p .. "%", crit.crit .. "%")
            if right ~= "" then AddStat(right) end
            return inStats
        end
    end
    if inStats then
        if IsCastKind(left) or MatchGame("cooldown", right, nil, true) then
            page.cast, page.cooldown = left, right
            return false
        end
        if not IsSentence(left) then
            AddStat(left)
            AddStat(right)
            return true
        end
    end
    if left ~= "" and right ~= "" then left = left .. " " .. right end
    if left ~= "" then AddDescription(left) end
    return false
end

-- First school the description names. FindDamageSchool stops at phrases like
-- "weapon damage", so the search goes on behind them.
local function DescribedSchool()
    local text = table.concat(page.desc, "\n", 1, page.descCount)
    while text ~= "" do
        local school = FindDamageSchool(text)
        if school then return school end
        local _, last = string.find(text, " damage", 1, true)
        if not last then return nil end
        text = string.sub(text, last + 1)
    end
    return nil
end

local readLeft, readRight = {}, {}
local function FormatBlackwellAbilityTooltip(tip, cdRest, cdMax, abilityKey)
    local lines = GetTooltipNumLines(tip)
    local tipName = tip and tip:GetName()
    if lines < 2 or not tipName then return false end
    -- Copied out first: ClearLines empties the font strings.
    for i = 1, lines do
        readLeft[i] = TooltipText(tipName, "Left", i)
        readRight[i] = TooltipText(tipName, "Right", i)
    end
    local title = Trim(readLeft[1])
    if title == "" or string.find(title, "|c", 1, true) then return false end
    if string.find(readLeft[2], "\194\183", 1, true) or string.find(readLeft[2], "|c", 1, true) then return false end

    StartPage(LocalizedAbilityName(abilityKey, title), Trim(WithoutCodes(readRight[1])))
    local inStats = true
    for i = 2, lines do
        local text = WithoutCodes(readLeft[i])
        local right = Trim(WithoutCodes(readRight[i]))
        local pos, length = 1, string.len(text)
        repeat
            local stop = string.find(text, "\n", pos, true) or length + 1
            local piece = Trim(string.sub(text, pos, stop - 1))
            if piece ~= "" or right ~= "" then
                inStats = ReadPiece(piece, right, inStats)
                right = ""
            end
            pos = stop + 1
        until pos > length
    end

    page.school = DescribedSchool() or ListedSchool(EnglishNameOfKey(abilityKey)) or AbilitySchool(title)
    WritePage(tip, cdRest, cdMax)
    return true
end

-- Our own short texts, for when the game has no tooltip for the ability.
local function RenderFallbackTooltip(tip, nameOrId, rank, cdRest, cdMax, abilityKey)
    local name = ResolveSpellKeyToName(abilityKey, nameOrId)
    local norm = NormalizeName(name)
    local entry = ABILITY_DESCRIPTIONS[norm] or ABILITY_DESCRIPTIONS[NormalizeName(abilityKey)]

    local title = entry and entry.name or name
    title = LocalizedAbilityName(abilityKey, LocalizedAbilityName(norm, title))
    if title == "" then title = L["Ability"] end
    local rankNumber = tonumber(rank) or 0
    local rankText = nil
    if rankNumber > 0 then
        rankText = B:GameFormat("rank", B.LANG, { n = math.floor(rankNumber) })
    end

    StartPage(title, rankText)
    if entry then
        page.cast = entry.cast
        if entry.cost ~= "None" and entry.cost ~= entry.cast then AddStat(entry.cost) end
        AddStat(entry.range)
        if entry.desc and entry.desc ~= "" then AddDescription(entry.desc) end
        page.school = DescribedSchool() or AbilitySchool(entry.name)
    end
    WritePage(tip, cdRest, cdMax)
end

function mod:Create()
    local f = CreateFrame("Frame", "BUI_BuildFrame", UIParent)
    f:SetWidth(TILE_SIZE * 5 + TILE_GAP * 4)
    f:SetHeight(TILE_SIZE)
    self.frame = f

    ScanSpellbook()

    ---------------------------------------------------------------------------
    --  Spell Tiles (Cooldown Manager Style)
    ---------------------------------------------------------------------------
    -- Round style: a rounded frame around a slightly inset icon. Sharp style:
    -- the old flat square with a 1px black border and a 1px icon inset.
    local round = B:IsRound()
    self.round = round
    local inset = (round and 3) or 1
    self.tileInset = inset

    local tiles = {}
    for i = 1, MAX_TILES do
        local tile = CreateFrame("Button", nil, f)
        tile:SetWidth(TILE_SIZE)
        tile:SetHeight(TILE_SIZE)
        tile:EnableMouse(true)
        if round then
            B:RoundPanel(tile, 6)
        else
            B:Backdrop(tile, 0.90)
        end

        -- Icon texture (trimmed 0.08, 0.92, 0.08, 0.92 for clean flat square)
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", tile, "TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -inset, inset)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        tile.icon = icon

        -- Cooldown dark overlay (covers the icon from bottom up)
        local cdOverlay = tile:CreateTexture(nil, "OVERLAY")
        B:Solid(cdOverlay, 0, 0, 0, 0.68)
        cdOverlay:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", inset, inset)
        cdOverlay:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -inset, inset)
        cdOverlay:SetHeight(0)
        cdOverlay:Hide()
        tile.cdOverlay = cdOverlay

        -- Cooldown countdown text (bold, centred, size 11, outline)
        local cdFs = B:Font(tile, 11, "CENTER")
        cdFs:SetPoint("CENTER", tile, "CENTER", 0, 0)
        cdFs:SetTextColor(1, 1, 1)
        cdFs:Hide()
        tile.cdFs = cdFs

        -- Rank badge (bottom-right, gold accent)
        local rankFs = B:Font(tile, 9, "RIGHT")
        rankFs:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -2, 1)
        rankFs:SetTextColor(1.0, 0.82, 0.10)
        rankFs:Hide()
        tile.rankFs = rankFs

        -- DoT / Active Debuff Counter badge (top-right corner, bold)
        local dotFs = B:Font(tile, 9, "RIGHT")
        dotFs:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -2, -1)
        dotFs:SetTextColor(1.0, 0.40, 0.20)
        dotFs:Hide()
        tile.dotFs = dotFs

        tile.isBUIBuildTile = true

        -- Tooltip handling (ability tooltip, kept up to date by the watcher below)
        tile:SetScript("OnEnter", function()
            activeBuildTile = this
            GameTooltip:SetOwner(this, "ANCHOR_TOP")
            local hasActionData = false
            if this.actionSlot and HasAction and HasAction(this.actionSlot) and GameTooltip.SetAction then
                GameTooltip:SetAction(this.actionSlot)
                hasActionData = (GetTooltipNumLines(GameTooltip) >= 2)
            end

            if not hasActionData and this.spellName and spellBookIds and GameTooltip.SetSpell then
                local sId = spellBookIds[this.spellName] or spellBookIds[NormalizeName(this.spellName)]
                if sId then
                    GameTooltip:ClearLines()
                    GameTooltip:SetSpell(sId, BOOKTYPE_SPELL or "spell")
                    hasActionData = (GetTooltipNumLines(GameTooltip) >= 2)
                end
            end

            if hasActionData then
                FormatBlackwellAbilityTooltip(GameTooltip, this.cdRest, this.cdMax, this.spellKey)
            else
                RenderFallbackTooltip(GameTooltip, this.spellName or this.spellKey, this.spellRank, this.cdRest, this.cdMax, this.spellKey)
            end
            GameTooltip:Show()
            writtenSignature = Signature()
        end)

        tile:SetScript("OnLeave", function()
            activeBuildTile = nil
            writtenSignature = nil
            HideRules()
            GameTooltip:Hide()
        end)

        tile:Hide()
        tiles[i] = tile
    end
    f.tiles = tiles

    -- Live Tooltip Watcher: only updates if external game engine rewrites tooltip
    -- Checked 10 times a second, not every frame: Signature() reads every
    -- tooltip line.
    local tipWatcher = CreateFrame("Frame", nil, f)
    local tipAcc = 0
    tipWatcher:SetScript("OnUpdate", function()
        if not GameTooltip:IsVisible() or not activeBuildTile then
            if tooltipRulesUsed > 0 then
                HideRules()
            end
            writtenSignature = nil
            tipAcc = 0
            return
        end
        tipAcc = tipAcc + (arg1 or 0)
        if tipAcc < 0.1 then return end
        tipAcc = 0
        local sig = Signature()
        if sig == writtenSignature or sig == "" then
            return
        end
        local owner = activeBuildTile
        if owner and owner.isBUIBuildTile then
            local ok = FormatBlackwellAbilityTooltip(GameTooltip, owner.cdRest, owner.cdMax, owner.spellKey)
            if ok then
                writtenSignature = Signature()
            end
        end
    end)

    local origTipHide = GameTooltip.Hide
    GameTooltip.Hide = function(self)
        activeBuildTile = nil
        writtenSignature = nil
        HideRules()
        if origTipHide then
            return origTipHide(self)
        end
    end

    if type(GameTooltip.GetScript) == "function" then
        local origTipOnHide = GameTooltip:GetScript("OnHide")
        GameTooltip:SetScript("OnHide", function()
            activeBuildTile = nil
            HideRules()
            if origTipOnHide then
                origTipOnHide()
            end
        end)
    end

    ---------------------------------------------------------------------------
    --  Buff Bars (stacked above the spell tiles with icons & spell colors)
    ---------------------------------------------------------------------------
    -- Round style: pill bars with round caps (B:RoundBar) and an icon in a
    -- small rounded frame. The pill height is fixed when it is built, so the
    -- "Buff bar height" option needs /reload there.
    local buffH = B:ModOpt(self.key, "buffHeight", BUFF_HEIGHT)
    self.buffBuiltHeight = buffH

    local buffContainer = CreateFrame("Frame", nil, f)
    buffContainer:SetWidth(BUFF_WIDTH)
    buffContainer:SetHeight(MAX_BUFFS * (buffH + BUFF_GAP))
    buffContainer:SetPoint("BOTTOM", f, "TOP", 0, 4)
    f.buffContainer = buffContainer

    local buffBars = {}
    for i = 1, BUFF_POOL do
        local r = CreateFrame("Frame", nil, buffContainer)
        r:SetWidth(BUFF_WIDTH)
        r:SetHeight(buffH)
        r:SetPoint("BOTTOM", buffContainer, "BOTTOM", 0, (i - 1) * (buffH + BUFF_GAP))

        -- Icon tile on the left (square, bar height)
        local iconFrame = CreateFrame("Frame", nil, r)
        iconFrame:SetWidth(buffH)
        iconFrame:SetHeight(buffH)
        iconFrame:SetPoint("LEFT", r, "LEFT", 0, 0)
        r.iconFrame = iconFrame

        local icon = iconFrame:CreateTexture(nil, "ARTWORK")
        if round then
            B:RoundPanel(iconFrame, 4)
            icon:SetPoint("TOPLEFT", iconFrame, "TOPLEFT", 2, -2)
            icon:SetPoint("BOTTOMRIGHT", iconFrame, "BOTTOMRIGHT", -2, 2)
        else
            B:Border(iconFrame, 0, 0, 0, 1)
            icon:SetAllPoints(iconFrame)
        end
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.icon = icon

        -- Bar on the right of the icon
        local bar
        if round then
            bar = B:RoundBar(r, buffH)
        else
            bar = B:Bar(r, nil)
        end
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 2, 0)
        bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
        r.bar = bar
        r.isRound = round

        local textInset = (round and math.floor(buffH / 2)) or 4
        r.textInset = textInset

        local timeFs = B:Font(bar, 9, "RIGHT")
        timeFs:SetPoint("RIGHT", bar, "RIGHT", -textInset, 0)
        timeFs:SetWidth(44)
        timeFs:SetHeight(12)
        r.timeFs = timeFs

        local nameFs = B:Font(bar, 9, "LEFT")
        nameFs:SetPoint("LEFT", bar, "LEFT", textInset, 0)
        nameFs:SetPoint("RIGHT", timeFs, "LEFT", -2, 0)
        nameFs:SetHeight(12)
        r.nameFs = nameFs

        r:Hide()
        buffBars[i] = r
    end
    f.buffBars = buffBars

    ---------------------------------------------------------------------------
    --  Stored Level-Up Button
    ---------------------------------------------------------------------------
    local lvlUpBtn = CreateFrame("Button", "BUI_LevelUpButton", f)
    lvlUpBtn:SetWidth(180)
    lvlUpBtn:SetHeight(22)
    lvlUpBtn:SetPoint("BOTTOM", f, "TOP", 0, 4)
    local lvlUpFs
    if round then
        -- Round style: pill-shaped panel with a gold tint instead of a frame;
        -- hover turns the tint cyan. The text sits on the tint's frame so the
        -- tint never covers it.
        B:RoundPanel(lvlUpBtn, 11)
        local pill = B:RoundBar(lvlUpBtn, 22)
        pill:SetAllPoints(lvlUpBtn)
        pill:SetTrackColor(1.0, 0.82, 0.10, 0.22)
        pill:SetFill(0)
        lvlUpBtn.pill = pill
        lvlUpFs = B:Font(pill, 10, "CENTER")
        lvlUpFs:SetPoint("CENTER", pill, "CENTER", 0, 0)
    else
        B:Backdrop(lvlUpBtn, 0.92)
        B:Border(lvlUpBtn, 1.0, 0.82, 0.10, 1)
        lvlUpFs = B:Font(lvlUpBtn, 10, "CENTER")
        lvlUpFs:SetPoint("CENTER", lvlUpBtn, "CENTER", 0, 0)
    end
    lvlUpFs:SetTextColor(1.0, 0.88, 0.30)
    lvlUpBtn.fs = lvlUpFs

    lvlUpBtn:EnableMouse(true)
    if lvlUpBtn.RegisterForClicks then
        lvlUpBtn:RegisterForClicks("LeftButtonUp")
    end
    lvlUpBtn:SetScript("OnClick", function()
        if AZS_OpenStoredLevels then
            AZS_OpenStoredLevels()
        end
    end)
    lvlUpBtn:SetScript("OnEnter", function()
        if this.pill then
            this.pill:SetTrackColor(0.0, 0.90, 1.0, 0.28)
            this.pill:SetFill(0)
        else
            B:Border(this, 0.0, 0.90, 1.0, 1)
        end
        this.fs:SetTextColor(0.0, 0.90, 1.0)
        GameTooltip:SetOwner(this, "ANCHOR_TOP")
        GameTooltip:ClearLines()
        GameTooltip:AddLine(L["Level Up Choices Ready"], 1.0, 0.82, 0.10)
        GameTooltip:AddLine(L["Click or press [Y] to choose your talent cards."], 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    lvlUpBtn:SetScript("OnLeave", function()
        if this.pill then
            this.pill:SetTrackColor(1.0, 0.82, 0.10, 0.22)
            this.pill:SetFill(0)
        else
            B:Border(this, 1.0, 0.82, 0.10, 1)
        end
        this.fs:SetTextColor(1.0, 0.88, 0.30)
        GameTooltip:Hide()
    end)
    lvlUpBtn:Hide()
    f.lvlUpBtn = lvlUpBtn

    -- Perfectly centered horizontally between Player (-240) and Target (+240) at Y = 140
    B:RegisterMover(f, "build", L["Build & Cooldowns"], "BOTTOM", "BOTTOM", 0, 140)
end

-- Reads the module settings into self.opt and applies sizes, fonts and the
-- buff bar layout. Called after Create and after every option change.
function mod:ApplyOptions()
    local f = self.frame
    if not f then return end
    local key = self.key
    local o = self.opt or {}
    self.opt = o

    o.size = math.floor(tonumber(B:ModOpt(key, "tileSize", 32)) or TILE_SIZE)
    o.gap = math.floor(tonumber(B:ModOpt(key, "tileGap", 2)) or TILE_GAP)
    local perRow = math.floor(tonumber(B:ModOpt(key, "tilesPerRow", 8)) or MAX_TILES)
    if perRow < 1 then perRow = 1 end
    if perRow > MAX_TILES then perRow = MAX_TILES end
    o.perRow = perRow
    o.growth = B:ModOpt(key, "rowGrowth", "up")
    o.showRank = B:ModOpt(key, "showRank", true)
    o.showDots = B:ModOpt(key, "showDots", true)
    o.showSwipe = B:ModOpt(key, "showSwipe", true)
    o.showCdText = B:ModOpt(key, "showCdText", true)
    local maxBuffs = math.floor(tonumber(B:ModOpt(key, "maxBuffs", 5)) or MAX_BUFFS)
    if maxBuffs < 1 then maxBuffs = 1 end
    if maxBuffs > BUFF_POOL then maxBuffs = BUFF_POOL end
    o.maxBuffs = maxBuffs
    o.showLevelUp = B:ModOpt(key, "showLevelUp", true)

    -- Spell tiles
    local size = o.size
    local cdSize = math.floor(tonumber(B:ModOpt(key, "cdTextSize", 11)) or 11)
    for i = 1, MAX_TILES do
        local tile = f.tiles[i]
        tile:SetWidth(size)
        tile:SetHeight(size)
        tile.cdFs.buiSize = cdSize
        B:ApplyFont(tile.cdFs)
        if not o.showRank then tile.rankFs:Hide() end
        if not o.showDots then tile.dotFs:Hide() end
        if not o.showSwipe then tile.cdOverlay:Hide() end
        if not o.showCdText then tile.cdFs:Hide() end
    end

    -- Buff bars. The round pill keeps the height it was built with.
    local bw = math.floor(tonumber(B:ModOpt(key, "buffWidth", 220)) or BUFF_WIDTH)
    local bh = math.floor(tonumber(B:ModOpt(key, "buffHeight", 16)) or BUFF_HEIGHT)
    if self.round and self.buffBuiltHeight then bh = self.buffBuiltHeight end
    local showIcons = B:ModOpt(key, "showBuffIcons", true)
    local showTimers = B:ModOpt(key, "showBuffTimers", true)
    f.buffContainer:SetWidth(bw)
    f.buffContainer:SetHeight(maxBuffs * (bh + BUFF_GAP))
    for i = 1, BUFF_POOL do
        local r = f.buffBars[i]
        r:SetWidth(bw)
        r:SetHeight(bh)
        r:ClearAllPoints()
        r:SetPoint("BOTTOM", f.buffContainer, "BOTTOM", 0, (i - 1) * (bh + BUFF_GAP))
        r.iconFrame:SetWidth(bh)
        r.iconFrame:SetHeight(bh)
        r.bar:ClearAllPoints()
        if showIcons then
            r.iconFrame:Show()
            r.bar:SetPoint("TOPLEFT", r.iconFrame, "TOPRIGHT", 2, 0)
        else
            r.iconFrame:Hide()
            r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
        end
        r.bar:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
        r.nameFs:ClearAllPoints()
        r.nameFs:SetPoint("LEFT", r.bar, "LEFT", r.textInset, 0)
        if showTimers then
            r.timeFs:Show()
            r.nameFs:SetPoint("RIGHT", r.timeFs, "LEFT", -2, 0)
        else
            r.timeFs:Hide()
            r.nameFs:SetPoint("RIGHT", r.bar, "RIGHT", -r.textInset, 0)
        end
        if i > maxBuffs then r:Hide() end
    end

    if not o.showLevelUp and f.lvlUpBtn then f.lvlUpBtn:Hide() end
end

function mod:Update(state)
    local f = self.frame
    if not self.opt then self:ApplyOptions() end
    local o = self.opt
    local size = o.size
    local gap = o.gap
    local perRow = o.perRow
    local spells = state.spells or {}
    local nSpells = table.getn(spells)
    if nSpells > MAX_TILES then nSpells = MAX_TILES end

    local spellsAge = state.spellsAge or 0

    -- Tiles in rows of perRow, each row centred. Row 1 sits at the bottom
    -- edge (extra rows above) or at the top edge (extra rows below).
    local nRows = math.ceil(nSpells / perRow)
    if nRows < 1 then nRows = 1 end
    local firstRow = nSpells
    if firstRow > perRow then firstRow = perRow end
    local totalW = firstRow * size + (firstRow > 1 and (firstRow - 1) * gap or 0)
    if totalW < 100 then totalW = 100 end
    f:SetWidth(totalW)
    f:SetHeight(nRows * size + (nRows - 1) * gap)
    local growDown = (o.growth == "down")
    local inner = size - 2 * (self.tileInset or 1)

    for i = 1, MAX_TILES do
        local tile = f.tiles[i]
        local sp = (i <= nSpells) and spells[i]
        if sp and type(sp) == "table" then
            local rawName = sp.spell or ""
            local rawKey = tostring(sp.key or "")
            local resolvedName = ResolveSpellKeyToName(rawKey, rawName)
            tile.spellName = resolvedName
            tile.spellKey = rawKey
            tile.spellRank = sp.rank
            tile.actionSlot = FindSpellActionSlot(i, rawKey, resolvedName, nSpells)

            local rowIdx = math.floor((i - 1) / perRow)
            local col = i - 1 - rowIdx * perRow
            local inRow = nSpells - rowIdx * perRow
            if inRow > perRow then inRow = perRow end
            local rowW = inRow * size + (inRow - 1) * gap
            local offsetX = -rowW / 2 + size / 2 + col * (size + gap)
            tile:ClearAllPoints()
            if growDown then
                tile:SetPoint("TOP", f, "TOP", offsetX, -rowIdx * (size + gap))
            else
                tile:SetPoint("BOTTOM", f, "BOTTOM", offsetX, rowIdx * (size + gap))
            end
            tile:Show()

            -- Rank badge in bottom-right corner
            if o.showRank and sp.rank and tonumber(sp.rank) and tonumber(sp.rank) > 0 then
                tile.rankFs:SetText(tostring(sp.rank))
                tile.rankFs:Show()
            else
                tile.rankFs:Hide()
            end

            -- Resolve Icon Texture (Priority: Action Bar Slot Texture -> Dictionary -> Fallback)
            local iconTex = nil
            if tile.actionSlot and HasAction and HasAction(tile.actionSlot) and GetActionTexture then
                iconTex = GetActionTexture(tile.actionSlot)
            end
            if not iconTex or iconTex == "" then
                iconTex = GetAbilityIcon(resolvedName) or GetAbilityIcon(rawKey)
            end
            if not iconTex or iconTex == "" then
                iconTex = "Interface\\Icons\\INV_Misc_QuestionMark"
            end

            tile.icon:SetTexture(iconTex)
            tile.icon:Show()

            -- DoT / Active Debuff Counter badge in top-right corner
            local normName = NormalizeName(resolvedName)
            local dotCount = GetActiveDotCount(normName)
            if o.showDots and dotCount > 0 then
                tile.dotFs:SetText(tostring(dotCount))
                local dotCol = GetSpellColor(resolvedName)
                tile.dotFs:SetTextColor(dotCol.r, dotCol.g, dotCol.b)
                tile.dotFs:Show()
            else
                tile.dotFs:Hide()
            end

            -- Cooldown calculations
            local cd = tonumber(sp.cd) or 0
            local cdmax = tonumber(sp.cdmax) or 0
            local rest = cd - spellsAge
            if rest < 0 then rest = 0 end
            tile.cdRest = rest

            if rest > 0 then
                -- Dark swipe height (over the icon area only)
                if o.showSwipe then
                    if cdmax > 0 then
                        local pct = rest / cdmax
                        if pct > 1 then pct = 1 end
                        local h = math.floor(pct * inner + 0.5)
                        tile.cdOverlay:SetHeight(h)
                    else
                        tile.cdOverlay:SetHeight(inner)
                    end
                    tile.cdOverlay:Show()
                else
                    tile.cdOverlay:Hide()
                end

                -- Countdown format
                if not o.showCdText then
                    tile.cdFs:SetText("")
                    tile.cdFs:Hide()
                elseif rest >= 60 then
                    local m = math.floor(rest / 60)
                    local s = math.floor(math.mod(rest, 60))
                    tile.cdFs:SetText(string.format("%d:%02d", m, s))
                elseif rest >= 3 then
                    tile.cdFs:SetText(string.format("%d", math.ceil(rest)))
                else
                    tile.cdFs:SetText(string.format("%.1f", rest))
                end
                if o.showCdText then tile.cdFs:Show() end
            else
                tile.cdOverlay:Hide()
                tile.cdFs:Hide()
            end
        else
            tile:Hide()
        end
    end

    ---------------------------------------------------------------------------
    --  Buff Bars Update (Square Icons, Resolved Spell Names & Matching Colors)
    ---------------------------------------------------------------------------
    local showBuffs = (B.db and B.db.showBuffBars ~= false)
    local buffs = state.buffs or {}
    local nBuffs = table.getn(buffs)
    local buffsAge = state.buffsAge or 0

    local maxRows = o.maxBuffs or MAX_BUFFS
    if nBuffs < maxRows then maxRows = nBuffs end

    if not showBuffs then
        if f.buffContainer then f.buffContainer:Hide() end
        for i = 1, BUFF_POOL do
            local r = f.buffBars[i]
            if r then r:Hide() end
        end
    else
        if f.buffContainer then f.buffContainer:Show() end
        for i = 1, BUFF_POOL do
            local r = f.buffBars[i]
            local b = (i <= maxRows) and buffs[i]
            if b and type(b) == "table" then
                local rawSpell = b.spell or "Buff"
                local left = (tonumber(b.left) or 0) - buffsAge
                if left < 0 then left = 0 end

                local spName, iconTex, color = ResolveBuffInfo(rawSpell, left)

                if not buffMax[spName] or buffMax[spName] < left then
                    buffMax[spName] = left
                end
                local bMax = buffMax[spName]
                if bMax <= 0 then bMax = 1 end

                local pct = left / bMax
                if pct > 1 then pct = 1 end

                -- Set the matching color of the spell on the whole bar and dark tint on background
                if r.isRound then
                    r.bar:SetFillColor(color.r, color.g, color.b, 1)
                    r.bar:SetTrackColor(color.r * 0.25, color.g * 0.25, color.b * 0.25, 0.85)
                else
                    r.bar:SetValue(pct)
                    B:SetBarColor(r.bar, color.r, color.g, color.b)
                    local bg = r.bar.buiBg
                    if bg then
                        bg:SetVertexColor(color.r * 0.25, color.g * 0.25, color.b * 0.25)
                        bg:SetAlpha(0.85)
                    end
                end

                -- Set icon texture
                r.icon:SetTexture(iconTex)

                -- Set clean spell name and duration text
                r.nameFs:SetText(LocalizedAbilityName(NormalizeName(spName), spName))
                if left >= 60 then
                    local m = math.floor(left / 60)
                    local s = math.floor(math.mod(left, 60))
                    r.timeFs:SetText(string.format("%d:%02d", m, s))
                else
                    r.timeFs:SetText(string.format("%.1fs", left))
                end

                r:Show()
                -- Round pill: SetFill also redoes the cap layout, so it runs
                -- once the row is shown and sized.
                if r.isRound then r.bar:SetFill(pct) end
            else
                r:Hide()
            end
        end
    end

    -- Update Stored Level-Ups Button
    if f.lvlUpBtn then
        local stored = (AZS_GetStoredLevels and tonumber(AZS_GetStoredLevels())) or 0
        if stored > 0 and o.showLevelUp then
            f.lvlUpBtn.fs:SetText(string.format(L["LEVEL UP READY (%d) [Y]"], math.floor(stored)))
            if showBuffs and maxRows > 0 and f.buffBars[1] and f.buffBars[1]:IsShown() then
                f.lvlUpBtn:ClearAllPoints()
                f.lvlUpBtn:SetPoint("BOTTOM", f.buffContainer, "TOP", 0, 4)
            else
                f.lvlUpBtn:ClearAllPoints()
                f.lvlUpBtn:SetPoint("BOTTOM", f, "TOP", 0, 4)
            end
            f.lvlUpBtn:Show()
        else
            f.lvlUpBtn:Hide()
        end
    end
end

-- Buff peaks and DoT tick history belong to one run; a new run starts empty.
function mod:OnRunStart()
    ResetEffectCounter()
    for k in pairs(buffMax) do buffMax[k] = nil end
end

B:RegisterModule("build", mod)
