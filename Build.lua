-------------------------------------------------------------------------------
--  BlackwellUI for Azeroth Survivors  -  Build.lua
--  Copyright (c) 2026 Blackwell Code. All rights reserved. See LICENSE.
--  Cyberpunk Cooldown Manager / Active Build Spells & Aura Buff Tracker.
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
--  Magic Schools & Spell Colors (Cyberpunk / Authentic Azeroth Survivors)
-------------------------------------------------------------------------------
local SCHOOL_COLORS = {
    Holy     = { 1.00, 0.78, 0.15 },
    Fire     = { 1.00, 0.50, 0.10 },
    Frost    = { 0.30, 0.72, 1.00 },
    Nature   = { 0.30, 0.88, 0.25 },
    Shadow   = { 0.66, 0.38, 1.00 },
    Arcane   = { 1.00, 0.40, 0.85 },
    Physical = { 0.95, 0.27, 0.24 },
}

local SCHOOL_OF = {
    ["Consecration"] = "Holy", ["Exorcism"] = "Holy", ["Hammer of Wrath"] = "Holy", ["Holy Shock"] = "Holy",
    ["Holy Wrath"] = "Holy", ["Judgement"] = "Holy", ["Hammer of Justice"] = "Holy", ["Holy Light"] = "Holy",
    ["Divine Shield"] = "Holy", ["Holy Shield"] = "Holy", ["Redemption"] = "Holy", ["Smite"] = "Holy",
    ["Holy Nova"] = "Holy", ["Power Word: Shield"] = "Holy", ["Renew"] = "Holy", ["Holy Fire"] = "Holy",
    ["Shadow Word: Pain"] = "Shadow", ["Mind Blast"] = "Shadow", ["Mind Flay"] = "Shadow", ["Psychic Scream"] = "Shadow",
    ["Shadow Bolt"] = "Shadow", ["Corruption"] = "Shadow", ["Curse of Agony"] = "Shadow", ["Death Coil"] = "Shadow",
    ["Drain Life"] = "Shadow", ["Fear"] = "Shadow", ["Shadowmeld"] = "Shadow", ["Shadowburn"] = "Shadow",
    ["Flame Shock"] = "Fire", ["Magma Totem"] = "Fire", ["Searing Totem"] = "Fire", ["Fire Nova Totem"] = "Fire",
    ["Fireball"] = "Fire", ["Flamestrike"] = "Fire", ["Fire Blast"] = "Fire", ["Blast Wave"] = "Fire",
    ["Pyroblast"] = "Fire", ["Immolate"] = "Fire", ["Rain of Fire"] = "Fire", ["Hellfire"] = "Fire",
    ["Soul Fire"] = "Fire", ["Explosive Trap"] = "Fire", ["Immolation Trap"] = "Fire", ["Conflagrate"] = "Fire",
    ["Frost Shock"] = "Frost", ["Frostbolt"] = "Frost", ["Frost Nova"] = "Frost", ["Blizzard"] = "Frost",
    ["Cone of Cold"] = "Frost", ["Ice Barrier"] = "Frost", ["Frost Trap"] = "Frost", ["Freezing Trap"] = "Frost",
    ["Arcane Missiles"] = "Arcane", ["Arcane Explosion"] = "Arcane", ["Polymorph"] = "Arcane", ["Arcane Shot"] = "Arcane",
    ["Moonfire"] = "Arcane", ["Starfire"] = "Arcane", ["Hunter's Mark"] = "Arcane", ["Volley"] = "Arcane",
    ["Lightning Bolt"] = "Nature", ["Chain Lightning"] = "Nature", ["Earth Shock"] = "Nature", ["Lightning Shield"] = "Nature",
    ["Healing Wave"] = "Nature", ["Wrath"] = "Nature", ["Hurricane"] = "Nature", ["Entangling Roots"] = "Nature",
    ["Rejuvenation"] = "Nature", ["Regrowth"] = "Nature", ["Thorns"] = "Nature", ["Faerie Fire"] = "Nature",
    ["Serpent Sting"] = "Nature", ["Thunder Clap"] = "Nature",
    ["Cleave"] = "Physical", ["Whirlwind"] = "Physical", ["Mortal Strike"] = "Physical", ["Execute"] = "Physical",
    ["Rend"] = "Physical", ["Charge"] = "Physical", ["Intercept"] = "Physical", ["Heroic Leap"] = "Physical",
    ["Bladestorm"] = "Physical", ["Overpower"] = "Physical", ["Slam"] = "Physical", ["Sinister Strike"] = "Physical",
    ["Eviscerate"] = "Physical", ["Backstab"] = "Physical", ["Ambush"] = "Physical", ["Aimed Shot"] = "Physical",
    ["Multi-Shot"] = "Physical", ["Auto Shot"] = "Physical", ["Auto Attack"] = "Physical", ["Shoot"] = "Physical",
}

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

local KEY_NAMES = {
    ["sw_pain"] = "Shadow Word: Pain",
    ["pw_shield"] = "Power Word: Shield",
    ["demo_shout"] = "Demoralizing Shout",
    ["hunters_mark"] = "Hunter's Mark",
}

local function ResolveSpellKeyToName(key, spell)
    if spell and spell ~= "" and not tonumber(spell) then
        return spell
    end
    local kStr = tostring(key or "")
    if SPELL_ID_TO_NAME[kStr] then
        return SPELL_ID_TO_NAME[kStr]
    end
    if KEY_NAMES[kStr] then
        return KEY_NAMES[kStr]
    end
    if string.find(kStr, "_") then
        local name = string.gsub(kStr, "_", " ")
        local first = true
        return (string.gsub(name, "(%a)([%w']*)", function(initial, rest)
            local word = initial .. rest
            if not first and (word == "of" or word == "the" or word == "and") then
                return string.lower(word)
            end
            first = false
            return string.upper(initial) .. rest
        end))
    end
    if spell and spell ~= "" then
        return spell
    end
    return kStr
