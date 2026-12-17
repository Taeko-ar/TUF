-- Professions window: replaces Blizzard's ProfessionsFrame, which still opens (K, the menu bar button, clicking a
-- profession all go through Blizzard) but is shrunk to an invisible dot: the game pins it in place and an
-- invisible frame would still catch clicks. This window has its own position, saved, and can be dragged.
-- Two pages: the book (your professions, this file) and crafting (Crafting.lua).

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFProfessionsFrame", UIParent, "BackdropTemplate")
f:SetSize(760, 560)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "professions")
ns.movable(f, "professions")

local prof = { frame = f }
ns.prof = prof

f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
ns.closeButton(f, function() HideUIPanel(ProfessionsFrame) end)

-- pages share the area under the title bar
local function page()
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", 0, -60)
  p:SetPoint("BOTTOMRIGHT")
  p:Hide()
  return p
end
prof.book = page()
prof.craft = page()

-- Top row: "Professions" (book) and one button per profession with a crafting window.
local bookButton = ns.button(f, "Professions", 90, 22, function()
  prof.page = "book"
  prof.refresh()
end)
bookButton:SetPoint("TOPLEFT", 10, -32)

local profButtons = {}

-- {name, icon, rank, maxRank, modifier, skillLine, spells = {{slot, spellID, name, icon}}, canCraft}
local function professions()
  local out = {}
  local p1, p2, firstAid, fish, cook = GetProfessions() -- this order on Forever (Blizzard's ProfessionsBook.lua)
  for _, index in ipairs({ p1, p2, cook, firstAid, fish }) do
    if index then
      local name, icon, rank, maxRank, numSpells, offset, skillLine, modifier = GetProfessionInfo(index)
      local p = { name = name, icon = icon, rank = rank, maxRank = maxRank, modifier = modifier or 0,
        skillLine = skillLine, spells = {} }
      for i = 1, numSpells or 0 do
        local info = C_SpellBook.GetSpellBookItemInfo(offset + i, Enum.SpellBookSpellBank.Player)
        if info and info.spellID then
          p.spells[#p.spells + 1] = { slot = offset + i, spellID = info.spellID, name = info.name, icon = info.iconID }
        end
      end
      local first = p.spells[1]
      p.canCraft = first and C_TradeSkillUI.CanTradeSkillShowCraftingUI(first.spellID) or false
      out[#out + 1] = p
    end
  end
  return out
end
prof.professions = professions

-- Shift-click: put the profession's link into the open chat, like Blizzard's spellbook. Gathering professions
-- (Skinning, ...) have no recipe list, so they link their spell instead.
local function linkProfession(p)
  local first = p and p.spells[1]
  if not (first and IsModifiedClick("CHATLINK")) then return end
  local bank = Enum.SpellBookSpellBank.Player
  local link = C_SpellBook.GetSpellBookItemTradeSkillLink and C_SpellBook.GetSpellBookItemTradeSkillLink(first.slot, bank)
    or C_Spell.GetSpellLink(first.spellID)
  if link then ChatEdit_InsertLink(link) end
  return true
end

local function openProfession(skillLine)
  prof.page = "craft"
  C_TradeSkillUI.OpenTradeSkill(skillLine)
  prof.refresh()
end

local function drawProfButtons(list)
  local x = 0
  for _, p in ipairs(list) do
    if p.canCraft then
      x = x + 1
      local b = profButtons[x]
      if not b then
        b = CreateFrame("Button", nil, f, "BackdropTemplate")
        ns.flat(b, "button")
        b:SetSize(24, 24)
        b:SetPoint("LEFT", bookButton, "RIGHT", 8 + (x - 1) * 28, 0)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 2, -2)
        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b:SetScript("OnClick", function(self) if not linkProfession(self.p) then openProfession(self.skillLine) end end)
        b:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
          GameTooltip:SetText(self.name, 1, 1, 1)
          GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        profButtons[x] = b
      end
      b.skillLine, b.name, b.p = p.skillLine, p.name, p
      b.icon:SetTexture(p.icon)
      ns.border(b, prof.page == "craft" and prof.openSkillLine() == p.skillLine and "accent" or "normal")
      b:Show()
    end
  end
  for k = x + 1, #profButtons do profButtons[k]:Hide() end
end

-- skill line of the open trade skill, nil when none is open
function prof.openSkillLine()
  local info = C_TradeSkillUI.GetBaseProfessionInfo()
  if info and info.professionID and info.professionID ~= 0 then return info.professionID end
end

-- Book page ------------------------------------------------------------------------------------------------------

local cards = {}

local function spellButton(parent)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  ns.flat(b, "button")
  b:SetSize(30, 30)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b:SetScript("OnClick", function(self)
    if IsModifiedClick("CHATLINK") then ChatEdit_InsertLink(C_Spell.GetSpellLink(self.spell.spellID)) end
  end)
  b:RegisterForDrag("LeftButton")
  -- casting from an addon needs secure buttons, which would stop this window closing in combat; drag it to a bar
  b:SetScript("OnDragStart", function(self)
    C_SpellBook.PickupSpellBookItem(self.spell.slot, Enum.SpellBookSpellBank.Player)
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSpellByID(self.spell.spellID)
    GameTooltip:AddLine(L["Drag to an action bar to use it."], 0.6, 0.6, 0.6)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function card(i)
  local c = cards[i]
  if c then return c end
  c = CreateFrame("Frame", nil, prof.book, "BackdropTemplate")
  ns.flat(c, "card")
  c:SetHeight(70)
  c:EnableMouse(true)
  c:SetScript("OnMouseUp", function(self, button)
    local p = self.p
    if button ~= "RightButton" then return linkProfession(p) end
    -- unlearn: Blizzard's own confirmation popup, as its ProfessionsBook does
    ns.menu(self, { { text = p.name, title = true }, { text = UNLEARN or "Unlearn", func = function()
      StaticPopup_Show("UNLEARN_SKILL", p.name, nil, p.skillLine)
    end } }, true)
  end)
  c:SetPoint("TOPLEFT", 12, -8 - (i - 1) * 78)
  c:SetPoint("TOPRIGHT", -12, -8 - (i - 1) * 78)
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(44, 44)
  c.icon:SetPoint("LEFT", 12, 0)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.name = ns.text(c, "GameFontNormalLarge")
  c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, -2)
  c.bar = ns.bar(c)
  c.bar:SetSize(220, 16)
  c.bar:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 12, 2)
  c.bar:SetStatusBarColor(0.1, 0.45, 0.1)
  c.open = ns.button(c, "Open", 70, 22, function(self) openProfession(self:GetParent().skillLine) end)
  c.open:SetPoint("RIGHT", -12, 0)
  c.spells = { spellButton(c), spellButton(c) }
  c.spells[1]:SetPoint("RIGHT", c.open, "LEFT", -12, 0)
  c.spells[2]:SetPoint("RIGHT", c.spells[1], "LEFT", -6, 0)
  cards[i] = c
  return c
end

local empty = ns.text(prof.book, "GameFontDisable")
empty:SetPoint("CENTER")
empty:SetText(L["You have no professions yet. Visit a trainer."])

local function drawBook(list)
  for i, p in ipairs(list) do
    local c = card(i)
    c.skillLine, c.p = p.skillLine, p
    c.icon:SetTexture(p.icon)
    c.name:SetText(p.name)
    c.bar:SetMinMaxValues(0, math.max(p.maxRank or 1, 1))
    c.bar:SetValue(p.rank or 0)
    local mod = p.modifier ~= 0 and (" (%+d)"):format(p.modifier) or ""
    c.bar.text:SetText(("%d / %d%s"):format(p.rank or 0, p.maxRank or 0, mod))
    c.open:SetShown(p.canCraft)
    for k, b in ipairs(c.spells) do
      -- the first spell opens the crafting window (the Open button does that); show the extra ones (Smelting, ...)
      local spell = p.spells[k + 1]
      b.spell = spell
      b:SetShown(spell ~= nil and ns.opt("prof.spells"))
      if spell then b.icon:SetTexture(spell.icon) end
    end
    if not p.canCraft and p.spells[1] then -- gathering / fishing: its one spell is useful on a bar
      local b = c.spells[1]
      b.spell = p.spells[1]
      b.icon:SetTexture(p.spells[1].icon)
      b:SetShown(ns.opt("prof.spells"))
    end
    c:Show()
  end
  for i = #list + 1, #cards do cards[i]:Hide() end
  empty:SetShown(#list == 0)
end

-- Window ---------------------------------------------------------------------------------------------------------

function prof.refresh()
  if not f:IsShown() then return end
  local list = professions()
  if prof.page == "craft" and not prof.openSkillLine() then prof.page = "book" end
  drawProfButtons(list)
  prof.book:SetShown(prof.page == "book")
  prof.craft:SetShown(prof.page == "craft")
  if prof.page == "book" then
    f.title:SetText(TRADE_SKILLS or "Professions")
    drawBook(list)
  else
    local info = C_TradeSkillUI.GetBaseProfessionInfo()
    f.title:SetText(info and info.professionName or "")
    if prof.drawCraft then prof.drawCraft() end
  end
end

local pending = false
function prof.queueRefresh() -- many events arrive together: one redraw
  if pending or not f:IsShown() then return end
  pending = true
  C_Timer.After(0.1, function()
    pending = false
    prof.refresh()
  end)
end

local function hideBlizzard(hide)
  ProfessionsFrame:SetAlpha(hide and 0 or 1)
  ProfessionsFrame:SetScale(hide and 0.01 or 1)
end

local function cover()
  if not ns.opt("replaceProfessions") then
    hideBlizzard(false)
    return
  end
  hideBlizzard(true)
  ns.placeSaved(f, "professions")
  local bookShown = ProfessionsFrame.BookPage and ProfessionsFrame.BookPage:IsShown()
  prof.page = (bookShown or not prof.openSkillLine()) and "book" or "craft"
  f:Show()
  prof.refresh()
end

local function hook()
  ProfessionsFrame:HookScript("OnShow", cover)
  ProfessionsFrame:HookScript("OnHide", function() f:Hide() end)
end

ns.window("professions", { label = "Professions window", frames = { f }, place = function()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

table.insert(ns.applyFns, function()
  f:SetSize(ns.opt("prof.width"), ns.opt("prof.height"))
  if not ProfessionsFrame then return end
  if not ns.opt("replaceProfessions") and f:IsShown() then -- turned off while open: back to Blizzard's
    f:Hide()
    hideBlizzard(false)
  elseif ns.opt("replaceProfessions") and ProfessionsFrame:IsShown() and not f:IsShown() then
    cover()
  else
    prof.refresh()
  end
end)

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_NAME_UPDATE",
  "SKILL_LINES_CHANGED", "CHAT_MSG_SKILL", "BAG_UPDATE_DELAYED", "SPELL_UPDATE_COOLDOWN", "GET_ITEM_INFO_RECEIVED" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == "Blizzard_Professions" then hook() end
    return
  end
  if event == "TRADE_SKILL_SHOW" then prof.page = "craft" end
  prof.queueRefresh()
end)

local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
if isLoaded("Blizzard_Professions") then hook() end
