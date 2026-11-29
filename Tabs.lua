-- ProfessionProfit: Recipes / Profit / Queue tabs on the profession window, and attaching to it.

local ADDON, ns = ...
local RED, msg, log, isModern, baseHost = ns.RED, ns.msg, ns.log, ns.isModern, ns.baseHost
local hostFrame, hostShown, professionInfo, tabs, logEnvironment, refreshSoon = ns.hostFrame, ns.hostShown, ns.professionInfo, ns.tabs, ns.logEnvironment, ns.refreshSoon
local raiseAbove, createPanel, toggleQueueWindow, syncQueueWindow = ns.raiseAbove, ns.createPanel, ns.toggleQueueWindow, ns.syncQueueWindow

------------------------------------------------------------------------------
-- Tabs under the profession window
------------------------------------------------------------------------------

local built = false
ns.built = built
local lastError

-- Flat tabs in the Profit tab's style (Style.lua). Blizzard's tab templates
-- differ between clients and can fail silently, so don't depend on them.
-- Recipes and Profit sit in one segmented bar (like All / Learned / Not
-- learned); the selected one is the disabled one (selectTab). Queue opens a
-- window of its own, so it's a separate button on the right. SetText("Queue
-- (3)") shows the count as a badge.
local S = ns.S
local TAB_H, BAR_PAD, BAR_GAP, TAB_PAD = 26, 3, 2, 16

local function styleTab(tab)
  local C = S.C
  if tab.standalone then
    S.boxColors(tab, C.raised, C.raisedBorder)
    S.textColor(tab.label, C.text)
  elseif not tab:IsEnabled() then
    S.boxColors(tab, C.raised2, C.raised2Border)
    S.textColor(tab.label, C.text)
  else
    S.boxColors(tab, nil, nil)
    S.textColor(tab.label, C.text2)
  end
end

-- The bar behind Recipes and Profit, sized to them.
local function layoutBar()
  local bar = tabs.bar
  if not (bar and tabs[1] and tabs[2]) then return end
  bar:SetWidth(BAR_PAD * 2 + BAR_GAP + tabs[1]:GetWidth() + tabs[2]:GetWidth())
end

local function createTab(host, text, standalone)
  local C = S.C
  local tab = CreateFrame("Button", nil, host)
  tab.standalone = standalone
  tab:SetHeight(standalone and TAB_H + BAR_PAD * 2 or TAB_H)
  local radius = standalone and 8 or 6
  S.box(tab, radius)
  local hl = S.shape(tab, radius, { 1, 1, 1, 0.05 }, "HIGHLIGHT")
  hl:SetAllPoints()
  tab.label = S.text(tab, 11, "medium", C.text2, "OVERLAY", "CENTER")
  tab.badge = S.badge(tab, C.accent, C.onAccent)
  tab.badge:SetPoint("LEFT", tab.label, "RIGHT", 6, 0)
  tab.SetText = function(self, t)
    t = tostring(t or "")
    local base, n = t:match("^(.-)%s*%((%d+)%)$")
    self.label:SetText(base or t)
    self.badge:SetCount(tonumber(n))
    -- Label (and badge) centred, TAB_PAD either side.
    local extra = self.badge:IsShown() and (self.badge:GetWidth() + 6) or 0
    local w = S.textWidth(self.label) + extra
    self.label:ClearAllPoints()
    self.label:SetPoint("CENTER", -extra / 2, 0)
    self:SetWidth(math.max(math.floor(w + TAB_PAD * 2 + 0.5), 72))
    layoutBar()
  end
  tab:HookScript("OnEnable", styleTab)
  tab:HookScript("OnDisable", styleTab)
  if tab.SetMotionScriptsWhileDisabled then tab:SetMotionScriptsWhileDisabled(true) end
  tab:SetText(text)
  tab:SetFrameLevel(host:GetFrameLevel() + 45)
  styleTab(tab)
  return tab
end

-- Where the tabs go on a host window: the bar (Recipes, Profit) under its
-- bottom-left corner, Queue under its bottom-right.
local function placeTabs(host)
  local bar = tabs.bar
  bar:SetParent(host)
  bar:SetFrameLevel(host:GetFrameLevel() + 44)
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 16, -6)
  for i, tab in ipairs(tabs) do
    tab:SetParent(i == 3 and host or bar)
    tab:SetFrameLevel(host:GetFrameLevel() + 45)
    tab:ClearAllPoints()
  end
  tabs[1]:SetPoint("LEFT", bar, "LEFT", BAR_PAD, 0)
  tabs[2]:SetPoint("LEFT", tabs[1], "RIGHT", BAR_GAP, 0)
  if tabs[3] then tabs[3]:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", -16, -6) end
  layoutBar()
end

local function selectTab(id)
  for i = 1, 2 do
    -- Highlight the active tab by locking it pushed/disabled-looking.
    if tabs[i] then tabs[i]:SetEnabled(i ~= id) end
  end
  ns.panel:SetShown(id == 2)
end
ns.selectTab = selectTab

-- Used by the Profit table: clicking a row opens that recipe on the Recipes tab.
function ns.showRecipesTab() selectTab(1) end

