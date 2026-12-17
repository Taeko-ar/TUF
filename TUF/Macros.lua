-- Blizzard's Macros window (and its icon picker) in the TUF look, plus (each with its own option):
--   macros.width / macros.height  extra size; the extra goes to the edit box (the game caps a macro at 255 letters)
--   macros.search     a search box: macros whose name or text don't match fade; Enter selects the first match
--   macros.highlight  colors in the text: slash commands, [conditions], #lines, and spell / item names in green
--                     (in your spellbook or bags), orange (exists, not known) or red (no such spell or item)
--   macros.tools      More... (and right-click a macro): duplicate, copy or move it to the other tab
--   macros.counts     how many macros each tab holds, on the tabs (13/120)
--   macros.unsaved    "unsaved" while the text differs from the saved macro (closing the window or picking
--                     another macro saves it, as Blizzard does)
-- Cancel also puts the saved text back (Blizzard's only redraws the list).
--   macros.iconSearch a search box under the icon picker: icons of your spells and items by name
-- Blizzard_MacroUI loads when the window first opens. The look is set up only while macros.on is on (changing it
-- needs /reload); the extras are live.

local _, ns = ...
local L = ns.L

local function on(key) return ns.opt("macros.on") and (not key or ns.opt(key)) end

ns.window("macros", { label = "Macros window", blizzard = true })

local M -- MacroFrame
local function maxAccount() return Constants.MacroConsts and Constants.MacroConsts.MAX_ACCOUNT_MACROS or 120 end
local function maxCharacter() return Constants.MacroConsts and Constants.MacroConsts.MAX_CHARACTER_MACROS or 18 end

-- Your spells by lower-case name (rank removed) -> icon; rebuilt after SPELLS_CHANGED.
local spellIcons
local function spells()
  if spellIcons then return spellIcons end
  spellIcons = {}
  local function read(offset, count, bank)
    for slot = offset + 1, offset + count do
      local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
      if info and info.name then spellIcons[info.name:lower()] = info.iconID or true end
    end
  end
  local player = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
  for i = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
    if line then read(line.itemIndexOffset or 0, line.numSpellBookItems or 0, player) end
  end
  local pets = C_SpellBook.HasPetSpells and C_SpellBook.HasPetSpells()
  if pets and pets > 0 then read(0, pets, Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet or 1) end
  return spellIcons
end
local spellEvents = CreateFrame("Frame")
spellEvents:RegisterEvent("SPELLS_CHANGED")
spellEvents:SetScript("OnEvent", function() spellIcons = nil end)

-- Syntax colors -------------------------------------------------------------------------------------------------

local CAST = { ["/cast"] = true, ["/use"] = true, ["/castsequence"] = true, ["/castrandom"] = true,
  ["/userandom"] = true, ["/equip"] = true, ["/equipslot"] = true }

local function esc(s) return (s:gsub("|", "||")) end

local function nameColor(name)
  local plain = name:gsub("^!", ""):gsub("%s*%(.-%)$", ""):lower()
  if spells()[plain] then return ns.hex("good") end
  local ok, count = pcall(C_Item.GetItemCount, name)
  if ok and count and count > 0 then return ns.hex("good") end
  local okSpell, info = pcall(C_Spell.GetSpellInfo, plain)
  local okItem, item = pcall(C_Item.GetItemInfoInstant, name)
  if (okSpell and info) or (okItem and item) then return "|cffff9933" end
  return ns.hex("bad")
end

local function colorName(seg)
  local pre, name, post = seg:match("^(%s*)(.-)(%s*)$")
  local reset = name:match("^reset=%S+%s*")
  if reset then
    pre = pre .. esc(reset)
    name = name:sub(#reset + 1)
  end
  if name == "" or tonumber(name) then return pre .. esc(name) .. post end
  return pre .. nameColor(name) .. esc(name) .. "|r" .. post
end

local function colorLine(line)
  if line:match("^%s*#") then return "|cff8c8c8c" .. esc(line) .. "|r" end
  local cmd, rest = line:match("^(%s*/%S+)(.*)$")
  if not cmd then return esc(line) end
  local cast = CAST[strtrim(cmd):lower()]
  local out, pos = { ns.hex("accent") .. esc(cmd) .. "|r" }, 1
  while pos <= #rest do
    local s, e = rest:find("^%b[]", pos)
    if s then
      out[#out + 1] = "|cff7fb2e5" .. esc(rest:sub(s, e)) .. "|r"
    else
      s, e = rest:find("^[;,]", pos)
      if s then
        out[#out + 1] = rest:sub(s, e)
      else
        s, e = rest:find("^[^%[;,]+", pos)
        if not s then -- a "[" that never closes
          out[#out + 1] = esc(rest:sub(pos))
          break
        end
        local seg = rest:sub(s, e)
        out[#out + 1] = cast and colorName(seg) or esc(seg)
      end
    end
    pos = e + 1
  end
  return table.concat(out)
end

local function colorize(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = colorLine(line) end
  return table.concat(lines, "\n")
end

-- Window -------------------------------------------------------------------------------------------------------

local base = {} -- Blizzard's sizes
local overlay, searchBox, foundText, unsavedText, moreButton

local function selectedIndex()
  local i = M:GetSelectedIndex()
  return i and M:GetMacroDataIndex(i)
end

local function size()
  local w, h = on() and ns.opt("macros.width") or 0, on() and ns.opt("macros.height") or 0
  M:SetSize(base.frame[1] + w, base.frame[2] + h)
  MacroFrameTextBackground:SetSize(base.bg[1] + w, base.bg[2] + h)
  MacroFrameScrollFrame:SetSize(base.scroll[1] + w, base.scroll[2] + h)
  MacroFrameText:SetWidth(base.scroll[1] + w)
  MacroFrameTextButton:SetSize(base.scroll[1] + w, base.scroll[2] + h)
end

local function paintText()
  local hl = on("macros.highlight")
  overlay:SetShown(hl and MacroFrameText:IsShown())
  MacroFrameText:SetTextColor(1, 1, 1, hl and 0 or 1)
  if hl then overlay:SetText(colorize(MacroFrameText:GetText() or "")) end
  local i = selectedIndex()
  local body = i and select(3, GetMacroInfo(i))
  unsavedText:SetShown(on("macros.unsaved") and body ~= nil and body ~= (MacroFrameText:GetText() or ""))
end

local function counts()
  local acc, char = GetNumMacros()
  local name = (CHARACTER_SPECIFIC_MACROS or "%s Specific Macros"):format(UnitName("player"))
  if on("macros.counts") then
    MacroFrameTab1:SetText((GENERAL_MACROS or "General Macros") .. "  " .. acc .. "/" .. maxAccount())
    MacroFrameTab2:SetText(name .. "  " .. char .. "/" .. maxCharacter())
  else
    MacroFrameTab1:SetText(GENERAL_MACROS or "General Macros")
    MacroFrameTab2:SetText(name)
  end
  PanelTemplates_TabResize(MacroFrameTab1, -15, nil, nil, 190)
  PanelTemplates_TabResize(MacroFrameTab2, -15, nil, nil, 220)
end

-- Search ---------------------------------------------------------------------------------------------------------

local query = ""

local function matches(i)
  local name, _, body = GetMacroInfo(i)
  if not name then return false end
  return name:lower():find(query, 1, true) or (body or ""):lower():find(query, 1, true)
end

local function numShown() return M.MacroSelector.numMacros or 0 end

local function fade(b)
  local data = b.GetElementData and b:GetElementData()
  if type(data) ~= "number" then return end
  local hit = query == "" or not on("macros.search") or (data <= numShown() and matches(M:GetMacroDataIndex(data)))
  b:SetAlpha(hit and 1 or 0.25)
end

local function search()
  if not on("macros.search") then query = "" end
  local n = 0
  if query ~= "" then
    for k = 1, numShown() do
      if matches(M:GetMacroDataIndex(k)) then n = n + 1 end
    end
  end
  foundText:SetText(query ~= "" and L["%d found"]:format(n) or "")
  M.MacroSelector.ScrollBox:ForEachFrame(fade)
end

local function selectFirst()
  for k = 1, numShown() do
    if matches(M:GetMacroDataIndex(k)) then
      M:SaveMacro()
      M:SelectMacro(k, true)
      return
    end
  end
end

-- Duplicate, copy, move ------------------------------------------------------------------------------------------

local function macroData(i)
  local name, icon, body = GetMacroInfo(i)
  if C_Macro and C_Macro.GetSelectedMacroIcon then icon = C_Macro.GetSelectedMacroIcon(i) or icon end
  return name, icon, body
end

-- A copy of macro i in the general tab, or the character tab (perChar); its new index, or nil.
local function copy(i, perChar)
  if InCombatLockdown() then
    ns.msg(L["Macros can't change in combat."])
    return
  end
  local acc, char = GetNumMacros()
  if (perChar and char >= maxCharacter()) or (not perChar and acc >= maxAccount()) then
    ns.msg(L["That macro tab is full."])
    return
  end
  local name, icon, body = macroData(i)
  if not name then return end
  return CreateMacro(name, icon, body, perChar)
end

local function refresh(newIndex)
  M:Update()
  local tab = PanelTemplates_GetSelectedTab(M)
  local inTab = newIndex and (tab == 1) == (newIndex <= maxAccount())
  M:SelectMacro(inTab and newIndex - M.macroBase or M:GetSelectedIndex(), true)
end

local function macroMenu(owner, i, atCursor)
  M:SaveMacro()
  local name = GetMacroInfo(i)
  if not name then return end
  local isChar = i > maxAccount()
  local other = isChar and (GENERAL_MACROS or "General Macros")
    or (CHARACTER_SPECIFIC_MACROS or "%s Specific Macros"):format(UnitName("player"))
  ns.menu(owner, {
    { text = name, title = true },
    { text = L["Duplicate"], func = function() refresh(copy(i, isChar)) end },
    { text = L["Copy to %s"]:format(other), func = function() refresh(copy(i, not isChar)) end },
    { text = L["Move to %s"]:format(other), func = function()
      ns.confirm(L["Move \"%s\" to %s? It leaves your action bars, as a deleted macro does."]:format(name, other),
        function()
          if copy(i, not isChar) then
            DeleteMacro(i)
            refresh()
          end
        end, { accept = L["Move"] })
    end },
  }, atCursor)
end

-- Look -----------------------------------------------------------------------------------------------------------

-- A macro or icon slot: icon and selection border kept, the rest of its art hidden, our box behind.
local function slot(b)
  if b.tufSkinned then return end
  b.tufSkinned = true
  ns.strip(b, { [b.Icon or false] = true, [b.SelectedTexture or false] = true })
  ns.hoverBorder(b, ns.backdrop(b, "bar", 1, 1, 1, 1))
end

local function macroSlot(b)
  slot(b)
  if not b.tufMenu then
    b.tufMenu = true
    b:HookScript("OnMouseUp", function(self, button)
      local data = self:GetElementData()
      if button ~= "RightButton" or not on("macros.tools") or type(data) ~= "number" or data > numShown() then return end
      macroMenu(self, M:GetMacroDataIndex(data), true)
    end)
  end
  fade(b)
end

local function skinPopup(P)
  if not P or P.tufSkinned then return end
  P.tufSkinned = true
  ns.stripKeys(P, "NineSlice", "Bg")
  ns.strip(P)
  local box = P.BorderBox
  if box then
    ns.strip(box)
    if box.NineSlice then box.NineSlice:SetAlpha(0) end
    ns.skinButton(box.OkayButton)
    ns.skinButton(box.CancelButton)
    ns.skinEditBox(box.IconSelectorEditBox)
    ns.skinDropdown(box.IconTypeDropdown)
  end
  local bg = CreateFrame("Frame", nil, P, "BackdropTemplate")
  bg:SetAllPoints()
  bg:SetFrameLevel(P:GetFrameLevel())
  ns.windowBg(bg, "macros")
  if P.IconSelector then
    ns.skinScrollBar(P.IconSelector.ScrollBar)
    ns.onScrollFrames(P.IconSelector.ScrollBox, slot)
  end
end

local function skin()
  ns.skinWindow(M, "macros")
  for _, b in ipairs({ MacroEditButton, MacroCancelButton, MacroSaveButton, MacroDeleteButton, MacroNewButton,
    MacroExitButton }) do
    ns.skinButton(b)
  end
  local tabs = { MacroFrameTab1, MacroFrameTab2 }
  for _, tab in ipairs(tabs) do
    ns.skinTab(tab, function() return PanelTemplates_GetSelectedTab(M) == tab:GetID() end)
  end
  local function paintTabs(f)
    if f ~= M then return end
    for _, tab in ipairs(tabs) do tab.tufPaint() end
  end
  hooksecurefunc("PanelTemplates_SetTab", paintTabs)
  hooksecurefunc("PanelTemplates_UpdateTabs", paintTabs)
  ns.strip(MacroFrameTextBackground)
  if MacroFrameTextBackground.NineSlice then MacroFrameTextBackground.NineSlice:SetAlpha(0) end
  ns.backdrop(MacroFrameTextBackground, "button")
  ns.skinScrollBar(MacroFrameScrollFrame.ScrollBar)
  ns.skinScrollBar(M.MacroSelector.ScrollBar)
  slot(M.SelectedMacroButton)
  skinPopup(MacroPopupFrame)
end

-- Icon search ----------------------------------------------------------------------------------------------------

local function iconsFor(q)
  local out, seen = {}, {}
  local function add(icon)
    if type(icon) == "number" and not seen[icon] then
      seen[icon] = true
      out[#out + 1] = icon
    end
  end
  local names = {}
  for name in pairs(spells()) do if name:find(q, 1, true) then names[#names + 1] = name end end
  table.sort(names)
  for _, name in ipairs(names) do add(spells()[name]) end
  local function item(id)
    local name = id and C_Item.GetItemNameByID(id)
    if name and name:lower():find(q, 1, true) then add(C_Item.GetItemIconByID(id)) end
  end
  for slotID = 1, 19 do item(GetInventoryItemID("player", slotID)) end
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for s = 1, C_Container.GetContainerNumSlots(bag) or 0 do item(C_Container.GetContainerItemID(bag, s)) end
  end
  return out
end

local function iconSearch(P)
  local e = ns.editBox(P, 200, "Spell or item name", function(text)
    local sel = P.IconSelector
    if text == "" or not on("macros.iconSearch") then
      sel:SetSelectionsDataProvider(GenerateClosure(P.GetIconByIndex, P), GenerateClosure(P.GetNumIcons, P))
      return
    end
    local list = iconsFor(text)
    sel:SetSelectionsDataProvider(function(i) return list[i] end, function() return #list end)
  end)
  e:SetPoint("TOPLEFT", P, "BOTTOMLEFT", 8, -2)
  e:SetPoint("TOPRIGHT", P, "BOTTOMRIGHT", -8, -2)
  P:HookScript("OnShow", function()
    e:SetShown(on("macros.iconSearch"))
    e:SetText("")
  end)
end

-- Setup ----------------------------------------------------------------------------------------------------------

local function setup()
  M = MacroFrame
  if not (M and M.MacroSelector and MacroFrameText) then return end
  base.frame = { M:GetSize() }
  base.bg = { MacroFrameTextBackground:GetSize() }
  base.scroll = { MacroFrameScrollFrame:GetSize() }
  skin()

  overlay = MacroFrameText:CreateFontString(nil, "OVERLAY")
  overlay:SetFontObject(MacroFrameText:GetFontObject() or "GameFontHighlightSmall")
  overlay:SetPoint("TOPLEFT")
  overlay:SetPoint("TOPRIGHT")
  overlay:SetJustifyH("LEFT")
  overlay:SetJustifyV("TOP")
  overlay:SetWordWrap(true)
  overlay:SetNonSpaceWrap(true)
  MacroFrameText:HookScript("OnTextChanged", paintText)
  MacroFrameText:HookScript("OnShow", paintText)
  MacroFrameText:HookScript("OnHide", paintText)

  unsavedText = ns.text(M, "GameFontNormalSmall")
  unsavedText:SetPoint("LEFT", MacroFrameCharLimitText, "RIGHT", 10, 0)
  unsavedText:SetText(L["unsaved"])
  unsavedText:Hide()

  searchBox = ns.editBox(M, 120, "Search", function(text)
    query = text
    search()
  end)
  searchBox:SetHeight(18)
  searchBox:SetPoint("TOPLEFT", 8, -4)
  searchBox:SetScript("OnEnterPressed", function(self)
    selectFirst()
    self:ClearFocus()
  end)
  foundText = ns.text(M, "GameFontHighlightSmall")
  foundText:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)

  moreButton = ns.button(M, "More...", 80, 22, function(b)
    local i = selectedIndex()
    if i then macroMenu(b, i) end
  end)
  moreButton:SetPoint("LEFT", MacroDeleteButton, "RIGHT", 4, 0)

  ns.onScrollFrames(M.MacroSelector.ScrollBox, macroSlot)
  hooksecurefunc(M, "Update", function()
    counts()
    search()
    paintText()
  end)
  -- Blizzard's Cancel only redraws the list; put the saved text back too
  MacroCancelButton:HookScript("OnClick", function()
    local k = M:GetSelectedIndex()
    if k then M:SelectMacro(k) end
  end)
  hooksecurefunc(M, "SelectMacro", paintText)
  hooksecurefunc(M, "SaveMacro", paintText)
  iconSearch(MacroPopupFrame)

  local function apply()
    size()
    searchBox:SetShown(on("macros.search"))
    foundText:SetShown(on("macros.search"))
    moreButton:SetShown(on("macros.tools"))
    if M:IsShown() then
      counts()
      search()
      paintText()
    end
  end
  M:HookScript("OnShow", apply)
  table.insert(ns.applyFns, apply)
  apply()
end

ns.atLogin(function()
  if not ns.opt("macros.on") then return end
  ns.whenLoaded("Blizzard_MacroUI", setup)
end)
