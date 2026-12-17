-- Blizzard's Options window (SettingsPanel) in the TUF look: window, tabs, page list, buttons, search box, scroll
-- bars and every row's control (checkboxes, sliders, dropdowns, keybinding buttons). The menus the dropdowns open
-- stay Blizzard's. Extras, each with its own option:
--   options.lastPage  reopens on the page you closed it on (an addon opening its own page still wins)
--   options.move      drag by the title bar, resize from the bottom right corner; spot and size saved
--   options.changed   a mark on settings that differ from their default, and a Changed button that lists them all
--   options.cvar      the setting's CVar name in its tooltip (for /console and macros)
--   options.pages     search also finds pages by name (addon pages that have no searchable rows too)
--   options.esc       Esc in the search box clears it (a second Esc closes the window, as Blizzard does it)
-- The look is set up at login only while options.on is on (changing it needs /reload); the extras are live.
-- Nothing of ours replaces Blizzard's handlers: art is hidden and boxes go behind; we only read settings.

local _, ns = ...
local L = ns.L
local P = SettingsPanel
if not (P and P.GetSettingsList and P.GetCategoryList and P:GetSettingsList()) then return end

local function on(key) return ns.opt("options.on") and (not key or ns.opt(key)) end

local W, H = P:GetSize() -- Blizzard's size: the smallest it can be resized to

ns.window("options", { label = "Options window", blizzard = true, place = function()
  ns.db.optionsSize = nil
  P:SetSize(W, H)
  P:ClearAllPoints()
  P:SetPoint("CENTER")
end })

-- Changed from default -------------------------------------------------------------------------------------------

local function changed(setting)
  local ok, v, d = pcall(function() return setting:GetValue(), setting:GetDefaultValue() end)
  if not ok or v == nil or d == nil then return false end
  if type(v) == "number" and type(d) == "number" then return math.abs(v - d) > 0.0001 end
  return v ~= d
end

local function settingOf(f)
  if not (f and f.GetSetting and f.data) then return nil end
  local ok, s = pcall(f.GetSetting, f)
  return ok and s or nil
end

local function mark(f)
  local setting = settingOf(f)
  if not setting then
    if f.tufMark then f.tufMark:Hide() end
    return
  end
  if not f.tufMark then
    f.tufMark = f:CreateTexture(nil, "OVERLAY")
    f.tufMark:SetSize(3, 16)
  end
  f.tufMark:ClearAllPoints()
  f.tufMark:SetPoint("RIGHT", f.Text, "LEFT", -6, 0)
  f.tufMark:SetColorTexture(ns.color("accent"))
  f.tufMark:SetShown(on("options.changed") and changed(setting))
end

local function list() return P:GetSettingsList() end
local function markAll() list().ScrollBox:ForEachFrame(mark) end

-- Every category and subcategory, depth first.
local function eachCategory(fn)
  local function visit(cat)
    fn(cat)
    for _, sub in ipairs(cat:GetSubcategories() or {}) do visit(sub) end
  end
  for _, cat in ipairs(P:GetAllCategories() or {}) do visit(cat) end
end

local changedButton
local showingChanged = false

local function paintChangedButton()
  if changedButton then
    changedButton:SetShown(on("options.changed"))
    ns.select(changedButton, showingChanged)
  end
end

-- The Changed view: every setting that differs from its default, under its page's name (click it to go there).
local function showChanged()
  local layout, n, seen = CreateVerticalLayout(), 0, {}
  eachCategory(function(cat)
    local lay = P:GetLayout(cat)
    if not (lay and lay.IsVerticalLayout and lay:IsVerticalLayout()) then return end
    local first = true
    for _, init in lay:EnumerateInitializers() do
      local ok, setting = pcall(function() return init.GetSetting and init:GetSetting() end)
      if ok and setting and not seen[setting] and init:ShouldShow() and changed(setting) then
        seen[setting] = true
        if first then
          layout:AddInitializer(CreateSettingsListSearchCategoryInitializer(cat))
          first = false
        end
        layout:AddInitializer(init)
        n = n + 1
      end
    end
  end)
  if n == 0 then layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L["Nothing differs from its default."])) end
  P:DisplayLayout(layout)
  list().Header.Title:SetText(L["Changed from default"] .. " (" .. n .. ")")
  list().Header.DefaultsButton:Hide()
end

