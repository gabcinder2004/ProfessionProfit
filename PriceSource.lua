-- ProfessionProfit: the settings menu (the settings button in the Profit
-- tab's header): the price source - Auctionator or one of TSM's prices, saved
-- in db.priceSource and handed to LibCraftProfit, which reads every price
-- from it. A font picker (db.font, Style.lua; changing it reloads the UI) is
-- commented out below for now.

local ADDON, ns = ...
local API, msg = ns.API, ns.msg
local db
ns.onInit(function(saved)
  db = saved
  if db.priceSource then API.SetPriceSource(db.priceSource) end
end)

local ROW = 26
local menu
local S = ns.S

local function choose(key)
  db.priceSource = key
  API.SetPriceSource(key) -- fires PricesUpdated: the table refreshes
  menu:Hide()
  local source = API.ActiveSource()
  msg("prices now come from " .. (source and source.name or "nothing (no price source loaded)") .. ".")
end

local function createRow(i)
  local row = CreateFrame("Button", nil, menu)
  row:SetHeight(ROW)
  row:SetPoint("TOPLEFT", 8, -38 - (i - 1) * ROW)
  row:SetPoint("RIGHT", -8, 0)
  local hl = S.shape(row, 6, S.C.raised2, "HIGHLIGHT")
  hl:SetAllPoints()
  row.check = S.icon(row, "check", 13, S.C.accent, "OVERLAY")
  row.check:SetPoint("LEFT", 8, 0)
  row.text = S.text(row, 11, "medium", S.C.text)
  row.text:SetPoint("LEFT", 28, 0)
  row.text:SetPoint("RIGHT", -6, 0)
  row:SetScript("OnClick", function(self) if self.source.available then choose(self.source.key) end end)
  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.source.name)
    GameTooltip:AddLine(self.source.description, 1, 1, 1, true)
    if not self.source.available then GameTooltip:AddLine("Not loaded.", 1, 0.5, 0.45) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end

--[==[ Font picker, off for now.
-- Fonts: each name in its own font. Picking another one reloads the
-- interface (every text and width is made with the font).
local function createFontRow(i)
  local row = CreateFrame("Button", nil, menu)
  row:SetHeight(ROW)
  row:SetPoint("RIGHT", -8, 0)
  local hl = S.shape(row, 6, S.C.raised2, "HIGHLIGHT")
  hl:SetAllPoints()
  row.check = S.icon(row, "check", 13, S.C.accent, "OVERLAY")
  row.check:SetPoint("LEFT", 8, 0)
  row.text = row:CreateFontString(nil, "OVERLAY")
  row.text:SetPoint("LEFT", 28, 0)
  row.text:SetJustifyH("LEFT")
  S.textColor(row.text, S.C.text)
  row.hint = S.text(row, 10, "medium", S.C.text3, "OVERLAY", "RIGHT")
  row.hint:SetPoint("RIGHT", -8, 0)
  row:SetScript("OnClick", function(self)
    if self.key == S.fontFamily() then menu:Hide() return end
    db.font = self.key
    ReloadUI()
  end)
  row:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(S.FONT_FAMILIES[self.key].name)
    if self.key == S.fontFamily() then
      GameTooltip:AddLine("The font in use.", 1, 1, 1, true)
    else
      GameTooltip:AddLine("Click to use it: the interface reloads.", 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)
  return row
end
]==]

local function createMenu(parent)
  menu = CreateFrame("Frame", "ProfessionProfitPriceSourceMenu", parent)
  menu:Hide()
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetClampedToScreen(true)
  menu:EnableMouse(true)
  S.panel(menu)
  local title = S.caption(menu, "Price source")
  title:SetPoint("TOPLEFT", 16, -16)
  local close = S.iconButton(menu, "close", 24, 13)
  close:SetPoint("TOPRIGHT", -6, -6)
  close:SetScript("OnClick", function() menu:Hide() end)
  menu.note = S.text(menu, 10, "medium", S.C.text3)
  menu.note:SetPoint("BOTTOMLEFT", 16, 12)
  menu.note:SetPoint("RIGHT", -16, 0)
  menu.note:SetWordWrap(true)
  menu.rows = {}
  -- Font picker, off for now:
  -- menu.fontTitle = S.caption(menu, "Font")
  -- menu.fontRows = {}
  tinsert(UISpecialFrames, menu:GetName()) -- Escape closes it
end

local function update()
  local sources = API.PriceSources()
  local chosen, active = API.GetPriceSource(), API.ActiveSource()
  for i, source in ipairs(sources) do
    local row = menu.rows[i] or createRow(i)
    menu.rows[i] = row
    row.source = source
    row.check:SetShown(active ~= nil and source.key == active.key)
    row.text:SetText(source.available and source.name or (source.name .. " (not loaded)"))
    S.textColor(row.text, source.available and S.C.text or S.C.disabled)
    row:Show()
  end
  local note
  if not active then
    note = "No price source loaded: install Auctionator or TSM."
  elseif active.key ~= chosen then
    note = "Your choice isn't loaded, so " .. active.name .. " is used."
  elseif active.key ~= "auctionator" then
    note = "Scan AH searches through Auctionator, which doesn't update TSM's prices."
  end
  menu.note:SetText(note or "")
  --[==[ Font picker, off for now: the font section under the sources.
  local y = -38 - #sources * ROW - 12
  menu.fontTitle:ClearAllPoints()
  menu.fontTitle:SetPoint("TOPLEFT", 16, y - 4)
  y = y - 22
  local current = S.fontFamily()
  for i, key in ipairs(S.FONT_ORDER) do
    local row = menu.fontRows[i] or createFontRow(i)
    menu.fontRows[i] = row
    local fam = S.FONT_FAMILIES[key]
    row.key = key
    row:SetPoint("TOPLEFT", 8, y - (i - 1) * ROW)
    row.text:SetFontObject(S.previewFont(key, 12))
    row.text:SetText(fam.name)
    S.textColor(row.text, S.C.text)
    row.hint:SetText(fam.hint)
    row.check:SetShown(key == current)
  end
  local fontsH = 34 + #S.FONT_ORDER * ROW
  ]==]
  local fontsH = 0
  menu:SetSize(250, 46 + #sources * ROW + fontsH + (note and 40 or 6))
end

-- Opens under its button when that's in the top half of the screen (the
-- header's settings button), above it otherwise.
function ns.togglePriceSourceMenu(anchor)
  if not menu then createMenu(anchor:GetParent()) end
  if menu:IsShown() then menu:Hide() return end
  update()
  menu:ClearAllPoints()
  local _, y = anchor:GetCenter()
  local top = y and UIParent:GetHeight() and (y * anchor:GetEffectiveScale() / UIParent:GetEffectiveScale()) > UIParent:GetHeight() / 2
  if top then
    menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -6)
  else
    menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4)
  end
  menu:Show()
end
