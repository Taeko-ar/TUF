-- Crafting page of the professions window: recipe list (categories, search, filters) on the left; the chosen
-- recipe on the right with reagents (have / need), prices and profit (Prices.lua), and Create / Create All.

local _, ns = ...
local L = ns.L

local prof = ns.prof
local page = prof.craft
-- Enum.TradeskillRelativeDifficulty: 0 Optimal, 1 Medium, 2 Easy, 3 Trivial; colors "color.diff0".."color.diff3"
local function difficultyColor(d)
  if not (d and d >= 0 and d <= 3) then d = 3 end
  return ns.color("diff" .. d)
end

local selected -- recipe ID shown on the right
local search = ""

local function db()
  ns.db.craft = ns.db.craft or { collapsed = {} }
  return ns.db.craft
end

-- Left: search, filters, list ---------------------------------------------------------------------------------

local searchBox = ns.editBox(page, 290, "Search recipes", function(text)
  search = text
  prof.queueRefresh()
end)
searchBox:SetPoint("TOPLEFT", 10, -4)

local function filterCheck(key, label, x)
  local cb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
  cb:SetSize(22, 22)
  cb:SetPoint("TOPLEFT", x, -26)
  local t = ns.text(page, "GameFontHighlightSmall")
  t:SetPoint("LEFT", cb, "RIGHT", 2, 0)
  t:SetText(L[label])
  cb:SetScript("OnClick", function(self)
    db()[key] = self:GetChecked() and true or false
    prof.queueRefresh()
  end)
  cb:SetScript("OnShow", function(self) self:SetChecked(db()[key]) end)
  return cb
end
filterCheck("haveMats", "Have materials", 8)
filterCheck("skillUps", "Skill-ups only", 140)

local function init(row)
  row.toggle = ns.text(row, "GameFontNormal")
  row.toggle:SetPoint("LEFT", 2, 0)
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", 16, 0)
  row.name:SetPoint("RIGHT", -34, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.count = ns.text(row, "GameFontHighlightSmall")
  row.count:SetPoint("RIGHT", -4, 0)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if d.category then
      db().collapsed[d.category] = not db().collapsed[d.category] or nil
    elseif IsModifiedClick() and HandleModifiedItemClick(C_TradeSkillUI.GetRecipeLink(d.recipeID)) then
      return
    else
      selected = d.recipeID
    end
    prof.refresh()
  end)
end

local function draw(row, d)
  if d.category then
    row.toggle:SetText(db().collapsed[d.category] and "+" or "-")
    row.name:SetText(d.name)
    row.name:SetTextColor(ns.color("accent"))
    row.count:SetText("")
    return
  end
  row.toggle:SetText("")
  local mark = d.recipeID == selected and "> " or ""
  row.name:SetText(mark .. d.name)
  row.name:SetTextColor(difficultyColor(d.difficulty))
  row.count:SetText(ns.opt("craft.count") and d.craftable > 0 and ("[%d]"):format(d.craftable) or "")
end

local list = ns.list(page, function() return ns.opt("craft.row") end, init, draw)
list:SetPoint("TOPLEFT", 10, -52)
list:SetPoint("BOTTOMLEFT", 10, 10)

local divider = page:CreateTexture(nil, "ARTWORK")
divider:SetWidth(1)

local function categoryName(id)
  local info = id and C_TradeSkillUI.GetCategoryInfo(id)
  return info and info.name or MISCELLANEOUS or "Other"
end