local function setChanged(show, redraw)
  showingChanged = show
  paintChangedButton()
  if not redraw then return end
  if show then
    P.SearchBox:SetText("")
    showChanged()
  else
    P:DisplayCategory(P:GetCurrentCategory())
    list().Header.DefaultsButton:Show()
  end
end

-- Search finds pages by name ------------------------------------------------------------------------------------

local function searchPages(text)
  local pages = {}
  eachCategory(function(cat)
    local name = cat:GetName()
    if name and name:lower():find(text, 1, true) then pages[#pages + 1] = cat end
  end)
  if #pages == 0 then return end
  local layout = CreateVerticalLayout()
  layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L["Pages"]))
  for _, cat in ipairs(pages) do layout:AddInitializer(CreateSettingsListSearchCategoryInitializer(cat)) end
  local dp = list().ScrollBox:GetDataProvider()
  if dp then
    for _, init in dp:Enumerate() do
      local d = init.data
      if not (d and d.name == SETTINGS_SEARCH_NOTHING_FOUND) then layout:AddInitializer(init) end
    end
  end
  P:DisplayLayout(layout)
end

-- Look -----------------------------------------------------------------------------------------------------------

local function settingsRow(f)
  if f.Checkbox then ns.skinCheck(f.Checkbox, 18) end
  if f.SliderWithSteppers then ns.skinSlider(f.SliderWithSteppers) end
  if f.Control and f.Control.Dropdown then ns.skinDropdownSteppers(f.Control) end
  if f.Button and f.Button.IsObjectType and f.Button:IsObjectType("Button") then ns.skinButton(f.Button) end
  for _, b in ipairs(f.Buttons or {}) do -- keybinding row: two key buttons
    ns.skinButton(b)
    if b.SelectedHighlight then -- shown while waiting for a key
      b.SelectedHighlight:SetAlpha(1)
      b.SelectedHighlight:SetVertexColor(ns.color("accent"))
    end
  end
  mark(f)
end

local function categoryRow(b)
  if b.Background and b.Label and not b.Toggle then -- group heading (Gameplay, Accessibility, System)
    b.Background:SetAlpha(0)
    ns.backdrop(b, "bar", 0, -3, 0, -3)
    b.Label:SetTextColor(ns.color("accent"))
    return
  end
  if not (b.Texture and b.Label) or b.tufHooked then return end
  b.tufHooked = true
  b.Texture:SetAlpha(0)
  local box = ns.backdrop(b, "card", -8, 0, 4, 0)
  local function paint(_, selected)
    if selected == nil then selected = b.tufSel end
    b.tufSel = selected
    box:SetShown(selected or b.over or false)
    ns.border(box, selected and "accent" or "hover")
  end
  hooksecurefunc(b, "UpdateStateInternal", paint)
  b:HookScript("OnEnter", function() paint() end)
  b:HookScript("OnLeave", function() paint() end)
  paint(nil, false)
end

local function skin()
  local bg = ns.skinWindow(P, "options")
  local title = ns.title(ns.text(bg, "GameFontNormal"))
  title:SetPoint("TOP", 0, -8)
  title:SetText(SETTINGS_TITLE or "Options")

  local tabs = { P.GameTab, P.AddOnsTab }
  for _, tab in ipairs(tabs) do ns.skinTab(tab, function() return tab.IsSelected and tab:IsSelected() end) end
  local function paintTabs()
    for _, tab in ipairs(tabs) do if tab.tufPaint then tab.tufPaint() end end
  end
  for _, tab in ipairs(tabs) do
    if tab.SetSelected then hooksecurefunc(tab, "SetSelected", paintTabs) end
  end
  hooksecurefunc(P, "SetCurrentCategory", paintTabs)
  P:HookScript("OnShow", paintTabs)

  ns.skinButton(P.CloseButton)
  ns.skinButton(P.ApplyButton)
  ns.skinEditBox(P.SearchBox)
  local sl = list()
  ns.skinButton(sl.Header.DefaultsButton)
  for _, r in ipairs({ sl.Header:GetRegions() }) do
    if r:IsObjectType("Texture") then ns.flatDivider(r) end
  end
  ns.skinScrollBar(sl.ScrollBar)
  ns.skinScrollBar(P.CategoryList.ScrollBar)
  ns.onScrollFrames(sl.ScrollBox, settingsRow)
  ns.onScrollFrames(P.CategoryList.ScrollBox, categoryRow)
end

-- Move and resize ------------------------------------------------------------------------------------------------

