-- Item prices for the crafting page: the AHFlip addon's newest data for the global auction house (lowest buyout
-- per item) and/or Auctionator's price database. Option "priceSource":
-- "both" (AHFlip first, then Auctionator), "ahflip" or "auctionator". "price.maxAge" (days, 0 = any): older AHFlip
-- data is not used. "price.cut": the auction house cut on sales (default 5%).

local _, ns = ...
local L = ns.L

function ns.ahCut() return ns.opt("price.cut") end

-- Same rule as AHFlip's tooltip (ns.lowest in AHFlip.lua): the last in-game scan (AHFlipDB.lows) or the API snapshot
-- (AHFlipAPI), whichever is newer. An item missing from the newer one isn't listed: the older price is never used.
local function ahflip(itemID)
  -- "horde" = the global house Horde and Alliance share
  local best, name = AHFlipDB and AHFlipDB.lows and AHFlipDB.lows.horde, L["AHFlip scan"]
  local api = AHFlipAPI and AHFlipAPI.horde
  if api and (not best or api.t > best.t) then best, name = api, L["AHFlip API"] end
  local maxAge = ns.opt("price.maxAge") or 0
  if best and maxAge > 0 and time() - best.t > maxAge * 86400 then return end -- too old: not used
  local p = best and best.p[itemID]
  if p then return p, name, best.t end
end

local function auctionator(itemID)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not (api and api.GetAuctionPriceByItemID) then return end
  local ok, p = pcall(api.GetAuctionPriceByItemID, "TUF", itemID)
  if ok and p then return p, "Auctionator" end
end

-- price (copper), source name, time of the data (AHFlip only); nil when no source knows the item
function ns.price(itemID)
  if not itemID then return end
  local src = ns.opt("priceSource")
  if not (AHFlipDB or AHFlipAPI) then src = "auctionator" end -- AHFlip (private) not installed
  if src ~= "auctionator" then
    local p, name, t = ahflip(itemID)
    if p then return p, name, t end
  end
  if src ~= "ahflip" then return auctionator(itemID) end
end

-- Value of crafting a recipe once: {cost, costKnown, value (after AH cut), profit} from its basic reagents and
-- output; nil if the game has no schematic for it. value/profit are nil without an output price.
function ns.recipeValue(recipeID)
  local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, recipeID, false)
  if not ok or not schematic or not schematic.reagentSlotSchematics then return end
  local cost, costKnown = 0, true
  for _, slot in ipairs(schematic.reagentSlotSchematics) do
    local reagent = slot.reagents and slot.reagents[1]
    if slot.required and slot.reagentType == Enum.CraftingReagentType.Basic and reagent and reagent.itemID then
      local p = ns.price(reagent.itemID)
      if p then cost = cost + p * (slot.quantityRequired or 1) else costKnown = false end
    end
  end
  local r = { cost = cost, costKnown = costKnown }
  local out = schematic.outputItemID
  local p = out and out ~= 0 and ns.price(out)
  if p then
    r.value = p * (schematic.quantityMin or 1) * (1 - ns.ahCut())
    r.profit = r.value - cost
  end
  return r
end

function ns.money(copper)
  if not copper then return "?" end
  return GetMoneyString(math.floor(copper + 0.5), true)
end

function ns.ago(t)
  if not t then return "" end
  local s = time() - t
  if s < 3600 then return L["%d min ago"]:format(math.floor(s / 60)) end
  if s < 86400 then return L["%d h ago"]:format(math.floor(s / 3600)) end
  return L["%d d ago"]:format(math.floor(s / 86400))
end
