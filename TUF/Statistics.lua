-- Statistics tab: the game's statistics (Times camped, Auctions posted, ...) under collapsible categories.

local _, ns = ...

local list
local open = {} -- [categoryID] = true when unfolded (saved in ns.db.statsOpen); the first category starts open

local function init(row)
  row.toggle = ns.text(row, "GameFontNormal")
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.value = ns.text(row, "GameFontHighlightSmall")
  row.value:SetPoint("RIGHT", -6, 0)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if d.category then
      open[d.category] = not open[d.category]
      ns.refresh()
    end
  end)
end

local function draw(row, d)
  local x = d.depth * 14
  row.toggle:ClearAllPoints()
  row.toggle:SetPoint("LEFT", x, 0)
  row.toggle:SetText(d.category and (open[d.category] and "-" or "+") or "")
  row.name:ClearAllPoints()
  row.name:SetPoint("LEFT", x + 14, 0)
  row.name:SetPoint("RIGHT", row.value, "LEFT", -6, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetText(d.name)
  if d.category then row.name:SetTextColor(ns.color("accent")) else row.name:SetTextColor(1, 1, 1) end
  row.value:SetText(d.value or "")
end

local function build(panel)
  list = ns.list(panel, function() return ns.opt("statistics.row") end, init, draw)
  list:SetPoint("TOPLEFT", 10, -8)
  list:SetPoint("BOTTOMRIGHT", -6, 34) -- room for the Options button (Settings.lua)
end

local function refresh()
  ns.setTitle(STATISTICS or "Statistics")
  local first = not ns.db.statsOpen
  ns.db.statsOpen = ns.db.statsOpen or {}
  open = ns.db.statsOpen
  local children, tops = {}, {}
  for _, id in ipairs(GetStatisticsCategoryList() or {}) do
    local _, parent = GetCategoryInfo(id)
    if parent and parent > 0 then
      children[parent] = children[parent] or {}
      table.insert(children[parent], id)
    else
      tops[#tops + 1] = id
    end
  end
  if first and tops[1] then open[tops[1]] = true end

  local items = {}
  local function add(id, depth)
    items[#items + 1] = { category = id, name = (GetCategoryInfo(id)) or UNKNOWN, depth = depth }
    if not open[id] then return end
    for i = 1, GetCategoryNumAchievements(id) or 0 do
      local quantity, skip, statID = GetStatistic(id, i)
      if not skip and statID then
        local value = quantity and tostring(quantity) or ""
        if value == "" or value == "0" then value = "--" end
        items[#items + 1] = { name = select(2, GetAchievementInfo(statID)) or UNKNOWN, value = value, depth = depth + 1 }
      end
    end
    for _, child in ipairs(children[id] or {}) do add(child, depth + 1) end
  end
  for _, id in ipairs(tops) do add(id, 0) end
  list.set(items)
end

local tab = ns.addTab("Statistics", build, refresh)
ns.watch(tab, "CRITERIA_UPDATE")