local function place()
  if not on("options.move") then return end
  local s = ns.db.optionsSize
  if s then P:SetSize(math.max(W, s[1]), math.max(H, s[2])) end
  ns.placeSaved(P, "options")
end

local function moveAndSize()
  P:SetMovable(true)
  P:SetResizable(true)
  if P.SetResizeBounds then P:SetResizeBounds(W, H) end
  P:SetClampedToScreen(true)
  -- the title bar, between the left edge and the close button, above the tabs
  local bar = CreateFrame("Frame", nil, P)
  bar:SetPoint("TOPLEFT", 8, -2)
  bar:SetPoint("TOPRIGHT", -34, -2)
  bar:SetHeight(22)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function()
    if on("options.move") then P:StartMoving() end
  end)
  bar:SetScript("OnDragStop", function()
    P:StopMovingOrSizing()
    local point, _, _, x, y = P:GetPoint()
    ns.db.positions["options"] = { point, x, y }
  end)
  local grip = CreateFrame("Button", nil, P)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(P:GetFrameLevel() + 20)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" and on("options.move") then P:StartSizing("BOTTOMRIGHT") end
  end)
  grip:SetScript("OnMouseUp", function()
    P:StopMovingOrSizing()
    ns.db.optionsSize = { math.floor(P:GetWidth() + 0.5), math.floor(P:GetHeight() + 0.5) }
    local point, _, _, x, y = P:GetPoint()
    ns.db.positions["options"] = { point, x, y }
  end)
  table.insert(ns.applyFns, function() grip:SetShown(on("options.move")) end)
  grip:SetShown(on("options.move"))
end

-- Setup ----------------------------------------------------------------------------------------------------------

ns.atLogin(function()
  if not ns.opt("options.on") then return end
  skin()
  moveAndSize()

  changedButton = ns.button(P, "Changed", 80, 22, function() setChanged(not showingChanged, true) end)
  changedButton:SetPoint("RIGHT", P.SearchBox, "LEFT", -12, 0)
  changedButton:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(L["Changed"], 1, 1, 1)
    GameTooltip:AddLine(L["Every setting that differs from its default. Click again to go back."], nil, nil, nil, true)
    GameTooltip:Show()
  end)
  changedButton:HookScript("OnLeave", function() GameTooltip:Hide() end)
  paintChangedButton()

  P:HookScript("OnShow", function()
    place()
    local id = ns.db.optionsPage
    if on("options.lastPage") and id ~= nil then
      local cat = P:GetCategory(id)
      if cat and cat ~= P:GetCurrentCategory() then P:SelectCategory(cat, true) end
    end
  end)
  P:HookScript("OnHide", function()
    local cat = P:GetCurrentCategory()
    if cat then ns.db.optionsPage = cat:GetID() end
    setChanged(false)
  end)

  -- a page picked on the left, or a search: the Changed view is over
  EventRegistry:RegisterCallback("Settings.CategoryChanged", function()
    setChanged(false)
    list().Header.DefaultsButton:Show() -- hidden by the Changed view; Blizzard shows it again only after a search
  end, changedButton)
  P.SearchBox:HookScript("OnTextChanged", function(box)
    local text = strtrim(box:GetText() or ""):lower()
    if text ~= "" then setChanged(false) end
    if text ~= "" and on("options.pages") then searchPages(text) end
  end)
  P.SearchBox:HookScript("OnEscapePressed", function(box)
    if on("options.esc") and (box:GetText() or "") ~= "" then
      box:SetText("")
      box:ClearFocus()
    end
  end)

  hooksecurefunc(P, "OnSettingValueChanged", function() if P:IsShown() then markAll() end end)

  -- the CVar behind a setting, under its tooltip
  local adding = false
  hooksecurefunc(SettingsTooltip, "Show", function(tip)
    if adding or not on("options.cvar") then return end
    local f, setting = tip:GetOwner(), nil
    for _ = 1, 3 do
      setting = settingOf(f)
      if setting or not f then break end
      f = f.GetParent and f:GetParent()
    end
    if not setting then return end
    local ok, var = pcall(setting.GetVariable, setting)
    if not ok or type(var) ~= "string" or not (C_CVar.GetCVarInfo and C_CVar.GetCVarInfo(var)) then return end
    adding = true
    tip:AddLine("CVar: " .. var, 0.55, 0.55, 0.55)
    tip:Show()
    adding = false
  end)

  table.insert(ns.applyFns, function()
    paintChangedButton()
    if P:IsShown() then markAll() end
  end)
end)
