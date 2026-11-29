-- ProfessionProfit: the Profit tab's panel: header (profession, skill, AH
-- status, Scan AH), toolbar (search, recipe set, filter chips, Filters),
-- the table frame and its scroll bar, the details panel's place, and the
-- footer (counts, colour key, restock and queue). The rows themselves are
-- ProfitTable.lua's; the look is Style.lua's.

local ADDON, ns = ...
local API, S, pt = ns.API, ns.S, ns.pt
local C, H = S.C, S.H
local log, professionInfo, expandAll, closeHost, startScan = ns.log, ns.professionInfo, ns.expandAll, ns.closeHost, ns.startScan
local db
ns.onInit(function(saved)
  db = saved
  saved.hazeScan = nil -- left by a removed diagnostic
  saved.hideOtherSpecs = nil -- now the specialization filter (not saved)
end)

local HEADER_H, TOOLBAR_H, THEAD_H, FOOTER_H = 58, 46, 30, 48
local DOT = "\194\183"

local PROFESSION_ICONS = {
  Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Enchanting = "Trade_Engraving",
  Engineering = "Trade_Engineering", Leatherworking = "Trade_LeatherWorking", Tailoring = "Trade_Tailoring",
  Cooking = "INV_Misc_Food_15", ["First Aid"] = "Spell_Holy_SealOfSacrifice", Jewelcrafting = "INV_Misc_Gem_01",
  Inscription = "INV_Inscription_Tradeskill01", Mining = "Trade_Mining", Smelting = "Spell_Fire_FlameBlades",
  Fishing = "Trade_Fishing", Poisons = "Trade_BrewPoison",
}

-- The background glow's colour per profession (the accent for the rest).
local PROFESSION_TINT = {
  Alchemy = "5FC88F", Blacksmithing = "F28A48", Enchanting = "A57CF0", Engineering = "E0B04A",
  Leatherworking = "C99560", Tailoring = "D97FB4", Cooking = "EE8650", ["First Aid"] = "E0605A",
  Jewelcrafting = "52C4E6", Inscription = "6E93F5", Mining = "CF8D5B", Smelting = "E9774A",
  Fishing = "4FB3D9", Poisons = "8FCB4A",
}

-- "just now", "12 min ago", "3 h ago", "Nov 27".
local function ago(t)
  local mins = math.floor((time() - t) / 60)
  if mins < 1 then return "just now" end
  if mins < 90 then return mins .. " min ago" end
  if mins < 36 * 60 then return math.floor(mins / 60 + 0.5) .. " h ago" end
  return date("%b %d", t)
end
ns.agoText = ago

-- Give a Blizzard-template button (the secure Disenchant button) this look.
-- Cosmetic only: its textures go invisible, its scripts are untouched.
local function restyleTemplateButton(b)
  if not b or b.ppStyled then return end
  b.ppStyled = true
  for _, key in ipairs({ "Left", "Middle", "Right", "LeftSeparator", "RightSeparator" }) do
    if b[key] and b[key].SetAlpha then b[key]:SetAlpha(0) end
  end
  for _, getter in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetHighlightTexture", "GetDisabledTexture" }) do
    local t = b[getter] and b[getter](b)
    if t then t:SetAlpha(0) end
  end
  S.box(b, 6, C.raised2, C.raised2Border)
  local hl = S.shape(b, 6, { 1, 1, 1, 0.05 }, "HIGHLIGHT")
  hl:SetAllPoints()
  local font = CreateFont("ProfessionProfitTemplateButtonFont")
  font:CopyFontObject(S.font(11, "semibold"))
  font:SetTextColor(C.text[1], C.text[2], C.text[3])
  if b.SetNormalFontObject then b:SetNormalFontObject(font) end
  if b.SetHighlightFontObject then b:SetHighlightFontObject(font) end
  if b.SetDisabledFontObject then b:SetDisabledFontObject(font) end
  b:SetHeight(28)
end

