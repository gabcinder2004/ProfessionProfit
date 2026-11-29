-- ProfessionProfit: The Profit tab's recipe list - reading, pricing, filtering
-- and sorting the open profession's recipes - and the table rows.
-- The panel around it (header, toolbar, footer) is ProfitPanel.lua, the
-- details panel Inspector.lua, and the look Style.lua.

local ADDON, ns = ...
local API, S = ns.API, ns.S
local C, H = S.C, S.H
local RED, GREY = ns.RED, ns.GREY
local BLUE = "|cff6aa6f8" -- tooltip text: not listed on the AH

local log, professionInfo, isBoP, ownedAuctions, evaluate = ns.log, ns.professionInfo, ns.isBoP, ns.ownedAuctions, ns.evaluate
local readRecipes, openRecipeInUI, updateScanButton = ns.readRecipes, ns.openRecipeInUI, ns.updateScanButton
local recipeSpec, specName, specLetter, ownedSpecs = ns.recipeSpec, ns.specName, ns.specLetter, ns.ownedSpecs
local db
ns.onInit(function(saved) db = saved end)

local pt = {} -- shared with ProfitPanel.lua and Inspector.lua
ns.pt = pt
local panel -- the Profit panel (ProfitPanel.lua hands it over with pt.attach)

local ROWH = 24
pt.ROWH = ROWH

------------------------------------------------------------------------------
-- Columns and difficulty
------------------------------------------------------------------------------

-- Right of the recipe name, in order. drop: hidden in this order (1 first)
-- when the table is too narrow for a readable name. enchanter: only shown
-- while this character has Enchanting (panel.showShuffle).
local COLUMNS = {
  { key = "name",    title = "Recipe" },
  { key = "cost",    title = "Cost",      width = 70 },
  { key = "sell",    title = "Sells for", width = 80 },
  { key = "profit",  title = "Profit",    width = 98 },
  { key = "margin",  title = "Margin",    width = 50, drop = 3 },
  { key = "shuffle", title = "Shuffle",   width = 76, drop = 4, enchanter = true },
  { key = "vendor",  title = "Vendor",    width = 72, drop = 2 },
  { key = "stock",   title = "Stock",     width = 40, drop = 1 },
  { key = "queue",   title = "",          width = 22, noSort = true },
}
local GAP, PAD_L, PAD_R, NAME_MIN = 8, 14, 10, 150
pt.COLUMNS, pt.PAD_L = COLUMNS, PAD_L

