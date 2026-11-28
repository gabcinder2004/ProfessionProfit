-- ProfessionProfit: The Profit tab: the recipe table with cost, price and profit, and its controls.

local ADDON, ns = ...
local ROW_HEIGHT, API, RED, GREY, GREEN, DIFFICULTY_COLORS = ns.ROW_HEIGHT, ns.API, ns.RED, ns.GREY, ns.GREEN, ns.DIFFICULTY_COLORS
local BLUE = "|cff4fc3f7" -- not listed on the AH

local log, professionInfo, expandAll, isBoP, ownedAuctions, evaluate = ns.log, ns.professionInfo, ns.expandAll, ns.isBoP, ns.ownedAuctions, ns.evaluate
local readRecipes, openRecipeInUI, closeHost, updateScanButton, startScan = ns.readRecipes, ns.openRecipeInUI, ns.closeHost, ns.updateScanButton, ns.startScan
local db
ns.onInit(function(saved) db = saved end)

local panel, refresh -- the Profit panel (createPanel) and its refresh, defined below


------------------------------------------------------------------------------
-- Table UI
------------------------------------------------------------------------------

local COLUMNS = {
  { key = "name",   title = "Recipe",    width = nil, justify = "LEFT" },
  { key = "skill",  title = "Skill",     width = 88,  justify = "LEFT" },
  { key = "cost",   title = "Cost",      width = 60,  justify = "RIGHT" },
  { key = "sell",   title = "Sells for", width = 60,  justify = "RIGHT" },
  { key = "profit", title = "Profit",    width = 60,  justify = "RIGHT" },
  { key = "shuffle", title = "Shuffle",  width = 60,  justify = "RIGHT" },
  { key = "vendor", title = "Vendor",    width = 60,  justify = "RIGHT" },
  { key = "margin", title = "Margin",    width = 44,  justify = "RIGHT" },
  { key = "stock",  title = "Stock",     width = 36,  justify = "RIGHT" },
  { key = "queue",  title = "",          width = 22,  justify = "CENTER", noSort = true },
}

local SORT_VALUE = {
  name = function(r) return r.name end,
  skill = function(r) return r.levels and (r.levels.learn or r.levels.yellow) end,
  stock = function(r) return r.stock end,
  cost = function(r) return r.cost end,
  sell = function(r) return r.sell end,
  profit = function(r) return r.profit end,
  shuffle = function(r) return r.shuffleProfit end,
  vendor = function(r) return r.vendorProfit end,
  margin = function(r) return r.margin end,
}

local function sortRecipes(list)
  if not SORT_VALUE[db.sortKey] then db.sortKey, db.sortDesc = "profit", true end -- e.g. old "Can make" sort
  local getter, desc = SORT_VALUE[db.sortKey], db.sortDesc
  table.sort(list, function(a, b)
    local va, vb = getter(a), getter(b)
    if va == nil and vb == nil then return a.name < b.name end
    if va == nil then return false end   -- unknown values always last
    if vb == nil then return true end
    if va == vb then return a.name < b.name end
    if desc then return va > vb end
    return va < vb
  end)
end

local function layoutColumns(parent, row)
  local right = -4
  for i = #COLUMNS, 2, -1 do
    local col = COLUMNS[i]
    row.cells[col.key]:ClearAllPoints()
    row.cells[col.key]:SetPoint("RIGHT", row, "RIGHT", right, 0)
    row.cells[col.key]:SetWidth(col.width)
    right = right - col.width - 6
  end
  row.cells.name:ClearAllPoints()
  row.cells.name:SetPoint("LEFT", row, "LEFT", 4, 0)
  row.cells.name:SetPoint("RIGHT", row, "RIGHT", right, 0)
end

