-- Skills tab: class skills, professions, secondary and weapon skills under collapsible headers, with rank bars.
-- Folding is ours (ns.db.skillsClosed[header name] = true), not the game's: the game's own collapse reopened headers
-- by itself after two. A header the game has folded (Blizzard's window) is opened in the game on its first click.

local _, ns = ...

local list

local function closed()
  ns.db.skillsClosed = ns.db.skillsClosed or {}
  return ns.db.skillsClosed
end

local function init(row)
  row.toggle = ns.text(row, "GameFontNormal")
  row.toggle:SetPoint("LEFT", 0, 0)
  row.name = ns.text(row, "GameFontNormalSmall")
  row.name:SetPoint("LEFT", 14, 0)
  row.bar = ns.bar(row)
  row.bar:SetPoint("LEFT", 14, 0)
  row.bar:SetPoint("RIGHT", -4, 0)
  row.bar:SetHeight(16)
  row.bar.text:ClearAllPoints()
  row.bar.text:SetPoint("LEFT", 6, 0)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if not d.isHeader then return end
    if d.gameCollapsed then C_SkillInfo.ExpandSkillHeader(d.index) end
    closed()[d.name] = not d.isCollapsed or nil
    ns.refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local d = self.item
    if not d or not d.description or d.description == "" then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.name, 1, 1, 1)
    GameTooltip:AddLine(d.description, nil, nil, nil, true)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function draw(row, d)
  row.toggle:SetText(d.isHeader and (d.isCollapsed and "+" or "-") or "")
  row.name:SetShown(d.isHeader)
  row.bar:SetShown(not d.isHeader)
  if d.isHeader then
    row.name:SetText(d.name)
    return
  end
  local max = d.maxRank or 0
  if max <= 1 then -- class / single-rank skills: no rank to show
    row.bar:SetMinMaxValues(0, 1)
    row.bar:SetValue(1)
    row.bar:SetStatusBarColor(0.45, 0.45, 0.45)
    row.bar.text:SetText(ns.hex("accent") .. d.name .. "|r")
  else
    local rank = (d.rank or 0) + (d.modifier or 0)
    row.bar:SetMinMaxValues(0, max)
    row.bar:SetValue(math.min(rank, max))
    row.bar:SetStatusBarColor(ns.color("skill"))
    local mod = (d.modifier or 0) ~= 0 and (" (%+d)"):format(d.modifier) or ""
    row.bar.text:SetText(("%s%s|r  %d/%d%s"):format(ns.hex("accent"), d.name, d.rank or 0, max, mod))
  end
end

local function build(panel)
  list = ns.list(panel, function() return ns.opt("skills.row") end, init, draw)
  list:SetPoint("TOPLEFT", 10, -8)
  list:SetPoint("BOTTOMRIGHT", -6, 10)
end

local function refresh()
  ns.setTitle(UnitPVPName("player") or UnitName("player"))
  local items, skip = {}, false -- skip: under a folded header
  for i = 1, C_SkillInfo.GetNumSkillLines() do
    local d = C_SkillInfo.GetSkillLineInfo(i)
    if d and d.isHeader then skip = false end
    -- child skill lines repeat their profession (Leatherworking twice); Blizzard's SkillsFrame skips them too
    if d and d.name and (d.parentSkillLineID or 0) == 0 and not skip then
      d.index = i
      if d.isHeader then
        d.gameCollapsed = d.isCollapsed
        d.isCollapsed = d.isCollapsed or closed()[d.name] or false
        skip = d.isCollapsed
      end
      items[#items + 1] = d
    end
  end
  list.set(items)
end

local tab = ns.addTab("Skills", build, refresh)
ns.watch(tab, "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL")