-- rows for the list, and every recipe ID shown (to keep the selection valid)
local function buildList()
  local items, shown, firstRecipe = {}, {}, nil
  local f = db()
  local lastCategory
  for _, id in ipairs(C_TradeSkillUI.GetFilteredRecipeIDs() or {}) do
    local info = C_TradeSkillUI.GetRecipeInfo(id)
    if info and info.learned and not info.isDummyRecipe then
      local craftable = C_TradeSkillUI.GetCraftableCount(id) or 0
      local keep = (search == "" or (info.name or ""):lower():find(search, 1, true))
        and (not f.haveMats or craftable > 0)
        and (not f.skillUps or (info.relativeDifficulty or 3) ~= 3)
      if keep then
        if info.categoryID ~= lastCategory then
          lastCategory = info.categoryID
          items[#items + 1] = { category = info.categoryID, name = categoryName(info.categoryID) }
        end
        if not f.collapsed[info.categoryID] then
          items[#items + 1] = { recipeID = id, name = info.name, difficulty = info.relativeDifficulty, craftable = craftable }
        end
        shown[id] = true
        firstRecipe = firstRecipe or id
      end
    end
  end
  return items, shown, firstRecipe
end

-- Right: skill bar, recipe, reagents, prices, create ------------------------------------------------------------

local right = CreateFrame("Frame", nil, page)
right:SetPoint("BOTTOMRIGHT", -12, 10)

-- Recipe list width (option "craft.listWidth"): the search box, list, divider and right side follow it.
local function layout()
  local w = ns.opt("craft.listWidth")
  searchBox:SetWidth(w - 10)
  list:SetWidth(w - 10)
  divider:SetColorTexture(ns.color("border"))
  divider:ClearAllPoints()
  divider:SetPoint("TOPLEFT", w + 8, -4)
  divider:SetPoint("BOTTOMLEFT", w + 8, 10)
  right:SetPoint("TOPLEFT", w + 18, -4)
end

local skill = ns.bar(right)
skill:SetPoint("TOPLEFT")
skill:SetPoint("TOPRIGHT")
-- Shift-click the profession bar to link the whole profession into the open chat, like any other link
skill:EnableMouse(true)
skill:SetScript("OnMouseUp", function()
  local link = IsModifiedClick("CHATLINK") and C_TradeSkillUI.GetTradeSkillListLink()
  if link then ChatEdit_InsertLink(link) end
end)
skill:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:SetText(L["Shift-click to link this profession in chat"], 1, 1, 1)
  GameTooltip:Show()
end)
skill:SetScript("OnLeave", function() GameTooltip:Hide() end)
skill:SetHeight(16)
skill:SetStatusBarColor(0.1, 0.45, 0.1)

local icon = CreateFrame("Button", nil, right, "BackdropTemplate")
icon:SetSize(44, 44)
icon:SetPoint("TOPLEFT", 0, -28)
ns.flat(icon, "button")
icon.tex = icon:CreateTexture(nil, "ARTWORK")
icon.tex:SetPoint("TOPLEFT", 2, -2)
icon.tex:SetPoint("BOTTOMRIGHT", -2, 2)
icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon.count = ns.text(icon, "NumberFontNormal")
icon.count:SetPoint("BOTTOMRIGHT", -2, 2)
icon:SetScript("OnEnter", function(self)
  if not selected then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetRecipeResultItem(selected)
  GameTooltip:Show()
end)
icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
icon:SetScript("OnClick", function()
  local link = selected and C_TradeSkillUI.GetRecipeLink(selected)
  if link and IsModifiedClick() then HandleModifiedItemClick(link) end
end)

local name = ns.text(right, "GameFontNormalLarge")
name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -2)
name:SetPoint("RIGHT")
name:SetJustifyH("LEFT")
local sub = ns.text(right, "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
sub:SetPoint("RIGHT")
sub:SetJustifyH("LEFT")

local reagentHead = ns.text(right, "GameFontNormal")
reagentHead:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -14)
reagentHead:SetText(L["Reagents"])

