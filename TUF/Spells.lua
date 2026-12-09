-- Spellbook window: every spell in rows (General, each class school, pet, professions), search, highest rank only
-- or all ranks, the next rank and when you can train it, a mark on spells that are on no action bar. Click a row to
-- cast it (secure buttons), drag it to an action bar.
-- Combat: the rows are secure buttons, so the window is protected. It opens and closes in combat only through its
-- key (P) and the menu button (both secure handlers) and its own close button; the list, search and folding stay as
-- they were until combat ends; Esc closes it only out of combat.
-- Blizzard's spellbook (PlayerSpellsFrame) is not changed: we take over the spellbook key and button only, and a
-- "Blizzard window" button opens it.
-- Next ranks: ns.SPELL_RANKS (SpellRanks.lua, generated from the game data) gives every rank's level; class trainer
-- visits are saved (ns.db.trainerSpells[class]) and add the cost, and the spells you don't know yet.

local _, ns = ...
local L = ns.L

local BANK_PLAYER = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
local BANK_PET = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Pet or 1
local SPELL_TYPE = Enum.SpellBookItemType and Enum.SpellBookItemType.Spell or 1
local FUTURE_TYPE = Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell or 2

local f = CreateFrame("Frame", "TUFSpellsFrame", UIParent, "BackdropTemplate")
f:SetSize(520, 560)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "spells")
ns.movable(f, "spells")
f.canDrag = function() return not InCombatLockdown() end
f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
f.title:SetText(SPELLBOOK or "Spellbook")

-- A button that shows / hides f, in combat too (secure snippet). Used for the key, the menu button and close.
local function secureToggle(name, parent, hideOnly)
  local b = CreateFrame("Button", name, parent or UIParent, "SecureHandlerClickTemplate")
  b:SetFrameRef("win", f)
  b:SetAttribute("_onclick", hideOnly and [[ self:GetFrameRef("win"):Hide() ]] or [[
    local w = self:GetFrameRef("win")
    if w:IsShown() then w:Hide() else w:Show() end
  ]])
  return b
end

-- close button: our look, secure click
local close = secureToggle(nil, f, true)
close:SetSize(20, 20)
close:SetPoint("TOPRIGHT", -4, -4)
do
  local look = CreateFrame("Frame", nil, close, "BackdropTemplate")
  look:SetAllPoints()
  ns.flat(look, "button")
  for _, angle in ipairs({ 45, -45 }) do
    local line = look:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.85, 0.85, 0.85, 1)
    line:SetSize(12, 2)
    line:SetPoint("CENTER")
    line:SetRotation(math.rad(angle))
  end
  close:HookScript("OnEnter", function() ns.border(look, "hover") end)
  close:HookScript("OnLeave", function() ns.border(look, "normal") end)
end

local function db()
  ns.db.spells = ns.db.spells or {}
  ns.db.spells.closed = ns.db.spells.closed or {}
  return ns.db.spells
end

local function classFile() return select(2, UnitClass("player")) end

local function rankOf(subName)
  return subName and tonumber(subName:match("(%d+)")) or nil
end

-- Trainer visits ---------------------------------------------------------------------------------------------------
-- ns.db.trainerSpells[CLASS]["Name|N"] (N: rank number, any client language) = {name, rank, level, cost, id}; kept
-- across visits (trainer filters
-- show only part of the list at a time).

local function saveTrainer()
  if IsTradeskillTrainer and IsTradeskillTrainer() then return end
  ns.db.trainerSpells = ns.db.trainerSpells or {}
  local cls = classFile()
  ns.db.trainerSpells[cls] = ns.db.trainerSpells[cls] or {}
  local saved = ns.db.trainerSpells[cls]
  for i = 1, GetNumTrainerServices() or 0 do
    local name, _, _, reqLevel, subText = GetTrainerServiceInfo(i)
    if name then
      local data = C_TooltipInfo and C_TooltipInfo.GetTrainerService and C_TooltipInfo.GetTrainerService(i)
      saved[name .. "|" .. (rankOf(subText) or "")] = { name = name, rank = rankOf(subText), level = reqLevel or 0,
        cost = GetTrainerServiceCost(i) or 0, id = data and data.id }
    end
  end
