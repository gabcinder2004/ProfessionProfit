-- ProfessionProfit: a "Profit" tab under the profession window listing every
-- learned recipe with reagent cost, sale price and profit. While the auction
-- house is open it searches the AH for all reagents and crafted items.
--
-- Prices come from Auctionator or TSM (chosen with the cog, PriceSource.lua)
-- through LibCraftProfit-1.0 (shared with RecipeProfit). Scan AH searches
-- through Auctionator.
--
-- Two profession UIs are supported:
--   modern:  ProfessionsFrame + C_TradeSkillUI (WoW Forever: one window, K)
--   classic: TradeSkillFrame + GetTradeSkillInfo() etc.
-- Diagnostics go to DevLog when it's installed (/devlog to view).
--
-- The addon is split into files (see the TOC) sharing the namespace table
-- `ns`. Core.lua: shared helpers - profession window detection, item info,
-- stock counts and pricing.

local ADDON, ns = ...

-- Saved variables (ProfessionProfitDB) reach every file through onInit:
-- each file keeps its own `local db`, set when the addon loads.
local inits = {}
function ns.onInit(fn) inits[#inits + 1] = fn end
function ns.runInit(saved) for _, fn in ipairs(inits) do fn(saved) end end

local ROW_HEIGHT = 18
ns.ROW_HEIGHT = ROW_HEIGHT

local API = LibStub("LibCraftProfit-1.0")
ns.API = API
local db
ns.onInit(function(saved) db = saved end)

local RED, GREY, GREEN = "|cffff6666", "|cffa0a0a0", "|cff33ff33"
ns.RED = RED; ns.GREY = GREY; ns.GREEN = GREEN

local DIFFICULTY_COLORS = {
  optimal = { 1, 0.5, 0.25 }, medium = { 1, 1, 0 }, easy = { 0.25, 0.75, 0.25 }, trivial = { 0.55, 0.55, 0.55 },
  unlearned = { 0.75, 0.45, 0.95 }, -- not learned yet ("Unlearned" filter)
}
ns.DIFFICULTY_COLORS = DIFFICULTY_COLORS

-- Which recipes the Profit table lists (db.recipeFilter): nil = all,
-- "learned", or "unlearned". Older saves used db.hideUnlearned.
local function recipeFilter()
  if db.hideUnlearned then db.recipeFilter, db.hideUnlearned = "learned", nil end
  return db.recipeFilter
end
ns.recipeFilter = recipeFilter

local function msg(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100ProfessionProfit:|r " .. text)
end
ns.msg = msg

-- The last RECENT_MAX diagnostic lines stay in memory for bug reports
-- (BugReport.lua), with or without DevLog.
local RECENT_MAX = 200
local recent, recentNext = {}, 1

-- The last n lines logged, oldest first.
function ns.recentLog(n)
  local lines = {}
  for i = n - 1, 0, -1 do
    local line = recent[(recentNext - 2 - i) % RECENT_MAX + 1]
    if line then lines[#lines + 1] = line end
  end
  return lines
end

local function log(...)
  if DevLog then DevLog.Log(ADDON, ...) end
  local parts = {}
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    parts[i] = type(v) == "table" and "{table}" or tostring(v)
  end
  recent[recentNext] = date("%H:%M:%S ") .. table.concat(parts, " "):sub(1, 300)
  recentNext = recentNext % RECENT_MAX + 1
end
ns.log = log

-- "1h 05m", "12m 30s", "45s".
local function formatDuration(seconds)
  seconds = math.max(0, math.floor(seconds + 0.5))
  local h, m, s = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
  if h > 0 then return ("%dh %02dm"):format(h, m) end
  if m > 0 then return ("%dm %02ds"):format(m, s) end
  return s .. "s"
end
ns.formatDuration = formatDuration

local GetItemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local RequestLoadItemDataByID = (C_Item and C_Item.RequestLoadItemDataByID) or function() end

local function idFromLink(link)
  return link and tonumber(link:match("item:(%d+)"))
end
ns.idFromLink = idFromLink

local function nameFromLink(link)
  return link and link:match("%[(.-)%]")
end
ns.nameFromLink = nameFromLink

local function ahOpen()
  return (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or (AuctionFrame and AuctionFrame:IsShown())
end
ns.ahOpen = ahOpen

------------------------------------------------------------------------------
-- Reading learned recipes
------------------------------------------------------------------------------

-- Modern when the client ships the retail Professions UI (loaded on demand
-- the first time you press K), even before that window exists.
local modernCached
local function isModern()
  if modernCached ~= nil then return modernCached end
  if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs) then
    modernCached = false
    return false
  end
  if ProfessionsFrame then
    modernCached = true
    return true
  end
  local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
  local ok, name, _, _, loadable, reason = pcall(getInfo, "Blizzard_Professions")
  modernCached = ok and name ~= nil and reason ~= "MISSING"
  return modernCached
end
ns.isModern = isModern

-- Blizzard's profession window (nil until it exists).
local function baseHost()
  if isModern() then return ProfessionsFrame end
  return TradeSkillFrame
end
ns.baseHost = baseHost

-- The window our tab and panel attach to.
local function hostFrame()
  return baseHost()
end
ns.hostFrame = hostFrame

-- Daylight UI replaces the profession window with its own (DaylightUICraft) and
-- parks the game's frame invisibly off screen, where it keeps running. Anything
-- the player should see goes on Daylight's window while it's open.
local function daylightHost()
  local d = rawget(_G, "DaylightUICraft")
  if type(d) == "table" and d.IsShown then return d end
end
ns.daylightHost = daylightHost

local function visibleHost()
  local d = daylightHost()
  if d and d:IsShown() then return d end
  return baseHost()
end
ns.visibleHost = visibleHost

local function hostShown()
  local host = baseHost()
  return host and host:IsShown()
end
ns.hostShown = hostShown

-- name, rank, maxRank of the open profession
local lastProfession -- { name, rank, max }: the overview page reports no profession

local function professionInfo(strict)
  if isModern() then
    for _, getter in ipairs({ "GetChildProfessionInfo", "GetBaseProfessionInfo" }) do
      local fn = C_TradeSkillUI[getter]
      local ok, info = pcall(fn or error)
      if ok and type(info) == "table" and info.professionName and info.professionName ~= "" then
        lastProfession = { info.professionName, info.skillLevel, info.maxSkillLevel }
        return info.professionName, info.skillLevel, info.maxSkillLevel
      end
    end
    if lastProfession and not strict then return unpack(lastProfession) end
    return nil
  end
  local name, rank, maxRank = GetTradeSkillLine and GetTradeSkillLine()
  if name and name ~= "" and name ~= "UNKNOWN" then return name, rank, maxRank end
end
ns.professionInfo = professionInfo

local function professionName()
  return (professionInfo())
end
ns.professionName = professionName

-- Classic only: expand collapsed categories so every learned recipe is listed.
local function expandAll()
  if not isModern() and ExpandTradeSkillSubClass then pcall(ExpandTradeSkillSubClass, 0) end
end
ns.expandAll = expandAll

-- Items whose info was asked for and hasn't arrived: the table refreshes
-- when one of these arrives, not on every item the game loads (in a city
-- that's a constant stream of other players' gear).
-- An item the game never sends (it doesn't exist on this server, or its info
-- arrives empty) is asked for at most MAX_ITEM_REQUESTS times: asking again
-- after every answer refreshed the table once a second, forever, while it
-- was open (GET_ITEM_INFO_RECEIVED -> refresh -> ask again -> ...).
local MAX_ITEM_REQUESTS = 3
ns.itemNamePending = false
ns.pendingItems = {}
local itemRequests = {}
local function waitFor(itemID)
  if not ns.pendingItems[itemID] then
    local asked = itemRequests[itemID] or 0
    if asked >= MAX_ITEM_REQUESTS then return end
    itemRequests[itemID] = asked + 1
    ns.pendingItems[itemID] = true
    RequestLoadItemDataByID(itemID)
  end
  ns.itemNamePending = true
end
ns.waitForItem = waitFor

-- GET_ITEM_INFO_RECEIVED said the item doesn't exist: never ask again.
local function itemFailed(itemID)
  itemRequests[itemID] = MAX_ITEM_REQUESTS
end
ns.itemFailed = itemFailed

local function itemName(itemID)
  local name = itemID and GetItemInfo(itemID)
  if not name and itemID then waitFor(itemID) end
  return name
end
ns.itemName = itemName

-- Bind on pickup: can't be sold on the AH. Unknown until the item's data
-- has loaded (the table refreshes when it arrives).
-- An item's bind type and vendor sell price never change, so each is read
-- once (the Profit table asks for every recipe on every refresh).
local BIND_ON_PICKUP = (Enum and Enum.ItemBind and Enum.ItemBind.OnAcquire) or 1
local bopCache, sellPriceCache = {}, {}
local function isBoP(itemID)
  if not itemID then return false end
  local bop = bopCache[itemID]
  if bop ~= nil then return bop end
  local name, _, _, _, _, _, _, _, _, _, _, _, _, bindType = GetItemInfo(itemID)
  if not name then
    waitFor(itemID)
    return false
  end
  bop = bindType == BIND_ON_PICKUP
  bopCache[itemID] = bop
  return bop
end
ns.isBoP = isBoP

-- What a vendor pays for one; nil until the item's info has loaded.
local function vendorSellPrice(itemID)
  local price = sellPriceCache[itemID]
  if price ~= nil then return price end
  price = select(11, GetItemInfo(itemID))
  if not price then
    waitFor(itemID)
    return nil
  end
  sellPriceCache[itemID] = price
  return price
end

------------------------------------------------------------------------------
-- Stock: crafted items you own (bags + bank + your active auctions)
------------------------------------------------------------------------------

local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
ns.GetItemCount = GetItemCount

-- Built once the player's name is known (it's asked for per recipe).
local charKeyCached
local function charKey()
  if charKeyCached then return charKeyCached end
  local name = UnitName("player")
  local key = (name or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
  if name and name ~= "" and name ~= UNKNOWNOBJECT then charKeyCached = key end
  return key
end
ns.charKey = charKey

-- Active auctions are only visible while the AH is open, so keep the last
-- known counts per character.
local function ownedAuctions()
  db.ownedAuctions = db.ownedAuctions or {}
  return db.ownedAuctions[charKey()]
end
ns.ownedAuctions = ownedAuctions

local function recordOwnedAuctions()
  if not (C_AuctionHouse and C_AuctionHouse.GetNumOwnedAuctions) then return end
  local counts = {}
  local soldStatus = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
  for i = 1, C_AuctionHouse.GetNumOwnedAuctions() do
    local info = C_AuctionHouse.GetOwnedAuctionInfo(i)
    if info and info.itemKey and info.status ~= soldStatus then
      local id = info.itemKey.itemID
      counts[id] = (counts[id] or 0) + (info.quantity or 1)
    end
  end
  db.ownedAuctions = db.ownedAuctions or {}
  db.ownedAuctions[charKey()] = { counts = counts, time = time() }
  log("owned auctions recorded:", C_AuctionHouse.GetNumOwnedAuctions(), "auctions")
end
ns.recordOwnedAuctions = recordOwnedAuctions

-- total, bags, bank, onAH
local function stockOf(itemID)
  if not itemID or not GetItemCount then return 0, 0, 0, 0 end
  local bags = GetItemCount(itemID, false) or 0
  local all = GetItemCount(itemID, true) or bags
  local owned = ownedAuctions()
  local onAH = owned and owned.counts[itemID] or 0
  return all + onAH, bags, all - bags, onAH
end
ns.stockOf = stockOf

------------------------------------------------------------------------------
-- Pricing (LibCraftProfit: the chosen price source)
------------------------------------------------------------------------------

-- "Buy items from vendors" (reagent window, /pp vendor): ticked unless
-- db.noVendor. Unticked, the craft queue's shopping list prices vendor-sold
-- reagents from the AH (and Scan AH searches them). The Profit table always
-- uses vendor prices.
local priceOptions = {}
local function priceOpts()
  priceOptions.noVendor = db.noVendor or nil
  return priceOptions
end
ns.priceOpts = priceOpts

-- Vendor profit: what a merchant pays for the crafted item (GetItemInfo's
-- sell price) times the number made, minus the craft cost. The embedded
-- LibCraftProfit (MINOR 5) doesn't set these, so the Vendor column showed
-- "-" for every recipe. Left nil when the item can't be sold to a vendor
-- (sell price 0) or its item info hasn't loaded yet (it fills on a refresh).
local function evaluateVendor(recipe)
  recipe.vendorSell, recipe.vendorProfit, recipe.vendorIncomplete = nil, nil, nil
  if not recipe.productID then return end
  local sellPrice = vendorSellPrice(recipe.productID)
  if not sellPrice or sellPrice <= 0 then return end
  recipe.vendorSell = sellPrice
  recipe.vendorProfit = sellPrice * (recipe.made or 1) - (recipe.cost or 0)
  recipe.vendorIncomplete = (recipe.staleCount or 0) > 0 or (recipe.shortCount or 0) > 0 or nil
end

-- Price passes: pricing hundreds of recipes at once asks for the same
-- reagent's AH price, age and vendor price over and over (Iron Bar in dozens
-- of recipes, each price read twice per reagent), and Auctionator's age
-- lookup copies and sorts the item's whole price history on every call.
-- Between beginPricePass() and endPricePass() each answer is read once and
-- remembered; prices can't change in between (it all runs in one frame).
-- LibCraftProfit reads them through lib.AHPrice / lib.VendorPrice /
-- lib.PriceAge, so those are swapped for remembering versions for the pass
-- and always put back (callers end the pass even after an error).
local passDepth, passOriginals = 0, nil
local NONE = false -- remembered "no price"
local function remembering(fn)
  local seen = {}
  return function(itemID)
    if itemID == nil then return fn(itemID) end
    local value = seen[itemID]
    if value == nil then
      value = fn(itemID)
      if value == nil then value = NONE end
      seen[itemID] = value
    end
    if value == NONE then return nil end
    return value
  end
end
local function beginPricePass()
  passDepth = passDepth + 1
  if passDepth > 1 then return end
  passOriginals = { API.AHPrice, API.VendorPrice, API.PriceAge }
  API.AHPrice = remembering(passOriginals[1])
  API.VendorPrice = remembering(passOriginals[2])
  API.PriceAge = remembering(passOriginals[3])
end
local function endPricePass()
  if passDepth == 0 then return end
  passDepth = passDepth - 1
  if passDepth > 0 then return end
  API.AHPrice, API.VendorPrice, API.PriceAge = passOriginals[1], passOriginals[2], passOriginals[3]
  passOriginals = nil
end
ns.beginPricePass, ns.endPricePass = beginPricePass, endPricePass

-- fn() inside a price pass; errors still end the pass, then propagate.
local function inPricePass(fn)
  beginPricePass()
  local ok, a, b = pcall(fn)
  endPricePass()
  if not ok then error(a, 0) end
  return a, b
end
ns.inPricePass = inPricePass

local function evaluate(recipe)
  API.Evaluate(recipe)
  evaluateVendor(recipe)
  if recipe.productID then
    recipe.stock, recipe.stockBags, recipe.stockBank, recipe.stockAH = stockOf(recipe.productID)
  else
    recipe.stock = nil
  end
end
ns.evaluate = evaluate
local tabs = {}
ns.tabs = tabs