local function createPanel(host)
  local panel = CreateFrame("Frame", "ProfessionProfitPanel", host)
  pt.attach(panel)
  panel:SetAllPoints(host)
  panel:SetFrameLevel(host:GetFrameLevel() + 40)
  panel.host = host
  panel:EnableMouse(true)
  S.box(panel, 0, C.win, C.line)
  panel:Hide()
  -- A crisp edge whatever is behind the window: a dark line just outside
  -- the outline, and a faint light one just inside its top.
  local outer = S.rect(panel, { 0, 0, 0, 0.55 }, "BACKGROUND", -8)
  outer:SetPoint("TOPLEFT", -1, 1)
  outer:SetPoint("BOTTOMRIGHT", 1, -1)
  local topLight = S.hline(panel, "BORDER")
  topLight:SetPoint("TOPLEFT", 1, -1)
  topLight:SetPoint("TOPRIGHT", -1, -1)
  S.tint(topLight, { 1, 1, 1, 0.06 })

  -- Background: darkening gently downwards, with the profession's colour
  -- washing down from the top edge, gone by the column headings so the
  -- table stays neutral. Two gradients (strong to faint, faint to nothing)
  -- so it eases out instead of stopping at a line. A small glow behind the
  -- icon, kept inside the header and toolbar.
  local backdrop = S.vgradient(panel, S.mix(C.win, { 1, 1, 1 }, 0.025), S.mix(C.win, { 0, 0, 0 }, 0.4), "BACKGROUND", 2)
  backdrop:SetPoint("TOPLEFT", 1, -1)
  backdrop:SetPoint("BOTTOMRIGHT", -1, 1)
  local WASH_KNEE, WASH_END = 60, HEADER_H + TOOLBAR_H + 8
  local wash1 = S.vgradient(panel, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, "BACKGROUND", 3)
  wash1:SetPoint("TOPLEFT", 1, -1)
  wash1:SetPoint("TOPRIGHT", -1, -1)
  wash1:SetHeight(WASH_KNEE - 1)
  local wash2 = S.vgradient(panel, { 0, 0, 0, 0 }, { 0, 0, 0, 0 }, "BACKGROUND", 3)
  wash2:SetPoint("TOPLEFT", 1, -WASH_KNEE)
  wash2:SetPoint("TOPRIGHT", -1, -WASH_KNEE)
  wash2:SetHeight(WASH_END - WASH_KNEE)
  local glow = S.glow(panel, "TOPLEFT", 33, HEADER_H / 2, 300, 70, nil, "BACKGROUND", 4)
  local function tintGlow(hex)
    local c = S.rgb(hex or "E7A64C")
    S.setGradient(wash1, S.alpha(c, 0.15), S.alpha(c, 0.055))
    S.setGradient(wash2, S.alpha(c, 0.055), S.alpha(c, 0))
    S.tint(glow, S.alpha(c, 0.12))
  end
  tintGlow()

  ------------------------------------------------------------------------
  -- Header
  ------------------------------------------------------------------------
  local header = CreateFrame("Frame", nil, panel)
  header:SetPoint("TOPLEFT")
  header:SetPoint("TOPRIGHT")
  header:SetHeight(HEADER_H)

  local iconFrame = CreateFrame("Frame", nil, header)
  iconFrame:SetSize(34, 34)
  iconFrame:SetPoint("LEFT", 16, 0)
  local icon = iconFrame:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
  S.applyMask(icon, S.mask(iconFrame, "mask-icon"))

  panel.title = S.text(header, 14, "semibold")
  panel.title:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 12, -2)
  local skillTrack = S.rect(header, C.raised2, "ARTWORK")
  skillTrack:SetSize(110, 4)
  skillTrack:SetPoint("TOPLEFT", iconFrame, "TOPRIGHT", 12, -24)
  local skillFill = S.rect(header, C.accent, "ARTWORK", 1)
  skillFill:SetHeight(4)
  skillFill:SetPoint("TOPLEFT", skillTrack, "TOPLEFT")
  local skillText = S.text(header, 10, "medium", C.text2)
  skillText:SetPoint("LEFT", skillTrack, "RIGHT", 8, 0)
  -- Where the (secure) Disenchant button goes for enchanters: right of the
  -- title and the skill bar, centred in the header (Disenchant.lua places it).
  local deAnchor = header:CreateTexture(nil, "BACKGROUND")
  deAnchor:SetSize(1, 28)
  deAnchor:SetColorTexture(0, 0, 0, 0)
  panel.deAnchor = deAnchor

  function panel.setProfession(prof, rank, maxRank)
    panel.title:SetText((prof or "Profession") .. "  " .. H.text3 .. "Profit|r")
    local file = prof and PROFESSION_ICONS[prof]
    icon:SetTexture(file and ("Interface\\Icons\\" .. file) or "Interface\\Icons\\INV_Misc_Coin_02")
    tintGlow(prof and PROFESSION_TINT[prof])
    if rank and maxRank and maxRank > 0 then
      skillFill:SetWidth(math.max(1, math.floor(110 * math.min(rank / maxRank, 1) + 0.5)))
      skillText:SetText(rank .. " / " .. maxRank)
      skillTrack:Show()
      skillFill:Show()
      skillText:Show()
    else
      skillTrack:Hide()
      skillFill:Hide()
      skillText:Hide()
    end
    local x = math.max(S.textWidth(panel.title), skillText:IsShown() and (110 + 8 + S.textWidth(skillText)) or 0)
    deAnchor:ClearAllPoints()
    deAnchor:SetPoint("LEFT", iconFrame, "RIGHT", 12 + math.floor(x + 0.5) + 18, 0)
  end

  local close = S.iconButton(header, "close", 28, 16)
  close:SetPoint("RIGHT", -12, 0)
  close:SetScript("OnClick", closeHost)
  S.tooltip(close, function() GameTooltip:AddLine("Close") end)

  local settings = S.iconButton(header, "sliders", 28, 16)
  settings:SetPoint("RIGHT", close, "LEFT", -2, 0)
  settings:SetScript("OnClick", function(self) ns.togglePriceSourceMenu(self) end)
  S.tooltip(settings, function()
    local source = API.ActiveSource()
    GameTooltip:AddLine("Settings")
    GameTooltip:AddLine("Prices: " .. (source and source.name or "none loaded - install Auctionator or TSM."), 1, 1, 1, true)
    -- With the font picker back (PriceSource.lua):
    -- GameTooltip:AddLine("Font: " .. S.FONT_FAMILIES[S.fontFamily()].name, 1, 1, 1, true)
    GameTooltip:AddLine("Click to choose where prices come from.", 0.7, 0.7, 0.7, true)
  end)
  panel.cog = settings

  panel.scanButton = S.button(header, "secondary", "Scan AH")
  panel.scanButton:SetPoint("RIGHT", settings, "LEFT", -10, 0)
  panel.scanButton:SetScript("OnClick", function()
    log("Scan AH clicked")
    startScan()
  end)
  -- If clicks never show up in DevLog, something is covering the button.
  panel.scanButton:HookScript("OnMouseDown", function() log("Scan AH mouse down") end)
  S.tooltip(panel.scanButton, function()
    GameTooltip:AddLine("Scan AH")
    if not ns.ahOpen() then GameTooltip:AddLine("Open the auction house to scan.", 1, 0.5, 0.45, true) end
    GameTooltip:AddLine("Searches the AH for every reagent and crafted item of this profession, through Auctionator (results show in its Shopping tab). Prices update as they come in.", 1, 1, 1, true)
    local source = API.ActiveSource()
    if source and source.key ~= "auctionator" then
      GameTooltip:AddLine("Prices come from " .. source.name .. ", which this doesn't update: change it with the settings button.", 1, 0.5, 0.45, true)
    end
    GameTooltip:AddLine(db.noVendor and "Vendor-sold reagents are searched too, for the craft queue's shopping list (Buy items from vendors is off). The table always uses their vendor price."
      or "Vendor-sold reagents are skipped: their vendor price is used.", 0.7, 0.7, 0.7, true)
  end)

  -- AH status, two lines left of Scan AH: a coloured dot and what the
  -- prices are, and a hint. Scan.lua fills it in (setScanStatus).
  local ahLine = S.text(header, 11, "medium", C.text2, "OVERLAY", "RIGHT")
  ahLine:SetPoint("BOTTOMRIGHT", panel.scanButton, "LEFT", -14, 1)
  local ahDot = S.circle(header, 7, C.warn, "OVERLAY")
  ahDot:SetPoint("RIGHT", ahLine, "LEFT", -7, 0)
  local ahHint = S.text(header, 10, "medium", C.text3, "OVERLAY", "RIGHT")
  ahHint:SetPoint("TOPRIGHT", panel.scanButton, "LEFT", -14, -4)
  panel.status = ahLine
  function panel.setScanStatus(dot, line, hint)
    S.tint(ahDot, dot or C.warn)
    ahLine:SetText(line or "")
    ahHint:SetText(hint or "")
  end

  ------------------------------------------------------------------------
  -- Toolbar
  ------------------------------------------------------------------------
  local toolbar = CreateFrame("Frame", nil, panel)
  toolbar:SetPoint("TOPLEFT", 0, -HEADER_H)
  toolbar:SetPoint("TOPRIGHT", 0, -HEADER_H)
  toolbar:SetHeight(TOOLBAR_H)

  local search = S.searchBox(toolbar, 220, "Search recipes or reagents")
  search.frame:SetPoint("LEFT", 16, 2)
  search:HookScript("OnTextChanged", function(self)
    local raw = (self:GetText() or ""):match("^%s*(.-)%s*$")
    local key = raw:lower()
    if key == (panel.searchKey or "") then return end
    local words = {}
    for word in key:gmatch("%S+") do words[#words + 1] = word end
    panel.searchKey, panel.searchRaw, panel.searchWords = key, raw, #words > 0 and words or nil
    pt.refilter(true)
  end)
  S.tooltip(search.frame, function()
    GameTooltip:AddLine("Search")
    GameTooltip:AddLine("Shows recipes whose name, crafted item, reagents or specialization contain every word you type (\"iron bar\", \"bracers\", \"armorsmith\", \"not learned\").", 1, 1, 1, true)
  end)
  search.frame:EnableMouse(true)
  search.frame:SetScript("OnMouseDown", function() search:SetFocus() end)
  panel.search = search

  local sets = S.segmented(toolbar, { { "all", "All" }, { "learned", "Learned" }, { "unlearned", "Not learned" } }, function(v)
    db.recipeFilter = v ~= "all" and v or nil
    panel.offset = 0
    pt.refresh() -- learned only reads a different list
  end)
  sets:SetPoint("LEFT", search.frame, "RIGHT", 10, 0)
  panel.sets = sets
  S.tooltip(sets, function()
    GameTooltip:AddLine("Learned / not learned")
    GameTooltip:AddLine("Not learned recipes (in italics) are priced like the rest, to see which are worth learning. Queue them to buy their reagents; they craft once learned.", 1, 1, 1, true)
    GameTooltip:AddLine("Scan AH skips them on Learned.", 0.7, 0.7, 0.7, true)
  end)

  local function chip(text, key, tip)
    local c = S.chip(toolbar, text, function(on)
      db[key] = on or nil
      pt.refilter(true)
    end)
    S.tooltip(c, function()
      GameTooltip:AddLine(text)
      GameTooltip:AddLine(tip(), 1, 1, 1, true)
    end)
    return c
  end
  panel.chips = {
    chip("Profitable", "profitableOnly", function()
      return "Only recipes that make money - by the best of selling on the AH, vendoring" ..
        (panel.showShuffle and " and disenchanting" or "") .. " - and meet the minimums in Filters."
    end),
    chip("Skill-ups", "skillUpsOnly", function()
      return "Only orange, yellow and green recipes at your skill (for ones you haven't learned: what they'd be once learned)."
    end),
  }

  -- Right side: the chips, then Filters. Left side: search, then the sets.
  local filterButton = S.button(toolbar, "tool", "Filters", { icon = "filter", padding = 11 })
  filterButton:SetPoint("RIGHT", -16, 2)
  filterButton.badge = S.badge(filterButton)
  filterButton.badge:SetPoint("LEFT", filterButton.label, "RIGHT", 6, 0)
  panel.filterButton = filterButton
  panel.chips[2]:SetPoint("RIGHT", filterButton, "LEFT", -8, 0)
  panel.chips[1]:SetPoint("RIGHT", panel.chips[2], "LEFT", -6, 0)

  -- The search box takes what's left (up to SEARCH_MAX). Narrow window:
  -- drop the set counts first, then shorten the search box to SEARCH_MIN.
  local SEARCH_MIN, SEARCH_MAX = 120, 260
  local SETS = { "all", "learned", "unlearned" }
  local function layoutToolbar()
    local width = toolbar:GetWidth() or 0
    if width <= 1 then return end
    local function room()
      local w = 16 + 10 + sets:GetWidth() + 16
      for _, c in ipairs(panel.chips) do w = w + c:GetWidth() + 6 end
      return width - (w + 2 + filterButton:GetWidth() + 16)
    end
    local counts = pt.setCounts()
    for _, v in ipairs(SETS) do sets:SetCount(v, counts[v]) end
    if room() < 180 then
      for _, v in ipairs(SETS) do sets:SetCount(v, nil) end
    end
    search.frame:SetWidth(math.floor(math.max(SEARCH_MIN, math.min(SEARCH_MAX, room()))))
  end
  toolbar:SetScript("OnSizeChanged", layoutToolbar)
  panel.layoutToolbar = layoutToolbar

  ------------------------------------------------------------------------
  -- Filters popover
  ------------------------------------------------------------------------
  -- A title, two sections (what to show, minimums) and a footer, PAD in
  -- from the edges.
  local POP_W, ROW, PAD = 304, 34, 16
  local filters = pt.createPopover(filterButton, POP_W, 292)
  filters.keepActive = function() return pt.activeFilterCount() > 0 end
  filterButton:SetScript("OnClick", function() pt.togglePopover(filters) end)

  local title = S.text(filters, 12, "semibold", C.text)
  title:SetPoint("TOPLEFT", PAD, -15)
  title:SetText("Filters")
  local close = S.iconButton(filters, "close", 22, 12)
  close:SetPoint("TOPRIGHT", -9, -9)
  close:SetScript("OnClick", function() filters:Hide() end)

  local include = S.caption(filters, "Show")
  include:SetPoint("TOPLEFT", PAD, -44)
  local function includeBox(y, label, key, tip)
    local box = S.checkbox(filters, label, function(on)
      db[key] = not on or nil
      pt.refilter(true)
    end)
    box:SetPoint("TOPLEFT", PAD, y)
    S.tooltip(box, function()
      GameTooltip:AddLine(label)
      for _, line in ipairs(tip) do GameTooltip:AddLine(line[1], line[2], line[2], line[2], true) end
    end, "ANCHOR_RIGHT")
    box.key = key
    return box
  end
  local includes = {
    includeBox(-56, "Recipes with no AH price", "hideIncomplete", {
      { "Recipes where the crafted item or a reagent has never had an AH price (a dash for the price). Ticked: shown whatever the other filters say.", 1 },
      { "Prices over a week old aren't missing: the table uses the last known price (with a clock) and filters on it.", 0.7 },
    }),
    includeBox(-82, "Items not listed right now", "hideUnlisted", {
      { "Crafted items nobody has listed on the AH today (by today's Scan AH; a blue dot before the price). Ticked: shown whatever the other filters say, since you could list them at your own price.", 1 },
      { "Hover a recipe for its break-even listing price.", 0.7 },
    }),
  }

  local sep = S.hline(filters, "ARTWORK")
  sep:SetPoint("TOPLEFT", 1, -118)
  sep:SetPoint("TOPRIGHT", -1, -118)

  -- Specialization (professions that have them): yours by default, found on
  -- the character; All; or one of them (a chip). Not saved: every session and
  -- character starts with its own (ProfitTable's specFilterSet).
  local specTitle = S.caption(filters, "Specialization")
  local specFound = S.text(filters, 10, "medium", C.text3, "OVERLAY", "RIGHT")
  local syncSpec -- below
  local specSets = S.segmented(filters, { { "mine", "Mine" }, { "all", "All" } }, function(v)
    panel.specChoice = v == "all" and "all" or nil
    syncSpec()
    pt.refilter(true)
  end)
  S.tooltip(specSets, function()
    local prof = professionInfo() or "crafter"
    GameTooltip:AddLine("Specialization")
    GameTooltip:AddLine(("Recipes any %s can make always show. Mine: plus those for your specialization. All: every specialization's. A chip: just that one's."):format(prof:lower()), 1, 1, 1, true)
    GameTooltip:AddLine("A pick lasts until you log out or reload.", 0.7, 0.7, 0.7, true)
  end, "ANCHOR_RIGHT")
  local specChips = {} -- [spec spell] = chip, made as professions need them
  local function chipFor(spec)
    local chip = specChips[spec]
    if chip then return chip end
    chip = S.chip(filters, ns.specLabel(spec) or ns.specName(spec) or "?", function(on)
      panel.specChoice = on and spec or nil -- unpicking goes back to yours
      syncSpec()
      pt.refilter(true)
    end)
    chip.spec = spec
    S.tooltip(chip, function()
      GameTooltip:AddLine(ns.specName(spec) or "?")
      GameTooltip:AddLine("Only this specialization's recipes, with those anyone can make. Click again for yours.", 1, 1, 1, true)
    end, "ANCHOR_RIGHT")
    specChips[spec] = chip
    return chip
  end
  syncSpec = function()
    local choice = panel.specChoice
    specSets:SetValue(choice == "all" and "all" or choice == nil and "mine" or nil)
    for spec, chip in pairs(specChips) do chip:SetChecked(choice == spec) end
    local mine = pt.mySpecs()
    local names = {}
    for i, spec in ipairs(mine) do names[i] = ns.specLabel(spec) or "?" end
    specFound:SetText(#names > 0 and ("yours: " .. table.concat(names, " + ")) or "none on this character")
  end
  local specSep = S.hline(filters, "ARTWORK")

  local thresholds = S.caption(filters, "Minimums")

  local ROW_H = 28
  local function rowLabel(text)
    local fs = S.text(filters, 11, "medium", C.text)
    fs:SetText(text)
    return fs
  end

  -- Min profit: gold and silver boxes (db.minProfit, copper). Empty = no limit.
  local profitLabel = rowLabel("Profit per craft")
  local goldBox = S.input(filters, { width = 54, maxLetters = 5, numeric = true, hint = "0" })
  local silverBox = S.input(filters, { width = 38, maxLetters = 2, numeric = true, hint = "0" })
  local sUnit = S.text(filters, 10, "semibold", C.silver)
  sUnit:SetText("s")
  silverBox.frame:SetPoint("RIGHT", sUnit, "LEFT", -4, 0)
  local gUnit = S.text(filters, 10, "semibold", C.gold)
  gUnit:SetText("g")
  gUnit:SetPoint("RIGHT", silverBox.frame, "LEFT", -8, 0)
  goldBox.frame:SetPoint("RIGHT", gUnit, "LEFT", -4, 0)
  local function showMinProfit()
    local m = db.minProfit
    goldBox:SetText(m and m >= 10000 and tostring(math.floor(m / 10000)) or "")
    silverBox:SetText(m and math.floor(m / 100) % 100 > 0 and tostring(math.floor(m / 100) % 100) or "")
  end
  local function readMinProfit()
    local g, s = tonumber(goldBox:GetText()), tonumber(silverBox:GetText())
    local total = (g or 0) * 10000 + (s or 0) * 100
    db.minProfit = total > 0 and total or nil
    pt.refilter(true)
  end
  for _, box in ipairs({ goldBox, silverBox }) do
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:HookScript("OnEditFocusLost", function() readMinProfit() showMinProfit() end)
    S.tooltip(box.frame, function()
      GameTooltip:AddLine("Minimum profit")
      GameTooltip:AddLine("Only recipes making at least this much per craft (after the AH cut). Empty: no limit.", 1, 1, 1, true)
    end, "ANCHOR_RIGHT")
  end

  local marginLabel = rowLabel("Margin")
  local marginBox = S.input(filters, { width = 54, maxLetters = 4, hint = "0" })
  local pct = S.text(filters, 10, "semibold", C.text3)
  pct:SetText("%")
  marginBox.frame:SetPoint("RIGHT", pct, "LEFT", -4, 0)
  local function showMinMargin() marginBox:SetText(db.minMargin and tostring(db.minMargin) or "") end
  marginBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  marginBox:HookScript("OnEditFocusLost", function(self)
    db.minMargin = tonumber(((self:GetText() or ""):gsub(",", ".")))
    showMinMargin()
    pt.refilter(true)
  end)
  S.tooltip(marginBox.frame, function()
    GameTooltip:AddLine("Minimum margin")
    GameTooltip:AddLine("Only recipes whose profit is at least this % of their reagent cost. Empty: no limit.", 1, 1, 1, true)
  end, "ANCHOR_RIGHT")
  -- Tab moves gold -> silver -> margin -> gold.
  goldBox:SetScript("OnTabPressed", function() silverBox:SetFocus() end)
  silverBox:SetScript("OnTabPressed", function() marginBox:SetFocus() end)
  marginBox:SetScript("OnTabPressed", function() goldBox:SetFocus() end)

  -- With both set: must a recipe meet both, or either?
  local needLabel = rowLabel("Must meet")
  local need = S.segmented(filters, { { "all", "Both" }, { "any", "Either" } }, function(v)
    db.minAny = v == "any" or nil
    pt.refilter(true)
  end)
  S.tooltip(need, function()
    GameTooltip:AddLine("Minimum profit and margin")
    GameTooltip:AddLine("Both: a recipe must meet both minimums. Either: meeting one is enough. Only used with both set.", 1, 1, 1, true)
  end, "ANCHOR_RIGHT")

  -- Footer: Reset on the left, Done on the right, under a line.
  local footSep = S.hline(filters, "ARTWORK")
  footSep:SetPoint("BOTTOMLEFT", 1, 52)
  footSep:SetPoint("BOTTOMRIGHT", -1, 52)
  local reset = S.button(filters, "ghost", "Reset", { height = 28, padding = 10 })
  reset:SetPoint("BOTTOMLEFT", PAD - 10, 12)
  local done = S.button(filters, "primary", "Done", { height = 28, padding = 16 })
  done:SetPoint("BOTTOMRIGHT", -PAD, 12)
  done:SetScript("OnClick", function() filters:Hide() end)

  local function layoutFilters()
    local y = -118 -- the line under Show
    local specs = panel.profSpecs or {}
    local hasSpecs = #specs > 0
    for _, el in ipairs({ specTitle, specFound, specSets, specSep }) do el:SetShown(hasSpecs) end
    for _, chip in pairs(specChips) do chip:Hide() end
    if hasSpecs then
      y = y - 16
      specTitle:ClearAllPoints()
      specTitle:SetPoint("TOPLEFT", PAD, y)
      specFound:ClearAllPoints()
      specFound:SetPoint("TOPRIGHT", -PAD, y + 1)
      y = y - 14
      specSets:ClearAllPoints()
      specSets:SetPoint("TOPLEFT", PAD, y)
      y = y - ROW_H - 8
      local x = PAD
      for _, spec in ipairs(specs) do
        local chip = chipFor(spec)
        chip:SetChecked(panel.specChoice == spec)
        local w = chip:GetWidth()
        if x > PAD and x + w > POP_W - PAD then
          x = PAD
          y = y - ROW_H - 6
        end
        chip:ClearAllPoints()
        chip:SetPoint("TOPLEFT", x, y)
        chip:Show()
        x = x + w + 6
      end
      y = y - ROW_H - 12
      specSep:ClearAllPoints()
      specSep:SetPoint("TOPLEFT", 1, y)
      specSep:SetPoint("TOPRIGHT", -1, y)
    end
    -- Minimums: the caption, then three rows ROW apart (centres).
    thresholds:ClearAllPoints()
    thresholds:SetPoint("TOPLEFT", PAD, y - 16)
    local y1 = y - 44
    local rows = { { profitLabel, sUnit }, { marginLabel, pct }, { needLabel, need } }
    for i, r in ipairs(rows) do
      local cy = y1 - (i - 1) * ROW
      r[1]:ClearAllPoints()
      r[1]:SetPoint("LEFT", filters, "TOPLEFT", PAD, cy)
      r[2]:ClearAllPoints()
      r[2]:SetPoint("RIGHT", filters, "TOPRIGHT", -PAD, cy)
    end
    filters:SetHeight(-(y1 - 2 * ROW) + 62)
  end

  local function updateReset()
    reset:SetEnabled(pt.activeFilterCount() > 0 or db.minAny ~= nil)
  end
  local function syncFilters()
    layoutFilters()
    syncSpec()
    for _, box in ipairs(includes) do box:SetChecked(not db[box.key]) end
    showMinProfit()
    showMinMargin()
    need:SetValue(db.minAny and "any" or "all")
    local both = db.minProfit ~= nil and db.minMargin ~= nil
    need:SetAlpha(both and 1 or 0.45)
    needLabel:SetAlpha(both and 1 or 0.45)
    updateReset()
  end
  reset:SetScript("OnClick", function()
    db.hideIncomplete, db.hideUnlisted, db.minProfit, db.minMargin, db.minAny = nil, nil, nil, nil, nil
    panel.specChoice = nil -- back to yours
    syncFilters()
    pt.refilter(true)
  end)
  filters:HookScript("OnShow", syncFilters)
  panel.syncFilters = syncFilters
  panel.filters, panel.filterBoxes = filters, includes
  panel.specSets, panel.specChips = specSets, specChips
  syncFilters()

  ------------------------------------------------------------------------
  -- Main area: the table, and the details panel on its right
  ------------------------------------------------------------------------
  local main = CreateFrame("Frame", nil, panel)
  main:SetPoint("TOPLEFT", 0, -(HEADER_H + TOOLBAR_H))
  main:SetPoint("BOTTOMRIGHT", 0, FOOTER_H)
  local mainLine = S.hline(main)
  mainLine:SetPoint("TOPLEFT", 1, 0)
  mainLine:SetPoint("TOPRIGHT", -1, 0)

  local inspector = ns.createInspector(panel, main)
  inspector:SetPoint("TOPRIGHT", -1, -1)
  inspector:SetPoint("BOTTOMRIGHT", -1, 0)
  panel.inspector = inspector

  local tableArea = CreateFrame("Frame", nil, main)
  tableArea:SetPoint("TOPLEFT", 1, -1)
  tableArea:SetPoint("BOTTOMRIGHT", -1, 0)

  local headerRow = CreateFrame("Frame", nil, tableArea)
  headerRow:SetPoint("TOPLEFT")
  headerRow:SetPoint("TOPRIGHT")
  headerRow:SetHeight(THEAD_H)
  local headLine = S.hline(headerRow)
  headLine:SetPoint("BOTTOMLEFT")
  headLine:SetPoint("BOTTOMRIGHT")
  panel.headerRow = headerRow

  -- Column headers: click to sort, again to flip.
  local headers = {}
  local function headerButton(col)
    local b = CreateFrame("Button", nil, headerRow)
    b:SetHeight(THEAD_H)
    b.key = col.key
    b.label = S.caption(b, col.title)
    b.arrow = S.icon(b, "down", 11, C.text, "OVERLAY")
    if col.key == "name" then
      b.label:SetPoint("LEFT", 0, 0)
      b.arrow:SetPoint("LEFT", b.label, "RIGHT", 3, 0)
    else
      b.label:SetJustifyH("RIGHT")
      b.label:SetPoint("RIGHT", 0, 0)
      b.arrow:SetPoint("RIGHT", b.label, "LEFT", -2, 0)
    end
    if not col.noSort then
      b:SetScript("OnClick", function()
        pt.sortBy(col.key)
        pt.refilter(true)
      end)
      b:SetScript("OnEnter", function(self) if db.sortKey ~= self.key then S.textColor(self.label, C.text2) end end)
      b:SetScript("OnLeave", function(self) if db.sortKey ~= self.key then S.textColor(self.label, C.text3) end end)
    end
    headers[#headers + 1] = b
    return b
  end
  panel.headerCells = {}
  for _, col in ipairs(pt.COLUMNS) do
    local b = headerButton(col)
    if col.key == "name" then
      b:SetPoint("LEFT", pt.PAD_L, 0)
      b:SetWidth(120)
    else
      panel.headerCells[col.key] = b
    end
  end
  local function updateHeaders()
    for _, b in ipairs(headers) do
      local on = b.key == db.sortKey
      S.textColor(b.label, on and C.text or C.text3)
      b.arrow:SetShown(on)
      if on then b.arrow:SetTexture(S.MEDIA .. "icon-" .. (db.sortDesc and "down" or "up") .. ".tga") end
    end
  end

  local list = CreateFrame("Frame", nil, tableArea)
  list:SetPoint("TOPLEFT", 0, -(THEAD_H + 4))
  list:SetPoint("BOTTOMRIGHT", 0, 4)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    local step = IsShiftKeyDown and IsShiftKeyDown() and (panel.visibleRows or 10) or 3
    pt.scrollTo((panel.offset or 0) - delta * step)
  end)
  list:SetScript("OnSizeChanged", function(self, width) pt.relayout(width) end)
  panel.list = list

  -- Scroll bar: a slim thumb on the right edge; drag it, or use the wheel.
  local thumb = CreateFrame("Button", nil, tableArea)
  thumb:SetWidth(6)
  thumb:SetFrameLevel(list:GetFrameLevel() + 10)
  thumb.tex = S.shape(thumb, 3, C.thumb, "ARTWORK")
  thumb.tex:SetAllPoints()
  thumb:SetScript("OnEnter", function(self) S.tint(self.tex, C.hover2) end)
  thumb:SetScript("OnLeave", function(self) if not self.dragging then S.tint(self.tex, C.thumb) end end)
  local function cursorY(self)
    local _, y = GetCursorPosition()
    return y / self:GetEffectiveScale()
  end
  thumb:SetScript("OnMouseDown", function(self)
    self.dragging, self.dragY, self.dragOffset = true, cursorY(self), panel.offset or 0
    self:SetScript("OnUpdate", function(me)
      local track = list:GetHeight() - me:GetHeight()
      if track <= 0 or (panel.maxOffset or 0) <= 0 then return end
      local dy = me.dragY - cursorY(me)
      pt.scrollTo(me.dragOffset + dy / track * panel.maxOffset)
    end)
  end)
  thumb:SetScript("OnMouseUp", function(self)
    self.dragging = nil
    self:SetScript("OnUpdate", nil)
    if not self:IsMouseOver() then S.tint(self.tex, C.thumb) end
  end)
  thumb:Hide()
  function panel.updateScrollbar()
    local total, visible = #(panel.shown or {}), panel.visibleRows or 1
    if total <= visible then thumb:Hide() return end
    local track = list:GetHeight()
    local h = math.max(28, math.floor(track * visible / total))
    local y = (track - h) * ((panel.offset or 0) / math.max(panel.maxOffset or 1, 1))
    thumb:SetHeight(h)
    thumb:SetFrameLevel(list:GetFrameLevel() + 10) -- above the rows, after the panel's been raised
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -3, -math.floor(y + 0.5))
    thumb:Show()
  end

  -- Shown instead of rows when nothing passes the search and filters.
  local empty = CreateFrame("Frame", nil, list)
  empty:SetSize(340, 110)
  empty:SetPoint("TOP", 0, -60)
  empty.title = S.text(empty, 13, "semibold", C.text, "OVERLAY", "CENTER")
  empty.title:SetPoint("TOP")
  empty.text = S.text(empty, 11, "medium", C.text2, "OVERLAY", "CENTER")
  empty.text:SetPoint("TOP", empty.title, "BOTTOM", 0, -8)
  empty.text:SetWidth(340)
  empty.text:SetWordWrap(true)
  empty.button = S.button(empty, "secondary", "Clear search and filters", { height = 26 })
  empty.button:SetPoint("TOP", empty.text, "BOTTOM", 0, -14)
  empty.button:SetScript("OnClick", function()
    panel.search:SetText("")
    db.hideIncomplete, db.hideUnlisted, db.minProfit, db.minMargin = nil, nil, nil, nil
    db.profitableOnly, db.skillUpsOnly = nil, nil
    panel.specChoice = "all"
    for _, c in ipairs(panel.chips) do c:SetChecked(false) end
    if filters:IsShown() then syncFilters() end
    if db.recipeFilter then
      db.recipeFilter = nil
      sets:SetValue("all")
      pt.refresh()
    else
      pt.refilter(true)
    end
  end)
  empty:Hide()

  -- The details panel takes the table's right side while a recipe is selected.
  function panel.showInspector(recipe)
    tableArea:ClearAllPoints()
    tableArea:SetPoint("TOPLEFT", 1, -1)
    if recipe then
      inspector:Show()
      tableArea:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMLEFT", 0, 0)
      inspector.qty:SetValue(1)
      inspector.update(recipe)
    else
      inspector:Hide()
      tableArea:SetPoint("BOTTOMRIGHT", main, "BOTTOMRIGHT", -1, 0)
    end
  end
  -- After a refresh: show the selected recipe's new numbers, or close if
  -- it's gone (another profession).
  function panel.updateInspector()
    if not panel.selectedKey then return end
    local recipe = pt.selected()
    if recipe then
      if inspector:IsShown() then inspector.update(recipe) else panel.showInspector(recipe) end
    else
      pt.select(nil)
    end
  end

  ------------------------------------------------------------------------
  -- Footer: counts and colour key; restock and queue on the right
  ------------------------------------------------------------------------
  local footer = CreateFrame("Frame", nil, panel)
  footer:SetPoint("BOTTOMLEFT")
  footer:SetPoint("BOTTOMRIGHT")
  footer:SetHeight(FOOTER_H)
  local footLine = S.hline(footer)
  footLine:SetPoint("TOPLEFT", 1, 0)
  footLine:SetPoint("TOPRIGHT", -1, 0)

  panel.counts = S.text(footer, 10, "medium", C.text2)
  panel.counts:SetPoint("LEFT", 16, 0)
  local legend = CreateFrame("Frame", nil, footer)
  legend:SetSize(260, 20)
  legend:SetPoint("LEFT", panel.counts, "RIGHT", 14, 0)
  local legendSep = S.vline(legend)
  legendSep:SetHeight(14)
  legendSep:SetPoint("LEFT")
  local function legendItem(mark, text, prev)
    local fs = S.text(legend, 10, "medium", C.text3)
    mark:SetPoint("LEFT", prev, "RIGHT", 14, 0)
    fs:SetPoint("LEFT", mark, "RIGHT", 6, 0)
    fs:SetText(text)
    return fs
  end
  local l1 = legendItem(S.circle(legend, 6, C.blue), "Not listed", legendSep)
  local l2 = legendItem(S.icon(legend, "clock", 11, C.text3), "Old price", l1)
  local dash = S.text(legend, 10, "medium", C.text3)
  dash:SetText(S.DASH)
  local l3 = legendItem(dash, "No AH price", l2)
  legend.width = function()
    return 14 * 4 + 6 * 3 + 6 + 11 + S.textWidth(dash) + S.textWidth(l1) + S.textWidth(l2) + S.textWidth(l3)
  end

  local queueButton = S.button(footer, "secondary", "Queue profitable")
  queueButton:SetPoint("RIGHT", -12, 0)
  queueButton:SetScript("OnClick", function()
    ns.queueProfitable()
    if panel.toast then panel.toast("Queued the profitable recipes shown") end
  end)
  S.tooltip(queueButton, function()
    GameTooltip:AddLine("Queue profitable")
    GameTooltip:AddLine("Adds every recipe the table shows (after your search and filters) that makes a profit to the craft queue, crafting the reagents you've chosen before (or the craft-or-buy rule picks). Recipes with incomplete prices (*) are skipped; not learned ones only on Not learned.", 1, 1, 1, true)
    GameTooltip:AddLine(db.queueTopUp and "Use restock is on: enough of each to reach its restock target - or the quantity if it has none - counting bags, bank, your auctions and what's queued."
      or "Use restock is off: the quantity beside this, of each.", 0.7, 0.7, 0.7, true)
  end, "ANCHOR_TOP")
  panel.queueButton = queueButton

  local qty = S.stepper(footer, 1, 999, function(n) db.queueQty = n end)
  S.tooltip(qty, function()
    GameTooltip:AddLine("Crafts of each")
    GameTooltip:AddLine("How many of each recipe Queue profitable adds while Use restock is off. Shift-click or the mouse wheel for steps of 5.", 1, 1, 1, true)
  end, "ANCHOR_TOP")

  local rules = S.button(footer, "ghost", "Restock rules")
  rules:SetScript("OnClick", function() ns.toggleTargetsWindow() end)
  S.tooltip(rules, function()
    GameTooltip:AddLine("Restock rules")
    GameTooltip:AddLine("See and edit how many of each item Use restock restocks to. Set new ones with \"Restock to\" after clicking + on a recipe.", 1, 1, 1, true)
  end, "ANCHOR_TOP")

  local restock = S.switch(footer, "Use restock", function(on)
    db.queueTopUp = on and true or false
    panel.layoutFooter()
  end)
  S.tooltip(restock, function()
    GameTooltip:AddLine("Use restock")
    GameTooltip:AddLine("On: Queue profitable tops each item up to its restock target. Off: it queues the same quantity of everything.", 1, 1, 1, true)
  end, "ANCHOR_TOP")

  local deScan = S.button(footer, "ghost", "Disenchant scan")
  deScan:SetScript("OnClick", function() ns.toggleDisenchantScan() end)
  S.tooltip(deScan, function()
    GameTooltip:AddLine("Disenchant scan")
    GameTooltip:AddLine("Find gear on the AH that's worth more disenchanted than its buyout. Needs the auction house open.", 1, 1, 1, true)
  end, "ANCHOR_TOP")
  deScan:Hide()
  panel.deScanButton = deScan

  function panel.layoutFooter()
    local useRestock = db.queueTopUp and true or false
    restock:SetChecked(useRestock)
    qty:SetValue(db.queueQty or 1)
    qty:SetShown(not useRestock)
    local prev = queueButton
    local function chain(f, gap)
      f:ClearAllPoints()
      f:SetPoint("RIGHT", prev, "LEFT", -(gap or 8), 0)
      prev = f
    end
    if not useRestock then chain(qty, 8) end
    chain(rules, 8)
    chain(restock, 12)
    if deScan:IsShown() then chain(deScan, 10) end
    -- The colour key goes when there's no room for it.
    local left = (prev:GetLeft() or 0) - (footer:GetLeft() or 0)
    local need = 16 + S.textWidth(panel.counts) + 14 + legend.width() + 16
    legend:SetShown(left <= 0 or need <= left)
  end
  footer:SetScript("OnSizeChanged", function() panel.layoutFooter() end)

  function panel.setEnchanting(on)
    if deScan:IsShown() == (on and true or false) then return end
    deScan:SetShown(on and true or false)
    panel.layoutFooter()
  end

  ------------------------------------------------------------------------
  -- Toast: a short confirmation above the footer.
  ------------------------------------------------------------------------
  local toast = CreateFrame("Frame", nil, panel)
  toast:SetHeight(30)
  toast:SetPoint("BOTTOM", 0, FOOTER_H + 12)
  toast:SetFrameLevel(panel:GetFrameLevel() + 30)
  S.box(toast, 14, C.toast, S.mix(C.toast, { 1, 1, 1 }, 0.12))
  toast.check = S.icon(toast, "check", 13, C.pos, "OVERLAY")
  toast.check:SetPoint("LEFT", 12, 0)
  toast.text = S.text(toast, 11, "medium", C.text)
  toast.text:SetPoint("LEFT", toast.check, "RIGHT", 7, 0)
  toast:Hide()
  local toastToken = 0
  function panel.toast(text)
    toastToken = toastToken + 1
    local mine = toastToken
    toast.text:SetText(text)
    toast:SetWidth(math.floor(S.textWidth(toast.text) + 44 + 0.5))
    toast:SetFrameLevel(panel:GetFrameLevel() + 30)
    toast:Show()
    C_Timer.After(2.4, function() if mine == toastToken then toast:Hide() end end)
  end

  ------------------------------------------------------------------------
  -- After every filter pass: counts, empty state, headers, badges.
  ------------------------------------------------------------------------
  function panel.onFiltered(shownN, total, profitable)
    local counts = shownN < total and ("%s%d|r of %d shown"):format(H.text, shownN, total) or ("%s%d|r recipes"):format(H.text, total)
    panel.counts:SetText(counts .. "  " .. DOT .. "  " .. ("%s%d|r profitable"):format(H.text, profitable))
    if shownN == 0 then
      local filtersOn = pt.activeFilterCount() > 0 or db.profitableOnly or db.skillUpsOnly or pt.specFilterSet() ~= nil
      if panel.searchWords then
        empty.title:SetText("No recipes match")
        empty.text:SetText(("Nothing matches \"%s\"%s."):format(panel.searchRaw, filtersOn and " with the current filters" or ""))
      elseif total == 0 then
        empty.title:SetText("No recipes yet")
        empty.text:SetText("The game hasn't sent this profession's recipes yet. They show as soon as it does.")
      else
        empty.title:SetText("No recipes match")
        empty.text:SetText("The current filters hide every recipe.")
      end
      empty.button:SetShown(total > 0)
      empty:Show()
    else
      empty:Hide()
    end
    updateHeaders()
    local n = pt.activeFilterCount()
    filterButton.badge:SetCount(n)
    filterButton.extraWidth = n > 0 and (filterButton.badge:GetWidth() + 6) or 0
    filterButton.label:ClearAllPoints()
    filterButton.label:SetPoint("CENTER", (filterButton.iconTex:GetWidth() + 5 - filterButton.extraWidth) / 2, 0)
    filterButton:Fit()
    filterButton:SetActive(n > 0 or filters:IsShown())
    updateReset()
    -- What Queue profitable would add (before restock targets).
    local queueable = 0
    local unlearnedSet = ns.recipeFilter() == "unlearned"
    for _, recipe in ipairs(panel.shown or {}) do
      if recipe.profit and recipe.profit > 0 and not recipe.incomplete and (not recipe.unlearned or unlearnedSet) then
        queueable = queueable + 1
      end
    end
    queueButton:SetText(("Queue profitable (%d)"):format(queueable))
    queueButton:SetEnabled(queueable > 0)
    layoutToolbar()
    panel.layoutFooter()
  end

  -- The real work of showing: on top of the window, the recipe list read
  -- fresh and priced. Only where the player can see it, and not in combat
  -- once there's something to show (it catches up when combat ends).
  local function showNow()
    if pt.inCombat() and panel.recipes then
      pt.refreshAfterCombat()
      return
    end
    expandAll()
    pt.forgetRecipes() -- opening the tab always reads the list fresh
    pt.refresh()
    -- Re-measure once a just-moved window has laid out (nothing to re-price).
    C_Timer.After(0.05, function()
      if not panel:IsVisible() then return end
      S.fixLines()
      pt.relayout(list:GetWidth())
      layoutToolbar()
      panel.layoutFooter()
    end)
  end
  -- Above everything in the window it's on, at once (never after a delay:
  -- the window's own list would show through it meanwhile), and once more
  -- when Daylight UI's opening animation has added its pieces.
  local function raise()
    if panel:IsVisible() and pt.onScreen() then ns.raiseAbove(panel.host) end
  end
  panel:SetScript("OnShow", function()
    S.fixLines() -- one-pixel lines, at the scale it's shown at now
    sets:SetValue(ns.recipeFilter() or "all")
    panel.chips[1]:SetChecked(db.profitableOnly)
    panel.chips[2]:SetChecked(db.skillUpsOnly)
    panel.layoutFooter()
    raise()
    C_Timer.After(0.4, raise)
    if pt.onScreen() then
      showNow()
    else
      -- On the game's window Daylight UI parks (when its own window closes,
      -- or in between): nothing to draw. It may be coming back on screen (a
      -- list handed back to the game's window): look again.
      C_Timer.After(0.3, function()
        if pt.onScreen() then
          raise()
          showNow()
        end
      end)
    end
  end)
  panel:SetScript("OnHide", function() pt.closePopovers() end) -- else they'd reappear with the tab

  -- Hooks OnShow / OnHide, so after the scripts above are set. A problem
  -- with the (secure) Disenchant button must never cost the whole tab.
  local ok, err = pcall(ns.attachDisenchantButton, panel)
  if not ok then log("Disenchant button not attached:", err) end
  -- It's a secure button: resizing it waits until you're out of combat.
  local function restyle()
    local done, why = pcall(restyleTemplateButton, _G.ProfessionProfitDisenchantButton)
    if not done then log("Disenchant button not restyled:", why) end
  end
  if InCombatLockdown() then
    local wait = CreateFrame("Frame")
    wait:RegisterEvent("PLAYER_REGEN_ENABLED")
    wait:SetScript("OnEvent", function(self)
      self:UnregisterAllEvents()
      restyle()
    end)
  else
    restyle()
  end
end
ns.createPanel = createPanel