-- A recipe's colour: the skill-up chance for a learned one; for an unlearned
-- one, what it would be once learned ("locked" while your skill is below the
-- level it's learned at, "unknown" without skill data).
local LEARNED_DIFF = { optimal = "orange", medium = "yellow", easy = "green", trivial = "grey" }
local function difficultyOf(recipe, skill)
  if not recipe.unlearned then return LEARNED_DIFF[recipe.difficulty] or "grey" end
  local lv = recipe.levels
  if not (lv and skill) then return "unknown" end
  if lv.learn and skill < lv.learn then return "locked" end
  if skill < lv.yellow then return "orange" end
  if skill < lv.green then return "yellow" end
  if skill < lv.grey then return "green" end
  return "grey"
end

local DIFF_COLOR = { orange = C.orange, yellow = C.yellow, green = C.green, grey = C.grey, locked = C.text3, unknown = C.text2 }
local DIFF_LINE = {
  orange = "Orange: a skill-up every craft", yellow = "Yellow: usually a skill-up", green = "Green: rarely a skill-up",
  grey = "Grey: no skill-ups", unknown = "No skill-up data",
}
pt.DIFF_COLOR, pt.DIFF_LINE = DIFF_COLOR, DIFF_LINE
local SKILL_UP = { orange = true, yellow = true, green = true }

------------------------------------------------------------------------------
-- Sorting
------------------------------------------------------------------------------

local SORT_VALUE = {
  name = function(r) return r.name end,
  stock = function(r) return r.stock end,
  cost = function(r) return r.cost end,
  sell = function(r) return r.sell and r.sell * r.made end,
  profit = function(r) return r.profit end,
  shuffle = function(r) return r.shuffleProfit end,
  vendor = function(r) return r.vendorProfit end,
  margin = function(r) return r.margin end,
}

local function sortRecipes(list)
  if not SORT_VALUE[db.sortKey] then db.sortKey, db.sortDesc = "profit", true end -- e.g. the old Skill column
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

function pt.sortBy(key)
  if db.sortKey == key then
    db.sortDesc = not db.sortDesc
  else
    db.sortKey, db.sortDesc = key, key ~= "name"
  end
end

------------------------------------------------------------------------------
-- Selection: the recipe the details panel shows (by recipe ID, or name on
-- the classic window), kept across refreshes.
------------------------------------------------------------------------------

local function recipeKey(recipe) return recipe.recipeID or recipe.name end

function pt.selected()
  if not (panel and panel.selectedKey and panel.recipes) then return nil end
  for _, recipe in ipairs(panel.recipes) do
    if recipeKey(recipe) == panel.selectedKey then return recipe end
  end
end

local renderRows -- below

function pt.select(recipe)
  local key = recipe and recipeKey(recipe) or nil
  if not panel or key == panel.selectedKey then return end
  panel.selectedKey = key
  if panel.showInspector then panel.showInspector(recipe) end
  renderRows(true)
end

-- Open a recipe on the Recipes tab.
function pt.openRecipe(recipe)
  openRecipeInUI(recipe)
  ns.showRecipesTab()
end

------------------------------------------------------------------------------
-- Row tooltip: the crafted item and the full breakdown, beside the window.
------------------------------------------------------------------------------

local function showRecipeTooltip(row)
  local recipe = row.recipe
  if not recipe then return end
  GameTooltip:SetOwner(row, "ANCHOR_NONE")
  GameTooltip:ClearAllPoints()
  local top, ptop = row:GetTop(), panel:GetTop()
  GameTooltip:SetPoint("TOPLEFT", panel, "TOPRIGHT", 6, (top and ptop) and (top - ptop) or 0)
  if recipe.link and not recipe.isEnchant then
    GameTooltip:SetHyperlink(recipe.link)
    GameTooltip:AddLine(" ")
  else
    GameTooltip:AddLine(recipe.name, 1, 1, 1)
  end
  if recipe.unlearned then
    GameTooltip:AddLine("Not learned yet - what it would make once you learn it.", 0.75, 0.75, 0.75, true)
    if recipe.spec then
      if recipe.specMissing then
        GameTooltip:AddLine("Requires " .. specName(recipe.spec) .. " - you don't have it.", 1, 0.5, 0.45, true)
      else
        GameTooltip:AddLine("Requires " .. specName(recipe.spec) .. ".", 0.85, 0.85, 0.85, true)
      end
    end
  end
  local levels = recipe.levels
  if levels then
    local _, skill = professionInfo()
    local L = ns.LEVEL_HEX
    if levels.learn then
      local short = recipe.unlearned and skill and skill < levels.learn
      local where = levels.item and (" from " .. (ns.itemName(levels.item) or "its recipe item"))
        or levels.fromTrainer and " from a trainer" or ""
      GameTooltip:AddDoubleLine("Learned at" .. where, (short and RED or ("|cff" .. L.learn)) .. levels.learn .. "|r"
        .. (short and (GREY .. " (you have " .. skill .. ")|r") or ""), 1, 1, 1, 1, 1, 1)
    else
      GameTooltip:AddDoubleLine("Learned at", GREY .. "unknown - open its trainer once|r", 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Skill-up range", ("|cff%syellow %d|r  |cff%sgreen %d|r  |cff%sgrey %d|r"):format(
      L.yellow, levels.yellow, L.green, levels.green, L.grey, levels.grey), 1, 1, 1, 1, 1, 1)
  end
  GameTooltip:AddLine("Reagents", 1, 0.82, 0)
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
  if recipe.unlisted then
    -- What it would take to list it: per item, after the AH cut.
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(BLUE .. "Not listed on the AH|r (none found in today's Scan AH)" ..
      (recipe.sell and " - its price is the last known one." or " and never seen there."), 1, 1, 1, true)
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
    GameTooltip:AddDoubleLine("Shuffle profit", API.Money(recipe.shuffleProfit), 1, 1, 1,
      recipe.shuffleProfit >= 0 and 0.36 or 0.94, recipe.shuffleProfit >= 0 and 0.79 or 0.5, recipe.shuffleProfit >= 0 and 0.54 or 0.43)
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
    end
  end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click for details, double-click to open the recipe.", 0.6, 0.6, 0.6)
  if recipe.recipeID then
    GameTooltip:AddLine("Right-click (or +) to queue it, choosing which reagents to craft.", 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
end
pt.showRecipeTooltip = showRecipeTooltip

------------------------------------------------------------------------------
-- Rows. Pooled: one per visible line, refilled as the list scrolls
-- (renderRows), so a profession of 500 recipes still makes ~20 rows.
------------------------------------------------------------------------------

-- Which columns fit in a table this wide (the name keeps NAME_MIN).
local function visibleColumns(width)
  local shown = {}
  for _, col in ipairs(COLUMNS) do shown[col.key] = not col.enchanter or (panel ~= nil and panel.showShuffle == true) end
  local function nameWidth()
    local used = PAD_L + PAD_R
    for _, col in ipairs(COLUMNS) do
      if col.width and shown[col.key] then used = used + col.width + GAP end
    end
    return width - used
  end
  for level = 1, 4 do
    if nameWidth() >= NAME_MIN then break end
    for _, col in ipairs(COLUMNS) do
      if col.drop == level then shown[col.key] = false end
    end
  end
  return shown, nameWidth()
end

-- Place a row's (or the header's) cells right to left; cells[key] are regions.
local function layoutCells(row, cells)
  local shown = panel.colShown or visibleColumns(panel.listWidth or 600)
  local right = -PAD_R
  for i = #COLUMNS, 2, -1 do
    local col = COLUMNS[i]
    local cell = cells[col.key]
    cell:ClearAllPoints()
    if shown[col.key] then
      cell:SetPoint("RIGHT", row, "RIGHT", right, 0)
      cell:SetWidth(col.width)
      cell:Show()
      right = right - col.width - GAP
    else
      cell:Hide()
    end
  end
  row.nameMax = math.max((panel.listWidth or 600) + right - PAD_L, 40)
  return right
