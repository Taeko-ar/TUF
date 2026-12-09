-- Merchant and Buyback tabs: every item in one scrolling list grouped by item type, instead of Blizzard's pages of 10.
-- A panel over Blizzard's item area (its buttons stay underneath, covered). Edit mode shows a checkbox per item:
-- unticked items are hidden for this character at this NPC (SavedVariablesPerCharacter TUFCharDB:
-- hiddenMerchant[npcID][itemID] = true). "Show hidden" brings them back dimmed.
-- Clicks as in the game: right-click buys, shift-click opens the stack split frame,
-- left-click picks up, shift-click while typing links, ctrl-click dresses up.

local _, ns = ...
local L = ns.L

-- Blizzard's item area measured from screenshots: options "merchant.top", "merchant.bottom", "merchant.side" tune it
-- if the panel covers too much or too little.
local getItemInfo = C_Item and C_Item.GetItemInfo or GetItemInfo
local getItemInfoInstant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant

local panel = CreateFrame("Frame", nil, MerchantFrame, "BackdropTemplate")
panel.noStrip = true -- Npc.lua's skin leaves it alone
panel:SetFrameLevel(MerchantFrame:GetFrameLevel() + 20)
panel:EnableMouse(true)
ns.npcMovable(MerchantFrame, panel) -- drag the panel's empty space to move the window
ns.flat(panel)
ns.border(panel, "none")

local edit, showHidden, search = false, false, ""

local function hiddenSet() return ns.npcSet("hiddenMerchant") end

local function itemInfo(i)
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then return C_MerchantFrame.GetItemInfo(i) end
  local name, texture, price, stackCount, numAvailable, isPurchasable, isUsable, hasExtendedCost = GetMerchantItemInfo(i)
  return name and { name = name, texture = texture, price = price, stackCount = stackCount, numAvailable = numAvailable,
    isPurchasable = isPurchasable, isUsable = isUsable, hasExtendedCost = hasExtendedCost }
end

-- Top bar -------------------------------------------------------------------------------------------------------

local editButton, showButton
local refresh

editButton = ns.button(panel, "Edit", 44, 20, function()
  edit = not edit
  refresh()
end)
editButton:SetPoint("TOPLEFT", 4, -4)

showButton = ns.button(panel, "", 110, 20, function()
  showHidden = not showHidden
  refresh()
end)
showButton:SetPoint("TOPRIGHT", -4, -4)

local searchBox = ns.editBox(panel, 100, "Search", function(text)
  search = text
  refresh()
end)
searchBox:SetPoint("LEFT", editButton, "RIGHT", 4, 0)
searchBox:SetPoint("RIGHT", showButton, "LEFT", -4, 0)

local note = ns.text(panel, "GameFontNormalSmall")
note:SetPoint("TOPLEFT", 6, -30)
note:SetPoint("TOPRIGHT", -6, -30)
note:SetJustifyH("LEFT")

-- Rows ----------------------------------------------------------------------------------------------------------

local function buy(it, qty)
  qty = qty or 1
  if it.extended then -- costs items or currency: ask, as Blizzard does
    ns.confirmSet(L["Buy %s? It costs items or currency (see the tooltip)."]:format(it.name),
      function() BuyMerchantItem(it.index, qty) end, "merchant.confirm")
  else
    BuyMerchantItem(it.index, qty)
  end
end

local function onClick(row, button)
  local it = row.item
  if not it or it.header then return end
  if edit then
    local hidden = hiddenSet()
    hidden[it.id] = not hidden[it.id] or nil
    refresh()
  elseif IsModifiedClick("CHATLINK") and it.link and ChatEdit_GetActiveWindow() then -- as Blizzard: only while typing
    ChatEdit_InsertLink(it.link)
  elseif IsModifiedClick("DRESSUP") and it.link then
    DressUpItemLink(it.link)
  elseif it.buyback then
    BuybackItem(it.index)
  elseif IsModifiedClick("SPLITSTACK") then
    -- Blizzard's stack split frame (BetterStackSplit hooks it): as many as fit in a stack and the purse
    local max = GetMerchantItemMaxStack(it.index)
    if it.price > 0 then max = math.min(max, math.floor(GetMoney() / (it.price / it.stack))) end
    if max > 1 then
      row.SplitStack = function(_, split) buy(it, split) end
      if StackSplitFrame.OpenStackSplitFrame then
        StackSplitFrame:OpenStackSplitFrame(max, row, "BOTTOMLEFT", "TOPLEFT", it.stack)
      else
        OpenStackSplitFrame(max, row, "BOTTOMLEFT", "TOPLEFT")
      end
    else
      buy(it)
    end
  elseif button == "RightButton" then
    buy(it)
  else
    PickupMerchantItem(it.index)
  end