end


-------------------------------------------------------------------------------
--  Azeroth Survivors Master Ability Icons Dictionary
-------------------------------------------------------------------------------
local ABILITY_ICONS = {
    -- Warrior
    ["cleave"] = "Interface\\Icons\\Ability_Warrior_Cleave",
    ["whirlwind"] = "Interface\\Icons\\Ability_Whirlwind",
    ["thunder_clap"] = "Interface\\Icons\\Spell_Nature_ThunderClap",
    ["mortal_strike"] = "Interface\\Icons\\Ability_Warrior_SavageBlow",
    ["execute"] = "Interface\\Icons\\INV_Sword_48",
    ["demo_shout"] = "Interface\\Icons\\Ability_Warrior_WarCry",
    ["demoralizing_shout"] = "Interface\\Icons\\Ability_Warrior_WarCry",
    ["battle_shout"] = "Interface\\Icons\\Ability_Warrior_BattleShout",
    ["bloodthirst"] = "Interface\\Icons\\Spell_Nature_BloodLust",
    ["rend"] = "Interface\\Icons\\Ability_Gouge",
    ["shield_slam"] = "Interface\\Icons\\INV_Shield_05",
    ["bloodrage"] = "Interface\\Icons\\Ability_Racial_BloodRage",
    ["charge"] = "Interface\\Icons\\Ability_Warrior_Charge",
    ["heroic_leap"] = "Interface\\Icons\\Ability_Warrior_Charge",
    ["bladestorm"] = "Interface\\Icons\\Ability_Whirlwind",
    ["deep_wounds"] = "Interface\\Icons\\Ability_BackStab",
    ["rampage"] = "Interface\\Icons\\Ability_Warrior_Rampage",
    ["flurry"] = "Interface\\Icons\\Ability_GhoulFrenzy",
    ["sweeping_strikes"] = "Interface\\Icons\\Ability_Rogue_SliceDice",
    ["enrage"] = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy",
    ["death_wish"] = "Interface\\Icons\\Spell_Shadow_DeathPact",
    ["last_stand"] = "Interface\\Icons\\Spell_Holy_AshesToAshes",
    ["shield_wall"] = "Interface\\Icons\\Ability_Warrior_ShieldWall",
    ["retaliation"] = "Interface\\Icons\\Ability_Warrior_Challange",
    ["recklessness"] = "Interface\\Icons\\Ability_CriticalStrike",
    ["overpower"] = "Interface\\Icons\\Ability_MeleeDamage",
    ["slam"] = "Interface\\Icons\\Ability_Warrior_DecisiveStrike",
    ["hamstring"] = "Interface\\Icons\\Ability_ShockWave",
    ["mocking_blow"] = "Interface\\Icons\\Ability_Warrior_PunishingBlow",
    ["taunt"] = "Interface\\Icons\\Spell_Nature_Reincarnation",
    ["disarm"] = "Interface\\Icons\\Ability_Warrior_Disarm",
    ["pummel"] = "Interface\\Icons\\INV_Gauntlets_04",
    ["shield_bash"] = "Interface\\Icons\\Ability_Warrior_ShieldBash",
    ["intercept"] = "Interface\\Icons\\Ability_Rogue_Sprint",
    ["berserker_rage"] = "Interface\\Icons\\Spell_Nature_AncestralGuardian",
    ["blood_frenzy"] = "Interface\\Icons\\Ability_Warrior_BloodFrenzy",
    ["second_wind"] = "Interface\\Icons\\Ability_Hunter_Harass",
    ["victory_rush"] = "Interface\\Icons\\Ability_Warrior_Devastate",
    ["devastate"] = "Interface\\Icons\\INV_Sword_11",
    ["shockwave"] = "Interface\\Icons\\Ability_Warrior_Shockwave",
    ["heroic_strike"] = "Interface\\Icons\\Ability_Rogue_Ambush",
    ["sunder_armor"] = "Interface\\Icons\\Ability_Warrior_Sunder",
    ["concussion_blow"] = "Interface\\Icons\\Ability_ThunderBolt",

    -- Paladin
    ["consecration"] = "Interface\\Icons\\Spell_Holy_InnerFire",
    ["exorcism"] = "Interface\\Icons\\Spell_Holy_Excorcism_02",
    ["hammer_of_wrath"] = "Interface\\Icons\\Ability_ThunderClap",
    ["holy_shock"] = "Interface\\Icons\\Spell_Holy_SearingLight",
    ["holy_wrath"] = "Interface\\Icons\\Spell_Holy_Excorcism",
    ["judgement"] = "Interface\\Icons\\Spell_Holy_RighteousFury",
    ["hammer_of_justice"] = "Interface\\Icons\\Spell_Holy_SealOfMight",
    ["holy_light"] = "Interface\\Icons\\Spell_Holy_HolyBolt",
    ["divine_shield"] = "Interface\\Icons\\Spell_Holy_DivineIntervention",
    ["holy_shield"] = "Interface\\Icons\\Spell_Holy_BlessingOfProtection",
    ["redemption"] = "Interface\\Icons\\Spell_Holy_Resurrection",
    ["blessing_of_freedom"] = "Interface\\Icons\\Spell_Holy_SealOfValor",

    -- Hunter
    ["auto_shot"] = "Interface\\Icons\\INV_Weapon_Bow_07",
    ["arcane_shot"] = "Interface\\Icons\\Ability_ImpalingBolt",
    ["multi_shot"] = "Interface\\Icons\\Ability_UpgradeMoonGlaive",
    ["serpent_sting"] = "Interface\\Icons\\Ability_Hunter_Quickshot",
    ["volley"] = "Interface\\Icons\\Ability_Marksmanship",
    ["explosive_trap"] = "Interface\\Icons\\Spell_Fire_SelfDestruct",
    ["concussive_shot"] = "Interface\\Icons\\Spell_Frost_Stun",
    ["aimed_shot"] = "Interface\\Icons\\INV_Spear_07",
    ["immolation_trap"] = "Interface\\Icons\\Spell_Fire_FlameShock",
    ["frost_trap"] = "Interface\\Icons\\Spell_Frost_FreezingBreath",
    ["hunters_mark"] = "Interface\\Icons\\Ability_Hunter_SniperShot",
    ["aspect_of_the_cheetah"] = "Interface\\Icons\\Ability_Mount_JungleTiger",

    -- Rogue
    ["sinister_strike"] = "Interface\\Icons\\Spell_Shadow_RitualOfSacrifice",
    ["eviscerate"] = "Interface\\Icons\\Ability_Rogue_Eviscerate",
    ["blade_flurry"] = "Interface\\Icons\\Ability_Warrior_PunishingBlow",
    ["rupture"] = "Interface\\Icons\\Ability_Rogue_Rupture",
    ["kidney_shot"] = "Interface\\Icons\\Ability_Rogue_KidneyShot",
    ["gouge"] = "Interface\\Icons\\Ability_Gouge",
    ["ghostly_strike"] = "Interface\\Icons\\Spell_Shadow_Curse",
    ["adrenaline_rush"] = "Interface\\Icons\\Spell_Shadow_ShadowWordDominate",
    ["backstab"] = "Interface\\Icons\\Ability_BackStab",
    ["slice_and_dice"] = "Interface\\Icons\\Ability_Rogue_SliceDice",
    ["seal_fate"] = "Interface\\Icons\\Spell_Shadow_ChillTouch",
    ["sprint"] = "Interface\\Icons\\Ability_Rogue_Sprint",

    -- Priest
    ["smite"] = "Interface\\Icons\\Spell_Holy_HolySmite",
    ["sw_pain"] = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    ["shadow_word_pain"] = "Interface\\Icons\\Spell_Shadow_ShadowWordPain",
    ["mind_blast"] = "Interface\\Icons\\Spell_Shadow_UnholyFrenzy",
    ["holy_nova"] = "Interface\\Icons\\Spell_Holy_HolyNova",
    ["pw_shield"] = "Interface\\Icons\\Spell_Holy_PowerWordShield",
    ["power_word_shield"] = "Interface\\Icons\\Spell_Holy_PowerWordShield",
    ["renew"] = "Interface\\Icons\\Spell_Holy_Renew",
    ["holy_fire"] = "Interface\\Icons\\Spell_Holy_SearingLight",
    ["mind_flay"] = "Interface\\Icons\\Spell_Shadow_SiphonMana",
    ["psychic_scream"] = "Interface\\Icons\\Spell_Shadow_PsychicScream",
    ["devouring_plague"] = "Interface\\Icons\\Spell_Shadow_BlackPlague",
    ["lightwell"] = "Interface\\Icons\\Spell_Holy_SummonLightwell",
    ["penance"] = "Interface\\Icons\\Spell_Holy_HolySmite",
    ["fade"] = "Interface\\Icons\\Spell_Magic_LesserInvisibilty",

    -- Shaman
    ["lightning_bolt"] = "Interface\\Icons\\Spell_Nature_Lightning",
    ["chain_lightning"] = "Interface\\Icons\\Spell_Nature_ChainLightning",
    ["earth_shock"] = "Interface\\Icons\\Spell_Nature_EarthShock",
    ["flame_shock"] = "Interface\\Icons\\Spell_Fire_FlameShock",
    ["frost_shock"] = "Interface\\Icons\\Spell_Frost_FrostShock",
    ["lightning_shield"] = "Interface\\Icons\\Spell_Nature_LightningShield",
    ["magma_totem"] = "Interface\\Icons\\Spell_Fire_SelfDestruct",
    ["searing_totem"] = "Interface\\Icons\\Spell_Fire_SearingTotem",
    ["fire_nova"] = "Interface\\Icons\\Spell_Fire_SealOfFire",
    ["healing_wave"] = "Interface\\Icons\\Spell_Nature_MagicImmunity",
    ["call_of_flame"] = "Interface\\Icons\\Spell_Fire_Immolation",
    ["ghost_wolf"] = "Interface\\Icons\\Spell_Nature_SpiritWolf",

    -- Mage
    ["fireball"] = "Interface\\Icons\\Spell_Fire_FlameBolt",
    ["frostbolt"] = "Interface\\Icons\\Spell_Frost_FrostBolt02",
    ["arcane_missiles"] = "Interface\\Icons\\Spell_Nature_StarFall",
    ["frost_nova"] = "Interface\\Icons\\Spell_Frost_FrostNova",
    ["arcane_explosion"] = "Interface\\Icons\\Spell_Nature_WispSplode",
    ["blizzard"] = "Interface\\Icons\\Spell_Frost_IceStorm",
    ["flamestrike"] = "Interface\\Icons\\Spell_Fire_SelfDestruct",
    ["fire_blast"] = "Interface\\Icons\\Spell_Fire_Fireball",
    ["cone_of_cold"] = "Interface\\Icons\\Spell_Frost_Glacier",
    ["blast_wave"] = "Interface\\Icons\\Spell_Holy_Excorcism_02",
    ["pyroblast"] = "Interface\\Icons\\Spell_Fire_Fireball02",
    ["ice_barrier"] = "Interface\\Icons\\Spell_Ice_Lament",
    ["polymorph"] = "Interface\\Icons\\Spell_Nature_Polymorph",
    ["arcane_power"] = "Interface\\Icons\\Spell_Nature_Lightning",
    ["blink"] = "Interface\\Icons\\Spell_Arcane_Blink",

    -- Warlock
    ["shadow_bolt"] = "Interface\\Icons\\Spell_Shadow_ShadowBolt",
    ["corruption"] = "Interface\\Icons\\Spell_Shadow_AbominationExplosion",
    ["immolate"] = "Interface\\Icons\\Spell_Fire_Immolation",
    ["curse_of_agony"] = "Interface\\Icons\\Spell_Shadow_CurseOfSargeras",
    ["rain_of_fire"] = "Interface\\Icons\\Spell_Shadow_RainOfFire",
    ["hellfire"] = "Interface\\Icons\\Spell_Fire_Incinerate",
    ["death_coil"] = "Interface\\Icons\\Spell_Shadow_DeathCoil",
    ["searing_pain"] = "Interface\\Icons\\Spell_Fire_SoulBurn",
    ["drain_life"] = "Interface\\Icons\\Spell_Shadow_LifeDrain02",
    ["fear"] = "Interface\\Icons\\Spell_Shadow_Possession",
    ["soul_fire"] = "Interface\\Icons\\Spell_Fire_Fireball02",

    -- Druid
    ["wrath"] = "Interface\\Icons\\Spell_Nature_AbolishMagic",
    ["moonfire"] = "Interface\\Icons\\Spell_Nature_StarFall",
    ["starfire"] = "Interface\\Icons\\Spell_Arcane_StarFire",
    ["hurricane"] = "Interface\\Icons\\Spell_Nature_Lightning",
    ["insect_swarm"] = "Interface\\Icons\\Spell_Nature_InsectSwarm",
    ["entangling_roots"] = "Interface\\Icons\\Spell_Nature_StrangleVines",
    ["rejuvenation"] = "Interface\\Icons\\Spell_Nature_Rejuvenation",
    ["regrowth"] = "Interface\\Icons\\Spell_Nature_ResistNature",
    ["thorns"] = "Interface\\Icons\\Spell_Nature_Thorns",
    ["swipe"] = "Interface\\Icons\\INV_Misc_MonsterClaw_03",
    ["faerie_fire"] = "Interface\\Icons\\Spell_Nature_FaerieFire",

    -- Racials
    ["blood_fury"] = "Interface\\Icons\\Racial_Orc_BerserkerStrength",
    ["berserking"] = "Interface\\Icons\\Racial_Troll_Berserk",
    ["war_stomp"] = "Interface\\Icons\\Ability_WarStomp",
    ["will_of_the_forsaken"] = "Interface\\Icons\\Spell_Shadow_RaiseDead",
    ["stoneform"] = "Interface\\Icons\\Spell_Shadow_UnholyStrength",
    ["escape_artist"] = "Interface\\Icons\\Ability_Rogue_Trip",
    ["shadowmeld"] = "Interface\\Icons\\Ability_Ambush",
    ["perception"] = "Interface\\Icons\\Spell_Nature_Sleep",
}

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