end

local function trainerCost(name, rank)
  local saved = ns.db.trainerSpells and ns.db.trainerSpells[classFile()]
  -- "Name|Rank N": saved by older versions (English clients)
  local e = saved and (saved[name .. "|" .. (rank or "")] or rank and saved[name .. "|Rank " .. rank])
  return e and e.cost
end

-- Next rank of a spell you know: {rank, level, cost, now, unseen} or nil. The game data gives every rank's level but
-- not where it is learned (some ranks are books or drops, e.g. Healing Wave 10): "now" (train now) needs your level
-- and a class trainer having listed that rank (cost known); unseen: your level, but no trainer listed it yet.
-- SpellRanks.lua is keyed by English name: this client's names come from each spell's first rank ID.
local localRanks
local function ranksOf(name)
  if not localRanks then
    localRanks = {}
    for english, ranks in pairs(ns.SPELL_RANKS and ns.SPELL_RANKS[classFile()] or {}) do
      localRanks[C_Spell.GetSpellName(ranks[1][1]) or english] = ranks
    end
  end
  return localRanks[name]
end

local function nextRank(name, rank)
  local ranks = ranksOf(name)
  if not ranks or not rank then return end
  for _, r in ipairs(ranks) do
    if r[2] > rank then
      local cost, reached = trainerCost(name, r[2]), r[3] <= UnitLevel("player")
      return { rank = r[2], level = r[3], cost = cost, now = reached and cost ~= nil, unseen = reached and cost == nil }
    end
  end
end

-- Reading the spellbook ---------------------------------------------------------------------------------------------

local function onBars(ids)
  if not (C_ActionBar and C_ActionBar.FindSpellActionButtons) then return true end
  for _, id in ipairs(ids) do
    local slots = C_ActionBar.FindSpellActionButtons(id)
    if slots and #slots > 0 then return true end
  end
  return false
end

