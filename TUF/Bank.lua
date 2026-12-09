-- Equipment sets at the bank: take all of a set's items out (bank and warband bank) or put them in (bank only).
-- With Bagnon's bank, a button next to Bagnon's own that opens a menu; else a small window with the same choices.
-- Never call C_EquipmentSet.GetItemLocations here: it crashes the Forever client while the bank is open (found by
-- ForeverLevelingBiS). Items are matched by item ID, so every copy moves ("of the Bear" and "of the Owl").

local _, ns = ...
local L = ns.L

local WIDTH, BUTTON = 180, 22
local atBank, pending = false, false

local function playerBags()
  local out = {}
  for bag = 0, NUM_BAG_SLOTS or 4 do out[#out + 1] = bag end
  return out
end

local function bankBags(...) -- "Character", "Account"
  local out = {}
  for _, kind in ipairs({ ... }) do
    if C_Bank.CanUseBank(Enum.BankType[kind]) then
      for tab = 1, 9 do out[#out + 1] = Enum.BagIndex[kind .. "BankTab_" .. tab] end
    end
  end
  return out
end

-- The set's items that are in these bags: { {bag, slot}, ... }. Worn items aren't in a bag, so they never move.
local function setItems(setID, bags)
  local wanted, out = {}, {}
  local ignored = C_EquipmentSet.GetIgnoredSlots(setID) or {}
  for invSlot, id in pairs(C_EquipmentSet.GetItemIDs(setID) or {}) do
    if not ignored[invSlot] then wanted[id] = true end
  end
  for _, bag in ipairs(bags) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local id = C_Container.GetContainerItemID(bag, slot)
      if id and wanted[id] then out[#out + 1] = { bag, slot } end
    end
  end
  return out
end

-- Free slots in the normal ones of these bags (not quivers, soul bags, ...): { {bag, slot}, ... }
local function freeSlots(bags)
  local out = {}
  for _, bag in ipairs(bags) do
    local _, family = C_Container.GetContainerNumFreeSlots(bag)
    if family == 0 then
      for _, slot in ipairs(C_Container.GetContainerFreeSlots(bag) or {}) do out[#out + 1] = { bag, slot } end
    end
  end
  return out
end

local TAKE = {
  title = "Take set from bank", verb = "Take", ask = "Take the set \"%s\" from the bank (%d items)?",
  from = function()
    if ns.opt("bank.warband") then return bankBags("Character", "Account") end
    return bankBags("Character")
  end, to = playerBags,
  done = "%s: taking %d items from the bank.", full = " Bags full, %d left in the bank.",
}
-- no warband bank: soulbound gear can't go there
local PUT = {
  title = "Put set in bank", verb = "Put", ask = "Put the set \"%s\" in the bank (%d items)?",
  from = playerBags, to = function() return bankBags("Character") end,
  done = "%s: putting %d items in the bank.", full = " Bank full, %d left in your bags.",
}

local function move(way, setID, name)
  if not atBank then -- left with the question still open
    ns.msg("sets can only be moved at the bank.")
    return
  end
  if CursorHasItem() then
    ns.msg("put down the item on your cursor first.")
    return
  end
  local free, moved, full, skipped = freeSlots(way.to()), 0, 0, 0
  for _, from in ipairs(setItems(setID, way.from())) do
    local info = C_Container.GetContainerItemInfo(from[1], from[2])
    local to = free[moved + 1]
    if not info or info.isLocked then -- still moving
      skipped = skipped + 1
    elseif not to then
      full = full + 1
    else
      C_Container.PickupContainerItem(from[1], from[2])
      if CursorHasItem() then
        C_Container.PickupContainerItem(to[1], to[2])
        moved = moved + 1
      else
        skipped = skipped + 1
      end
      ClearCursor()
    end
  end
  local text = L[way.done]:format(name, moved)
  if full > 0 then text = text .. L[way.full]:format(full) end
  if skipped > 0 then text = text .. L[" %d couldn't be picked up, click again."]:format(skipped) end
  ns.msg(text)
end

local function askMove(s) -- s: an entry of movable()
  ns.confirmSet(L[s.way.ask]:format(s.name, s.count), function() move(s.way, s.id, s.name) end, "bank.confirm")
end

-- Sets with items to move this way: { {way, id, name, count}, ... } by name
local function movable(way)
  local out, bags = {}, way.from()
  for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
    local count = #setItems(id, bags)
    if count > 0 then
      out[#out + 1] = { way = way, id = id, name = C_EquipmentSet.GetEquipmentSetInfo(id), count = count }
    end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Bagnon -------------------------------------------------------------------------------------------------------

local bagnonButton

local function bagnonMenu(owner)
  ns.contextMenu(owner, function(_, menu)
    if not atBank then
      menu:CreateTitle("Equipment sets")
      menu:CreateButton("Only works at the bank"):SetEnabled(false)
      return
    end
    for _, way in ipairs({ TAKE, PUT }) do
      menu:CreateTitle(way.title)
      local sets = movable(way)
      for _, s in ipairs(sets) do
        menu:CreateButton(("%s (%d)"):format(s.name, s.count), function() askMove(s) end)
      end
      if #sets == 0 then menu:CreateButton("Nothing to move"):SetEnabled(false) end
    end
  end)
end

local function newBagnonButton(frame)
  local b = CreateFrame("Button", nil, frame, "BagnonButtonTemplate") -- same look as Bagnon's own buttons
  b.Icon:SetTexture("Interface/Icons/INV_Chest_Plate04")
  b.Icon:SetAllPoints()
  b:SetScript("OnClick", bagnonMenu)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L["Equipment sets"], 1, 1, 1)
    GameTooltip:AddLine(L["Take a set from the bank or put it in."])
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- Adds the button to Bagnon's bank window once it exists. Hooks the window itself, not the Bagnon.Bank class:
-- DepositSame hooks the class and keeps only its first two buttons, so a class hook of ours could get dropped.
-- Bagnon places, shows and hides every button GetExtraButtons returns.
local function hookBagnon()
  local frame = not bagnonButton and Bagnon and Bagnon.Frames and Bagnon.Frames:Get("bank")
  -- (until the window is made, Get returns a plain table without [0])
  if not (frame and frame[0] and frame.GetExtraButtons and frame.Layout) then return end
  bagnonButton = newBagnonButton(frame)
  bagnonButton.bagnonFrame = frame
  local original = frame.GetExtraButtons
  frame.GetExtraButtons = function(self)
    local out = {}
    for _, b in pairs(original(self)) do -- pairs: the list can have gaps
      if b then out[#out + 1] = b end
    end
    if ns.opt("bank.on") and ns.opt("bank.bagnon") then
      out[#out + 1] = bagnonButton
    else
      bagnonButton:Hide()
    end
    return out
  end
  frame:Layout()
end

-- Window -------------------------------------------------------------------------------------------------------

local f = CreateFrame("Frame", "TUFBankFrame", UIParent, "BackdropTemplate")
f:SetWidth(WIDTH)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "bank")
ns.movable(f, "bank")

local title = ns.text(f, "GameFontHighlight")
title:SetPoint("TOPLEFT", 8, -8)
title:SetText(L["Equipment sets"])
local closed = false -- closed with the X, until the next bank visit
ns.closeButton(f, function()
  closed = true
  f:Hide()
end)

local function place()
  if ns.placeSaved(f, "bank") then return end
  f:ClearAllPoints()
  f:SetPoint("TOP", UIParent, "TOP", 0, -100)
end

local buttons = {}

local function update()
  pending = false
  if atBank then pcall(hookBagnon) end -- if Bagnon changed, the small window is used
  local inBagnon = bagnonButton and bagnonButton:IsVisible()
  local sets = {}
  if atBank and not closed and not inBagnon and ns.opt("bank.on") and ns.opt("bank.window") then
    sets = movable(TAKE)
    for _, s in ipairs(movable(PUT)) do sets[#sets + 1] = s end
  end
  for i, s in ipairs(sets) do
    local b = buttons[i]
    if not b then
      b = ns.button(f, "", WIDTH - 16, BUTTON, function(self) askMove(self.set) end)
      b:SetPoint("TOPLEFT", 8, -30 - (i - 1) * (BUTTON + 4))
      buttons[i] = b
    end
    b.set = s
    b.text:SetText(("%s %s (%d)"):format(L[s.way.verb], s.name, s.count))
    b:Show()
  end
  for i = #sets + 1, #buttons do buttons[i]:Hide() end
  f:SetHeight(34 + #sets * (BUTTON + 4))
  f:SetShown(#sets > 0)
end

ns.window("bank", { label = "Bank sets window", frames = { f }, place = place, apply = function()
  if atBank then update() end
  local bf = bagnonButton and bagnonButton.bagnonFrame
  if bf and bf.Layout then pcall(bf.Layout, bf) end -- Bagnon shows or drops our button
end })

local events = CreateFrame("Frame")
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED",
  "PLAYER_ACCOUNT_BANK_TAB_SLOTS_CHANGED", "EQUIPMENT_SETS_CHANGED" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event)
  if event == "BANKFRAME_OPENED" then
    atBank, closed = true, false
    place()
  elseif event == "BANKFRAME_CLOSED" then
    atBank = false
    f:Hide()
  end
  if atBank and not pending then
    pending = true
    C_Timer.After(0.1, update) -- slot events come in bursts
  end
end)
