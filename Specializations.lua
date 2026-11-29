-- ProfessionProfit: Profession specializations and the recipes that need one,
-- so the Profit table can tell which unlearned recipes this character could
-- learn (Armorsmith / Weaponsmith and its three masters, Dragonscale /
-- Elemental / Tribal Leatherworking, Gnomish / Goblin Engineering).
--
-- Keys are recipe spell IDs (the profession window's recipe IDs). Sources,
-- extracted 2026-11-28:
--   No note: WoW Forever's own client tables (wago.tools, branch wowf:
--     ItemSparse, ItemEffect, ItemXItemEffect, SpellEffect, SkillLineAbility,
--     as Tools/make-skilllevels.mjs reads them): recipes taught by a recipe
--     item whose RequiredAbility is a specialization - what "Requires
--     Armorsmith" on the item means. This includes Forever's changes: Wildthorn
--     Mail, Storm Gauntlets, Helm of the Great Chief and Invulnerable Mail are
--     Leatherworking there (Tribal / Elemental), and Season of Discovery's
--     "Hardened", "Refined", "Living" ... versions (461645-461743).
--   "(trainer)": the client has no trainer data. From cmangos classic-db
--     (github.com/cmangos/classic-db, Full_DB ClassicDB_1_12_1_z2815, commit
--     28ef6259, 2024-01-17): recipes taught only by specialization trainers -
--     the Armorsmith and Weaponsmith trainers (creature_template TrainerSpell
--     9788 / 9787), the Master Dragonscale / Elemental / Tribal
--     Leatherworkers, the Master Gnome / Goblin Engineers - and by no other
--     trainer or recipe item. Cross-checked with Ackis Recipe List Classic,
--     the Forever port (github.com/Videatur, AckisRecipeList_Blacksmithing /
--     _Leatherworking / _Engineering, 2026-11-26): the same trainers, and the
--     same specialization for every Engineering one. Inlaid Mithril Cylinder,
--     which cmangos also has at a Goblin trainer, is Gnomish in ARL. Not here:
--     Goblin Rocket Boots and Goblin Mining Helmet (Forever's data has recipe
--     items for them that need no specialization), Feathered Breastplate
--     (general trainers teach it too).
--   "(gossip)": the two transporters, taught by gossip gated on Gnomish /
--     Goblin Engineer (cmangos conditions 185 / 187; ARL agrees).
--   "(cmangos only)": cmangos recipe items needing a specialization that
--     Forever's ItemSparse doesn't have. "(ARL only)": no other source.
--   Left out, sources disagree: Pet Bombling and Lil' Smoky (ARL Classic says
--     Goblin / Gnomish; their schematics need neither in cmangos or Forever).
-- Forever's own recipes (IDs over 1,000,000): none of their recipe items needs
-- a specialization; trainer-taught ones aren't known (/pp dump records what
-- the client reports about every recipe).

local ADDON, ns = ...

-- Specialization spells (IsPlayerSpell says whether this character has one):
-- the full name for tooltips and search, a short label, and the letters on
-- the table's badge.
local SPECS = {
  [9788]  = { "Armorsmith", "Armorsmith", "A" },
  [9787]  = { "Weaponsmith", "Weaponsmith", "W" },
  [17039] = { "Master Swordsmith", "Swordsmith", "Sw" },
  [17040] = { "Master Hammersmith", "Hammersmith", "Hm" },
  [17041] = { "Master Axesmith", "Axesmith", "Ax" },
  [10656] = { "Dragonscale Leatherworking", "Dragonscale", "D" },
  [10658] = { "Elemental Leatherworking", "Elemental", "E" },
  [10660] = { "Tribal Leatherworking", "Tribal", "T" },
  [20219] = { "Gnomish Engineering", "Gnomish", "Gn" },
  [20222] = { "Goblin Engineering", "Goblin", "Gb" },
}