end
pt.layoutCells = layoutCells

local function numCell(row)
  local fs = S.text(row, 12, "medium", C.text, "OVERLAY", "RIGHT")
  fs:SetHeight(ROWH)
  return fs
end

-- The + button shows on the row under the mouse and the selected one.
local function updatePlus(row)
  local show = row.recipe ~= nil and row.recipe.recipeID ~= nil and (row.isSelected or row:IsMouseOver())
  row.plus:SetShown(show and true or false)
end

local function createRow(parent)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(ROWH)
  row.selBg = S.rect(row, S.alpha(C.accent, 0.11), "BACKGROUND")
  row.selBg:SetAllPoints()
  row.selBg:Hide()
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 1, 1, 0.035)

  row.name = S.text(row, 12, "medium")
  row.name:SetPoint("LEFT", PAD_L, 0)
  -- Specialization badge ("A", "W", "Ax"...) right after the name.
  local badge = CreateFrame("Frame", nil, row)
  badge:SetSize(16, 15)
  badge:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
  badge.bg = S.shape(badge, 4, nil, "ARTWORK")
  badge.bg:SetAllPoints()
  badge.letter = S.text(badge, 9, "bold", C.specHave, "OVERLAY", "CENTER")
  badge.letter:SetPoint("CENTER", 0, 0)
  badge:EnableMouse(true)
  badge:SetScript("OnEnter", function(self)
    local recipe = row.recipe
    if not (recipe and recipe.spec) then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Requires " .. specName(recipe.spec))
    if recipe.specMissing then
      GameTooltip:AddLine("You don't have this specialization.", 1, 0.5, 0.45)
    elseif recipe.unlearned then
      GameTooltip:AddLine("You have it: you can learn this recipe.", 0.75, 0.75, 0.75)
    end
    GameTooltip:Show()
  end)
  badge:SetScript("OnLeave", GameTooltip_Hide)
  row.badge = badge

  local cells = {}
  for _, col in ipairs(COLUMNS) do
    if col.key ~= "name" and col.key ~= "queue" then cells[col.key] = numCell(row) end
  end
  -- Not listed: a blue dot before the price. Old price: a clock.
  row.dot = S.circle(row, 6, C.blue)
  row.clock = S.icon(row, "clock", 11, C.text3)

  -- + : queue it (the reagent window, to choose what to craft).
  local plus = CreateFrame("Button", nil, row)
  plus:SetSize(20, 20)
  S.box(plus, 5, C.win, S.mix(C.win, { 1, 1, 1 }, 0.14))
  plus.icon = S.icon(plus, "plus", 12, C.text2, "OVERLAY")
  plus.icon:SetPoint("CENTER")
  plus:SetScript("OnEnter", function(self)
    S.boxColors(self, C.accent, nil)
    S.tint(self.icon, C.onAccent)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Queue " .. (row.recipe and row.recipe.name or "") .. "...", 1, 1, 1)
    GameTooltip:AddLine("Choose how many and which reagents to craft.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  plus:SetScript("OnLeave", function(self)
    S.boxColors(self, C.win, S.mix(C.win, { 1, 1, 1 }, 0.14))
    S.tint(self.icon, C.text2)
    GameTooltip_Hide()
    updatePlus(row)
  end)
  plus:SetScript("OnClick", function() if row.recipe then ns.openQueuePopup(row.recipe) end end)
  plus:Hide()
  row.plus = plus
  -- The queue column's cell: a holder the button centres on.
  cells.queue = CreateFrame("Frame", nil, row)
  cells.queue:SetHeight(ROWH)
  plus:SetPoint("CENTER", cells.queue, "CENTER")
  row.cells = cells
  layoutCells(row, cells)

  row:SetScript("OnEnter", function(self)
    updatePlus(self)
    showRecipeTooltip(self)
  end)
  row:SetScript("OnLeave", function(self)
    updatePlus(self)
    GameTooltip_Hide()
  end)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    if not self.recipe then return end
    if button == "RightButton" then
      ns.openQueuePopup(self.recipe)
    else
      pt.select(self.recipe)
    end
  end)
  row:SetScript("OnDoubleClick", function(self, button)
    if self.recipe and button ~= "RightButton" then pt.openRecipe(self.recipe) end
  end)
  return row
end

local FONT_NAME, FONT_NAME_ITALIC

local function signColor(n)
  return n >= 0 and C.pos or C.neg
end

-- Right-aligned text with a marker just left of where the text starts.
local function markLeftOf(cell, region, gap)
  region:ClearAllPoints()
  region:SetPoint("RIGHT", cell, "RIGHT", -(math.min(S.textWidth(cell), cell:GetWidth()) + (gap or 5)), 0)
  region:Show()
end