end

local function init(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", onClick)
  row:SetScript("OnEnter", function(self)
    if not self.item or self.item.header then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.item.buyback then GameTooltip:SetBuybackItem(self.item.index)
    else GameTooltip:SetMerchantItem(self.item.index) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", GameTooltip_Hide)

  row.sep = row:CreateTexture(nil, "BACKGROUND")
  row.sep:SetColorTexture(0.15, 0.15, 0.17, 1)
  row.sep:SetHeight(1)
  row.sep:SetPoint("BOTTOMLEFT")
  row.sep:SetPoint("BOTTOMRIGHT")

  row.head = ns.text(row, "GameFontDisableSmall")
  row.head:SetPoint("BOTTOMLEFT", 4, 4)

  row.check = CreateFrame("Frame", nil, row, "BackdropTemplate")
  ns.flat(row.check, "button")
  row.check:SetSize(14, 14)
  row.check:SetPoint("LEFT", 4, 0)
  row.check.fill = row.check:CreateTexture(nil, "ARTWORK")

  row.check.fill:SetPoint("TOPLEFT", 3, -3)
  row.check.fill:SetPoint("BOTTOMRIGHT", -3, 3)

  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(24, 24)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.count = ns.text(row, "NumberFontNormalSmall")
  row.count:SetPoint("BOTTOMRIGHT", row.icon, 1, -1)

  row.price = ns.text(row, "GameFontHighlightSmall")
  row.price:SetPoint("RIGHT", -4, 0)
  row.lvl = ns.text(row, "GameFontDisableSmall")
  row.lvl:SetPoint("RIGHT", row.price, "LEFT", -8, 0)
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
  row.name:SetPoint("RIGHT", row.lvl, "LEFT", -6, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
end

local function draw(row, it)
  local header = it.header ~= nil
  row.head:SetShown(header)
  row:EnableMouse(not header)
  for _, w in ipairs({ row.icon, row.count, row.name, row.lvl, row.price }) do w:SetShown(not header) end
  row.check:SetShown(edit and not header)
  if header then
    row.head:SetText(it.header:upper())
    row:SetAlpha(1)
    return
  end
  row.icon:ClearAllPoints()
  row.icon:SetPoint("LEFT", edit and 24 or 4, 0)
  row.icon:SetTexture(it.texture)
  row.count:SetText(it.stack > 1 and it.stack or "")
  local stock = ns.opt("merchant.stock") and it.available >= 0 and (" (" .. it.available .. ")") or ""
  row.name:SetText(it.name .. stock)
  if it.usable then row.name:SetTextColor(ns.qualityColor(it.quality or 1)) else row.name:SetTextColor(ns.color("bad")) end
  row.lvl:SetText(ns.opt("merchant.level") and it.level and it.level > 1 and L["Lvl %d"]:format(it.level) or "")
  local money = it.price > 0 and ns.money(it.price) or nil
  row.price:SetText(money and it.extended and (money .. "  " .. it.extended) or money or it.extended or "")
  row.check.fill:SetColorTexture(ns.color("accent"))
  row.check.fill:SetShown(not it.hidden)
  row:SetAlpha(it.hidden and 0.45 or 1)
end

local list = ns.list(panel, function() return ns.opt("merchant.row") end, init, draw)
list:SetPoint("TOPLEFT", 4, -28)
list:SetPoint("BOTTOMRIGHT", -2, 4)

-- Data ----------------------------------------------------------------------------------------------------------

local function isBuyback() return (MerchantFrame.selectedTab or 1) ~= 1 end

-- Items or currency an item costs, as "54 <icon>" pairs (Blizzard's alt-currency strip, in one line).
local function costText(i)
  local parts = {}
  for j = 1, GetMerchantItemCostInfo(i) or 0 do
    local texture, value = GetMerchantItemCostItem(i, j)
    if texture and value and value > 0 then parts[#parts + 1] = value .. " |T" .. texture .. ":0|t" end
  end
  return #parts > 0 and table.concat(parts, "  ") or "|cffaaaaaa" .. L["special"] .. "|r"
end

-- Buyback tab: what was sold here, newest first, in the same rows. Any click buys an item back.
local function buybackItems()
  local items = {}
  for i = 1, GetNumBuybackItems() do
    local name, texture, price, quantity, _, isUsable = GetBuybackItemInfo(i)
    if name and (search == "" or name:lower():find(search, 1, true)) then
      local link = GetBuybackItemLink(i)
      local _, _, quality, _, minLevel = getItemInfo(link or name)
      items[#items + 1] = { index = i, buyback = true, link = link, name = name, texture = texture, price = price or 0,
        stack = quantity or 1, available = -1, usable = isUsable ~= false, quality = quality, level = minLevel }
    end
  end
  return items
end

function refresh()
  if not panel:IsShown() then return end
  if isBuyback() then
    edit = false
    editButton:Hide()
    showButton:Hide()
    note:Hide()
    list:ClearAllPoints()
    list:SetPoint("TOPLEFT", 4, -28)
    list:SetPoint("BOTTOMRIGHT", -2, 4)
    list.set(buybackItems())
    return
  end
  editButton:Show()
  local hidden = hiddenSet()
  local groups, order, numHidden = {}, {}, 0
  for i = 1, GetMerchantNumItems() do
    local info = itemInfo(i)
    local id = GetMerchantItemID(i)
    if info and info.name and id then
      local isHidden = hidden[id] == true
      if isHidden then numHidden = numHidden + 1 end
      if (edit or showHidden or not isHidden) and (search == "" or info.name:lower():find(search, 1, true)) then
        local link = GetMerchantItemLink(i)
        local _, _, quality, _, minLevel = getItemInfo(link or id)
        local _, itemType, subType = getItemInfoInstant(id)
        local group = subType or itemType or MISCELLANEOUS
        if not groups[group] then groups[group] = {}; order[#order + 1] = group end
        table.insert(groups[group], {
          index = i, id = id, link = link, name = info.name, texture = info.texture, price = info.price or 0,
          stack = info.stackCount or 1, available = info.numAvailable or -1, usable = info.isUsable ~= false,
          extended = info.hasExtendedCost and costText(i), quality = quality, level = minLevel, hidden = isHidden,
        })
      end
    end
  end
  local items = {}
  for _, g in ipairs(order) do
    if #order > 1 and ns.opt("merchant.group") then items[#items + 1] = { header = g } end
    for _, it in ipairs(groups[g]) do items[#items + 1] = it end
  end
  editButton.text:SetText(L[edit and "Done" or "Edit"])
  ns.select(editButton, edit)
  showButton.text:SetText(showHidden and L["Hide hidden"] or L["Show hidden (%d)"]:format(numHidden))
  showButton:SetShown(not edit)
  note:SetShown(edit)
  note:SetText(L["Untick what you never buy. Saved for %s only, at this NPC."]:format(UnitName("player")))
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", 4, edit and -46 or -28)
  list:SetPoint("BOTTOMRIGHT", -2, 4)
  list.set(items)
end

-- Blizzard's last-sold-item strip at the bottom: hidden (the Buyback tab lists the same items). Alpha, not Hide:
-- Blizzard shows it again on every update. Shown again when the list or the "merchant.strip" option is off.
local function hideBuybackStrip(f, hide)
  for _, c in ipairs({ f:GetChildren() }) do
    local name = c:GetName()
    if name and name:find("BuyBack") then
      c:SetAlpha(hide and 0 or 1)
      c:EnableMouse(not hide)
    elseif not c.noStrip then
      hideBuybackStrip(c, hide)
    end
  end
end

local function update()
  local on = ns.npcOn("merchant.on")
  hideBuybackStrip(MerchantFrame, on and ns.opt("merchant.strip"))
  local side = ns.opt("merchant.side")
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", side, ns.opt("merchant.top"))
  panel:SetPoint("BOTTOMRIGHT", -side, ns.opt("merchant.bottom"))
  panel:SetShown(on and MerchantFrame:IsShown())
  refresh()
end
table.insert(ns.applyFns, function() if MerchantFrame:IsShown() then update() end end)

panel:SetScript("OnShow", refresh)
MerchantFrame:HookScript("OnShow", update)
MerchantFrame:HookScript("OnHide", function() edit = false end)
if MerchantFrame_Update then hooksecurefunc("MerchantFrame_Update", update) end
panel:RegisterEvent("MERCHANT_UPDATE")
panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
panel:SetScript("OnEvent", refresh)