-- Move the panel and tabs onto the profession window.
local function attachTo(host)
  if not ns.panel or not host or ns.panel.host == host then return end
  log("attaching to", host)
  ns.panel.host = host
  -- Hidden while it moves, shown again once it's anchored to the new window:
  -- its OnShow then sees where it really is, and only raises and refreshes
  -- it if the player can see it (not on the game's window Daylight UI parks
  -- off screen, which it lands on whenever Daylight's window hides).
  local shown = ns.panel:IsShown()
  ns.panel:Hide()
  ns.panel:SetParent(host)
  ns.panel:ClearAllPoints()
  ns.panel:SetAllPoints(host)
  placeTabs(host)
  if shown then ns.panel:Show() end
end

-- The overview page (no profession picked) has no recipes to price: hide
-- Recipes / Profit there, closing Profit if it's open. The recipe list lives
-- on ProfessionsFrame.CraftingPage, which the overview hides; switching back
-- to the overview may not change what the game reports as the profession.
-- Checked a moment after the window changes (the game updates a bit late).
local function updateTabsForOverview()
  C_Timer.After(0.2, function()
    if not (tabs[1] and isModern() and hostShown()) then return end
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local overview = (page and not page:IsShown()) or not professionInfo(true)
    if overview == tabs.overview then return end
    tabs.overview = overview
    local shown = {}
    for _, child in ipairs({ ProfessionsFrame:GetChildren() }) do
      if child:IsShown() and child ~= ns.panel then shown[#shown + 1] = child:GetDebugName() end
    end
    log("overview:", overview, "craftingPage shown:", page and page:IsShown(), "profession:",
      professionInfo(true) or "none", "| shown:", table.concat(shown, ", "))
    tabs[1]:SetShown(not overview)
    tabs[2]:SetShown(not overview)
    tabs.bar:SetShown(not overview)
    if overview and ns.panel and ns.panel:IsShown() then selectTab(1) end
  end)
end
ns.updateTabsForOverview = updateTabsForOverview

-- Daylight UI: its window shows a moment after the game's (parked) one, and
-- hides when it hands a list back to the game's window (guild, NPC crafting).
-- Follow it so the tabs and panel sit wherever the player can see them.
local daylightHooked = false
local function hookDaylight()
  local d = ns.daylightHost()
  if daylightHooked or not d then return end
  daylightHooked = true
  log("Daylight UI profession window found:", d)
  -- No refresh here: the panel's own OnShow refreshes it when it can be seen.
  d:HookScript("OnShow", function()
    attachTo(d)
    updateTabsForOverview()
    C_Timer.After(0.3, syncQueueWindow)
  end)
  d:HookScript("OnHide", function()
    local base = baseHost()
    if base then attachTo(base) end
  end)
  if d:IsShown() then attachTo(d) end
end

local baseHooked = false
local function hookBase()
  hookDaylight()
  local base = baseHost()
  if baseHooked or not base then return end
  baseHooked = true
  base:HookScript("OnShow", function()
    log("host OnShow")
    hookDaylight()
    attachTo(ns.visibleHost())
    updateTabsForOverview()
    C_Timer.After(0.3, syncQueueWindow)
  end)
  base:HookScript("OnHide", function()
    tabs.overview = nil
    C_Timer.After(0, syncQueueWindow)
  end)
  -- Switching between a profession and the overview swaps this page.
  local page = base.CraftingPage
  if page then
    page:HookScript("OnShow", updateTabsForOverview)
    page:HookScript("OnHide", updateTabsForOverview)
  end
end

local function buildUI()
  local host = baseHost()
  if built or not host then return end
  built = true
  ns.built = built
  log("building UI on", host)
  createPanel(host)
  local bar = CreateFrame("Frame", nil, host)
  bar:SetHeight(TAB_H + BAR_PAD * 2)
  S.box(bar, 8, S.C.raised, S.C.raisedBorder)
  tabs.bar = bar
  tabs[1] = createTab(bar, "Recipes")
  tabs[2] = createTab(bar, "Profit")
  tabs[3] = createTab(host, "Queue", true)
  placeTabs(host)
  tabs[1]:SetScript("OnClick", function() selectTab(1) end)
  tabs[2]:SetScript("OnClick", function() selectTab(2) end)
  tabs[3]:SetScript("OnClick", toggleQueueWindow)
  ns.updateQueueWindow()
  if not isModern() and TradeSkillFrame_Update then hooksecurefunc("TradeSkillFrame_Update", refreshSoon) end
  hookBase()
  selectTab(1)
  log("UI built; tab1:", tabs[1], "tab2:", tabs[2])
end

local function createTabs(reason)
  if built then hookBase() return end
  if not hostFrame() then return end
  local ok, err = xpcall(buildUI, function(e) return tostring(e) .. "\n" .. (debugstack and debugstack(2) or "") end)
  if ok then
    logEnvironment("UI built after " .. tostring(reason))
  else
    lastError = err
    ns.lastError = lastError
    log("buildUI error:", err)
    msg(RED .. "failed to add the Profit tab:|r " .. tostring(err):match("^[^\n]*"))
  end
end
ns.createTabs = createTabs
