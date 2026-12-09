-- Currency tab: currencies under collapsible group headers, and your gold at the bottom.

local _, ns = ...

local list, gold

local function init(row)
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", 6, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(16, 16)
  row.icon:SetPoint("RIGHT", -4, 0)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.count = ns.text(row, "GameFontHighlightSmall")
  row.count:SetPoint("RIGHT", row.icon, "LEFT", -6, 0)
  row.toggle = ns.text(row, "GameFontNormal")
  row.toggle:SetPoint("RIGHT", -4, 0)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if d.isHeader then
      C_CurrencyInfo.ExpandCurrencyList(d.index, not d.isHeaderExpanded)
      ns.refresh()
    end
  end)
  row:SetScript("OnEnter", function(self)
    local d = self.item
    if not d or d.isHeader or not d.currencyID then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetCurrencyByID(d.currencyID)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function draw(row, d)
  row.name:ClearAllPoints()
  row.icon:SetShown(not d.isHeader)
  row.count:SetShown(not d.isHeader)
  if d.isHeader then
    row.name:SetPoint("CENTER")
    row.name:SetText(d.name)
    row.name:SetTextColor(ns.color("accent"))
    row.toggle:SetText(d.isHeaderExpanded and "-" or "+")
    return
  end
  row.toggle:SetText("")
  row.name:SetPoint("LEFT", 6 + (d.currencyListDepth or 0) * 8, 0)
  row.name:SetText(d.name)
  local has = (d.quantity or 0) > 0
  if has then row.name:SetTextColor(1, 1, 1) else row.name:SetTextColor(0.5, 0.5, 0.5) end
  row.count:SetText(BreakUpLargeNumbers(d.quantity or 0))
  row.icon:SetTexture(d.iconFileID)
  row.icon:SetDesaturated(not has)
end

local function build(panel)
  list = ns.list(panel, function() return ns.opt("currency.row") end, init, draw)
  list:SetPoint("TOPLEFT", 10, -8)
  list:SetPoint("BOTTOMRIGHT", -6, 34)
  gold = ns.text(panel, "GameFontHighlight")
  gold:SetPoint("BOTTOMRIGHT", -14, 12)
end

local function refresh()
  ns.setTitle(UnitPVPName("player") or UnitName("player"))
  local items = {}
  for i = 1, C_CurrencyInfo.GetCurrencyListSize() do
    local d = C_CurrencyInfo.GetCurrencyListInfo(i)
    if d and d.name and (d.isHeader or (d.quantity or 0) > 0 or not ns.opt("currency.hideZero")) then
      d.index = i
      items[#items + 1] = d
    end
  end
  list.set(items)
  gold:SetText(GetMoneyString(GetMoney(), true))
  gold:SetShown(ns.opt("currency.gold"))
end

local tab = ns.addTab("Currency", build, refresh)
ns.watch(tab, "CURRENCY_DISPLAY_UPDATE", "PLAYER_MONEY")
