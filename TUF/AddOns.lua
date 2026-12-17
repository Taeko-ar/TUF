-- Blizzard's AddOn list in the TUF look, plus (each with its own option):
--   addons.profiles  saved sets of enabled addons ("Raid", "Leveling"...): save the list as it is, load one back
--   addons.count     how many addons you changed since the window opened (Okay then reloads the UI)
--   addons.metrics   CPU (session average) and memory next to each loaded addon
--   addons.tools     a bar with sort (CPU, memory), "Enabled only" and collapse / expand every category
--   addons.only      right-click an addon: "Enable only this", the rest off (its dependencies stay on)
--   addons.shift     shift-click a checkbox while the list shows this character: the change goes to every character
-- Changes are Blizzard's own pending changes: Cancel still throws them away, Okay saves them.
-- The look is set up at login only while addons.on is on (changing it needs /reload); the extras are live.

local _, ns = ...
local L = ns.L

local function on(key) return ns.opt("addons.on") and (not key or ns.opt(key)) end

ns.window("addons", { label = "AddOn list", blizzard = true })

local A -- AddonList, once Blizzard_AddOnList has loaded
local rightClicked -- the row a right-click menu is for
local bar, countText, profilesButton, sortButton, onlyButton, collapseButton

local function db()
  ns.db.addonList = ns.db.addonList or { sort = "default" }
  return ns.db.addonList
end

-- The character the list shows: nil = all characters (Blizzard keeps it in a local; we read its dropdown).
local function character()
  local ok, data = pcall(function()
    local d = MenuUtil.GetSelections(A.Dropdown:GetMenuDescription())[1]
    return d and d:GetData()
  end)
  if ok and data ~= nil then return data ~= "All" and data or nil end
  local t = A.Dropdown.Text and A.Dropdown.Text:GetText()
  if t == ALL then return nil end
  return UnitGUID("player")
end

local function enabled(i, char)
  return C_AddOns.GetAddOnEnableState(i, char) > Enum.AddOnEnableState.None
end

local function changes()
  if not A.startStatus then return 0 end
  local char, n = character(), 0
  for i = 1, C_AddOns.GetNumAddOns() do
    local reason = select(5, C_AddOns.GetAddOnInfo(i))
    if enabled(i, char) ~= A.startStatus[i] and reason ~= "DEP_DISABLED" then n = n + 1 end
  end
  return n
end

-- Profiles -------------------------------------------------------------------------------------------------------

local function sets()
  ns.db.addonSets = ns.db.addonSets or {}
  return ns.db.addonSets
end

local function saveSet(name)
  local set, char = {}, character()
  for i = 1, C_AddOns.GetNumAddOns() do set[C_AddOns.GetAddOnName(i)] = enabled(i, char) end
  sets()[name] = set
  ns.msg(L["AddOn profile saved: %s"]:format(name))
end

-- Addons the set doesn't know (installed after it was saved) keep their state.
local function loadSet(name)
  local set, char = sets()[name], character()
  if not set then return end
  for i = 1, C_AddOns.GetNumAddOns() do
    local want = set[C_AddOns.GetAddOnName(i)]
    if want == true then C_AddOns.EnableAddOn(i, char) elseif want == false then C_AddOns.DisableAddOn(i, char) end
  end
  AddonList_Update()
end

local function askSave(default)
  ns.confirm(L["Save the enabled addons as profile:"], function(name)
    if name == "" then return end
    if sets()[name] then
      ns.confirm(L["Replace the profile \"%s\"?"]:format(name), function() saveSet(name) end)
    else
      saveSet(name)
    end
  end, { edit = true, text = default or "", maxLetters = 40, accept = SAVE or "Save" })
end