-- Recipe spell IDs by the specialization they need. A Master Swordsmith (Axe-,
-- Hammer-) recipe needs that master, not just Weaponsmith.
local RECIPES = {
  [9788] = { -- Armorsmith: 26
    9954, -- Truesilver Gauntlets (trainer)
    9974, -- Truesilver Breastplate (trainer)
    15296, -- Dark Iron Plate
    16655, -- Fiery Plate Gauntlets
    16660, -- Dawnbringer Shoulders
    16667, -- Demon Forged Breastplate
    16724, -- Whitesoul Helm
    16729, -- Lionheart Helm
    16741, -- Stronghold Gauntlets
    16742, -- Enchanted Thorium Helm
    16744, -- Enchanted Thorium Leggings
    16745, -- Enchanted Thorium Breastplate
    20872, -- Fiery Chain Girdle
    20873, -- Fiery Chain Shoulders
    20874, -- Dark Iron Bracers
    20876, -- Dark Iron Leggings
    23636, -- Dark Iron Helm
    23637, -- Dark Iron Gauntlets
    24399, -- Dark Iron Boots
    27829, -- Titanic Leggings
    461651, -- Fiery Plate Gauntlets of the Hidden Technique
    461667, -- Tempered Dark Iron Plate
    461671, -- Stronger-hold Gauntlets
    461735, -- Invincible Mail
    461737, -- Tempest Gauntlets
    461739, -- Warcrest of the Great Chief
  },
  [9787] = { -- Weaponsmith: 12
    10003, -- The Shatterer (trainer)
    10007, -- Phantom Blade (trainer)
    10011, -- Blight (trainer)
    10015, -- Truesilver Champion (trainer)
    15292, -- Dark Iron Pulverizer
    15294, -- Dark Iron Sunderer
    16965, -- Bleakwood Hew (cmangos only)
    16986, -- Blood Talon (cmangos only)
    16987, -- Darkspear (cmangos only)
    16995, -- Heartseeker
    23638, -- Black Amnesty
    23639, -- Blackfury
  },
  [17039] = { -- Master Swordsmith: 10
    16978, -- Blazing Rapier
    16985, -- Corruption
    16990, -- Arcanite Champion
    16992, -- Frostguard
    20890, -- Dark Iron Reaver
    23652, -- Blackguard
    27832, -- Sageblade
    461669, -- Refined Arcanite Champion
    461730, -- Hardened Frostguard
    461743, -- Sageblade of the Archmagus
  },
  [17040] = { -- Master Hammersmith: 8
    16973, -- Enchanted Battlehammer
    16983, -- Serenity
    16988, -- Hammer of the Titans
    16993, -- Masterwork Stormhammer
    23650, -- Ebon Hand
    27830, -- Persuader
    461647, -- Skyrider's Masterwork Stormhammer
    461733, -- Finely-Enchanted Battlehammer
  },
  [17041] = { -- Master Axesmith: 6
    16970, -- Dawn's Edge
    16991, -- Annihilator
    16994, -- Arcanite Reaper
    20897, -- Dark Iron Destroyer
    23653, -- Nightfall
    461675, -- Refined Arcanite Reaper
  },
  [10656] = { -- Dragonscale Leatherworking: 26
    10619, -- Dragonscale Gauntlets (trainer)
    10650, -- Dragonscale Breastplate (trainer)
    19050, -- Green Dragonscale Breastplate
    19054, -- Red Dragonscale Breastplate
    19060, -- Green Dragonscale Leggings
    19077, -- Blue Dragonscale Breastplate
    19085, -- Black Dragonscale Breastplate
    19089, -- Blue Dragonscale Shoulders
    19094, -- Black Dragonscale Shoulders
    19106, -- Onyxia Scale Breastplate (cmangos only)
    19107, -- Black Dragonscale Leggings
    20855, -- Black Dragonscale Boots
    22926, -- Chromatic Cloak
    23708, -- Chromatic Gauntlets
    24654, -- Blue Dragonscale Leggings (trainer)
    24655, -- Green Dragonscale Gauntlets (trainer)
    24703, -- Dreamscale Breastplate (cmangos only)
    461645, -- Honed Blue Dragonscale Shoulders
    461649, -- Living Green Dragonscale Leggings
    461653, -- Brilliant Chromatic Cloak
    461655, -- Hardened Black Dragonscale Breastplate
    461657, -- Hardened Black Dragonscale Leggings
    461659, -- Hardened Black Dragonscale Shoulders
    461673, -- Honed Blue Dragonscale Breastplate
    461677, -- Living Green Dragonscale Gauntlets
    461720, -- Living Green Dragonscale Breastplate
  },
  [10658] = { -- Elemental Leatherworking: 21
    10630, -- Gauntlets of the Sea (trainer)
    10632, -- Helm of Fire (trainer)
    16661, -- Storm Gauntlets
    16746, -- Invulnerable Mail
    19059, -- Volcanic Leggings
    19061, -- Living Shoulders
    19067, -- Stormshroud Pants
    19076, -- Volcanic Breastplate
    19078, -- Living Leggings
    19079, -- Stormshroud Armor
    19090, -- Stormshroud Shoulders
    19095, -- Living Breastplate
    19101, -- Volcanic Shoulders
    20854, -- Molten Helm
    22928, -- Shifting Cloak
    23710, -- Molten Belt
    26279, -- Stormshroud Gloves
    461661, -- Masterwork Volcanic Breastplate
    461663, -- Masterwork Volcanic Shoulders
    461665, -- Masterwork Volcanic Leggings
    461690, -- Mastercrafted Shifting Cloak
  },
  [10660] = { -- Tribal Leatherworking: 22
    10621, -- Wolfshead Helm (trainer)
    16650, -- Wildthorn Mail
    16728, -- Helm of the Great Chief
    19053, -- Chimeric Gloves
    19062, -- Ironfeather Shoulders
    19063, -- Chimeric Boots
    19066, -- Frostsaber Boots
    19068, -- Warbear Harness
    19073, -- Chimeric Leggings
    19074, -- Frostsaber Leggings
    19080, -- Warbear Woolies
    19081, -- Chimeric Vest
    19084, -- Devilsaur Gauntlets
    19086, -- Ironfeather Breastplate
    19087, -- Frostsaber Gloves
    19097, -- Devilsaur Leggings
    19104, -- Frostsaber Tunic
    20853, -- Corehound Boots
    22927, -- Hide of the Wild
    23709, -- Corehound Belt
    461722, -- Devilcore Gauntlets
    461724, -- Devilcore Leggings
  },
  [20219] = { -- Gnomish Engineering: 12
    12759, -- Gnomish Death Ray (trainer)
    12895, -- Inlaid Mithril Cylinder (trainer)
    12897, -- Gnomish Goggles (trainer)
    12899, -- Gnomish Shrink Ray (trainer)
    12902, -- Gnomish Net-o-Matic Projector (trainer)
    12903, -- Gnomish Harm Prevention Belt (trainer)
    12905, -- Gnomish Rocket Boots (trainer)
    12906, -- Gnomish Battle Chicken (trainer)
    12907, -- Gnomish Mind Control Cap (trainer)
    23096, -- Alarm-O-Bot
    23129, -- World Enlarger
    23489, -- Ultrasafe Transporter - Gadgetzan (gossip)
  },
  [20222] = { -- Goblin Engineering: 11
    12715, -- Goblin Rocket Fuel Recipe (trainer)
    12716, -- Goblin Mortar (trainer)
    12718, -- Goblin Construction Helmet (trainer)
    12754, -- The Big One (trainer)
    12755, -- Goblin Bomb Dispenser (trainer)
    12758, -- Goblin Rocket Helmet (trainer)
    12760, -- Goblin Sapper Charge (trainer)
    12908, -- Goblin Dragon Gun (trainer)
    13240, -- The Mortar: Reloaded (ARL only)
    23078, -- Goblin Jumper Cables XL
    23486, -- Dimensional Ripper - Everlook (gossip)
  },
}

