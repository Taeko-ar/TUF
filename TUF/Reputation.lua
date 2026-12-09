-- Reputation tab: factions under collapsible headers, each with a standing bar. Click a header to fold it,
-- click a faction to show it on the reputation bar (click again to stop).

local _, ns = ...
local L = ns.L

local list, standing

local function indent(d)
  if d.isHeader then return d.isChild and 14 or 0 end
  return d.isChild and 28 or 14
end

local function init(row)
  row.toggle = ns.text(row, "GameFontNormal")
  row.toggle:SetPoint("LEFT", 0, 0)
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.name:SetJustifyH("LEFT")
  row.bar = ns.bar(row)
  row.bar:SetHeight(14)
  row.bar:SetPoint("RIGHT", -4, 0)
  row.name:SetPoint("RIGHT", row.bar, "LEFT", -6, 0)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if d.isHeader then
      if d.isCollapsed then C_Reputation.ExpandFactionHeader(d.index) else C_Reputation.CollapseFactionHeader(d.index) end
    elseif d.factionID and ns.opt("rep.watchClick") then
      C_Reputation.SetWatchedFactionByID(d.isWatched and 0 or d.factionID)
    end
    ns.refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local d = self.item
    if self.bar:IsShown() and self.bar.numbers then self.bar.text:SetText(self.bar.numbers) end -- like Blizzard's bar
    if not d or not d.description or d.description == "" then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.name, 1, 1, 1)
    GameTooltip:AddLine(d.description, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function(self)
    self.bar.text:SetText(ns.opt("rep.numbers") == "always" and self.bar.numbers or self.bar.label or "")
    GameTooltip:Hide()
  end)
end

local function draw(row, d)
  local x = indent(d)
  row.bar:SetWidth(ns.opt("rep.barWidth"))
  row.toggle:ClearAllPoints()
  row.toggle:SetPoint("LEFT", x, 0)
  row.toggle:SetText(d.isHeader and (d.isCollapsed and "+" or "-") or "")
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", x + (d.isHeader and 14 or 0), 0)
  row.name:SetPoint("RIGHT", row.bar, "LEFT", -6, 0)
  row.name:SetText(d.name)
  if d.isHeader then row.name:SetTextColor(ns.color("accent")) else row.name:SetTextColor(1, 1, 1) end
  if d.isWatched then row.name:SetTextColor(0.4, 0.8, 1) end
  local showBar = not d.isHeader or d.isHeaderWithRep
  row.bar:SetShown(showBar)
  if showBar then
    local lo, hi, value = d.currentReactionThreshold or 0, d.nextReactionThreshold or 1, d.currentStanding or 0
    row.bar.numbers = hi > lo and ("%d / %d"):format(value - lo, hi - lo) or nil -- "1234 / 6000" into this standing
    if hi <= lo then lo, hi, value = 0, 1, 1 end -- top standing: full bar
    row.bar:SetMinMaxValues(lo, hi)
    row.bar:SetValue(value)
    local c = FACTION_BAR_COLORS and FACTION_BAR_COLORS[d.reaction]
    if c then row.bar:SetStatusBarColor(c.r, c.g, c.b) else row.bar:SetStatusBarColor(0.6, 0.6, 0.6) end
    row.bar.label = _G["FACTION_STANDING_LABEL" .. (d.reaction or 0)] or ""
    local numbers = row:IsMouseOver() or ns.opt("rep.numbers") == "always"
    row.bar.text:SetText(numbers and row.bar.numbers or row.bar.label)
  end
end

local function build(panel)
  local head = ns.text(panel, "GameFontNormalSmall")
  head:SetPoint("TOPLEFT", 24, -6)
  head:SetText(L["Faction"])
  standing = ns.text(panel, "GameFontNormalSmall")
  standing:SetText(L["Standing"])
  list = ns.list(panel, function() return ns.opt("rep.row") end, init, draw)
  list:SetPoint("TOPLEFT", 10, -24)
  list:SetPoint("BOTTOMRIGHT", -6, 10)
end

local function refresh()
  ns.setTitle(UnitPVPName("player") or UnitName("player"))
  standing:ClearAllPoints() -- centered over the bars: list inset 6, row inset 8, bar inset 4
  standing:SetPoint("TOP", standing:GetParent(), "TOPRIGHT", -(18 + ns.opt("rep.barWidth") / 2), -6)
  local items = {}
  for i = 1, C_Reputation.GetNumFactions() do
    local d = C_Reputation.GetFactionDataByIndex(i)
    if d and d.name then
      d.index = i
      items[#items + 1] = d
    end
  end
  list.set(items)
end

local tab = ns.addTab("Reputation", build, refresh)
ns.watch(tab, "UPDATE_FACTION")