local function profileMenu(owner)
  local names = {}
  for name in pairs(sets()) do names[#names + 1] = name end
  table.sort(names)
  local items = {}
  if #names > 0 then items[#items + 1] = { text = L["Load"], title = true } end
  for _, name in ipairs(names) do items[#items + 1] = { text = name, func = function() loadSet(name) end } end
  items[#items + 1] = { text = L["Save the list as a profile..."], func = function() askSave() end }
  if #names > 0 then
    items[#items + 1] = { text = L["Delete"], title = true }
    for _, name in ipairs(names) do
      items[#items + 1] = { text = L["Delete %s"]:format(name), func = function()
        ns.confirm(L["Delete the AddOn profile \"%s\"?"]:format(name), function() sets()[name] = nil end)
      end }
    end
  end
  ns.menu(owner, items)
end

-- Sort, filter, collapse -----------------------------------------------------------------------------------------

local SORTS = { { "default", "Sort: Default" }, { "cpu", "Sort: CPU" }, { "memory", "Sort: Memory" } }
local function sortLabel()
  for _, s in ipairs(SORTS) do if s[1] == db().sort then return L[s[2]] end end
  return L["Sort: Default"]
end

-- Removes addons that are off for the shown character (a group stays while one of its addons is on).
local function prune(node, char)
  for i = #node.nodes, 1, -1 do
    local child = node.nodes[i]
    prune(child, char)
    local d = child:GetData()
    if not ((d.addonIndex and enabled(d.addonIndex, char)) or #child.nodes > 0) then node:Remove(child, true) end
  end
end

local function sortTree(dp)
  local mode = db().sort
  if mode == "default" then return end
  if mode == "memory" then A:UpdateAddOnMemoryUsage() end
  local value = {}
  local metric = Enum.AddOnProfilerMetric and Enum.AddOnProfilerMetric.SessionAverageTime
  for i = 1, C_AddOns.GetNumAddOns() do
    local name = C_AddOns.GetAddOnName(i)
    if mode == "cpu" then
      value[i] = (metric and C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric(name, metric)) or 0
    else
      value[i] = GetAddOnMemoryUsage(name) or 0
    end
  end
  dp:SetSortComparator(function(an, bn)
    local a, b = an:GetData(), bn:GetData()
    if a.category and b.category then return strcmputf8i(a.category, b.category) < 0 end
    if a.addonIndex and b.addonIndex then
      local va, vb = value[a.addonIndex], value[b.addonIndex]
      if va ~= vb then return va > vb end
      return a.addonIndex < b.addonIndex
    end
    return a.category ~= nil
  end, true)
end

local function categories(dp)
  local out = {}
  for _, node in ipairs(dp:GetRootNode().nodes) do
    if node:GetData().category then out[#out + 1] = node end
  end
  return out
end

local function anyExpanded(dp)
  for _, node in ipairs(categories(dp)) do
    if not node:IsCollapsed() then return true end
  end
  return false
end

local function collapseAll()
  local dp = A.ScrollBox:GetDataProvider()
  if not dp then return end
  local collapse = anyExpanded(dp)
  for _, node in ipairs(categories(dp)) do
    g_addonCategoriesCollapsed[node:GetData().category] = collapse or nil
  end
  AddonList_Update()
end

-- After every redraw of Blizzard's list: our filter and sort on its tree, the change count, the buttons.
local function afterUpdate()
  if not on() then return end
  local dp = A.ScrollBox:GetDataProvider()
  local tools = ns.opt("addons.tools")
  if dp and tools then
    if db().enabledOnly then
      prune(dp:GetRootNode(), character())
      dp:Invalidate()
    end
    sortTree(dp)
  end
  if bar then
    sortButton.text:SetText(sortLabel())
    ns.select(onlyButton, db().enabledOnly)
    collapseButton.text:SetText(L[dp and anyExpanded(dp) and "Collapse all" or "Expand all"])
  end
  if countText then
    local n = on("addons.count") and changes() or 0
    countText:SetText(n > 0 and L["%d changed: Okay reloads the UI"]:format(n) or "")
  end
end

-- Rows -----------------------------------------------------------------------------------------------------------

local function memText(kb)
  if kb >= 1024 then return ("%.1f MB"):format(kb / 1024) end
  return ("%d KB"):format(kb)
end

local function metric(entry)
  local fs = entry.tufMetric
  if not fs then return end
  local i = entry:GetID()
  local name = i and i > 0 and C_AddOns.GetAddOnName(i)
  local show = name and on("addons.metrics") and C_AddOns.IsAddOnLoaded(i) and (entry.Status:GetText() or "") == ""
    and not entry.Reload:IsShown() and not entry.LoadAddonButton:IsShown()
  if not show then
    fs:Hide()
    return
  end
  local cpu = ""
  if C_AddOnProfiler and C_AddOnProfiler.IsEnabled() and Enum.AddOnProfilerMetric then
    cpu = A:GetAddonMetricPercent(name, "%s", Enum.AddOnProfilerMetric.SessionAverageTime) or ""
  end
  local mem = memText(GetAddOnMemoryUsage(name) or 0)
  fs:SetText(cpu ~= "" and (cpu .. "    " .. mem) or mem)
  fs:Show()
end

local function row(f)
  ns.flatHighlight(f)
  if f.CollapseExpand then -- category
    f.Title:SetTextColor(ns.color("accent"))
    return
  end
  if not f.Enabled then return end
  if not f.tufHooked then
    f.tufHooked = true
    ns.skinCheck(f.Enabled, 16)
    ns.skinButton(f.LoadAddonButton)
    f.tufMetric = ns.text(f, "GameFontHighlightSmall")
    f.tufMetric:SetPoint("RIGHT", -4, 0)
    f.tufMetric:SetJustifyH("RIGHT")
    f:HookScript("OnMouseDown", function(self, button) if button == "RightButton" then rightClicked = self end end)
    f.Enabled:HookScript("OnClick", function(cb)
      if not (on("addons.shift") and IsShiftKeyDown() and character()) then return end
      local i = f:GetID()
      if cb:GetChecked() then C_AddOns.EnableAddOn(i) else C_AddOns.DisableAddOn(i) end -- no character: all of them
      AddonList_Update()
    end)
  end
  ns.tintCheck(f.Enabled)
  metric(f)
end

-- Look and bar ---------------------------------------------------------------------------------------------------

local function tip(b, title, text)
  b:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L[title], 1, 1, 1)
    if text then GameTooltip:AddLine(L[text], nil, nil, nil, true) end
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-- The bar (Profiles and the tools, each by its option) and the list under it.
local function placeList()
  local profiles, tools = on("addons.profiles"), on("addons.tools")
  bar:SetShown(profiles or tools)
  profilesButton:SetShown(profiles)
  for _, b in ipairs({ sortButton, onlyButton, collapseButton }) do b:SetShown(tools) end
  sortButton:ClearAllPoints()
  sortButton:SetPoint("LEFT", profiles and 96 or 0, 0)
  A.ScrollBox:ClearAllPoints()
  A.ScrollBox:SetPoint("TOP", A.Performance, "BOTTOM", 0, (profiles or tools) and -28 or 0)
  A.ScrollBox:SetPoint("LEFT", 7, 0)
  A.ScrollBox:SetPoint("BOTTOMRIGHT", -34, 28)
end

local function makeBar()
  bar = CreateFrame("Frame", nil, A)
  bar:SetPoint("TOPLEFT", A.Performance, "BOTTOMLEFT", 0, -2)
  bar:SetPoint("TOPRIGHT", A.Performance, "BOTTOMRIGHT", 0, -2)
  bar:SetHeight(22)
  profilesButton = ns.button(bar, "Profiles", 90, 20, function(b) profileMenu(b) end)
  profilesButton:SetPoint("LEFT")
  tip(profilesButton, "Profiles", "Save the enabled addons as a named set and load it back. Loading changes the list " ..
    "like your own clicks: Okay saves it, Cancel throws it away.")
  sortButton = ns.button(bar, "Sort: Default", 120, 20, function(b)
    local items = {}
    for _, s in ipairs(SORTS) do
      items[#items + 1] = { text = s[2], checked = function() return db().sort == s[1] end,
        func = function() db().sort = s[1]; AddonList_Update() end }
    end
    ns.menu(b, items)
  end)
  tip(sortButton, "Sort", "Inside each category: by CPU (session average) or memory, highest first.")
  onlyButton = ns.button(bar, "Enabled only", 100, 20, function()
    db().enabledOnly = not db().enabledOnly or nil
    AddonList_Update()
  end)
  onlyButton:SetPoint("LEFT", sortButton, "RIGHT", 6, 0)
  tip(onlyButton, "Enabled only", "Hide the addons that are off for the character the list shows.")
  collapseButton = ns.button(bar, "Collapse all", 100, 20, collapseAll)
  collapseButton:SetPoint("RIGHT")
end

local function skin()
  ns.skinWindow(A, "addons")
  ns.skinDropdown(A.Dropdown)
  ns.skinCheck(A.ForceLoad, 16)
  ns.skinEditBox(A.SearchBox)
  ns.flatDivider(A.Performance and A.Performance.Divider)
  for _, b in ipairs({ A.CancelButton, A.OkayButton, A.EnableAllButton, A.DisableAllButton }) do ns.skinButton(b) end
  ns.skinScrollBar(A.ScrollBar)
end

local function setup()
  A = AddonList
  if not (A and A.ScrollBox and A.Performance) then return end
  skin()
  makeBar()
  countText = ns.text(A, "GameFontHighlightSmall")
  countText:SetPoint("LEFT", A.DisableAllButton, "RIGHT", 10, 0)
  countText:SetPoint("RIGHT", A.OkayButton, "LEFT", -10, 0)
  countText:SetJustifyH("CENTER")
  countText:SetTextColor(ns.color("accent"))

  ns.onScrollFrames(A.ScrollBox, row)
  hooksecurefunc("AddonList_Update", afterUpdate)
  A.SearchBox:HookScript("OnTextChanged", afterUpdate) -- Blizzard's search calls its own copy of the function

  local ticker
  A:HookScript("OnShow", function()
    placeList()
    afterUpdate()
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(1, function()
      if not on("addons.metrics") then return end
      A:UpdateAddOnMemoryUsage()
      A.ScrollBox:ForEachFrame(metric)
    end)
  end)
  A:HookScript("OnHide", function()
    if ticker then ticker:Cancel() end
    ticker = nil
  end)

  if Menu and Menu.ModifyMenu then
    Menu.ModifyMenu("MENU_ADDON_LIST_ENTRY", function(_, root)
      if not on("addons.only") then return end
      local d = rightClicked and rightClicked.treeNode and rightClicked.treeNode:GetData()
      local i = d and d.addonIndex
      if not i then return end
      root:CreateDivider()
      root:CreateButton(L["Enable only this (and what it needs)"], function()
        local char = character()
        C_AddOns.DisableAllAddOns(char)
        if AddOnUtil and AddOnUtil.SetEnableStateForAddOnAndDependencies then
          AddOnUtil.SetEnableStateForAddOnAndDependencies(i, char, true)
        else
          C_AddOns.EnableAddOn(i, char)
        end
        AddonList_Update()
      end)
    end)
  end

  table.insert(ns.applyFns, function()
    if not A:IsShown() then return end
    placeList()
    AddonList_Update()
  end)
end

ns.atLogin(function()
  if not ns.opt("addons.on") then return end
  ns.whenLoaded("Blizzard_AddOnList", setup)
end)