local specOf = {}
for spec, recipes in pairs(RECIPES) do
  for _, recipeID in ipairs(recipes) do specOf[recipeID] = spec end
end
RECIPES = nil

-- The specialization spell a recipe needs, or nil.
function ns.recipeSpec(recipeID)
  return recipeID and specOf[recipeID] or nil
end

function ns.specName(spec)
  local s = SPECS[spec]
  return s and s[1]
end

function ns.specLabel(spec)
  local s = SPECS[spec]
  return s and s[2]
end

function ns.specLetter(spec)
  local s = SPECS[spec]
  return s and s[3]
end

-- Each profession's specializations (by its English name, as the rest of the
-- addon knows professions), in the order the filter menu lists them.
local BY_PROFESSION = {
  Blacksmithing = { 9788, 9787, 17041, 17040, 17039 },
  Leatherworking = { 10656, 10658, 10660 },
  Engineering = { 20219, 20222 },
}
function ns.professionSpecs(prof)
  local list = {}
  for i, spec in ipairs(prof and BY_PROFESSION[prof] or {}) do list[i] = spec end
  return list
end

-- { [spec] = true / false } for every specialization: whether this character
-- has it. nil when the client can't tell. One table, refilled on each call
-- (once per Profit table refresh).
local owned = {}
function ns.ownedSpecs()
  if not IsPlayerSpell then return nil end
  for spec in pairs(SPECS) do
    local ok, has = pcall(IsPlayerSpell, spec)
    owned[spec] = ok and has and true or false
  end
  return owned
end