local function showRecipeTooltip(row)
  local recipe = row.recipe
  if not recipe then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if recipe.link and not recipe.isEnchant then
    GameTooltip:SetHyperlink(recipe.link)
    GameTooltip:AddLine(" ")
  else
    GameTooltip:AddLine(recipe.name, 1, 1, 1)
  end
  if recipe.unlearned then
    GameTooltip:AddLine("Not learned yet - what it would make once you learn it.", 0.75, 0.45, 0.95, true)
  end
  local levels = recipe.levels
  if levels then
    local _, skill = professionInfo()
    local H = ns.LEVEL_HEX
    if levels.learn then
      local short = recipe.unlearned and skill and skill < levels.learn
      local where = levels.item and (" from " .. (ns.itemName(levels.item) or "its recipe item"))
        or levels.fromTrainer and " from a trainer" or ""
      GameTooltip:AddDoubleLine("Learned at" .. where, (short and RED or ("|cff" .. H.learn)) .. levels.learn .. "|r"
        .. (short and (GREY .. " (you have " .. skill .. ")|r") or ""), 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddDoubleLine("Learned at", GREY .. "unknown - open its trainer once|r", 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Skill-up range", ("|cff%syellow %d|r  |cff%sgreen %d|r  |cff%sgrey %d|r"):format(
      H.yellow, levels.yellow, H.green, levels.green, H.grey, levels.grey), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:AddLine("Profit breakdown", 1, 0.82, 0)
  for _, reagent in ipairs(recipe.reagents) do
    local left = "  " .. reagent.count .. "x " .. (reagent.name or "?")
    local right
    if reagent.stale then
      right = GREY .. API.Money(reagent.price * reagent.count) .. " last known, " .. API.StaleText(reagent.stale) .. "|r"
    elseif reagent.price then
      right = API.Money(reagent.price * reagent.count)
      if reagent.count > 1 then right = right .. GREY .. " (" .. API.Money(reagent.price) .. " ea)|r" end
      if reagent.src == "vendor" then right = right .. GREY .. " vendor|r" end
    else
      right = RED .. "no price|r"
    end
    GameTooltip:AddDoubleLine(left, right, 0.85, 0.85, 0.85, 1, 1, 1)
  end
  local cost = API.Money(recipe.cost)
  if recipe.missing > 0 then cost = cost .. RED .. " +" .. recipe.missing .. " unpriced|r" end
  GameTooltip:AddDoubleLine("Reagent cost", cost, 1, 1, 1, 1, 1, 1)
  if recipe.isEnchant then
    GameTooltip:AddLine("Enchant: not sold on the AH.", 0.6, 0.6, 0.6)
  elseif recipe.sell then
    local each = recipe.made > 1 and (" x" .. recipe.made) or ""
    local sells = API.Money(recipe.sell * recipe.made)
    if recipe.notListed then
      sells = BLUE .. "not listed, last known|r " .. sells
    elseif recipe.productStale then
      sells = GREY .. "last known price|r " .. sells
    end
    GameTooltip:AddDoubleLine("Sells for" .. each, sells, 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("After 5% AH cut", API.Money(recipe.sell * recipe.made * (1 - API.AH_CUT)), 0.85, 0.85, 0.85, 1, 1, 1)
    local good = recipe.profit >= 0
    GameTooltip:AddDoubleLine("Profit", API.Money(recipe.profit), 1, 1, 1, good and 0.2 or 1, good and 1 or 0.3, 0.2)
  else
    GameTooltip:AddDoubleLine("Sells for", RED .. "no price|r", 1, 1, 1, 1, 1, 1)
  end
  if recipe.unlisted then
    -- What it would take to list it: per item, after the AH cut.
    GameTooltip:AddLine(BLUE .. "Not listed on the AH|r (none found in today's Scan AH)" ..
      (recipe.sell and " - the price above is its last known price." or " and never seen there."), 1, 1, 1, true)
    if recipe.missing > 0 then
      GameTooltip:AddLine("Listing prices need every reagent priced.", 0.6, 0.6, 0.6, true)
    else
      local per = recipe.made * (1 - API.AH_CUT)
      local function listAt(label, total)
        GameTooltip:AddDoubleLine("  " .. label, API.Money(math.ceil(total / per)) .. (recipe.made > 1 and " ea" or ""),
          0.85, 0.85, 0.85, 1, 1, 1)
      end
      listAt("Break-even listing price", recipe.cost)
      if db.minMargin then listAt(("For a %s%% margin"):format(db.minMargin), recipe.cost * (1 + db.minMargin / 100)) end
      if db.minProfit then listAt("For " .. API.Money(db.minProfit) .. " profit", recipe.cost + db.minProfit) end
    end
  end
  if recipe.vendorSell then
    GameTooltip:AddLine(" ")
    local each = recipe.made > 1 and (" x" .. recipe.made) or ""
    GameTooltip:AddDoubleLine("Vendor pays" .. each, API.Money(recipe.vendorSell * recipe.made), 1, 1, 1, 1, 1, 1)
    local good = recipe.vendorProfit >= 0
    GameTooltip:AddDoubleLine("Vendor profit", API.Money(recipe.vendorProfit), 1, 1, 1, good and 0.2 or 1, good and 1 or 0.3, 0.2)
    GameTooltip:AddLine("What a vendor pays for it, minus the craft cost (no AH cut).", 0.6, 0.6, 0.6, true)
  end
  if recipe.deValue then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shuffle: craft and disenchant", 1, 0.82, 0)
    local _, _, yields = API.DisenchantValue(recipe.productID)
    for _, y in ipairs(yields or {}) do
      if y.chance > 0 then
        local range = y.min == y.max and y.min or (y.min .. "-" .. y.max)
        GameTooltip:AddDoubleLine(("  %sx %s  %d%%"):format(range, ns.itemName(y.id) or API.DE_MATS[y.id] or "?", math.floor(y.chance * 100 + 0.5)),
          y.value and (API.Money(y.value) .. GREY .. " expected|r") or (RED .. "no price|r"), 0.85, 0.85, 0.85, 1, 1, 1)
      end
    end
    local each = recipe.made > 1 and (" x" .. recipe.made) or ""
    GameTooltip:AddDoubleLine("Disenchants into" .. each, API.Money(recipe.deValue), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine("After 5% AH cut", API.Money(recipe.deValue * (1 - API.AH_CUT)), 0.85, 0.85, 0.85, 1, 1, 1)
    local good = recipe.shuffleProfit >= 0
    GameTooltip:AddDoubleLine("Shuffle profit", API.Money(recipe.shuffleProfit), 1, 1, 1, good and 0.2 or 1, good and 1 or 0.3, 0.2)
    GameTooltip:AddLine("Expected materials per disenchant (classic tables), at their cheapest AH price.", 0.6, 0.6, 0.6, true)
  end
  if recipe.productStale then
    GameTooltip:AddLine(("The crafted item's last known price is %s - Scan AH to update it."):format(API.StaleText(recipe.productStale)),
      0.7, 0.7, 0.7, true)
  end
  if recipe.staleCount > 0 then
    GameTooltip:AddLine("Some reagents use their last known price (grey) - Scan AH to update them.", 0.7, 0.7, 0.7, true)
  end
  if recipe.stock then
    local owned = ownedAuctions()
    GameTooltip:AddDoubleLine("In stock", ("%d  |cffa0a0a0(bags %d, bank %d, on AH %d)|r"):format(
      recipe.stock, recipe.stockBags, recipe.stockBank, recipe.stockAH), 1, 1, 1, 1, 1, 1)
    if not owned then
      GameTooltip:AddLine("Your auctions are counted once you open the AH's Auctions tab.", 0.6, 0.6, 0.6, true)
    elseif time() - owned.time > 3600 then
      GameTooltip:AddLine(("Auction count from %s ago."):format(SecondsToTime and SecondsToTime(time() - owned.time) or "a while"), 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:AddLine("Click to open this recipe.", 0.6, 0.6, 0.6)
  if recipe.recipeID then
    GameTooltip:AddLine("Right-click (or +) to add to the craft queue.", 0.6, 0.6, 0.6)
    if recipe.unlearned then
      GameTooltip:AddLine("Its reagents go on the shopping list; it crafts once you've learned it.", 0.6, 0.6, 0.6, true)
    end
  end
  GameTooltip:Show()
end -- defined with the tabs below

local function selectRecipe(recipe)
  openRecipeInUI(recipe)
  ns.showRecipesTab()
end

-- Rows are pooled: only enough for the visible part of the table exist, and
-- renderRows() points each at whichever recipe is scrolled into its place.
local function createRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROW_HEIGHT)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.08)
  -- Every other line is striped (by its place in the list, set in renderRows).
  row.stripe = row:CreateTexture(nil, "BACKGROUND")
  row.stripe:SetAllPoints()
  row.stripe:SetColorTexture(1, 1, 1, 0.03)
  row.cells = {}
  for _, col in ipairs(COLUMNS) do
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetJustifyH(col.justify)
    fs:SetWordWrap(false)
    row.cells[col.key] = fs
  end
  layoutColumns(parent, row)

  -- Per-row "+" button: add this recipe to the craft queue.
  local plus = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
  plus:SetSize(20, 16)
  plus:SetPoint("CENTER", row.cells.queue, "CENTER")
  plus:SetText("+")
  plus:SetScript("OnClick", function() if row.recipe then ns.openQueuePopup(row.recipe) end end)
  plus:SetScript("OnEnter", function(self)
    local recipe = row.recipe
    if not recipe then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Queue " .. recipe.name .. "...", 1, 1, 1)
    GameTooltip:AddLine("Opens a window to choose how many crafts and which craftable reagents to queue too.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  plus:SetScript("OnLeave", GameTooltip_Hide)
  row.queueButton = plus

  row:SetScript("OnEnter", showRecipeTooltip)
  row:SetScript("OnLeave", GameTooltip_Hide)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.recipe then return end
    if button == "RightButton" then
      ns.openQueuePopup(self.recipe)
    else
      selectRecipe(self.recipe)
    end
  end)
  return row
end

-- Money for the table's cells, short so the recipe names keep their room:
-- 1234g at 100 gold and up, 12g 34s from 1 gold, 34s 56c below. The
-- tooltip shows exact amounts.
local function money(copper)
  copper = math.floor(copper + 0.5)
  local sign, n = copper < 0 and "-" or "", math.abs(copper)
  local g, s = math.floor(n / 10000), math.floor(n / 100) % 100
  if g >= 100 then return sign .. g .. "|cffffd700g|r" end
  if g >= 1 then return sign .. g .. "|cffffd700g|r" .. (s > 0 and (" " .. s .. "|cffc7c7cfs|r") or "") end
  return API.Money(copper)
end

local function fillRow(row, recipe)
  row.recipe = recipe
  row.queueButton:SetShown(recipe.recipeID ~= nil)
  local c = row.cells
  c.name:SetText(recipe.name .. (recipe.made > 1 and (GREY .. " x" .. recipe.made .. "|r") or "")
    .. (recipe.unlearned and (GREY .. " (unlearned)|r") or ""))
  c.name:SetTextColor(unpack(DIFFICULTY_COLORS[recipe.difficulty] or { 1, 1, 1 }))
  c.skill:SetText(recipe.levelsText or ns.levelsText(recipe.levels))
  if recipe.stock == nil then
    c.stock:SetText(GREY .. "-|r")
  else
    c.stock:SetText(recipe.stock > 0 and recipe.stock or (GREY .. "0|r"))
  end

  -- Grey: a last known (old) price is part of it.
  local cost = recipe.staleCount > 0 and (GREY .. money(recipe.cost) .. "|r") or money(recipe.cost)
  if recipe.missing > 0 then cost = cost .. RED .. " +" .. recipe.missing .. "?|r" end
  c.cost:SetText(cost)

  if recipe.isEnchant then
    c.sell:SetText(GREY .. "enchant|r")
  elseif recipe.notListed then
    c.sell:SetText(BLUE .. money(recipe.sell * recipe.made):gsub("|r", "|r" .. BLUE) .. "|r")
  elseif recipe.sell then
    c.sell:SetText(recipe.productStale and (GREY .. money(recipe.sell * recipe.made) .. "|r") or money(recipe.sell * recipe.made))
  else
    c.sell:SetText(RED .. "no price|r")
  end

  if recipe.profit then
    -- To the whole copper (fractions dropped), like everything else here.
    local text = money(recipe.profit)
    if recipe.missing > 0 then
      text = text .. RED .. "*|r"
    elseif recipe.incomplete then
      text = text .. GREY .. "*|r" -- last known prices
    end
    c.profit:SetText(text)
    c.profit:SetTextColor(recipe.profit >= 0 and 0.2 or 1, recipe.profit >= 0 and 1 or 0.3, 0.2)
    c.margin:SetText(recipe.margin and ((recipe.margin >= 0 and GREEN or RED) .. math.floor(recipe.margin * 100 + 0.5) .. "%|r") or "")
  else
    c.profit:SetText(GREY .. "-|r")
    c.profit:SetTextColor(1, 1, 1)
    c.margin:SetText("")
  end

  if recipe.shuffleProfit then
    c.shuffle:SetText(money(recipe.shuffleProfit) .. (recipe.shuffleIncomplete and (RED .. "*|r") or ""))
    c.shuffle:SetTextColor(recipe.shuffleProfit >= 0 and 0.2 or 1, recipe.shuffleProfit >= 0 and 1 or 0.3, 0.2)
  else
    c.shuffle:SetText(GREY .. "-|r")
    c.shuffle:SetTextColor(1, 1, 1)
  end

  if recipe.vendorProfit then
    c.vendor:SetText(money(recipe.vendorProfit) .. (recipe.missing > 0 and (RED .. "*|r") or recipe.vendorIncomplete and (GREY .. "*|r") or ""))
    c.vendor:SetTextColor(recipe.vendorProfit >= 0 and 0.2 or 1, recipe.vendorProfit >= 0 and 1 or 0.3, 0.2)
  else
    c.vendor:SetText(GREY .. "-|r")
    c.vendor:SetTextColor(1, 1, 1)
  end
  row:Show()
end

-- No price at all for the crafted item or a reagent (an old price is
-- still a price: the last known one, shown grey).
local function priceMissing(recipe)
  return (not recipe.profit and not recipe.shuffleProfit and not recipe.vendorProfit) or recipe.missing > 0
end

-- The best of selling it on the AH, disenchanting it and selling it to a
-- vendor: profit, margin. A bind-on-pickup item can't go on the AH, so its AH
-- profit (if a stray price exists) never counts.
local function bestProfit(recipe)
  local profit, margin = recipe.profit, recipe.margin
  if isBoP(recipe.productID) then profit, margin = nil, nil end
  local shuffle, vendor = recipe.shuffleProfit, recipe.vendorProfit
  if shuffle and (not profit or shuffle > profit) then
    profit, margin = shuffle, recipe.cost > 0 and shuffle / recipe.cost or nil
  end
  if vendor and (not profit or vendor > profit) then
    profit, margin = vendor, recipe.cost > 0 and vendor / recipe.cost or nil
  end
  return profit, margin
end

-- Table filters: never bind-on-pickup items unless they can be disenchanted
-- or sold to a vendor
-- (Scan AH still searches them - they can be reagents). Recipes missing a
-- price show only with "Missing prices" ticked, whatever the other filters.
-- With "Profitable only" ticked the rest need a profit above 0, the minimum
-- profit per craft (copper) and the minimum margin (%) - both, or either
-- with db.minAny ("or") - by last known prices where that's all there is,
-- and by the best of selling, disenchanting and vendoring. Unticked, the minimums
-- are ignored.
local function passesFilters(recipe)
  if ns.recipeFilter() == "unlearned" and not recipe.unlearned then return false end
  if isBoP(recipe.productID) and not recipe.deValue and not recipe.vendorProfit then return false end
  if priceMissing(recipe) then return not db.hideIncomplete end
  -- Not listed: "Not listed" ticked shows it whatever its last known price says.
  if recipe.notListed and not db.hideUnlisted then return true end
  if not db.profitableOnly then return true end
  local minProfit, minMargin = db.minProfit, db.minMargin
  local profit, margin = bestProfit(recipe)
  if not profit or profit <= 0 then return false end
  local profitOK = not minProfit or profit >= minProfit
  local marginOK = not minMargin or (margin ~= nil and margin * 100 >= minMargin)
  if minProfit and minMargin and db.minAny then return profitOK or marginOK end
  return profitOK and marginOK
end

-- The open profession's recipes, read once and kept until the list can have
-- changed: TRADE_SKILL_* events, a trainer visit (learn levels) and the tab
-- opening all call ns.forgetRecipes() (Events.lua, Levels.lua). Reading
-- them asks the game for every recipe of the profession (hundreds, with
-- unlearned ones) and builds fresh tables for each; doing that on every
-- refresh - every price update, bag change and item info arrival, up to once
-- a second - was most of the table's cost and a steady stream of garbage.
-- Prices, stock and filters are still worked out on every refresh.
local recipeCache -- { key = profession, skill and filter, list = recipes }
local function cachedRecipes(includeUnlearned, prof, rank)
  -- A skill-up changes difficulty colours: part of the key too.
  local key = tostring(prof) .. "|" .. tostring(rank) .. (includeUnlearned and "|all" or "|learned")
  if recipeCache and recipeCache.key == key then return recipeCache.list end
  local list = readRecipes(includeUnlearned)
  for _, recipe in ipairs(list) do
    recipe.levels = ns.skillLevels(recipe)
    recipe.levelsText = ns.levelsText(recipe.levels)
  end
  -- An empty list is usually the game not having sent the recipes yet: ask again next time.
  recipeCache = #list > 0 and { key = key, list = list } or nil
  log("recipes read:", key, #list)
  return list
end

local function forgetRecipes() recipeCache = nil end
ns.forgetRecipes = forgetRecipes

-- Show recipes shown[first..] in the pooled rows. Each row sits at its
-- recipe's place in the scroll child (so the scroll bar and wheel work as
-- before) and the line at place k always uses pool slot k mod pool size, so
-- scrolling one line refills one row, not all of them. force: refill every
-- visible row (after a refresh: prices or filters changed).
local function renderRows(force)
  if not panel or not panel.scroll then return end
  local shown, rows, scroll = panel.shown or {}, panel.rows, panel.scroll
  local viewHeight = scroll:GetHeight()
  local pool = math.ceil(math.max(viewHeight, ROW_HEIGHT) / ROW_HEIGHT) + 1
  if pool ~= panel.poolSize then panel.poolSize, force = pool, true end
  -- The scroll range catches up with a shorter list a frame later: clamp.
  local offset = math.min(scroll:GetVerticalScroll(), math.max(#shown * ROW_HEIGHT - viewHeight, 0))
  local first = math.floor(math.max(offset, 0) / ROW_HEIGHT) + 1
  local last = math.min(first + pool - 1, #shown)
  local used = panel.usedSlots or {}
  panel.usedSlots = used
  for slot in pairs(used) do used[slot] = nil end
  for index = first, last do
    local slot = (index - 1) % pool + 1
    local row = rows[slot]
    if not row then
      row = createRow(panel.content)
      rows[slot] = row
    end
    used[slot] = true
    local recipe = shown[index]
    if force or row.index ~= index or row.recipe ~= recipe or not row:IsShown() then
      if row.index ~= index then
        row.index = index
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel.content, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
        row:SetPoint("RIGHT", panel.content, "RIGHT")
        row.stripe:SetShown(index % 2 == 0)
      end
      fillRow(row, recipe)
      -- A tooltip on a row that now shows another recipe follows it.
      if GameTooltip:IsOwned(row) then showRecipeTooltip(row) end
    end
  end
  for slot, row in pairs(rows) do -- pairs: after a resize the pool can have gaps
    if not used[slot] and (row:IsShown() or row.recipe) then
      row:Hide()
      row.recipe, row.index = nil, nil
    end
  end
end

-- The open profession's learned recipes by product plus what your other
-- professions and characters make (ns.withKnown), priced - for the craft
-- queue's reagent crafting. Built the first time it's needed after a refresh
-- instead of on every refresh (pricing every saved recipe of every character).
local function panelByProduct()
  if not (panel and panel.recipes) then return nil end
  if not panel.byProduct then
    local byProduct = {}
    for _, recipe in ipairs(panel.recipes) do
      -- Only learned recipes can craft reagents for the queue.
      if recipe.productID and not recipe.unlearned then byProduct[recipe.productID] = recipe end
    end
    panel.byProduct = ns.inPricePass(function() return ns.withKnown(byProduct) end)
  end
  return panel.byProduct
end
ns.panelByProduct = panelByProduct

function refresh()
  if not panel or not panel:IsVisible() then return end
  local prof, rank, maxRank = professionInfo()
  panel.title:SetText((prof or "Profession") .. " Profit" .. (rank and (GREY .. "  (" .. rank .. "/" .. maxRank .. ")|r") or ""))

  local recipes = cachedRecipes(ns.recipeFilter() ~= "learned", prof, rank)
  local canTell = ns.canTellListed() -- the same for every recipe: checked once
  local itemName = ns.itemName
  local shown = {}
  local profitable, unlearned, enchanting = 0, 0, false
  for _, recipe in ipairs(recipes) do
    -- Reagent names that hadn't loaded when the list was read.
    for _, reagent in ipairs(recipe.reagents) do
      if not reagent.name and reagent.id then reagent.name = itemName(reagent.id) end
    end
    evaluate(recipe)
    -- unlisted: none on the AH now. notListed: that, with a last known
    -- price to go by (no price at all is "Missing prices" instead).
    recipe.unlisted = ns.notListed(recipe, canTell)
    recipe.notListed = recipe.unlisted and recipe.sell ~= nil
    if passesFilters(recipe) then shown[#shown + 1] = recipe end
    if recipe.profit and recipe.profit > 0 then profitable = profitable + 1 end
    if recipe.unlearned then unlearned = unlearned + 1 end
    if recipe.isEnchant then enchanting = true end
  end
  sortRecipes(shown)
  panel.shown = shown
  panel.recipes = recipes
  panel.byProduct = nil -- prices changed: rebuilt when next needed (panelByProduct)

  local content = panel.content
  -- After moving to another window (Daylight UI's), the scroll frame can report
  -- 0 width until layout settles, leaving every row 0 px wide: re-measure here.
  local sw = panel.scroll and panel.scroll:GetWidth()
  if sw and sw > 1 then content:SetWidth(sw) end
  content:SetHeight(math.max(#shown * ROW_HEIGHT, 1))
  renderRows(true)

  -- Keep the reagent panel's Add to Queue preview current.
  if ns.popup and ns.popup:IsShown() and not ns.popup.recipe then ns.showBatch() end -- prices may have changed
  local shownText = #shown < #recipes and (", %d shown"):format(#shown) or ""
  local unlearnedText = unlearned > 0 and (" (%d unlearned)"):format(unlearned) or ""
  panel.summary:SetText(("%d recipes%s, %d profitable%s.\n%sgrey|r old price  %sblue|r not listed  %s*|r missing price")
    :format(#recipes, unlearnedText, profitable, shownText, GREY, BLUE, RED))

  for _, header in ipairs(panel.headers) do
    local arrow = ""
    if header.key == db.sortKey then arrow = db.sortDesc and " v" or " ^" end
    header.label:SetText(header.title .. arrow)
  end
  -- Enchanting is the only profession with enchant recipes.
  panel.deScanButton:SetShown(enchanting)
  updateScanButton()
end

-- Report a refresh error in chat (once per message) instead of failing silently.
-- The whole refresh is one price pass (Core.lua: each item's price read once).
do
  local refreshBody, reported = refresh, {}
  local function onError(e) return tostring(e) .. "\n" .. (debugstack and debugstack(2, 6, 0) or "") end
  refresh = function()
    ns.beginPricePass()
    local ok, err = xpcall(refreshBody, onError)
    ns.endPricePass()
    if not ok then
      local first = tostring(err):match("^[^\n]*")
      if not reported[first] then
        reported[first] = true
        print("|cffff6666ProfessionProfit refresh error:|r " .. tostring(err))
      end
      if ns.log then ns.log("refresh error:", err) end
      if ProfessionProfitDB then ProfessionProfitDB.lastRefreshError = tostring(err) end
    end
  end
end
ns.refresh = refresh

-- Bursts of events (bags, item info, profession updates) are merged into one
-- refresh, at most about once a second.
local refreshPending, lastRefresh = nil, 0
local MIN_REFRESH_GAP = 1
local function refreshSoon()
  if refreshPending or not panel or not panel:IsVisible() then return end
  refreshPending = true
  local wait = math.max(0.2, MIN_REFRESH_GAP - (GetTime() - lastRefresh))
  C_Timer.After(wait, function()
    refreshPending = nil
    lastRefresh = GetTime()
    refresh()
  end)
end
ns.refreshSoon = refreshSoon

-- Highest frame level used by anything inside the host window. Forever's
-- profession pages nest deeply, so a fixed offset above the host isn't enough.
local function maxDescendantLevel(frame, depth, ignore)
  local best = frame:GetFrameLevel()
  if (depth or 0) > 12 then return best end
  for _, child in ipairs({ frame:GetChildren() }) do
    if child ~= ignore and type(child) == "table" and child.GetFrameLevel then
      best = math.max(best, maxDescendantLevel(child, (depth or 0) + 1, ignore))
    end
  end
  return best
end

local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG" }

-- Some of Forever's profession widgets (skill bars) draw above everything
-- else in the window, so go one strata above the window, not just a level.
local function raiseAbove(host)
  if not panel then return end
  local hostStrata = host:GetFrameStrata()
  local strata = "HIGH"
  for i, name in ipairs(STRATA) do
    if name == hostStrata then strata = STRATA[math.min(i + 1, #STRATA)] end
  end
  local level = math.min(maxDescendantLevel(host, 0, panel) + 5, 9000)
  panel:SetFrameStrata(strata)
  panel:SetFrameLevel(level)
  log("panel raised: strata", strata, "level", level, "(host strata", hostStrata, ")")
end
ns.raiseAbove = raiseAbove

local function createPanel(host)
  panel = CreateFrame("Frame", "ProfessionProfitPanel", host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  ns.panel = panel
  panel:SetAllPoints(host)
  panel:SetFrameLevel(host:GetFrameLevel() + 40)
  panel.host = host
  panel:EnableMouse(true)
  if panel.SetBackdrop then
    panel:SetBackdrop({
      bgFile = "Interface\\Buttons\\WHITE8X8",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    panel:SetBackdropColor(0.07, 0.06, 0.05, 0.98)
    panel:SetBackdropBorderColor(0.6, 0.5, 0.3, 1)
  end
  panel:Hide()

  local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", closeHost)

  panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  panel.title:SetPoint("TOPLEFT", 16, -14)

  panel.scanButton = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  panel.scanButton:SetSize(90, 22)
  panel.scanButton:SetPoint("TOPRIGHT", -36, -10)
  panel.scanButton:SetScript("OnClick", function()
    log("Scan AH clicked")
    startScan()
  end)
  -- If clicks never show up in DevLog, something is covering the button.
  panel.scanButton:HookScript("OnMouseDown", function() log("Scan AH mouse down") end)
  panel.scanButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Scan AH")
    GameTooltip:AddLine("Searches the AH for every reagent and crafted item of your learned recipes, through Auctionator (results show in its Shopping tab). Prices update as they come in.", 1, 1, 1, true)
    local source = API.ActiveSource()
    if source and source.key ~= "auctionator" then
      GameTooltip:AddLine("Prices come from " .. source.name .. ", which this doesn't update: change it with the cog at the bottom left.", 1, 0.4, 0.4, true)
    end
    GameTooltip:AddLine(db.noVendor and "Vendor-sold reagents are searched too, for the craft queue's shopping list (Buy items from vendors is off). The table always uses their vendor price."
      or "Vendor-sold reagents are skipped: their vendor price is used.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  panel.scanButton:SetScript("OnLeave", GameTooltip_Hide)

  -- Top row, left of Scan AH: [x] Missing prices  [x] Not listed
  local unlistedLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  unlistedLabel:SetPoint("RIGHT", panel.scanButton, "LEFT", -14, 0)
  unlistedLabel:SetText("Not listed")
  local showUnlisted = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  showUnlisted:SetSize(22, 22)
  showUnlisted:SetPoint("RIGHT", unlistedLabel, "LEFT", -2, 0)
  showUnlisted:SetChecked(not db.hideUnlisted)
  showUnlisted:SetScript("OnClick", function(self) db.hideUnlisted = not self:GetChecked() or nil; refresh() end)
  showUnlisted:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Not listed")
    GameTooltip:AddLine("Crafted items with a last known price that nobody has listed on the AH right now (by today's Scan AH) - their price shows in " .. BLUE .. "blue|r.", 1, 1, 1, true)
    GameTooltip:AddLine("Ticked: show them whatever the other filters say, since you could list them at your own price. Unticked: filter them on their last known price like everything else.", 1, 1, 1, true)
    GameTooltip:AddLine("Items never priced on the AH are under Missing prices. Hover a recipe for its break-even listing price.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  showUnlisted:SetScript("OnLeave", GameTooltip_Hide)

  local missingLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  missingLabel:SetPoint("RIGHT", showUnlisted, "LEFT", -10, 0)
  missingLabel:SetText("Missing prices")
  local showMissing = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  showMissing:SetSize(22, 22)
  showMissing:SetPoint("RIGHT", missingLabel, "LEFT", -2, 0)
  showMissing:SetChecked(not db.hideIncomplete)
  showMissing:SetScript("OnClick", function(self) db.hideIncomplete = not self:GetChecked() or nil; refresh() end)
  showMissing:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Missing prices")
    GameTooltip:AddLine("Recipes where the crafted item or a reagent has never had an AH price (\"no price\", or a red +1? after the cost).", 1, 1, 1, true)
    GameTooltip:AddLine("Ticked: show them whatever the other filters say. Unticked: hide them.", 1, 1, 1, true)
    GameTooltip:AddLine("Prices over a week old aren't missing: the table uses the last known price (grey) and filters on it.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  showMissing:SetScript("OnLeave", GameTooltip_Hide)

  -- Learned / unlearned filter: a button that cycles All -> Learned -> Unlearned.
  local FILTERS = { { nil, "All recipes" }, { "learned", "Learned only" }, { "unlearned", "Unlearned only" } }
  local function filterIndex()
    local current = ns.recipeFilter()
    for i, f in ipairs(FILTERS) do if f[1] == current then return i end end
    return 1
  end
  local learnFilter = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
  learnFilter:SetSize(96, 20)
  learnFilter:SetPoint("RIGHT", showMissing, "LEFT", -10, 0)
  learnFilter:SetText(FILTERS[filterIndex()][2])
  learnFilter:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  learnFilter:SetScript("OnClick", function(self, button)
    local step = button == "RightButton" and #FILTERS - 1 or 1
    db.recipeFilter = FILTERS[(filterIndex() - 1 + step) % #FILTERS + 1][1]
    self:SetText(FILTERS[filterIndex()][2])
    refresh()
    self:GetScript("OnEnter")(self) -- tooltip follows the switch
  end)
  learnFilter:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Learned / unlearned recipes")
    local current = ns.recipeFilter()
    for _, f in ipairs(FILTERS) do
      local on = f[1] == current
      GameTooltip:AddLine((on and "> " or "   ") .. f[2], on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
    end
    GameTooltip:AddLine("Unlearned recipes (purple, marked \"unlearned\") are priced like the rest, to see which are worth learning. Queue them to buy their reagents; they craft once learned.", 1, 1, 1, true)
    GameTooltip:AddLine("Click for the next, right-click for the previous. Scan AH skips unlearned recipes' items on Learned only.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  learnFilter:SetScript("OnLeave", GameTooltip_Hide)

  -- Second row, right-aligned under Scan AH:
  -- [x] Profitable only  Min [ ]g [ ]s [ ]c  [ ]%   (empty = no limit)
  local function filterBox(width, unit, get, set, tipTitle, tipText)
    local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(6)
    box:SetJustifyH("CENTER")
    box:SetText(get() or "")
    local unitLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    unitLabel:SetPoint("LEFT", box, "RIGHT", 2, 0)
    unitLabel:SetText(unit)
    local function apply(self)
      set(tonumber((self:GetText():gsub(",", "."))))
      self:SetText(get() or "")
      self:ClearFocus()
      refresh()
    end
    box:SetScript("OnEnterPressed", apply)
    box:SetScript("OnEditFocusLost", apply)
    box:SetScript("OnEscapePressed", function(self) self:SetText(get() or "") self:ClearFocus() end)
    box:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:AddLine(tipTitle)
      GameTooltip:AddLine(tipText, 1, 1, 1, true)
      GameTooltip:AddLine("Applies with Profitable only ticked. Leave empty for no limit. 'Add to Queue' only queues what the table shows.", 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end)
    box:SetScript("OnLeave", GameTooltip_Hide)
    return box, unitLabel
  end

  local marginBox, pctLabel = filterBox(28, "%",
    function() return db.minMargin and tostring(db.minMargin) end,
    function(n) db.minMargin = n end,
    "Minimum margin", "Only show recipes whose profit is at least this % of their reagent cost.")
  marginBox:SetPoint("RIGHT", panel, "TOPRIGHT", -50, -42)

  -- "and" / "or" between the minimums: a word you click to switch.
  local joiner = CreateFrame("Button", nil, panel)
  joiner:SetSize(26, 20)
  -- Gaps allow for the input box border, drawn 5px left of each box.
  joiner:SetPoint("RIGHT", marginBox, "LEFT", -8, 0)
  joiner:SetNormalFontObject(GameFontNormalSmall)
  joiner:SetHighlightFontObject(GameFontHighlightSmall)
  joiner:SetDisabledFontObject(GameFontDisableSmall)
  joiner:SetText(db.minAny and "or" or "and")

  -- Minimum profit per craft in gold, silver and copper boxes (db.minProfit
  -- in copper); any of them changes the whole amount.
  local moneyBoxes = {}
  local function readMinProfit()
    local total, any = 0, false
    for _, part in ipairs(moneyBoxes) do
      local n = tonumber(part.box:GetText())
      if n then total, any = total + n * part.copper, true end
    end
    total = math.floor(total + 0.5)
    return any and total > 0 and total or nil
  end
  -- One box's share of the minimum: whole gold, or silver / copper 0-99.
  local function minProfitPart(copper)
    if not db.minProfit then return nil end
    local n = math.floor(db.minProfit / copper)
    if copper < 10000 then n = n % 100 end
    return n > 0 and tostring(n) or nil
  end
  local MONEY_TIP = "Only show recipes that make at least this much per craft (after the AH cut). 150s or 1.5g become 1g 50s."
  local anchor = joiner
  for i, part in ipairs({ { "c", 1, 26, -14 }, { "s", 100, 26, -20 }, { "g", 10000, 34, -20 } }) do
    local unit, copper, width, gap = part[1], part[2], part[3], part[4]
    local box, label = filterBox(width, unit,
      function() return minProfitPart(copper) end,
      function() db.minProfit = readMinProfit() end,
      "Minimum profit", MONEY_TIP)
    box:SetPoint("RIGHT", anchor, "LEFT", gap, 0)
    box:SetMaxLetters(copper == 10000 and 5 or 3)
    moneyBoxes[i] = { box = box, label = label, copper = copper }
    anchor = box
  end
  -- After a change, show the amount normalized in all three (150s -> 1g 50s).
  for _, part in ipairs(moneyBoxes) do
    part.box:HookScript("OnEditFocusLost", function()
      for _, other in ipairs(moneyBoxes) do
        if not other.box:HasFocus() then other.box:SetText(minProfitPart(other.copper) or "") end
      end
    end)
  end
  local minLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  minLabel:SetPoint("RIGHT", anchor, "LEFT", -11, 0)
  minLabel:SetText("Min")

  local onlyLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  onlyLabel:SetPoint("RIGHT", minLabel, "LEFT", -16, 0)
  onlyLabel:SetText("Profitable only")
  local onlyProfit = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
  onlyProfit:SetSize(22, 22)
  onlyProfit:SetPoint("RIGHT", onlyLabel, "LEFT", -2, 0)
  onlyProfit:SetChecked(db.profitableOnly)

  -- The minimums only apply with Profitable only ticked: greyed out without
  -- it. and / or only matters with both set.
  local function dimMinimums()
    local on = db.profitableOnly and true or false
    joiner:SetEnabled(on and db.minProfit ~= nil and db.minMargin ~= nil)
    joiner:SetAlpha(on and 1 or 0.4)
    local regions = { marginBox, pctLabel, minLabel }
    for _, part in ipairs(moneyBoxes) do
      regions[#regions + 1] = part.box
      regions[#regions + 1] = part.label
    end
    for _, region in ipairs(regions) do
      region:SetAlpha(on and 1 or 0.4)
      if region.SetEnabled then region:SetEnabled(on) end
      if not on and region.ClearFocus then region:ClearFocus() end
    end
  end
  joiner:SetScript("OnClick", function(self)
    db.minAny = not db.minAny or nil
    self:SetText(db.minAny and "or" or "and")
    refresh()
    self:GetScript("OnEnter")(self) -- tooltip follows the switch
  end)
  joiner:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Minimum profit " .. (db.minAny and "or" or "and") .. " margin")
    GameTooltip:AddLine(db.minAny and "or: a recipe meeting either minimum shows." or "and: a recipe must meet both minimums to show.", 1, 1, 1, true)
    GameTooltip:AddLine(self:IsEnabled() and "Click to switch." or "Set both a minimum profit and a margin (with Profitable only ticked) to choose.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  joiner:SetScript("OnLeave", GameTooltip_Hide)
  if joiner.SetMotionScriptsWhileDisabled then joiner:SetMotionScriptsWhileDisabled(true) end -- tooltip says why it's grey
  -- Filling in or clearing a minimum may enable or grey out and / or.
  marginBox:HookScript("OnEditFocusLost", function() dimMinimums() end)
  for _, part in ipairs(moneyBoxes) do part.box:HookScript("OnEditFocusLost", function() dimMinimums() end) end

  onlyProfit:SetScript("OnClick", function(self)
    db.profitableOnly = self:GetChecked() and true or false
    dimMinimums()
    refresh()
  end)
  dimMinimums()

  panel.status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.status:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -6)
  panel.status:SetPoint("RIGHT", onlyProfit, "LEFT", -8, 0)
  panel.status:SetJustifyH("LEFT")

  -- Column headers (click to sort)
  local headerRow = CreateFrame("Frame", nil, panel)
  headerRow:SetPoint("TOPLEFT", 14, -54)
  headerRow:SetPoint("TOPRIGHT", -34, -54)
  headerRow:SetHeight(20)
  headerRow.cells = {}
  panel.headers = {}
  for _, col in ipairs(COLUMNS) do
    local button = CreateFrame("Button", nil, headerRow)
    button:SetHeight(20)
    local label = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetAllPoints()
    label:SetJustifyH(col.justify)
    button.label, button.key, button.title = label, col.key, col.title
    button:SetScript("OnClick", function()
      if col.noSort then return end
      if db.sortKey == col.key then db.sortDesc = not db.sortDesc
      else db.sortKey, db.sortDesc = col.key, col.key ~= "name" end
      refresh()
    end)
    headerRow.cells[col.key] = button
    panel.headers[#panel.headers + 1] = button
  end
  layoutColumns(headerRow, headerRow)
  local line = headerRow:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(0.6, 0.5, 0.3, 0.6)
  line:SetHeight(1)
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")

  local scroll = CreateFrame("ScrollFrame", "ProfessionProfitScroll", panel, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", headerRow, "BOTTOMLEFT", 0, -2)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -34, 44) -- clear of the two-line footer
  panel.content = CreateFrame("Frame", nil, scroll)
  panel.content:SetSize(1, 1)
  scroll:SetScrollChild(panel.content)
  panel.scroll = scroll
  scroll:SetScript("OnSizeChanged", function(self, width)
    panel.content:SetWidth(width)
    renderRows() -- taller: more rows in view
  end)
  -- Scrolling (wheel, bar, or the range shrinking under a shorter list)
  -- brings other recipes into view. Hooked: the template's own handlers
  -- keep driving the scroll bar.
  scroll:HookScript("OnVerticalScroll", function() renderRows() end)
  scroll:HookScript("OnScrollRangeChanged", function() renderRows() end)
  panel.rows = {}

  -- Craft queue controls (bottom right)
  local queueBar = CreateFrame("Frame", nil, panel)
  queueBar:SetSize(424, 24)
  queueBar:SetPoint("BOTTOMRIGHT", -14, 6)
  panel.queueBar = queueBar

  local queueButton = CreateFrame("Button", nil, queueBar, "UIPanelButtonTemplate")
  queueButton:SetSize(120, 22)
  queueButton:SetPoint("RIGHT")
  queueButton:SetText("Add to Queue")
  queueButton:SetScript("OnClick", ns.queueProfitable)
  queueButton:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Add to Queue")
    GameTooltip:AddLine("Adds every recipe shown in the table (after your filters) with a positive profit to the craft queue (Qty crafts each), crafting the reagents you've chosen before (or the craft-or-buy rule picks). Adjust them afterwards in the reagent window under the queue. Recipes with incomplete prices (*) are skipped. Use + on a row to queue just that recipe.", 1, 1, 1, true)
    GameTooltip:AddLine("Use Restock off: Qty crafts of everything.", 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine("Use Restock on: enough to own each item's Restocking target - or Qty if it has none - counting bags, bank, your auctions and what's already queued.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  queueButton:SetScript("OnLeave", GameTooltip_Hide)

  local topUpLabel = queueBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  topUpLabel:SetPoint("RIGHT", queueButton, "LEFT", -8, 0)
  topUpLabel:SetText("Use Restock")
  local topUp = CreateFrame("CheckButton", nil, queueBar, "UICheckButtonTemplate")
  topUp:SetSize(22, 22)
  topUp:SetPoint("RIGHT", topUpLabel, "LEFT", -2, 0)
  topUp:SetChecked(db.queueTopUp)

  local qtyBox = CreateFrame("EditBox", nil, queueBar, "InputBoxTemplate")
  qtyBox:SetSize(42, 20)
  qtyBox:SetPoint("RIGHT", queueButton, "LEFT", -10, 0)
  qtyBox:SetAutoFocus(false)
  qtyBox:SetNumeric(true)
  qtyBox:SetMaxLetters(4)
  qtyBox:SetText(tostring(db.queueQty or 1))
  local function saveQty(self)
    local n = tonumber(self:GetText())
    if not n or n < 1 then n = 1 end
    db.queueQty = n
    self:SetText(tostring(n))
    self:ClearFocus()
  end
  qtyBox:SetScript("OnEnterPressed", saveQty)
  qtyBox:SetScript("OnEditFocusLost", saveQty)
  qtyBox:SetScript("OnEscapePressed", saveQty)
  local qtyLabel = queueBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  qtyLabel:SetPoint("RIGHT", qtyBox, "LEFT", -8, 0)
  qtyLabel:SetText("Qty")

  local restock = CreateFrame("Button", nil, queueBar, "UIPanelButtonTemplate")
  restock:SetSize(84, 22)
  restock:SetPoint("RIGHT", topUp, "LEFT", -10, 0)
  restock:SetText("Restocking")
  restock:SetScript("OnClick", function() ns.toggleTargetsWindow() end)
  restock:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Restocking")
    GameTooltip:AddLine("See and edit how many of each item Use Restock restocks to. Set new ones with \"Restock to\" after clicking + on a recipe.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  restock:SetScript("OnLeave", GameTooltip_Hide)

  -- Disenchant Scan: shown while Enchanting is open (see refresh).
  local deScan = CreateFrame("Button", nil, queueBar, "UIPanelButtonTemplate")
  deScan:SetSize(110, 22)
  deScan:SetPoint("RIGHT", restock, "LEFT", -10, 0)
  deScan:SetText("Disenchant Scan")
  deScan:SetScript("OnClick", function() ns.toggleDisenchantScan() end)
  deScan:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Disenchant Scan")
    GameTooltip:AddLine("Find gear on the AH that's worth more disenchanted than its buyout. Needs the auction house open.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  deScan:SetScript("OnLeave", GameTooltip_Hide)
  deScan:Hide()
  panel.deScanButton = deScan

  -- Qty sits beside Add to Queue and only shows with Use Restock off; Use
  -- Restock moves over when it's hidden.
  local function layoutQty()
    local useRestock = db.queueTopUp and true or false
    qtyBox:SetShown(not useRestock)
    qtyLabel:SetShown(not useRestock)
    topUpLabel:ClearAllPoints()
    topUpLabel:SetPoint("RIGHT", useRestock and queueButton or qtyLabel, "LEFT", useRestock and -8 or -12, 0)
  end
  topUp:SetScript("OnClick", function(self)
    db.queueTopUp = self:GetChecked() and true or false
    layoutQty()
  end)
  layoutQty()

  -- Bottom left: the price source menu (cog).
  local cog = CreateFrame("Button", nil, panel)
  cog:SetSize(20, 20)
  cog:SetPoint("BOTTOMLEFT", 14, 14)
  cog:SetNormalTexture("Interface\\Icons\\INV_Misc_Gear_01")
  cog:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  cog:SetScript("OnClick", function(self) ns.togglePriceSourceMenu(self) end)
  cog:SetScript("OnEnter", function(self)
    local source = API.ActiveSource()
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Price source")
    GameTooltip:AddLine(source and source.name or "None loaded - install Auctionator or TSM.", 1, 1, 1, true)
    GameTooltip:AddLine("Click to choose where prices come from.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  cog:SetScript("OnLeave", GameTooltip_Hide)
  panel.cog = cog

  panel.summary = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  panel.summary:SetPoint("BOTTOMLEFT", cog, "BOTTOMRIGHT", 8, -2)
  panel.summary:SetPoint("RIGHT", queueBar, "LEFT", -10, 0)
  panel.summary:SetJustifyH("LEFT")

  panel:SetScript("OnShow", function()
    raiseAbove(panel.host)
    queueBar:Show()
    if scroll:GetWidth() > 1 then panel.content:SetWidth(scroll:GetWidth()) end
    expandAll()
    forgetRecipes() -- opening the tab always reads the list fresh
    refresh()
    -- Re-measure once a just-moved window has laid out (nothing to re-price).
    C_Timer.After(0.05, function()
      if not panel:IsVisible() then return end
      if scroll:GetWidth() > 1 then panel.content:SetWidth(scroll:GetWidth()) end
      renderRows(true)
    end)
  end)
  -- Hooks OnShow / OnHide, so after the scripts above are set. A problem
  -- with the (secure) Disenchant button must never cost the whole tab.
  local ok, err = pcall(ns.attachDisenchantButton, panel)
  if not ok then log("Disenchant button not attached:", err) end
end
ns.createPanel = createPanel