local function fillRow(row, recipe)
  row.recipe = recipe
  local c = row.cells
  FONT_NAME = FONT_NAME or S.font(12, "medium")
  FONT_NAME_ITALIC = FONT_NAME_ITALIC or S.font(12, "italic")

  -- Name: coloured by skill-up chance, italic until learned, "x2" for multiples.
  row.name:SetFontObject(recipe.unlearned and FONT_NAME_ITALIC or FONT_NAME)
  row.name:SetText(recipe.name .. (recipe.made > 1 and (H.text3 .. " \195\151" .. recipe.made .. "|r") or ""))
  S.textColor(row.name, DIFF_COLOR[recipe.diff] or C.text)
  local maxW = row.nameMax - (recipe.spec and 26 or 0)
  row.name:SetWidth(math.max(math.min(S.textWidth(row.name) + 2, maxW), 20))
  if recipe.spec then
    local b = row.badge
    b.letter:SetText(specLetter(recipe.spec) or "?")
    b:SetWidth(math.max(16, math.floor(S.textWidth(b.letter) + 8 + 0.5)))
    if recipe.specMissing then
      S.tint(b.bg, S.mix(C.win, C.neg, 0.2))
      S.textColor(b.letter, C.specMiss)
    else
      S.tint(b.bg, S.mix(C.win, { 1, 1, 1 }, 0.11))
      S.textColor(b.letter, C.specHave)
    end
    b:Show()
  else
    row.badge:Hide()
  end

  -- Cost: muted when a last known (old) price is part of it.
  local cost = S.money(recipe.cost)
  if recipe.missing > 0 then cost = cost .. H.neg .. " +" .. recipe.missing .. "?|r" end
  c.cost:SetText(cost)
  S.textColor(c.cost, recipe.staleCount > 0 and C.text3 or C.text)

  -- Sells for: blue dot when nobody lists it now, a clock for an old price.
  row.dot:Hide()
  row.clock:Hide()
  if recipe.isEnchant then
    c.sell:SetText("Enchant")
    S.textColor(c.sell, C.text3)
  elseif recipe.sell then
    c.sell:SetText(S.money(recipe.sell * recipe.made))
    S.textColor(c.sell, recipe.productStale and C.text3 or C.text)
    if c.sell:IsShown() then
      if recipe.notListed then
        markLeftOf(c.sell, row.dot, 5)
      elseif recipe.productStale then
        markLeftOf(c.sell, row.clock, 4)
      end
    end
  else
    c.sell:SetText(S.DASH)
    S.textColor(c.sell, C.text3)
  end

  if recipe.profit then
    local mark = recipe.missing > 0 and (H.neg .. "*|r") or recipe.incomplete and (H.text3 .. "*|r") or ""
    c.profit:SetText(S.money(recipe.profit) .. mark)
    local color = signColor(recipe.profit)
    S.textColor(c.profit, color)
    if recipe.margin then
      c.margin:SetText(math.floor(math.abs(recipe.margin) * 100 + 0.5) .. "%")
      S.textColor(c.margin, color)
    else
      c.margin:SetText(S.DASH)
      S.textColor(c.margin, C.text3)
    end
  else
    c.profit:SetText(S.DASH)
    S.textColor(c.profit, C.text3)
    c.margin:SetText(S.DASH)
    S.textColor(c.margin, C.text3)
  end

  if recipe.shuffleProfit then
    c.shuffle:SetText(S.money(recipe.shuffleProfit) .. (recipe.shuffleIncomplete and (H.neg .. "*|r") or ""))
    S.textColor(c.shuffle, signColor(recipe.shuffleProfit))
  else
    c.shuffle:SetText(S.DASH)
    S.textColor(c.shuffle, C.text3)
  end

  if recipe.vendorProfit then
    c.vendor:SetText(S.money(recipe.vendorProfit) .. (recipe.missing > 0 and (H.neg .. "*|r") or recipe.vendorIncomplete and (H.text3 .. "*|r") or ""))
    S.textColor(c.vendor, S.alpha(signColor(recipe.vendorProfit), 0.8))
  else
    c.vendor:SetText(S.DASH)
    S.textColor(c.vendor, C.text3)
  end

  if recipe.stock and recipe.stock > 0 then
    c.stock:SetText(tostring(recipe.stock))
    S.textColor(c.stock, C.text)
  else
    c.stock:SetText("\226\128\147") -- en dash
    S.textColor(c.stock, C.text3)
  end

  row.isSelected = panel.selectedKey ~= nil and recipeKey(recipe) == panel.selectedKey
  row.selBg:SetShown(row.isSelected)
  updatePlus(row)
  row:Show()
end

------------------------------------------------------------------------------
-- Filters
------------------------------------------------------------------------------

-- No price at all for the crafted item or a reagent (an old price is
-- still a price: the last known one, shown muted).
local function priceMissing(recipe)
  return (not recipe.profit and not recipe.shuffleProfit and not recipe.vendorProfit) or recipe.missing > 0
end

