-- ProfessionProfit: a recipe's skill levels - the skill it's learned at
-- (orange), and where it turns yellow, green and grey - for the Skill column
-- and the recipe tooltip.
--
-- Yellow and grey come from the client's data (SkillLevels.lua, generated);
-- green is halfway between. The learn level is the recipe item's required
-- skill for recipes taught by an item, and for trainer recipes the
-- requirement the trainer window showed the last time you opened one
-- (saved in db.trainerRanks[recipe name]).

local ADDON, ns = ...
local log = ns.log
local db
ns.onInit(function(saved) db = saved end)

local HEX = { learn = "ff8040", yellow = "ffff00", green = "40bf40", grey = "8c8c8c" }
ns.LEVEL_HEX = HEX

-- { learn, yellow, green, grey, item, fromTrainer } for a recipe, or nil
-- when the data doesn't list it. learn is nil when it isn't known.
local function skillLevels(recipe)
  local data = recipe.recipeID and ns.SKILL_LEVELS and ns.SKILL_LEVELS[recipe.recipeID]
  if not data then return nil end
  local yellow, grey, learn, item = data[1], data[2], data[3], data[4]
  local fromTrainer
  if not learn and db.trainerRanks and recipe.name then
    learn = db.trainerRanks[recipe.name]
    fromTrainer = learn ~= nil or nil
  end
  return { learn = learn, yellow = yellow, green = math.floor((yellow + grey) / 2), grey = grey,
    item = item, fromTrainer = fromTrainer }
end
ns.skillLevels = skillLevels

-- "205 210 212 215" in orange, yellow, green and grey ("--" for an unknown learn level).
local function levelsText(levels)
  if not levels then return "|cff8c8c8c-|r" end
  local learn = levels.learn and ("|cff" .. HEX.learn .. levels.learn .. "|r") or "|cff606060--|r"
  return ("%s |cff%s%d|r |cff%s%d|r |cff%s%d|r"):format(learn, HEX.yellow, levels.yellow,
    HEX.green, levels.green, HEX.grey, levels.grey)
end
ns.levelsText = levelsText

-- Trainer window: remember each service's skill requirement by name. The
-- trainer's filters normally hide recipes you know ("used") and sometimes
-- ones you can't learn yet, so all three are switched on just while the
-- list is read, then put back as they were (the list filters client-side).
local FILTER_TYPES = { "available", "unavailable", "used" }
local reading -- the filter changes fire TRAINER_UPDATE, which calls back here

local function recordTrainer()
  if reading then return end
  if not (GetNumTrainerServices and GetTrainerServiceInfo and GetTrainerServiceSkillReq) then return end
  reading = true
  local restore = {}
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for _, kind in ipairs(FILTER_TYPES) do
      local ok, on = pcall(GetTrainerServiceTypeFilter, kind)
      if ok and not on then
        restore[#restore + 1] = kind
        pcall(SetTrainerServiceTypeFilter, kind, 1)
      end
    end
  end
  db.trainerRanks = db.trainerRanks or {}
  local saved = 0
  for i = 1, GetNumTrainerServices() or 0 do
    local name, kind = GetTrainerServiceInfo(i)
    if name and kind ~= "header" then
      local ok, skill, rank = pcall(GetTrainerServiceSkillReq, i)
      if ok and skill and type(rank) == "number" and rank > 0 then
        db.trainerRanks[name] = rank
        saved = saved + 1
      end
    end
  end
  for _, kind in ipairs(restore) do pcall(SetTrainerServiceTypeFilter, kind, 0) end
  reading = nil
  log("trainer: saved", saved, "skill requirements; filters restored:", #restore)
  if saved > 0 then
    if ns.forgetRecipes then ns.forgetRecipes() end -- the Profit table keeps each recipe's levels with it
    if ns.refreshSoon then ns.refreshSoon() end
  end
end
ns.recordTrainer = recordTrainer