-- One group's spells from a book range: { {name, rank, subName, spellID, icon, passive, slot, bank, ids} },
-- highest rank only unless allRanks (ids: every rank's spell ID, for the action bar check).
local function readRange(offset, count, bank, allRanks)
  local out, byName = {}, {}
  for slot = offset + 1, offset + count do
    local info = C_SpellBook.GetSpellBookItemInfo(slot, bank)
    if info and info.name and (info.itemType == SPELL_TYPE or info.itemType == FUTURE_TYPE) then
      local s = { name = info.name, subName = info.subName, rank = rankOf(info.subName), spellID = info.spellID,
        icon = info.iconID, passive = info.isPassive, future = info.itemType == FUTURE_TYPE, slot = slot, bank = bank }
      local prev = byName[s.name]
      if allRanks or not prev then
        out[#out + 1] = s
        s.ids = { s.spellID }
        byName[s.name] = s
      else
        prev.ids[#prev.ids + 1] = s.spellID
        if (s.rank or 0) > (prev.rank or 0) and not s.future then -- keep the highest known rank on the row
          local ids = prev.ids
          for k, v in pairs(s) do prev[k] = v end
          prev.ids = ids
        end
      end
    end
  end
  return out
end

-- Groups: { {key, name, icon, spells} }
local function groups()
  local out, all = {}, db().allRanks
  if all == nil then all = ns.opt("spells.allRanks") end
  for i = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
    local line = C_SpellBook.GetSpellBookSkillLineInfo(i)
    if line and not line.shouldHide and (line.numSpellBookItems or 0) > 0 and not line.offSpecID then
      out[#out + 1] = { key = "line:" .. (line.name or i), name = line.name or "?", icon = line.iconID,
        spells = readRange(line.itemIndexOffset or 0, line.numSpellBookItems, BANK_PLAYER, all) }
    end
  end
  if ns.opt("spells.pet") and C_SpellBook.HasPetSpells then
    local n = C_SpellBook.HasPetSpells()
    if n and n > 0 then
      out[#out + 1] = { key = "pet", name = PET or "Pet", spells = readRange(0, n, BANK_PET, all), pet = true }
    end
  end
  if ns.opt("spells.professions") and GetProfessions then
    local spells = {}
    for _, idx in ipairs({ GetProfessions() }) do
      if idx then
        local _, _, _, _, numAbilities, offset = GetProfessionInfo(idx)
        for _, s in ipairs(readRange(offset or 0, numAbilities or 0, BANK_PLAYER, all)) do spells[#spells + 1] = s end
      end
    end
    if #spells > 0 then out[#out + 1] = { key = "prof", name = TRADE_SKILLS or "Professions", spells = spells } end
  end
  -- spells your trainer teaches that you don't know any rank of (saved at the last visit)
  local saved = ns.opt("spells.trainerList") and ns.db.trainerSpells and ns.db.trainerSpells[classFile()]
  if saved then
    local known = {}
    for _, g in ipairs(out) do
      for _, s in ipairs(g.spells) do known[s.name] = true end
    end
    local best = {}
    for _, e in pairs(saved) do
      if not known[e.name] and (not best[e.name] or (e.rank or 0) < (best[e.name].rank or 0)) then best[e.name] = e end
    end
    local spells = {}
    for _, e in pairs(best) do
      spells[#spells + 1] = { name = e.name, rank = e.rank, subName = e.rank and L["Rank %d"]:format(e.rank) or nil,
        spellID = e.id, icon = e.id and C_Spell.GetSpellTexture(e.id), trainer = e, ids = {} }
    end
    table.sort(spells, function(a, b)
      if a.trainer.level ~= b.trainer.level then return a.trainer.level < b.trainer.level end
      return a.name < b.name
    end)
    if #spells > 0 then out[#out + 1] = { key = "trainer", name = L["Not learned yet (trainer)"], spells = spells } end
  end
  return out
end

-- Rows ---------------------------------------------------------------------------------------------------------------

local search, filter = "", "all"
local refresh -- set below

local function costText(id)
  local parts = {}
  if C_Spell.GetSpellPowerCost then
    for _, c in ipairs(C_Spell.GetSpellPowerCost(id) or {}) do
      if c.cost and c.cost > 0 then parts[#parts + 1] = c.cost .. " " .. (_G[c.name or ""] or c.name or ""):lower() end
    end
  end
  local info = C_Spell.GetSpellInfo(id)
  if info then
    parts[#parts + 1] = (info.castTime or 0) > 0 and ("%.1f s"):format(info.castTime / 1000) or "instant"
    if (info.maxRange or 0) > 0 then parts[#parts + 1] = L["%d yd"]:format(info.maxRange) end
  end
  return table.concat(parts, "  ")
end

local function initRow(row)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:RegisterForDrag("LeftButton")
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(28, 28)
  row.icon:SetPoint("LEFT", 4, 0)
  row.name = ns.text(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
  row.name:SetPoint("RIGHT", -150, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.sub = ns.text(row, "GameFontDisableSmall")
  row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
  row.sub:SetPoint("RIGHT", -150, 0)
  row.sub:SetJustifyH("LEFT")
  row.sub:SetWordWrap(false)
  row.right = ns.text(row, "GameFontHighlightSmall")
  row.right:SetPoint("TOPRIGHT", -6, -4)
  row.right:SetJustifyH("RIGHT")
  row.right2 = ns.text(row, "GameFontHighlightSmall")
  row.right2:SetPoint("BOTTOMRIGHT", -6, 4)
  row.right2:SetJustifyH("RIGHT")
  row.head = ns.text(row, "GameFontNormal")
  row.head:SetPoint("LEFT", 6, 0)
  row:HookScript("OnClick", function(self, button)
    local it = self.item
    if not it or InCombatLockdown() then return end
    if it.header then
      db().closed[it.key] = not db().closed[it.key] or nil
      refresh()
    elseif button == "RightButton" and it.spellID then
      local link = C_Spell.GetSpellLink(it.spellID)
      if link then ChatEdit_InsertLink(link) end
    end
  end)
  row:SetScript("OnDragStart", function(self)
    local s = self.item
    if not s or s.header or s.trainer then return end
    if s.bank == BANK_PET then C_SpellBook.PickupSpellBookItem(s.slot, BANK_PET) else C_Spell.PickupSpell(s.spellID) end
  end)
  row:SetScript("OnEnter", function(self)
    local s = self.item
    if not s or s.header then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if s.bank == BANK_PET then GameTooltip:SetSpellBookItem(s.slot, BANK_PET)
    elseif s.spellID then GameTooltip:SetSpellByID(s.spellID) end
    if s.next then
      GameTooltip:AddLine(L["Next: Rank %d at level %d%s"]:format(s.next.rank, s.next.level,
        s.next.cost and s.next.cost > 0 and (" (" .. ns.money(s.next.cost) .. ")") or ""), 0.4, 1, 0.4)
      if s.next.unseen then
        GameTooltip:AddLine(L["No class trainer has listed this rank: it may come from a book, a drop or a quest."],
          0.6, 0.6, 0.6, true)
      end
    end
    if s.trainer then
      GameTooltip:AddLine(L["Trainer: level %d%s"]:format(s.trainer.level,
        s.trainer.cost > 0 and (", " .. ns.money(s.trainer.cost)) or ""), 0.4, 1, 0.4)
    end
    if s.offBar then GameTooltip:AddLine(L["Not on any action bar"], 1, 0.5, 0.25) end
    GameTooltip:AddLine(L["Click: cast. Drag: to an action bar. Right-click: link"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function drawRow(row, s)
  local header = s.header and true or false
  row.head:SetShown(header)
  for _, w in ipairs({ row.icon, row.name, row.sub, row.right, row.right2 }) do w:SetShown(not header) end
  -- secure attributes: only out of combat (the list doesn't redraw in combat)
  local castable = not header and not s.passive and not s.future and not s.trainer and s.spellID ~= nil
  row:SetAttribute("type1", castable and "spell" or nil)
  row:SetAttribute("spell", castable and (s.bank == BANK_PET and s.name or s.spellID) or nil)
  if header then
    row.head:SetText((db().closed[s.key] and "+ " or "- ") .. s.name .. L["  |cff999999(%d)|r"]:format(s.count))
    return
  end
  row.icon:SetTexture(s.icon)
  row.icon:SetDesaturated(s.future or s.trainer ~= nil)
  row.name:SetText(s.name .. (s.subName and s.subName ~= "" and ("  |cff999999" .. s.subName .. "|r") or ""))
  if s.future or s.trainer then row.name:SetTextColor(0.6, 0.6, 0.6) else row.name:SetTextColor(1, 1, 1) end
  if s.passive then row.sub:SetText(SPELL_PASSIVE or "Passive")
  elseif s.trainer then row.sub:SetText(L["Level %d at the trainer"]:format(s.trainer.level))
  elseif ns.opt("spells.cost") and s.spellID then row.sub:SetText(costText(s.spellID))
  else row.sub:SetText("") end
  local r1, r2 = "", ""
  if s.next then
    r1 = s.next.now and L["|cff66ff66Rank %d: train now|r"]:format(s.next.rank)
      or s.next.unseen and L["|cff999999Rank %d: not at trainer|r"]:format(s.next.rank)
      or L["|cff999999Rank %d at %d|r"]:format(s.next.rank, s.next.level)
    if s.next.cost and s.next.cost > 0 then r2 = ns.money(s.next.cost) end
  elseif s.trainer then
    r1 = s.trainer.level <= UnitLevel("player") and "|cff66ff66" .. L["train now"] .. "|r" or L["|cff999999at %d|r"]:format(s.trainer.level)
    if s.trainer.cost > 0 then r2 = ns.money(s.trainer.cost) end
  end
  if s.offBar then r2 = "|cffff8040" .. L["not on a bar"] .. "|r" .. (r2 ~= "" and ("  " .. r2) or "") end
  row.right:SetText(r1)
  row.right2:SetText(r2)
end

-- Layout -------------------------------------------------------------------------------------------------------------

local searchBox = ns.editBox(f, 160, "Search", function(text)
  search = text
  refresh()
end)
searchBox:SetPoint("TOPLEFT", 10, -30)

local filterButtons = {}
for i, def in ipairs({ { "all", "All" }, { "train", "Trainable" }, { "offbar", "Not on bars" } }) do
  local b = ns.button(f, def[2], 76, 20, function()
    filter = def[1]
    refresh()
  end)
  b:SetPoint("TOPLEFT", 176 + (i - 1) * 80, -30)
  filterButtons[def[1]] = b
end

local list = ns.list(f, function() return ns.opt("spells.row") end, initRow, drawRow, "SecureActionButtonTemplate")
list:SetPoint("TOPLEFT", 10, -58)
list:SetPoint("BOTTOMRIGHT", -10, 44)

local ranksCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
ranksCheck:SetSize(22, 22)
ranksCheck:SetPoint("BOTTOMLEFT", 10, 12)
local ranksText = ns.text(f, "GameFontHighlightSmall")
ranksText:SetPoint("LEFT", ranksCheck, "RIGHT", 0, 0)
ranksText:SetText(L["All ranks"])
ranksCheck:SetScript("OnClick", function(self)
  db().allRanks = self:GetChecked() and true or false
  refresh()
end)

local status = ns.text(f, "GameFontHighlightSmall")
status:SetPoint("LEFT", ranksText, "RIGHT", 12, 0)

local blizz = ns.button(f, "Blizzard window", 110, 22, function()
  if InCombatLockdown() then return end
  f:Hide()
  if PlayerSpellsUtil and PlayerSpellsUtil.OpenToSpellBookTab then PlayerSpellsUtil.OpenToSpellBookTab()
  elseif ToggleSpellBook then ToggleSpellBook(BOOKTYPE_SPELL or "spell") end
end)
blizz:SetPoint("BOTTOMRIGHT", -12, 12)

local function matches(s)
  if search ~= "" and not s.name:lower():find(search, 1, true) then return false end
  if filter == "train" then return (s.next and s.next.now) or (s.trainer and s.trainer.level <= UnitLevel("player")) end
  if filter == "offbar" then return s.offBar end
  return true
end

local dirty = false
refresh = function()
  if not f:IsShown() then return end
  if InCombatLockdown() then
    dirty = true
    status:SetText(L["|cffff8040Combat: list frozen|r"])
    return
  end
  dirty = false
  f:SetSize(ns.opt("spells.width"), ns.opt("spells.height"))
  for k, b in pairs(filterButtons) do ns.select(b, k == filter) end
  local allRanks = db().allRanks
  if allRanks == nil then allRanks = ns.opt("spells.allRanks") end
  ranksCheck:SetChecked(allRanks)
  local items, trainable, offBar = {}, 0, 0
  for _, g in ipairs(groups()) do
    local shown = {}
    for _, s in ipairs(g.spells) do
      if not s.trainer and not s.future and ns.opt("spells.nextRank") then s.next = nextRank(s.name, s.rank) end
      s.offBar = ns.opt("spells.notOnBar") and not s.passive and not s.future and not s.trainer and not g.pet
        and not onBars(s.ids)
      if (s.next and s.next.now) or (s.trainer and s.trainer.level <= UnitLevel("player")) then trainable = trainable + 1 end
      if s.offBar then offBar = offBar + 1 end
      if matches(s) then shown[#shown + 1] = s end
    end
    if #shown > 0 then
      items[#items + 1] = { header = true, key = g.key, name = g.name, count = #shown }
      if not db().closed[g.key] or search ~= "" then
        for _, s in ipairs(shown) do items[#items + 1] = s end
      end
    end
  end
  list.set(items)
  status:SetText(L["%d trainable, %d not on bars"]:format(trainable, offBar))
end

f:SetScript("OnShow", function()
  if not InCombatLockdown() then ns.placeSaved(f, "spells") end
  PlaySound(SOUNDKIT.IG_SPELLBOOK_OPEN or 829)
  refresh()
end)
f:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_SPELLBOOK_CLOSE or 830) end)

ns.window("spells", { label = "Spellbook window", frames = { f }, place = function()
  if InCombatLockdown() then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

-- Key, menu button, Esc -----------------------------------------------------------------------------------------------

secureToggle("TUFToggleSpells") -- clicked by the spellbook key (override binding)
local owner = CreateFrame("Frame")
local bound
local function bindKeys()
  local on = ns.opt("replaceSpells") and ns.opt("spells.bindKey")
  local keys = on and table.concat({ GetBindingKey("TOGGLESPELLBOOK") }, ",") or "off"
  if keys == bound then return end
  if InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
  bound = keys
  ClearOverrideBindings(owner)
  if keys == "off" then return end
  for _, key in ipairs({ GetBindingKey("TOGGLESPELLBOOK") }) do
    SetOverrideBindingClick(owner, false, key, "TUFToggleSpells")
  end
end

local cover
local function coverMenuButton()
  local mb = _G.SpellbookMicroButton
  if not mb or cover then return end
  cover = secureToggle("TUFSpellsMenuCover", mb)
  cover:SetAllPoints(mb)
  cover:SetFrameLevel(mb:GetFrameLevel() + 5)
  cover:HookScript("OnEnter", function(self)
    mb:LockHighlight()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(SPELLBOOK or "Spellbook", 1, 1, 1)
    GameTooltip:Show()
  end)
  cover:HookScript("OnLeave", function()
    mb:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

local function setEsc(on)
  for i = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[i] == "TUFSpellsFrame" then table.remove(UISpecialFrames, i) end
  end
  if on then tinsert(UISpecialFrames, "TUFSpellsFrame") end
end

local function update()
  if InCombatLockdown() then return end
  bindKeys()
  if cover then cover:SetShown(ns.opt("replaceSpells") and ns.opt("spells.menuCover")) end
  setEsc(ns.opt("escClose"))
  if not ns.opt("replaceSpells") then f:Hide() end
end

table.insert(ns.applyFns, function()
  update()
  refresh()
end)

-- Level-up: the ranks you can train now ----------------------------------------------------------------------------

local function levelUp(level)
  if not ns.opt("spells.levelUp") then return end
  local names, unseen, total = {}, {}, 0
  for _, g in ipairs(groups()) do
    for _, s in ipairs(g.spells) do
      local n = not s.trainer and not s.future and nextRank(s.name, s.rank)
      if n and n.level == level then
        if n.cost then
          names[#names + 1] = ("%s %d"):format(s.name, n.rank)
          total = total + n.cost
        else
          unseen[#unseen + 1] = ("%s %d"):format(s.name, n.rank)
        end
      elseif s.trainer and s.trainer.level == level then
        names[#names + 1] = s.name
        total = total + s.trainer.cost
      end
    end
  end
  if #names > 0 then
    ns.msg(L["level %d: %d new at your trainer: %s. Cost %s."]:format(level, #names, table.concat(names, ", "),
      ns.money(total)))
  end
  if #unseen > 0 then
    ns.msg(L["level %d, not seen at a trainer yet (trainer, book or drop): %s."]:format(level, table.concat(unseen, ", ")))
  end
end

-- Events -------------------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
  "SPELLS_CHANGED", "ACTIONBAR_SLOT_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP", "TRAINER_SHOW",
  "TRAINER_UPDATE", "PET_BAR_UPDATE" }) do
  events:RegisterEvent(e)
end
local queued = false
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "PLAYER_LOGIN" then
    coverMenuButton()
    update()
    return
  end
  if event == "UPDATE_BINDINGS" then update() return end
  if event == "PLAYER_REGEN_DISABLED" then setEsc(false) return end -- Esc can't hide a protected window in combat
  if event == "PLAYER_REGEN_ENABLED" then
    update()
    if dirty then refresh() end
    return
  end
  if event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then saveTrainer() end
  if event == "PLAYER_LEVEL_UP" then C_Timer.After(2, function() levelUp(arg1) end) end
  if queued or not f:IsShown() then return end
  queued = true -- many events arrive together: one redraw
  C_Timer.After(0.2, function()
    queued = false
    refresh()
  end)
end)