local function GetAbilityIcon(nameOrId)
    if not nameOrId or nameOrId == "" then
        return "Interface\\Icons\\INV_Misc_QuestionMark"
    end

    if B and type(B.GetAbilityIcon) == "function" then
        local icon = B:GetAbilityIcon(nameOrId)
        if icon and icon ~= "Interface\\Icons\\INV_Misc_QuestionMark" then
            return icon
        end
    end

    local norm = NormalizeName(nameOrId)

    -- Resolve spell ID or key alias to canonical name if needed
    local idResolved = SPELL_ID_TO_NAME[nameOrId] or SPELL_ID_TO_NAME[norm] or KEY_NAMES[nameOrId]
    if idResolved then
        local idNorm = NormalizeName(idResolved)
        if ABILITY_ICONS[idNorm] then return ABILITY_ICONS[idNorm] end
        if ABILITY_ICONS[idResolved] then return ABILITY_ICONS[idResolved] end
        if B and type(B.GetAbilityIcon) == "function" then
            local icon = B:GetAbilityIcon(idResolved)
            if icon and icon ~= "Interface\\Icons\\INV_Misc_QuestionMark" then
                return icon
            end
        end
    end

    -- Dynamic weapon icon for Melee / Weapon swings
    if norm == "melee" or norm == "attack" or norm == "auto_attack" or norm == "autoattack" or norm == "swing" or norm == "physical" or norm == "hero_melee" or norm == "cuerpo_a_cuerpo" or norm == "nahkampf" then
        if type(GetInventoryItemTexture) == "function" then
            local wTex = GetInventoryItemTexture("player", 16)
            if wTex and wTex ~= "" then
                return wTex
            end
        end
        return "Interface\\Icons\\INV_Sword_04"
    end

    -- Dynamic weapon icon for Ranged / Auto Shot
    if norm == "shoot" or norm == "auto_shot" or norm == "autoshot" or norm == "ranged" or norm == "bow" or norm == "disparo_automatico" or norm == "automatischer_schuss" then
        if type(GetInventoryItemTexture) == "function" then
            local rTex = GetInventoryItemTexture("player", 18)
            if rTex and rTex ~= "" then
                return rTex
            end
        end
        return "Interface\\Icons\\INV_Weapon_Bow_07"
    end

    -- Dynamic weapon icon for Wand
    if norm == "wand" or norm == "shoot_wand" then
        if type(GetInventoryItemTexture) == "function" then
            local wandTex = GetInventoryItemTexture("player", 18)
            if wandTex and wandTex ~= "" then
                return wandTex
            end
        end
        return "Interface\\Icons\\INV_Wand_01"
    end

    -- 1. Direct dictionary match
    if ABILITY_ICONS[nameOrId] then
        return ABILITY_ICONS[nameOrId]
    end
    if ABILITY_ICONS[norm] then
        return ABILITY_ICONS[norm]
    end

    -- 2. Scanned spellbook icons
    if spellIcons and spellIcons[nameOrId] then
        return spellIcons[nameOrId]
    end
    if spellIcons and spellIcons[norm] then
        return spellIcons[norm]
    end

    -- 3. Stripped trailing punctuation/rank
    local stripped = string.gsub(norm, "_+$", "")
    if ABILITY_ICONS[stripped] then
        return ABILITY_ICONS[stripped]
    end

    -- 4. Prefix search in dictionary (safe string.sub without pattern metacharacter hazards)
    if string.len(stripped) >= 4 then
        local lenS = string.len(stripped)
        for k, v in pairs(ABILITY_ICONS) do
            if string.len(k) >= lenS and string.sub(k, 1, lenS) == stripped then
                return v
            end
        end
    end

    -- 5. Spell Buff DB match
    if SPELL_BUFF_DB and SPELL_BUFF_DB[nameOrId] then
        return SPELL_BUFF_DB[nameOrId].icon
    end
    if SPELL_BUFF_DB and SPELL_BUFF_DB[norm] then
        return SPELL_BUFF_DB[norm].icon
    end

    return "Interface\\Icons\\INV_Misc_QuestionMark"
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

    -- 3. Spell ID to canonical name lookup (SPELL_ID_TO_NAME / KEY_NAMES)
    local idResolved = SPELL_ID_TO_NAME[key] or SPELL_ID_TO_NAME[norm] or KEY_NAMES[key] or KEY_NAMES[norm]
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
--  Realtime DoT, Debuff & Totem Tracking Engine
-------------------------------------------------------------------------------
local dotTicks = {}    -- [normSpell] = { timestamp1, timestamp2, ... }
local shoutCasts = {}  -- [normSpell] = { at = time, last = time, count = N }
local fearHits = {}    -- [normSpell] = { timestamp1, timestamp2, ... }