-- The best of selling it on the AH, disenchanting it and selling it to a
-- vendor: profit, margin. A bind-on-pickup item can't go on the AH, so its AH
-- profit (if a stray price exists) never counts.
local function bestProfit(recipe)
  local profit, margin = recipe.profit, recipe.margin
  if isBoP(recipe.productID) then profit, margin = nil, nil end
  -- Disenchanting only counts for an enchanter (the Shuffle column's shown).
  local shuffle, vendor = panel.showShuffle and recipe.shuffleProfit or nil, recipe.vendorProfit
  if shuffle and (not profit or shuffle > profit) then
    profit, margin = shuffle, recipe.cost > 0 and shuffle / recipe.cost or nil
  end
  if vendor and (not profit or vendor > profit) then
    profit, margin = vendor, recipe.cost > 0 and vendor / recipe.cost or nil
  end
  return profit, margin
end

-- Search: every word typed must appear in the recipe's name, the item it
-- makes, one of its reagents or the specialization it needs, in any case.
-- recipe.searchText is built once and dropped when a reagent's name loads.
local function searchText(recipe)
  local text = recipe.searchText
  if not text then
    local parts = { recipe.name or "", recipe.productName or "", recipe.spec and specName(recipe.spec) or "",
      recipe.unlearned and "not learned" or "" }
    for _, reagent in ipairs(recipe.reagents) do parts[#parts + 1] = reagent.name or "" end
    text = table.concat(parts, "\n"):lower()
    recipe.searchText = text
  end
  return text
end

local function matchesSearch(recipe, words)
  local text = searchText(recipe)
  for _, word in ipairs(words) do
    if not text:find(word, 1, true) then return false end
  end
  return true
end

-- Never bind-on-pickup items unless they can be disenchanted or vendored
-- (Scan AH still searches them - they can be reagents). Recipes missing a
-- price show unless "Recipes with no AH price" is unticked, whatever the
-- other filters say; "Items not listed right now" likewise for crafted items
-- nobody lists at the moment. The specialization filter (panel.specAllowed)
-- hides recipes for other specializations. Then the chips - Profitable (a
-- profit above 0), Skill-ups (orange, yellow or green) - and the
-- minimum profit and margin from the Filters panel (both, or either with
-- db.minAny), by the best of selling, disenchanting and vendoring, by last
-- known prices where that's all there is. words: the search, as lower-case
-- words (nil when the box is empty), on top of every other filter.
local function passesFilters(recipe, words)
  if words and not matchesSearch(recipe, words) then return false end
  local set = ns.recipeFilter()
  if set == "unlearned" and not recipe.unlearned then return false end
  if set == "learned" and recipe.unlearned then return false end
  local allowed = panel.specAllowed
  if allowed and recipe.spec and not allowed[recipe.spec] then return false end
  if db.skillUpsOnly and not SKILL_UP[recipe.diff] then return false end
  local canDisenchant = panel.showShuffle and recipe.deValue
  if isBoP(recipe.productID) and not canDisenchant and not recipe.vendorProfit then return false end
  if priceMissing(recipe) then return not db.hideIncomplete end
  if recipe.notListed and not db.hideUnlisted then return true end
  local minProfit, minMargin = db.minProfit, db.minMargin
  if not db.profitableOnly and not minProfit and not minMargin then return true end
  local profit, margin = bestProfit(recipe)
  if db.profitableOnly and (not profit or profit <= 0) then return false end
  if not minProfit and not minMargin then return true end
  if not profit then return false end
  local profitOK = not minProfit or profit >= minProfit
  local marginOK = not minMargin or (margin ~= nil and margin * 100 >= minMargin)
  if minProfit and minMargin and db.minAny then return profitOK or marginOK end
  return profitOK and marginOK
end

-- The specialization filter. panel.specChoice: nil = this character's own
-- (detected: the default), "all", or one specialization spell. Not saved:
-- every session (and every character) starts with its own. Returns the set
-- of specializations whose recipes show (recipes needing none always do), or
-- nil for all of them - also when the character has none in this profession.
local function specFilterSet()
  local choice = panel.specChoice
  if choice == "all" then return nil end
  if type(choice) == "number" then return { [choice] = true } end
  local owned, mine, any = panel.ownedSpecs, {}, false
  if not owned then return nil end
  for _, spec in ipairs(panel.profSpecs or {}) do
    if owned[spec] then mine[spec], any = true, true end
  end
  return any and mine or nil
end
pt.specFilterSet = specFilterSet

-- This character's specializations in the open profession, in list order.
function pt.mySpecs()
  local list = {}
  for _, spec in ipairs(panel and panel.profSpecs or {}) do
    if panel.ownedSpecs and panel.ownedSpecs[spec] then list[#list + 1] = spec end
  end
  return list
end

-- Filters in the Filters panel that are hiding something (its badge). Not
-- the specialization filter's default (your own): only one picked by hand.
local function activeFilterCount()
  return (db.hideIncomplete and 1 or 0) + (db.hideUnlisted and 1 or 0)
    + (db.minProfit and 1 or 0) + (db.minMargin and 1 or 0)
    + ((panel and type(panel.specChoice) == "number") and 1 or 0)
end
pt.activeFilterCount = activeFilterCount

------------------------------------------------------------------------------
-- The recipe list, read once and kept until it can have changed:
-- TRADE_SKILL_* events, a trainer visit (learn levels) and the tab opening
-- all call ns.forgetRecipes() (Events.lua, Levels.lua). Reading asks the game
-- for every recipe of the profession; prices, stock and filters are still
-- worked out on every refresh.
------------------------------------------------------------------------------

local recipeCache -- { key = profession, skill and filter, list = recipes }
local setCounts = {} -- [profession] = { all, learned, unlearned }, from the last full read
local function cachedRecipes(includeUnlearned, prof, rank)
  -- A skill-up changes difficulty colours: part of the key too.
  local key = tostring(prof) .. "|" .. tostring(rank) .. (includeUnlearned and "|all" or "|learned")
  if recipeCache and recipeCache.key == key then return recipeCache.list end
  local list = readRecipes(includeUnlearned)
  local learned = 0
  for _, recipe in ipairs(list) do
    recipe.levels = ns.skillLevels(recipe)
    recipe.spec = recipeSpec(recipe.recipeID) -- Specializations.lua
    if not recipe.unlearned then learned = learned + 1 end
  end
  if prof and #list > 0 then
    local counts = setCounts[prof] or {}
    counts.learned = learned
    if includeUnlearned then counts.all, counts.unlearned = #list, #list - learned end
    setCounts[prof] = counts
  end
  -- An empty list is usually the game not having sent the recipes yet: ask again next time.
  recipeCache = #list > 0 and { key = key, list = list } or nil
  log("recipes read:", key, #list)
  return list
end

local function forgetRecipes() recipeCache = nil end
ns.forgetRecipes = forgetRecipes
pt.forgetRecipes = forgetRecipes

-- How many recipes All / Learned / Not learned would list (last known).
function pt.setCounts()
  local prof = professionInfo()
  return prof and setCounts[prof] or {}
end

------------------------------------------------------------------------------
-- Rendering: the list scrolls a whole row at a time (panel.offset rows
-- scrolled past); the scroll bar is drawn by ProfitPanel.lua.
------------------------------------------------------------------------------

function renderRows(force)
  if not panel or not panel.list then return end
  local shown, rows = panel.shown or {}, panel.rows
  local viewHeight = panel.list:GetHeight() or 0
  local visible = math.max(math.floor(viewHeight / ROWH), 1)
  local maxOffset = math.max(#shown - visible, 0)
  panel.offset = math.max(0, math.min(panel.offset or 0, maxOffset))
  panel.visibleRows, panel.maxOffset = visible, maxOffset
  for i = 1, visible do
    local row = rows[i]
    if not row then
      row = createRow(panel.list)
      row:SetPoint("TOPLEFT", panel.list, "TOPLEFT", 0, -(i - 1) * ROWH)
      row:SetPoint("RIGHT", panel.list, "RIGHT", 0, 0)
      rows[i] = row
      force = true
    end
    local recipe = shown[panel.offset + i]
    if recipe then
      if force or row.recipe ~= recipe or not row:IsShown() then
        fillRow(row, recipe)
        -- A tooltip on a row that now shows another recipe follows it.
        if GameTooltip:IsOwned(row) then showRecipeTooltip(row) end
      end
    elseif row:IsShown() or row.recipe then
      row:Hide()
      row.recipe = nil
    end
  end
  for i = visible + 1, #rows do
    if rows[i]:IsShown() or rows[i].recipe then
      rows[i]:Hide()
      rows[i].recipe = nil
    end
  end
  if panel.updateScrollbar then panel.updateScrollbar() end
end
pt.renderRows = renderRows

function pt.scrollTo(offset)
  if not panel then return end
  local new = math.max(0, math.min(math.floor(offset + 0.5), panel.maxOffset or 0))
  if new == panel.offset then return end
  panel.offset = new
  renderRows()
end

-- The table's width changed (window resized, details panel opened or closed):
-- work out which columns fit and lay every row and the header out again.
function pt.relayout(width)
  if not panel then return end
  if width and width > 1 then panel.listWidth = width end
  panel.colShown = visibleColumns(panel.listWidth or 600)
  for _, row in ipairs(panel.rows) do layoutCells(row, row.cells) end
  if panel.headerCells then layoutCells(panel.headerRow, panel.headerCells) end
  renderRows(true)
end

-- The open profession's learned recipes by product plus what your other
-- professions and characters make (ns.withKnown), priced - for the craft
-- queue's reagent crafting. Built the first time it's needed after a refresh.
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

-- Show or hide the Shuffle column as this character has Enchanting or not
-- (checked on every refresh: learning or dropping it changes it).
local function updateColumns()
  local show = (ns.isEnchanter and ns.isEnchanter()) and true or false
  if show == panel.showShuffle then return end
  panel.showShuffle = show
  if not show and db.sortKey == "shuffle" then db.sortKey, db.sortDesc = "profit", true end
  pt.relayout()
end

-- Filter, sort and show the priced recipes (panel.recipes, from refresh).
-- Changing a filter, the sort or the search only needs this - nothing is
-- priced again. resetScroll: back to the top (the list changed under you).
local function applyFilters(resetScroll)
  if not panel or not panel.recipes then return end
  local recipes, words = panel.recipes, panel.searchWords
  panel.specAllowed = specFilterSet()
  local shown, profitable = {}, 0
  for _, recipe in ipairs(recipes) do
    if passesFilters(recipe, words) then
      shown[#shown + 1] = recipe
      if recipe.profit and recipe.profit > 0 then profitable = profitable + 1 end
    end
  end
  sortRecipes(shown)
  panel.shown, panel.profitableShown = shown, profitable
  if resetScroll then panel.offset = 0 end
  renderRows(true)
  if panel.onFiltered then panel.onFiltered(#shown, #recipes, profitable) end
end

-- Can the player see the panel? Daylight UI parks the game's own profession
-- window, still running, at a tiny scale, and the panel can sit on it for a
-- while (Daylight's window closing, a list handed back to the game's
-- window): a full refresh there is work nobody sees. Not its transparency:
-- Daylight fades its window in from nothing. Unknown (not laid out yet):
-- assume it can.
local function onScreen()
  if not (panel and panel:IsVisible()) then return false end
  if ns.visibleHost and panel.host and ns.visibleHost() ~= panel.host then return false end
  local s = panel:GetEffectiveScale()
  if type(s) == "number" and s < 0.2 then return false end
  local l, r, t, b = panel:GetLeft(), panel:GetRight(), panel:GetTop(), panel:GetBottom()
  if not (l and r and t and b and type(s) == "number") then return true end
  local us = UIParent:GetEffectiveScale() or 1
  local w, h = (UIParent:GetRight() or 0) * us, (UIParent:GetTop() or 0) * us
  if w <= 0 or h <= 0 then return true end
  return r * s > 0 and l * s < w and t * s > 0 and b * s < h
end
pt.onScreen = onScreen

-- Nothing in the table can change in combat (no crafting, no auction house),
-- and a full refresh is real work: automatic refreshes wait for it to end.
local function inCombat() return (InCombatLockdown and InCombatLockdown()) and true or false end
pt.inCombat = inCombat

local function refreshBody()
  if not onScreen() then return end
  local prof, rank, maxRank = professionInfo()
  if panel.setProfession then panel.setProfession(prof, rank, maxRank) end
  updateColumns()

  local recipes = cachedRecipes(ns.recipeFilter() ~= "learned", prof, rank)
  local canTell = ns.canTellListed() -- the same for every recipe: checked once
  local itemName = ns.itemName
  local enchanting = false
  local specs = ownedSpecs() -- this character's specializations, nil: can't tell
  local mine = nil
  if specs then
    mine = {}
    for spec, has in pairs(specs) do if has then mine[spec] = true end end
  end
  panel.ownedSpecs = mine
  -- The open profession's specializations (all of them, even with only
  -- learned recipes listed), else the ones its recipes need.
  local profSpecs = ns.professionSpecs(prof)
  if #profSpecs == 0 then
    local seen = {}
    for _, recipe in ipairs(recipes) do
      if recipe.spec and not seen[recipe.spec] then
        seen[recipe.spec] = true
        profSpecs[#profSpecs + 1] = recipe.spec
      end
    end
  end
  panel.profSpecs = profSpecs
  for _, recipe in ipairs(recipes) do
    -- An unlearned recipe needing a specialization this character lacks
    -- (learning or dropping one changes it: checked on every refresh).
    recipe.specMissing = recipe.unlearned and recipe.spec and specs and not specs[recipe.spec] or nil
    recipe.diff = difficultyOf(recipe, rank)
    -- Reagent names that hadn't loaded when the list was read.
    for _, reagent in ipairs(recipe.reagents) do
      if not reagent.name and reagent.id then
        reagent.name = itemName(reagent.id)
        if reagent.name then recipe.searchText = nil end -- searchable by it now
      end
    end
    evaluate(recipe)
    -- unlisted: none on the AH now. notListed: that, with a last known
    -- price to go by (no price at all is "missing" instead).
    recipe.unlisted = ns.notListed(recipe, canTell)
    recipe.notListed = recipe.unlisted and recipe.sell ~= nil
    if recipe.isEnchant then enchanting = true end
  end
  panel.recipes = recipes
  panel.byProduct = nil -- prices changed: rebuilt when next needed (panelByProduct)
  panel.enchanting = enchanting
  applyFilters()
  if panel.updateInspector then panel.updateInspector() end

  -- Keep the reagent panel's Add to Queue preview current.
  if ns.popup and ns.popup:IsShown() and not ns.popup.recipe then ns.showBatch() end -- prices may have changed
  if panel.setEnchanting then panel.setEnchanting(enchanting) end
  updateScanButton()
end

-- Report a refresh error in chat (once per message) instead of failing silently.
local reportedErrors = {}
local function onError(e) return tostring(e) .. "\n" .. (debugstack and debugstack(2, 6, 0) or "") end
local function reportError(err)
  local first = tostring(err):match("^[^\n]*")
  if not reportedErrors[first] then
    reportedErrors[first] = true
    print("|cffff6666ProfessionProfit refresh error:|r " .. tostring(err))
  end
  if ns.log then ns.log("refresh error:", err) end
  if ProfessionProfitDB then ProfessionProfitDB.lastRefreshError = tostring(err) end
end
pt.reportError, pt.onError = reportError, onError

-- The whole refresh is one price pass (Core.lua: each item's price read once).
local lastRefresh = 0
local function refresh()
  lastRefresh = GetTime()
  ns.beginPricePass()
  local ok, err = xpcall(refreshBody, onError)
  ns.endPricePass()
  if not ok then reportError(err) end
end
ns.refresh = refresh
pt.refresh = refresh

-- Filters, sort and search: re-filter what's already priced.
local function refilter(resetScroll)
  local ok, err = xpcall(function() applyFilters(resetScroll) end, onError)
  if not ok then reportError(err) end
end
pt.refilter = refilter

-- Bursts of events (bags, item info, profession updates, crafts) are merged
-- into one refresh, at most about once a second, and only while the panel
-- can be seen (its next showing refreshes it anyway). In combat: one refresh
-- when combat ends.
local refreshPending = nil
local MIN_REFRESH_GAP = 1
local refreshSoon
local afterCombat = CreateFrame("Frame")
afterCombat:SetScript("OnEvent", function(self)
  self:UnregisterEvent("PLAYER_REGEN_ENABLED")
  self.waiting = nil
  refreshSoon()
end)
local function refreshAfterCombat()
  if afterCombat.waiting then return end
  afterCombat.waiting = true
  afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
end
pt.refreshAfterCombat = refreshAfterCombat
refreshSoon = function()
  if refreshPending or not onScreen() then return end
  if inCombat() then refreshAfterCombat() return end
  refreshPending = true
  local wait = math.max(0.2, MIN_REFRESH_GAP - (GetTime() - lastRefresh))
  C_Timer.After(wait, function()
    refreshPending = nil
    if not onScreen() then return end
    if inCombat() then refreshAfterCombat() return end
    refresh()
  end)
end
ns.refreshSoon = refreshSoon
pt.refreshSoon = refreshSoon

------------------------------------------------------------------------------
-- Staying on top of the host window
------------------------------------------------------------------------------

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

------------------------------------------------------------------------------
-- Popovers: small panels dropping down from a toolbar button (Filters, the
-- price source menu). One open at a time; a click anywhere else, the button
-- again, or the tab closing hides it.
--
-- Each is a child of UIParent with its own fixed strata, not of the panel:
-- raiseAbove() re-strata's and re-levels the panel whenever it shows, and the
-- host window (Daylight UI's) may clip or cover what's inside it. A click can
-- also reach a button as a press and a release; togglePopover ignores the
-- second.
------------------------------------------------------------------------------

local popovers = {}
local TOGGLE_GAP = 0.3 -- seconds: a second toggle this soon is the same click

local function closePopovers()
  for _, f in ipairs(popovers) do f:Hide() end
end
pt.closePopovers = closePopovers

-- point / relPoint / x / y: where it opens against its button (default:
-- below it, right edges lined up).
local function createPopover(anchor, width, height, point, relPoint, x, y)
  local f = CreateFrame("Frame", nil, UIParent)
  f:Hide()
  f:SetSize(width, height)
  f:SetPoint(point or "TOPRIGHT", anchor, relPoint or "BOTTOMRIGHT", x or 0, y or -6)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetFixedFrameStrata then f:SetFixedFrameStrata(true) end
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  S.panel(f)
  f.anchor = anchor
  f:SetScript("OnShow", function(self)
    self.openedAt = GetTime()
    -- Same size as the panel's own widgets, whatever the host window's scale.
    local mine, ui = panel:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if mine and ui and ui > 0 then self:SetScale(mine / ui) end
    S.fixLines() -- its separator lines, at that scale
    -- Close on a click outside (GLOBAL_MOUSE_DOWN, where the client has it).
    pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN")
    if self.anchor.SetActive then self.anchor:SetActive(true) end
  end)
  f:SetScript("OnHide", function(self)
    self:UnregisterAllEvents()
    if self.anchor.SetActive then self.anchor:SetActive(self.keepActive and self.keepActive() or false) end
  end)
  f:SetScript("OnEvent", function(self)
    if GetTime() - (self.openedAt or 0) < TOGGLE_GAP then return end -- the click that opened it
    if not self:IsMouseOver() and not self.anchor:IsMouseOver() then self:Hide() end
  end)
  popovers[#popovers + 1] = f
  return f
end
pt.createPopover = createPopover

local warnedHidden = false
local function togglePopover(f)
  local now = GetTime()
  if f.toggledAt and now - f.toggledAt < TOGGLE_GAP then return end
  f.toggledAt = now
  local open = not f:IsShown()
  closePopovers()
  if not open then return end
  f:Show()
  -- If something still keeps it from showing, say so once (for a bug report).
  if not f:IsVisible() and not warnedHidden then
    warnedHidden = true
    ns.msg(("the menu didn't open (strata %s, level %s, UIParent shown: %s). Please report this.")
      :format(tostring(f:GetFrameStrata()), tostring(f:GetFrameLevel()), tostring(UIParent:IsShown())))
  end
end
pt.togglePopover = togglePopover

-- ProfitPanel.lua's createPanel hands the new panel over.
function pt.attach(p)
  panel = p
  ns.panel = p
  p.rows = p.rows or {}
  p.offset = 0
end
