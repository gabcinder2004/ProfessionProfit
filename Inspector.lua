-- ProfessionProfit: the details panel on the right of the Profit tab: the
-- selected recipe's profit, where its sale price goes, stock, queue and
-- skill-up range, with a quantity stepper and Add to queue.

local ADDON, ns = ...
local API, S, pt = ns.API, ns.S, ns.pt
local C, H = S.C, S.H
local professionInfo, specName = ns.professionInfo, ns.specName
local db
ns.onInit(function(saved) db = saved end)

local W, PAD = 272, 16
local CW = W - PAD * 2 -- content width: the bars are this wide
local BAR_H = 8
pt.INSPECTOR_WIDTH = W

local WHITE_C = { 1, 1, 1, 1 }
local DOT = "\194\183" -- middle dot

-- A bar of coloured segments (rects), rounded at both ends by a mask.
local function createBar(parent, count)
  local bar = CreateFrame("Frame", nil, parent)
  bar:SetSize(CW, BAR_H)
  bar.mask = S.mask(bar, "mask-bar")
  bar.track = S.rect(bar, C.raised2, "ARTWORK", 0)
  bar.track:SetAllPoints()
  S.applyMask(bar.track, bar.mask)
  bar.segs = {}
  for i = 1, count do
    local t = S.rect(bar, C.text, "ARTWORK", i)
    t:SetPoint("TOP")
    t:SetPoint("BOTTOM")
    S.applyMask(t, bar.mask)
    bar.segs[i] = t
  end
  return bar
end

-- Place segment i at x..x+w (hidden when w < 1).
local function setSeg(bar, i, x, w, color)
  local t = bar.segs[i]
  if w < 1 then t:Hide() return end
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", bar, "TOPLEFT", x, 0)
  t:SetSize(w, BAR_H)
  S.tint(t, color)
end

-- A legend line: a small square, a label and an amount on the right.
local function legendRow(parent)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(CW, 22)
  r.sq = S.shape(r, 3, nil, "ARTWORK")
  r.sq:SetSize(8, 8)
  r.sq:SetPoint("LEFT", 0, 0)
  r.label = S.text(r, 11, "medium", C.text2)
  r.label:SetPoint("LEFT", r.sq, "RIGHT", 8, 0)
  r.value = S.text(r, 11, "medium", C.text, "OVERLAY", "RIGHT")
  r.value:SetPoint("RIGHT")
  return r
end

-- A line with a label on the left and a value on the right, under a hairline.
local function lineRow(parent, label)
  local r = CreateFrame("Frame", nil, parent)
  r:SetSize(CW, 32)
  local line = S.hline(r)
  line:SetPoint("TOPLEFT")
  line:SetPoint("TOPRIGHT")
  r.label = S.text(r, 11, "medium", C.text3)
  r.label:SetPoint("LEFT")
  r.label:SetText(label)
  r.value = S.text(r, 11, "medium", C.text2, "OVERLAY", "RIGHT")
  r.value:SetPoint("RIGHT")
  return r
end

local function tile(parent, caption, width)
  local t = CreateFrame("Frame", nil, parent)
  t:SetSize(width, 50)
  S.box(t, 7, C.raised, C.raisedBorder)
  t.cap = S.caption(t, caption)
  t.cap:SetPoint("TOPLEFT", 9, -9)
  t.value = S.text(t, 14, "semibold", C.text)
  t.value:SetPoint("TOPLEFT", 9, -24)
  t.value:SetPoint("RIGHT", -6, 0)
  return t
end

-- "3 days old", "Today" ... for the crafted item's AH price.
local function priceAge(recipe)
  if recipe.isEnchant then return "Enchant" end
  if not recipe.sell then return "No price" end
  if recipe.notListed then return "Not listed" end
  if recipe.productStale then return API.StaleText(recipe.productStale) end
  local days = recipe.productID and API.PriceAge(recipe.productID)
  if days == 0 then return "Today" end
  if days == 1 then return "Yesterday" end
  if days then return days .. " days old" end
  return "Unknown"
end