local FEAR_NAMES = {
    ["psychic_scream"] = 3.5,
    ["intimidating_shout"] = 3.5,
    ["howl_of_terror"] = 3.5,
    ["fear"] = 3.5,
}
local DOT_WINDOW = 2.5

-- Drops timestamps older than maxAge in place and returns the new length.
-- Index assignment plus clearing the tail, never table.insert: Lua 5.0 would
-- pin the length with setn and later index writes would not be counted.
local function PruneStamps(list, now, maxAge)
    local n = table.getn(list)
    local w = 0
    for i = 1, n do
        local t = list[i]
        if (now - t) <= maxAge then
            w = w + 1
            list[w] = t
        end
    end
    for i = w + 1, n do list[i] = nil end
    return w
end

-- Records a hit and keeps the list bounded, also for spells that never get a
-- tile (GetActiveDotCount only prunes lists it is asked about).
local function PushStamp(store, norm, now, maxAge)
    local list = store[norm]
    if not list then
        list = {}
        store[norm] = list
    end
    local n = PruneStamps(list, now, maxAge)
    list[n + 1] = now
end

local dotWatcher = CreateFrame("Frame")
dotWatcher:RegisterEvent("CHAT_MSG_SPELL_PERIODIC_CREATURE_DAMAGE")
dotWatcher:RegisterEvent("CHAT_MSG_SPELL_PERIODIC_HOSTILEPLAYER_DAMAGE")
dotWatcher:RegisterEvent("CHAT_MSG_SPELL_SELF_DAMAGE")
dotWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
dotWatcher:SetScript("OnEvent", function()
    local msg = arg1 or ""
    local ev = event
    if ev == "PLAYER_REGEN_ENABLED" then
        dotTicks = {}
        shoutCasts = {}
        fearHits = {}
        return
    end

    if ev == "CHAT_MSG_SPELL_SELF_DAMAGE" then
        local _, _, spell, target = string.find(msg, "^Your (.-) hits (.-) for %d+")
        if not spell then
            _, _, spell, target = string.find(msg, "^Your (.-) crits (.-) for %d+")
        end
        if spell then
            local norm = NormalizeName(spell)
            local now = GetTime()
            if norm == "demoralizing_shout" or norm == "demo_shout" then
                local cast = shoutCasts[norm]
                if not cast or (now - cast.last > 0.6) then
                    cast = { at = now, last = now, count = 0 }
                    shoutCasts[norm] = cast
                end
                cast.last = now
                cast.count = cast.count + 1
            elseif FEAR_NAMES[norm] then
                PushStamp(fearHits, norm, now, FEAR_NAMES[norm])
            end
        end
        return
    end

    local _, _, spell = string.find(msg, " suffers %d+ .- from your (.-)%.")
    if not spell then
        _, _, spell = string.find(msg, " suffers %d+ .- damage from your (.-)%.")
    end
    if spell then
        PushStamp(dotTicks, NormalizeName(spell), GetTime(), DOT_WINDOW)
    end
end)