local reagentRows = {}
local function reagentRow(i)
  local r = reagentRows[i]
  if r then return r end
  r = CreateFrame("Button", nil, right)
  r:SetHeight(24)
  r:SetPoint("TOPLEFT", reagentHead, "BOTTOMLEFT", 0, -4 - (i - 1) * 26)
  r:SetPoint("RIGHT", right, "RIGHT")
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(22, 22)
  r.icon:SetPoint("LEFT")
  r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  r.price = ns.text(r, "GameFontHighlightSmall")
  r.price:SetPoint("RIGHT")
  r.have = ns.text(r, "GameFontHighlightSmall")
  r.have:SetPoint("RIGHT", r, "RIGHT", -110, 0)
  r.name = ns.text(r, "GameFontHighlightSmall")
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.name:SetPoint("RIGHT", r.have, "LEFT", -6, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r:SetScript("OnClick", function(self)
    if not self.itemID or not IsModifiedClick() then return end
    local _, link = C_Item.GetItemInfo(self.itemID)
    if link then HandleModifiedItemClick(link) end
  end)
  reagentRows[i] = r
  return r
end

local priceLines = {}
local function priceLine(i)
  local l = priceLines[i]
  if l then return l end
  l = { label = ns.text(right, "GameFontHighlightSmall"), value = ns.text(right, "GameFontHighlightSmall") }
  l.label:SetPoint("BOTTOMLEFT", right, "BOTTOMLEFT", 0, 120 - (i - 1) * 16)
  l.value:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", 0, 120 - (i - 1) * 16)
  priceLines[i] = l
  return l
end

-- quantity and create buttons
local qty = ns.editBox(right, 44)
qty:SetNumeric(true)
qty:SetJustifyH("CENTER")
qty:SetText("1")
qty:SetPoint("BOTTOMLEFT", 24, 4)
local minus = ns.button(right, "-", 20, 20, function()
  qty:SetText(math.max(1, (tonumber(qty:GetText()) or 1) - 1))
end)
minus:SetPoint("RIGHT", qty, "LEFT", -2, 0)
local plus = ns.button(right, "+", 20, 20, function()
  qty:SetText((tonumber(qty:GetText()) or 1) + 1)
end)
plus:SetPoint("LEFT", qty, "RIGHT", 2, 0)

-- CraftRecipe must run from a click (a hardware event), never from a timer.
local function craft(count)
  if not selected or count < 1 then return end
  C_TradeSkillUI.CraftRecipe(selected, count)
end
local createAll = ns.button(right, "Create All", 90, 22, function()
  craft(selected and C_TradeSkillUI.GetCraftableCount(selected) or 0)
end)
createAll:SetPoint("BOTTOMRIGHT", 0, 3)
local create = ns.button(right, "Create", 90, 22, function() craft(tonumber(qty:GetText()) or 1) end)
create:SetPoint("RIGHT", createAll, "LEFT", -6, 0)

local none = ns.text(right, "GameFontDisable")
none:SetPoint("CENTER")
none:SetText(L["No recipe matches."])

-- bags, plus (options) bank and reagent bank, warband bank
local function itemCount(itemID)
  local bank = ns.opt("craft.bank")
  return C_Item.GetItemCount(itemID, bank, false, bank, ns.opt("craft.warband")) or 0
end

local function drawRecipe()
  local info = selected and C_TradeSkillUI.GetRecipeInfo(selected)
  local shown = info ~= nil
  for _, w in ipairs({ icon, name, sub, reagentHead, qty, minus, plus, create, createAll }) do w:SetShown(shown) end
  none:SetShown(not shown)
  for _, r in ipairs(reagentRows) do r:Hide() end
  for _, l in ipairs(priceLines) do l.label:SetText(""); l.value:SetText("") end
  if not shown then return end

  local schematic = C_TradeSkillUI.GetRecipeSchematic(selected, false)
  local output = C_TradeSkillUI.GetRecipeOutputItemData(selected)
  icon.tex:SetTexture(output and output.icon or info.icon)
  local made = schematic and schematic.quantityMin or 1
  icon.count:SetText(made > 1 and made or "")
  name:SetText(info.name)
  name:SetTextColor(difficultyColor(info.relativeDifficulty))

  local notes = {}
  if info.canSkillUp and (info.numSkillUps or 1) > 1 then notes[#notes + 1] = L["Skill-up x%d"]:format(info.numSkillUps) end
  local craftable = C_TradeSkillUI.GetCraftableCount(selected) or 0
  notes[#notes + 1] = L["Can make %d"]:format(craftable)
  local cd = C_TradeSkillUI.GetRecipeCooldown(selected)
  if cd and cd > 0 then notes[#notes + 1] = ns.hex("bad") .. L["Cooldown %s"]:format(SecondsToTime(cd)) .. "|r" end
  sub:SetText(table.concat(notes, "   "))

  -- reagents and their cost
  local cost, costKnown, sources = 0, true, {} -- sources: name -> time of its data (true: unknown)
  local n = 0
  for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
    local reagent = slot.reagents and slot.reagents[1]
    if slot.required and slot.reagentType == Enum.CraftingReagentType.Basic and reagent then
      n = n + 1
      local r = reagentRow(n)
      local need = slot.quantityRequired or 1
      local have, label, tex
      if reagent.itemID then
        r.itemID = reagent.itemID
        have = itemCount(reagent.itemID)
        label = C_Item.GetItemNameByID(reagent.itemID)
        if not label then -- not cached yet: ask for it; GET_ITEM_INFO_RECEIVED redraws with the name
          C_Item.RequestLoadItemDataByID(reagent.itemID)
          label = L["item %d"]:format(reagent.itemID)
        end
        tex = C_Item.GetItemIconByID(reagent.itemID)
        local p, src, t = ns.price(reagent.itemID)
        if p then
          cost = cost + p * need
          sources[src] = t or true
          -- the total for all needed; "2x" says so, as the item's tooltip shows the price of one
          r.price:SetText((need > 1 and L["|cff888888%dx|r "]:format(need) or "") .. ns.money(p * need))
        else
          costKnown = false
          r.price:SetText(L["|cff888888" .. L["no price"] .. "|r"])
        end
        r.price:SetShown(ns.opt("craft.reagentPrices"))
      else -- currency reagent
        r.itemID = nil
        local cur = C_CurrencyInfo.GetCurrencyInfo(reagent.currencyID)
        have = cur and cur.quantity or 0
        label = cur and cur.name or "currency"
        tex = cur and cur.iconFileID
        r.price:SetText("")
      end
      r.icon:SetTexture(tex)
      r.name:SetText(label)
      r.have:SetText(("%s%d / %d|r"):format(have >= need and "|cffffffff" or ns.hex("bad"), have, need))
      r:Show()
    end
  end

  -- sale value and profit (none for enchants: they make no item)
  local lines = {}
  local function add(label, value) lines[#lines + 1] = { L[label], value } end
  add("Reagent cost", (costKnown and "" or L["at least "]) .. ns.money(cost))
  local outID = output and output.itemID or (schematic and schematic.outputItemID)
  local sale = outID and outID ~= 0 and not info.isEnchantingRecipe and ns.price(outID)
  if sale then
    local value = sale * made
    add(L["Sells for (x%d)"]:format(made), ns.money(value))
    local cut = ns.ahCut()
    add(L["After AH cut (%g%%)"]:format(cut * 100), ns.money(value * (1 - cut)))
    local profit = value * (1 - cut) - cost
    local color = profit >= 0 and ns.hex("good") or ns.hex("bad")
    add("Profit per craft", color .. (profit < 0 and "-" or "") .. ns.money(math.abs(profit)) .. "|r")
    -- for your own use: buying pays the full price (no cut), so compare that with the reagents
    if costKnown and value ~= cost and ns.opt("craft.buyVsCraft") then
      local label = value < cost and "Buy instead of crafting: saves" or "Craft instead of buying: saves"
      add(label, ns.hex("good") .. ns.money(math.abs(cost - value)) .. "|r")
    end
  else
    add("Sells for", "|cff888888" .. L["no price"] .. "|r")
  end
  local names = {}
  for s, t in pairs(sources) do names[#names + 1] = t == true and s or s .. " " .. ns.ago(t) end
  if #names > 0 and ns.opt("craft.source") then
    add("|cff888888" .. L["Prices: %s"]:format(table.concat(names, ", ")) .. "|r", "")
  end
  if not ns.opt("craft.prices") then lines = {} end
  for i, l in ipairs(lines) do
    local pl = priceLine(i)
    pl.label:SetText(l[1])
    pl.value:SetText(l[2])
  end
  create:SetEnabled(craftable > 0)
  createAll:SetEnabled(craftable > 0)
end

function prof.drawCraft()
  layout()
  -- the child info comes back with professionID 0 when there is none (Blizzard's Professions.GetProfessionInfo)
  local info = C_TradeSkillUI.GetChildProfessionInfo()
  if not info or (info.professionID or 0) == 0 then info = C_TradeSkillUI.GetBaseProfessionInfo() end
  if info and (info.maxSkillLevel or 0) == 0 then -- still empty: take the rank from your profession list
    for _, p in ipairs(prof.professions()) do
      if p.skillLine == info.professionID or p.name == info.professionName then
        info = { professionName = p.name, skillLevel = p.rank, maxSkillLevel = p.maxRank, skillModifier = p.modifier }
      end
    end
  end
  if info then
    skill:SetMinMaxValues(0, math.max(info.maxSkillLevel or 1, 1))
    skill:SetValue(info.skillLevel or 0)
    local mod = (info.skillModifier or 0) ~= 0 and (" (%+d)"):format(info.skillModifier) or ""
    skill.text:SetText(("%s  %d / %d%s"):format(info.professionName or "", info.skillLevel or 0, info.maxSkillLevel or 0, mod))
  end
  local items, shown, first = buildList()
  if not (selected and shown[selected]) then selected = first end
  list.set(items)
  drawRecipe()
end