function ns.createInspector(panel, parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetWidth(W)
  -- Darkening downwards like the window behind it.
  local bg = S.vgradient(f, S.mix(C.side, { 1, 1, 1 }, 0.02), S.mix(C.side, { 0, 0, 0 }, 0.22), "BACKGROUND")
  bg:SetAllPoints()
  local edge = S.vline(f)
  edge:SetPoint("TOPLEFT")
  edge:SetPoint("BOTTOMLEFT")

  -- Header: the name in its skill-up colour, a line under it, open and close.
  f.close = S.iconButton(f, "close", 24, 14)
  f.close:SetPoint("TOPRIGHT", -8, -10)
  f.close:SetScript("OnClick", function() pt.select(nil) end)
  S.tooltip(f.close, function() GameTooltip:AddLine("Close details") end)
  f.open = S.iconButton(f, "open", 24, 14)
  f.open:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
  f.open:SetScript("OnClick", function() if f.recipe then pt.openRecipe(f.recipe) end end)
  S.tooltip(f.open, function()
    GameTooltip:AddLine("Open recipe")
    GameTooltip:AddLine("Show it on the Recipes tab (or double-click its row).", 1, 1, 1, true)
  end)
  f.name = S.text(f, 13, "semibold")
  f.name:SetPoint("TOPLEFT", PAD, -15)
  f.name:SetWidth(CW - 50)
  f.name:SetWordWrap(true)
  if f.name.SetMaxLines then f.name:SetMaxLines(2) end
  f.sub = S.text(f, 10, "medium", C.text3)
  f.sub:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -5)
  f.sub:SetWidth(CW)

  -- Footer: quantity and Add to queue.
  local foot = CreateFrame("Frame", nil, f)
  foot:SetPoint("BOTTOMLEFT")
  foot:SetPoint("BOTTOMRIGHT")
  foot:SetHeight(52)
  local footLine = S.hline(foot)
  footLine:SetPoint("TOPLEFT")
  footLine:SetPoint("TOPRIGHT")
  f.qty = S.stepper(foot, 1, 999, function() f.updateAddLabel() end)
  f.qty:SetPoint("LEFT", PAD, 0)
  f.add = S.button(foot, "primary", "Add 1 to queue", { width = CW - 82 - 8 })
  f.add:SetPoint("LEFT", f.qty, "RIGHT", 8, 0)
  function f.updateAddLabel()
    f.add:SetText(("Add %d to queue"):format(f.qty:GetValue()))
  end
  f.add:SetScript("OnClick", function()
    local recipe = f.recipe
    if not recipe then return end
    local n = f.qty:GetValue()
    local ok, why = ns.queueRecipe(recipe, n)
    if ok then
      if panel.toast then panel.toast(("Added %s \195\151%d to the queue"):format(recipe.name, n)) end
      f.update(recipe)
    elseif why then
      ns.msg(why)
    end
  end)
  S.tooltip(f.add, function()
    local recipe = f.recipe
    GameTooltip:AddLine("Add to queue")
    GameTooltip:AddLine("Queues this many crafts, crafting the reagents the craft-or-buy rule picks (change them in the reagent window under the queue).", 1, 1, 1, true)
    if recipe and recipe.unlearned then
      GameTooltip:AddLine("Not learned yet: its reagents go on the shopping list and it crafts once you've learned it.", 0.75, 0.75, 0.75, true)
    end
    if not (recipe and recipe.recipeID) then
      GameTooltip:AddLine("Queueing needs the Professions (K) window.", 1, 0.5, 0.45, true)
    end
  end, "ANCHOR_TOP")

  -- Body: everything between, placed top-down by update().
  local body = CreateFrame("Frame", nil, f)
  body:SetPoint("TOPLEFT", f.sub, "BOTTOMLEFT", 0, -14)
  body:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", -PAD, 0)
  f.body = body

  -- Specialization: "Requires Armorsmith. You have it."
  local spec = CreateFrame("Frame", nil, body)
  spec:SetWidth(CW)
  S.box(spec, 7)
  spec.icon = S.icon(spec, "lock", 13, nil, "OVERLAY")
  spec.icon:SetPoint("TOPLEFT", 10, -9)
  spec.text = S.text(spec, 10, "medium")
  spec.text:SetPoint("TOPLEFT", 30, -9)
  spec.text:SetWidth(CW - 40)
  spec.text:SetWordWrap(true)
  f.spec = spec

  -- Hero: profit per craft, and the margin pill.
  local hero = CreateFrame("Frame", nil, body)
  hero:SetSize(CW, 50)
  hero.sq = S.shape(hero, 3, nil, "ARTWORK")
  hero.sq:SetSize(8, 8)
  hero.sq:SetPoint("TOPLEFT", 0, -2)
  hero.cap = S.caption(hero, "")
  hero.cap:SetPoint("LEFT", hero.sq, "RIGHT", 6, 0)
  hero.value = S.text(hero, 20, "semibold")
  hero.value:SetPoint("TOPLEFT", 0, -20)
  hero.pill = CreateFrame("Frame", nil, hero)
  hero.pill:SetHeight(20)
  hero.pill:SetPoint("RIGHT", hero, "TOPRIGHT", 0, -31)
  S.box(hero.pill, 10)
  hero.pill.text = S.text(hero.pill, 10, "semibold", C.pos, "OVERLAY", "CENTER")
  hero.pill.text:SetPoint("CENTER")
  f.hero = hero

  -- Where the sale price goes: reagents | AH cut | profit (a loss in red).
  local split = CreateFrame("Frame", nil, body)
  split:SetWidth(CW)
  local splitLine = S.hline(split)
  splitLine:SetPoint("TOPLEFT")
  splitLine:SetPoint("TOPRIGHT")
  split.label = S.text(split, 11, "medium", C.text2)
  split.label:SetPoint("TOPLEFT", 0, -14)
  split.label:SetText("Sells for on the AH")
  split.value = S.text(split, 11, "medium", C.text, "OVERLAY", "RIGHT")
  split.value:SetPoint("TOPRIGHT", 0, -14)
  split.dot = S.circle(split, 6, C.blue, "OVERLAY")
  split.clock = S.icon(split, "clock", 11, C.text3, "OVERLAY")
  split.note = S.text(split, 10, "medium", C.text2)
  split.note:SetPoint("TOPLEFT", 0, -14)
  split.note:SetWidth(CW)
  split.note:SetWordWrap(true)
  split.bar = createBar(split, 5) -- reagents, cut, profit, loss, and the gaps on top
  split.bar:SetPoint("TOPLEFT", 0, -36)
  split.gaps = { S.rect(split.bar, C.side, "OVERLAY"), S.rect(split.bar, C.side, "OVERLAY") }
  for _, g in ipairs(split.gaps) do
    g:SetSize(2, BAR_H)
    S.applyMask(g, split.bar.mask)
  end
  split.rows = { legendRow(split), legendRow(split) }
  split.rows[1].label:SetText("Reagents")
  S.tint(split.rows[1].sq, C.reagents)
  split.rows[2].label:SetText("AH cut 5%")
  S.tint(split.rows[2].sq, C.cut)
  f.split = split

  f.vendor = lineRow(body, "Vendor pays instead")
  f.shuffle = lineRow(body, "Disenchants into")

  -- Tiles: in stock, queued, price age.
  local tw = math.floor((CW - 16) / 3)
  f.tiles = CreateFrame("Frame", nil, body)
  f.tiles:SetSize(CW, 50)
  f.tiles.stock = tile(f.tiles, "In stock", tw)
  f.tiles.stock:SetPoint("TOPLEFT")
  f.tiles.queued = tile(f.tiles, "Queued", tw)
  f.tiles.queued:SetPoint("LEFT", f.tiles.stock, "RIGHT", 8, 0)
  f.tiles.price = tile(f.tiles, "Price", CW - tw * 2 - 16)
  f.tiles.price:SetPoint("LEFT", f.tiles.queued, "RIGHT", 8, 0)

  -- Skill-up: the range as a bar with your skill marked on it.
  local skill = CreateFrame("Frame", nil, body)
  skill:SetSize(CW, 84)
  local skillLine = S.hline(skill)
  skillLine:SetPoint("TOPLEFT")
  skillLine:SetPoint("TOPRIGHT")
  skill.cap = S.caption(skill, "Skill-up")
  skill.cap:SetPoint("TOPLEFT", 0, -14)
  skill.line = S.text(skill, 10, "medium", C.text2, "OVERLAY", "RIGHT")
  skill.line:SetPoint("TOPRIGHT", 0, -13)
  skill.dot = S.circle(skill, 7, C.orange, "OVERLAY")
  skill.dot:SetPoint("RIGHT", skill.line, "LEFT", -6, 0)
  skill.you = S.text(skill, 9, "semibold", C.text, "OVERLAY", "CENTER")
  skill.bar = createBar(skill, 3) -- orange, yellow, green over the grey track
  skill.bar:SetPoint("TOPLEFT", 0, -50)
  skill.markEdge = S.rect(skill, C.side, "OVERLAY", 1)
  skill.markEdge:SetSize(5, 18)
  skill.mark = S.rect(skill, C.text, "OVERLAY", 2)
  skill.mark:SetSize(2, 15)
  skill.labels = {}
  for i = 1, 4 do skill.labels[i] = S.text(skill, 9, "medium", C.text3, "OVERLAY", "CENTER") end
  skill.none = S.text(skill, 10, "medium", C.text3)
  skill.none:SetPoint("TOPLEFT", 0, -36)
  skill.none:SetWidth(CW)
  skill.none:SetWordWrap(true)
  f.skill = skill

  ------------------------------------------------------------------------
  -- update(recipe): fill everything in and stack the sections.
  ------------------------------------------------------------------------

  local function place(region, y)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -y)
    region:Show()
  end

  local function markLeftOf(fs, region, gap)
    region:ClearAllPoints()
    region:SetPoint("RIGHT", fs, "RIGHT", -(S.textWidth(fs) + gap), 0)
    region:Show()
  end

  local function fillSplit(recipe)
    split.dot:Hide()
    split.clock:Hide()
    local sells = recipe.sell and recipe.sell * recipe.made
    if not sells then
      split.label:Hide()
      split.value:Hide()
      split.bar:Hide()
      split.note:SetText(recipe.isEnchant and "Enchants can't be sold on the AH."
        or "No AH price for this item yet. Scan the auction house to price it.")
      split.note:Show()
      local noteH = math.max(14, split.note:GetStringHeight() or 14)
      split.rows[1]:ClearAllPoints()
      split.rows[1]:SetPoint("TOPLEFT", 0, -(14 + noteH + 8))
      split.rows[1].value:SetText(S.money(recipe.cost) .. (recipe.missing > 0 and (H.neg .. " +" .. recipe.missing .. "?|r") or ""))
      split.rows[2]:Hide()
      split:SetHeight(14 + noteH + 8 + 22 + 6)
      return
    end
    split.note:Hide()
    split.label:Show()
    split.value:Show()
    split.value:SetText(S.money(sells))
    S.textColor(split.value, recipe.productStale and C.text3 or C.text)
    if recipe.notListed then
      markLeftOf(split.value, split.dot, 5)
    elseif recipe.productStale then
      markLeftOf(split.value, split.clock, 4)
    end
    -- Sale price = reagents + cut + profit. A loss: the bar is cost + cut,
    -- and the part the sale doesn't cover is red.
    local cut = sells * API.AH_CUT
    local bar = split.bar
    bar:Show()
    for i = 1, 5 do bar.segs[i]:Hide() end
    for _, g in ipairs(split.gaps) do g:Hide() end
    local function gap(i, x)
      local g = split.gaps[i]
      g:ClearAllPoints()
      g:SetPoint("TOPLEFT", bar, "TOPLEFT", x - 1, 0)
      g:Show()
    end
    if (recipe.profit or 0) >= 0 and sells > 0 then
      local rw = math.floor(math.min(recipe.cost / sells, 1) * CW + 0.5)
      local cw = math.floor(cut / sells * CW + 0.5)
      setSeg(bar, 1, 0, rw, C.reagents)
      setSeg(bar, 2, rw, cw, C.cut)
      setSeg(bar, 3, rw + cw, CW - rw - cw, C.pos)
      if rw > 0 then gap(1, rw) end
      if CW - rw - cw > 0 then gap(2, rw + cw) end
    else
      local total = recipe.cost + cut
      local rw = math.floor(recipe.cost / total * CW + 0.5)
      local lx = math.floor(sells / total * CW + 0.5)
      setSeg(bar, 1, 0, rw, C.reagents)
      setSeg(bar, 2, rw, CW - rw, C.cut)
      setSeg(bar, 4, lx, CW - lx, C.neg)
      gap(1, rw)
      gap(2, lx)
    end
    split.rows[1]:ClearAllPoints()
    split.rows[1]:SetPoint("TOPLEFT", 0, -50)
    split.rows[1].value:SetText(S.money(recipe.cost) .. (recipe.missing > 0 and (H.neg .. " +" .. recipe.missing .. "?|r") or ""))
    split.rows[2]:ClearAllPoints()
    split.rows[2]:SetPoint("TOPLEFT", split.rows[1], "BOTTOMLEFT", 0, 0)
    split.rows[2].value:SetText(S.money(cut))
    split.rows[2]:Show()
    split:SetHeight(50 + 44 + 6)
  end

  local function fillSkill(recipe, rank)
    local lv = recipe.levels
    local diff = recipe.diff or "unknown"
    if diff == "locked" and lv and lv.learn then
      skill.line:SetText("Learnable at " .. lv.learn)
      S.tint(skill.dot, C.neg)
    else
      skill.line:SetText(pt.DIFF_LINE[diff] or "")
      S.tint(skill.dot, pt.DIFF_COLOR[diff] or C.text3)
    end
    skill.dot:SetShown(diff ~= "unknown")
    if not (lv and rank) then
      skill.bar:Hide()
      skill.mark:Hide()
      skill.markEdge:Hide()
      skill.you:Hide()
      for _, l in ipairs(skill.labels) do l:Hide() end
      skill.none:SetText("No skill-up data for this recipe.")
      skill.none:Show()
      skill:SetHeight(60)
      return
    end
    skill.none:Hide()
    skill.bar:Show()
    -- From where it's learned (or turns yellow) to grey, plus a grey tail.
    local tail = 22
    local lo = lv.learn or lv.yellow
    local span = math.max(lv.grey - lo, 1)
    local sc = (CW - tail) / span
    local function pos(v) return math.floor((math.min(math.max(v, lo), lv.grey) - lo) * sc + 0.5) end
    local o, y, g = pos(lv.yellow), pos(lv.green), pos(lv.grey)
    setSeg(skill.bar, 1, 0, o, C.orange)
    setSeg(skill.bar, 2, o, y - o, C.yellow)
    setSeg(skill.bar, 3, y, g - y, C.barGreen)
    S.tint(skill.bar.track, C.barGrey)
    local m
    if rank >= lv.grey then m = CW - math.floor(tail / 2)
    elseif rank < lo then m = 0
    else m = pos(rank) end
    m = math.max(1, math.min(CW - 1, m))
    skill.mark:ClearAllPoints()
    skill.mark:SetPoint("CENTER", skill.bar, "LEFT", m, 0)
    skill.markEdge:ClearAllPoints()
    skill.markEdge:SetPoint("CENTER", skill.mark, "CENTER")
    skill.mark:Show()
    skill.markEdge:Show()
    skill.you:SetText("You " .. rank)
    skill.you:ClearAllPoints()
    skill.you:SetPoint("BOTTOM", skill.bar, "TOPLEFT", math.max(18, math.min(CW - 18, m)), 6)
    skill.you:Show()
    -- Level labels under the bar, skipping any too close to the last one.
    local pts, seen = {}, {}
    for _, v in ipairs({ lv.learn or false, lv.yellow, lv.green, lv.grey }) do
      if v and not seen[v] then seen[v] = true pts[#pts + 1] = v end
    end
    local last, n = -99, 0
    for _, v in ipairs(pts) do
      local x = pos(v)
      if x - last >= 22 then
        n = n + 1
        local l = skill.labels[n]
        l:SetText(tostring(v))
        l:ClearAllPoints()
        l:SetPoint("TOP", skill.bar, "BOTTOMLEFT", math.max(8, x), -5)
        l:Show()
        last = x
      end
    end
    for i = n + 1, #skill.labels do skill.labels[i]:Hide() end
    skill:SetHeight(84)
  end

  function f.update(recipe)
    f.recipe = recipe
    if not recipe then return end
    local _, rank = professionInfo()

    f.name:SetText(recipe.name)
    S.textColor(f.name, pt.DIFF_COLOR[recipe.diff] or C.text)
    f.name:SetFontObject(S.font(13, recipe.unlearned and "italic" or "semibold"))
    local sub = recipe.unlearned and "Not learned" or "Learned"
    if recipe.unlearned and recipe.levels and recipe.levels.learn then
      sub = sub .. " " .. DOT .. " learnable at " .. recipe.levels.learn
    end
    if recipe.made > 1 then sub = sub .. " " .. DOT .. " makes " .. recipe.made end
    f.sub:SetText(sub)
    f.open:SetShown(recipe.recipeID ~= nil or recipe.index ~= nil)

    local y = 0
    if recipe.spec then
      local have = not recipe.specMissing
      local text = "Requires " .. specName(recipe.spec)
      if recipe.unlearned or recipe.specMissing then
        text = text .. (have and ". You have it." or ". You don't have it.")
      end
      spec.text:SetText(text)
      if have then
        S.boxColors(spec, S.mix(C.side, WHITE_C, 0.05))
        S.textColor(spec.text, C.text2)
        S.tint(spec.icon, C.text2)
      else
        S.boxColors(spec, S.mix(C.side, C.neg, 0.1))
        S.textColor(spec.text, C.specMiss)
        S.tint(spec.icon, C.specMiss)
      end
      local h = math.max(13, spec.text:GetStringHeight() or 13) + 18
      spec:SetHeight(h)
      place(spec, y)
      y = y + h + 12
    else
      spec:Hide()
    end

    -- Hero
    local profit = recipe.profit
    hero.cap:SetText(profit and profit < 0 and "LOSS PER CRAFT" or "PROFIT PER CRAFT")
    if profit then
      local color = profit >= 0 and C.pos or C.neg
      S.tint(hero.sq, color)
      hero.value:SetText(S.money(profit) .. (recipe.incomplete and (H.text3 .. "*|r") or ""))
      S.textColor(hero.value, color)
      if recipe.margin then
        hero.pill.text:SetText(math.floor(math.abs(recipe.margin) * 100 + 0.5) .. "% margin")
        S.textColor(hero.pill.text, color)
        S.boxColors(hero.pill, S.mix(C.side, color, 0.13))
        hero.pill:SetWidth(math.floor(S.textWidth(hero.pill.text) + 18 + 0.5))
        hero.pill:Show()
      else
        hero.pill:Hide()
      end
    else
      S.tint(hero.sq, C.text3)
      hero.value:SetText(S.DASH)
      S.textColor(hero.value, C.text3)
      hero.pill:Hide()
    end
    place(hero, y)
    y = y + 50 + 8

    fillSplit(recipe)
    place(split, y)
    y = y + split:GetHeight()

    if recipe.vendorSell then
      f.vendor.value:SetText(S.money(recipe.vendorSell * recipe.made))
      place(f.vendor, y)
      y = y + 32
    else
      f.vendor:Hide()
    end
    if panel.showShuffle and recipe.deValue then
      f.shuffle.value:SetText(S.money(recipe.deValue))
      place(f.shuffle, y)
      y = y + 32
    else
      f.shuffle:Hide()
    end
    y = y + 6

    -- Tiles
    local t = f.tiles
    if recipe.stock and recipe.stock > 0 then
      t.stock.value:SetText(tostring(recipe.stock))
      S.textColor(t.stock.value, C.text)
    else
      t.stock.value:SetText(recipe.stock and "0" or S.DASH)
      S.textColor(t.stock.value, C.text3)
    end
    local queued = recipe.recipeID and ns.queuedCount and ns.queuedCount(recipe.recipeID) or 0
    t.queued.value:SetText(tostring(queued))
    S.textColor(t.queued.value, queued > 0 and C.text or C.text3)
    t.price.value:SetFontObject(S.font(11, "medium"))
    t.price.value:SetText(priceAge(recipe))
    S.textColor(t.price.value, C.text2)
    local tilesY = y
    y = y + 50 + 16

    fillSkill(recipe, rank)
    -- Too tall for the window: the tiles go first.
    local room = body:GetHeight() or 0
    if room > 0 and y + skill:GetHeight() > room then
      t:Hide()
      y = tilesY
    else
      place(t, tilesY)
    end
    place(skill, y)

    f.updateAddLabel()
    f.add:SetEnabled(recipe.recipeID ~= nil)
  end

  f:SetScript("OnSizeChanged", function() if f.recipe and f:IsShown() then f.update(f.recipe) end end)
  f:Hide()
  return f
end