local function GetActiveDotCount(normSpell)
    if not normSpell or normSpell == "" then return 0 end
    local now = GetTime()

    if normSpell == "demoralizing_shout" or normSpell == "demo_shout" then
        local cast = shoutCasts["demoralizing_shout"] or shoutCasts["demo_shout"]
        if cast and (now - cast.at <= 6.0) then
            return cast.count
        end
        return 0
    end

    if FEAR_NAMES[normSpell] then
        local fList = fearHits[normSpell]
        if fList then
            return PruneStamps(fList, now, FEAR_NAMES[normSpell])
        end
        return 0
    end

    local tList = dotTicks[normSpell]
    if tList then
        local n = PruneStamps(tList, now, DOT_WINDOW)
        local countInWindow = 0
        local lastTick = 0
        for i = 1, n do
            local t = tList[i]
            if t > lastTick then lastTick = t end
            if (now - t) <= 2.0 then
                countInWindow = countInWindow + 1
            end
        end

        if countInWindow > 0 and (now - lastTick <= 2.5) then
            local haste = tonumber(AZS_STATS and AZS_STATS.doth) or 0
            if haste < 0 then haste = 0 end
            local interval = 1.0 / (1.0 + haste)
            local expectedTicksPerMob = 2.0 / interval
            if expectedTicksPerMob <= 0 then expectedTicksPerMob = 2.0 end
            local mobs = math.floor((countInWindow / expectedTicksPerMob) + 0.5)
            if mobs < 1 then mobs = 1 end
            return mobs
        end
    end

    return 0
end

-------------------------------------------------------------------------------
--  Action Bar Slot Scanner & Dynamic Ability Tooltip Engine (Cyberpunk Style)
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
--  Tooltip Line Counting & Cyberpunk Separators (WoW 1.12.1 Safe)
-------------------------------------------------------------------------------
local function GetTooltipNumLines(tip)
    if not tip then return 0 end
    if type(tip.NumLines) == "function" then
        local ok, n = pcall(tip.NumLines, tip)
        if ok and type(n) == "number" and n > 0 then return n end
    end
    local name = tip:GetName()
    if not name then return 0 end
    local count = 0
    for i = 1, 30 do
        local fs = getglobal(name .. "TextLeft" .. i)
        if fs and fs:IsShown() and fs:GetText() and fs:GetText() ~= "" then
            count = i
        else
            break
        end
    end
    return count
end

if GameTooltip and not GameTooltip.NumLines then
    GameTooltip.NumLines = function(self)
        return GetTooltipNumLines(self)
    end
end

local activeBuildTile = nil
local writtenSignature = nil

-- Tooltip line FontStrings are looked up once per line index (no name
-- concatenation per call) and the parts buffer is reused; table.concat gets
-- explicit bounds, so stale parts beyond num never count.
local tipLeft, tipRight = {}, {}
local sigParts = {}

local function TipLine(l)
    local left = tipLeft[l]
    if not left then
        left = getglobal("GameTooltipTextLeft" .. l)
        tipLeft[l] = left
        tipRight[l] = getglobal("GameTooltipTextRight" .. l)
    end
    return left, tipRight[l]
end

local function Signature()
    local num = GetTooltipNumLines(GameTooltip)
    if num < 1 then return "" end
    for l = 1, num do
        local left, right = TipLine(l)
        local lText = (left and left:GetText()) or ""
        local rText = (right and right:IsShown() and right:GetText()) or ""
        sigParts[l] = lText .. "~" .. rText
    end
    return table.concat(sigParts, "^", 1, num)
end

-- Thin 1px rule separators across GameTooltip
local tooltipRules = {}
local tooltipRulesUsed = 0

local function HideRules()
    for i = 1, table.getn(tooltipRules) do
        tooltipRules[i]:Hide()
    end
    tooltipRulesUsed = 0
end

local function AddRule(lineIndex, color)
    if not lineIndex or lineIndex <= 0 then return end
    tooltipRulesUsed = tooltipRulesUsed + 1
    local rule = tooltipRules[tooltipRulesUsed]
    if not rule then
        rule = GameTooltip:CreateTexture(nil, "ARTWORK")
        rule:SetTexture("Interface\\ChatFrame\\ChatFrameBackground")
        rule:SetHeight(1)
        tooltipRules[tooltipRulesUsed] = rule
    end
    local text = getglobal("GameTooltipTextLeft" .. lineIndex)
    if text then
        rule:ClearAllPoints()
        rule:SetPoint("LEFT", text, "LEFT", 0, 0)
        rule:SetPoint("RIGHT", GameTooltip, "RIGHT", -10, 0)
        rule:SetVertexColor(color[1], color[2], color[3], 0.55)
        rule:Show()
    end
end

local function Plain(text)
    if not text then return "" end
    local s = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end

local function Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end

local function Capital(text)
    if not text or text == "" then return "" end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

local function SplitCommaList(text)
    local items = {}
    if not text or text == "" then return items end
    local pos = 1
    local len = string.len(text)
    while pos <= len do
        local s, e = string.find(text, ",", pos, true)
        local piece = string.sub(text, pos, (s or (len + 1)) - 1)
        piece = string.gsub(piece, "^%s+", "")
        piece = string.gsub(piece, "%s+$", "")
        if piece ~= "" then
            table.insert(items, piece)
        end
        if not s then break end
        pos = e + 1
    end
    return items
end

local function SplitLines(text)
    local lines = {}
    if not text or text == "" then return lines end
    local pos = 1
    local len = string.len(text)
    while pos <= len do
        local s, e = string.find(text, "\n", pos, true)
        local piece = string.sub(text, pos, (s or (len + 1)) - 1)
        table.insert(lines, piece)
        if not s then break end
        pos = e + 1
    end
    return lines
end

local function HighlightText(text, school, schoolColor)
    text = string.gsub(text, "(%d[%d%.]*)(%%?)( ?)(%a*)", function(num, pct, sp, word)
        if pct ~= "" then
            return "|cffffc214" .. num .. "%|r" .. sp .. word
        elseif school and word == school then
            return Hex(schoolColor) .. num .. sp .. word .. "|r"
        elseif word == "sec" then
            return "|cff8cccff" .. num .. sp .. word .. "|r"
        elseif word == "yd" then
            return "|cff99f2bf" .. num .. sp .. word .. "|r"
        end
        return "|cffffffff" .. num .. "|r" .. sp .. word
    end)
    if school then
        text = string.gsub(text, school .. "|r damage", school .. " damage|r")
    end
    text = string.gsub(text, "|cffffffff([%d%.]+)|r damage", Hex(schoolColor) .. "%1 damage|r")
    for _, lead in pairs({ "[Hh]eals you for ", "Absorbs the next ", "Absorbs up to ", "Shields you against ", "Restores " }) do
        local s, e = string.find(text, lead)
        if s then
            text = string.gsub(text, lead .. "|cffffffff", lead .. "|cff4dff70")
        end
    end
    return text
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

local function ReadTooltipData(tip)
    local count = GetTooltipNumLines(tip)
    if count < 2 then return nil end

    local titleFs = getglobal("GameTooltipTextLeft1")
    local rankFs = getglobal("GameTooltipTextRight1")
    local rawTitle = titleFs and titleFs:GetText() or ""
    local title = Plain(rawTitle)
    if title == "" then return nil end

    -- Guard against re-reading already-formatted tooltips:
    if string.find(rawTitle, "|c", 1, true) then
        return nil
    end
    local line2Fs = getglobal("GameTooltipTextLeft2")
    local line2Text = line2Fs and line2Fs:GetText() or ""
    if string.find(line2Text, "·", 1, true) or string.find(line2Text, "|c", 1, true) then
        return nil
    end

    local rank = (rankFs and rankFs:IsShown()) and Plain(rankFs:GetText()) or nil

    local ability = {
        title = title,
        rank = rank,
        stats = {},
        description = {},
        sections = {},
        other = {},
        cast = nil,
        cooldown = nil,
        crit = nil,
    }

    local castLine = nil
    for line = 2, count do
        local lFs = getglobal("GameTooltipTextLeft" .. line)
        local rFs = getglobal("GameTooltipTextRight" .. line)
        local leftText = lFs and Plain(lFs:GetText()) or ""
        local rightText = (rFs and rFs:IsShown()) and Plain(rFs:GetText()) or ""

        if string.find(rightText, "cooldown", 1, true) or leftText == "Automatic" or leftText == "Passive" or string.find(leftText, "cast", 1, true) or string.find(leftText, "Instant", 1, true) or string.find(leftText, "Channeled", 1, true) or string.find(leftText, "Ranged", 1, true)
            or IsGameWord("automatic", leftText) or IsGameWord("passive", leftText) or (rightText ~= "" and MatchGame("cooldown", rightText)) then
            castLine = line
            ability.cast = (leftText ~= "") and leftText or "Instant"
            ability.cooldown = (rightText ~= "") and rightText or nil
            break
        end
    end

    local descStart = 2
    if castLine then
        for line = 2, castLine - 1 do
            local lFs = getglobal("GameTooltipTextLeft" .. line)
            local text = lFs and Plain(lFs:GetText()) or ""
            if text ~= "" then
                table.insert(ability.stats, text)
            end
        end
        descStart = castLine + 1
    end

    for line = descStart, count do
        local lFs = getglobal("GameTooltipTextLeft" .. line)
        local fullText = lFs and (lFs:GetText() or "") or ""
        local split = SplitLines(fullText)
        for p = 1, table.getn(split) do
            local text = Plain(split[p])
            if text ~= "" then
                local upgrades = StripGamePrefix("upgrades", text)
                local bonuses = not upgrades and StripGamePrefix("bonuses", text)
                local talents = not upgrades and not bonuses and StripGamePrefix("talents", text)
                local critValues = MatchGame("crit", text, nil, true)

                if upgrades then
                    table.insert(ability.sections, { title = "Upgrades", color = { 1.00, 0.82, 0.30 }, items = SplitGameList(upgrades) })
                elseif bonuses then
                    table.insert(ability.sections, { title = "Your bonuses", color = { 0.12, 1.00, 0.20 }, items = SplitGameList(bonuses) })
                elseif talents then
                    table.insert(ability.sections, { title = "Talents", color = { 0.44, 0.84, 1.00 }, items = SplitGameList(talents) })
                elseif critValues and critValues.p and critValues.crit then
                    ability.crit = string.format(L["%s crit · %s dmg"], critValues.p .. "%", critValues.crit .. "%")
                else
                    table.insert(ability.description, text)
                end
            end
        end
    end

    return ability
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

local function FormatBlackwellAbilityTooltip(tip, cdRest, cdMax, abilityKey)
    local ability = ReadTooltipData(tip)
    if not ability then return false end

    HideRules()
    tip:ClearLines()

    local name = ability.title
    local englishName = B:EnglishAbilityName(name)
    local school = SCHOOL_OF[name] or (englishName and SCHOOL_OF[englishName]) or "Physical"
    for index = 1, table.getn(ability.description) do
        local word = FindDamageSchool(ability.description[index])
        if word then
            school = word
            break
        end
    end
    local tint = SCHOOL_COLORS[school] or SCHOOL_COLORS["Physical"]
    local what = school .. " damage"
    if B.LANG ~= "en" then
        what = B:GameString("school_" .. school, B.LANG) or what
    end

    -- Title & Rank
    local rankStr = ability.rank or ""
    local shownName = LocalizedAbilityName(abilityKey, name)
    if rankStr ~= "" then
        tip:AddDoubleLine(shownName, rankStr, tint[1], tint[2], tint[3], 0.60, 0.60, 0.60)
    else
        tip:AddLine(shownName, tint[1], tint[2], tint[3])
    end

    -- Subtitle: School & Cast mode / Cooldown
    local castMode = ability.cast or "Instant"
    local cdText = ability.cooldown or ""
    if cdText ~= "" then
        cdText = string.gsub(cdText, "([%d%.]+)", "|cff8cccff%1|r", 1)
    end
    tip:AddDoubleLine(Hex(tint) .. what .. "|r · " .. castMode, cdText, 0.65, 0.65, 0.65, 0.65, 0.65, 0.65)

    -- Stats: Range / Radius / Crits
    local statStr = table.concat(ability.stats, " · ")
    if statStr ~= "" then
        statStr = ColorDistances(statStr)
    end
    local critStr = ability.crit or ""
    if critStr ~= "" then
        critStr = string.gsub(critStr, "(%d+%%)", "|cffffc214%1|r")
    end
    if statStr ~= "" or critStr ~= "" then
        tip:AddDoubleLine(statStr, critStr, 0.65, 0.65, 0.65, 1.00, 0.82, 0.10)
    end

    -- Rule / Divider before description
    if table.getn(ability.description) > 0 then
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), tint)
        for index = 1, table.getn(ability.description) do
            local highlighted = HighlightText(ability.description[index], school, tint)
            tip:AddLine(highlighted, 0.78, 0.78, 0.78, 1)
        end
    end

    -- Upgrades, Bonuses, Talents sections
    for s = 1, table.getn(ability.sections) do
        local sec = ability.sections[s]
        local col = sec.color
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), col)
        tip:AddLine(L[sec.title], col[1], col[2], col[3])
        for it = 1, table.getn(sec.items) do
            local itemText = sec.items[it]
            local sVal, eVal, val, lbl = string.find(itemText, "^([%+%-]?[%d%.]+%%?) (.+)$")
            if val and lbl then
                tip:AddDoubleLine("  " .. Capital(lbl), val, 0.65, 0.65, 0.65, col[1], col[2], col[3])
            else
                tip:AddLine("  " .. itemText, col[1], col[2], col[3], 1)
            end
        end
    end

    -- Remaining cooldown
    if cdRest and cdRest > 0 then
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), { 0.0, 0.90, 1.0 })
        tip:AddLine(string.format(L["Cooldown remaining: %.1fs"], cdRest), 0.0, 0.90, 1.0)
    elseif cdMax and cdMax > 0 then
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), { 0.60, 0.60, 0.60 })
        tip:AddLine(string.format(L["Cooldown: %.1fs"], cdMax), 0.60, 0.60, 0.60)
    end

    tip:Show()
    writtenSignature = Signature()
    return true
end

local function RenderFallbackTooltip(tip, nameOrId, rank, cdRest, cdMax, abilityKey)
    HideRules()
    tip:ClearLines()

    local resolved = ResolveSpellKeyToName(nameOrId, nameOrId)
    local norm = NormalizeName(resolved)
    local info = ABILITY_DESCRIPTIONS[norm] or ABILITY_DESCRIPTIONS[nameOrId]
    local school = SCHOOL_OF[resolved] or "Physical"
    local tint = SCHOOL_COLORS[school] or SCHOOL_COLORS["Physical"]

    local title = LocalizedAbilityName(abilityKey, (info and info.name) or resolved or L["Ability"])
    local rankStr = (rank and tonumber(rank) and tonumber(rank) > 0) and (B:GameFormat("rank", B.LANG, { n = rank }) or ("Rank " .. tostring(rank))) or nil

    if rankStr then
        tip:AddDoubleLine(title, rankStr, tint[1], tint[2], tint[3], 0.60, 0.60, 0.60)
    else
        tip:AddLine(title, tint[1], tint[2], tint[3])
    end

    if info then
        local what = Hex(tint) .. school .. " damage|r"
        local cast = info.cast or "Instant"
        local cost = info.cost or ""
        tip:AddDoubleLine(what .. " · " .. cast, cost, 0.65, 0.65, 0.65, 0.65, 0.65, 0.65)

        if info.range and info.range ~= "" then
            tip:AddLine(string.gsub(info.range, "([%d%.]+ yd)", "|cff99f2bf%1|r"), 0.65, 0.65, 0.65, 1)
        end

        if info.desc and info.desc ~= "" then
            tip:AddLine(" ")
            AddRule(GetTooltipNumLines(tip), tint)
            local highlighted = HighlightText(info.desc, school, tint)
            tip:AddLine(highlighted, 0.78, 0.78, 0.78, 1)
        end
    end

    if cdRest and cdRest > 0 then
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), { 0.0, 0.90, 1.0 })
        tip:AddLine(string.format(L["Cooldown remaining: %.1fs"], cdRest), 0.0, 0.90, 1.0)
    elseif cdMax and cdMax > 0 then
        tip:AddLine(" ")
        AddRule(GetTooltipNumLines(tip), { 0.60, 0.60, 0.60 })
        tip:AddLine(string.format(L["Cooldown: %.1fs"], cdMax), 0.60, 0.60, 0.60)
    end

    tip:Show()
    writtenSignature = Signature()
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

        -- Tooltip handling (Full Cyberpunk ability tooltip with dynamic updates)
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
    --  Stored Level-Up Button (Cyberpunk pulse style)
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
    for k in pairs(buffMax) do buffMax[k] = nil end
    for k in pairs(dotTicks) do dotTicks[k] = nil end
    for k in pairs(fearHits) do fearHits[k] = nil end
    for k in pairs(shoutCasts) do shoutCasts[k] = nil end
end

B:RegisterModule("build", mod)
