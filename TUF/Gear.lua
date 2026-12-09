-- Gear slots shared by the Character tab and the Inspect window: icon, item level, quality border and the
-- enchant name next to each slot.

local _, ns = ...
local L = ns.L

local SLOT_SIZE, GAP, TOP = 36, 4, -50
ns.SLOT_SIZE, ns.GAP, ns.SLOTS_TOP = SLOT_SIZE, GAP, TOP
local LEFT = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
local RIGHT = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
local BOTTOM = { "MainHand", "SecondaryHand", "Ranged" }


local SHORT = {
  ITEM_MOD_STRENGTH_SHORT = "Str", ITEM_MOD_AGILITY_SHORT = "Agi", ITEM_MOD_STAMINA_SHORT = "Stam",
  ITEM_MOD_INTELLECT_SHORT = "Int", ITEM_MOD_SPIRIT_SHORT = "Spi",
  ITEM_MOD_ATTACK_POWER_SHORT = "AP", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "RAP",
  ITEM_MOD_SPELL_POWER_SHORT = "SP", ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "Spell Dmg",
  ITEM_MOD_SPELL_HEALING_DONE_SHORT = "Heal",
  ITEM_MOD_CRIT_RATING_SHORT = "Crit", ITEM_MOD_HIT_RATING_SHORT = "Hit", ITEM_MOD_HASTE_RATING_SHORT = "Haste",
  ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Def", ITEM_MOD_DODGE_RATING_SHORT = "Dodge",
  ITEM_MOD_PARRY_RATING_SHORT = "Parry", ITEM_MOD_BLOCK_RATING_SHORT = "Block",
  ITEM_MOD_BLOCK_VALUE_SHORT = "Block Value", ITEM_MOD_EXPERTISE_RATING_SHORT = "Exp",
  ITEM_MOD_MANA_REGENERATION_SHORT = "Mp5", ITEM_MOD_HEALTH_REGEN_SHORT = "Hp5",
  ITEM_MOD_MANA_SHORT = "Mana", ITEM_MOD_HEALTH_SHORT = "Health",
  RESISTANCE1_NAME = "Holy Res", RESISTANCE2_NAME = "Fire Res", RESISTANCE3_NAME = "Nature Res",
  RESISTANCE4_NAME = "Frost Res", RESISTANCE5_NAME = "Shadow Res", RESISTANCE6_NAME = "Arcane Res",
}
-- armor: every armor piece has it; weapon DPS gets its own text; this client returns each resistance twice
-- (RESISTANCE5_NAME and ITEM_MOD_SHADOW_RESISTANCE_SHORT, same value), so the ITEM_MOD_ copies are dropped
local SKIP = { RESISTANCE0_NAME = true, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = true }
for _, school in ipairs({ "HOLY", "FIRE", "NATURE", "FROST", "SHADOW", "ARCANE" }) do
  SKIP["ITEM_MOD_" .. school .. "_RESISTANCE_SHORT"] = true
end

-- Our short name, else the game's string, else the key made readable ("ITEM_MOD_FOO_BAR_SHORT" -> "Foo Bar"):
-- some keys this client returns have no global string.
local function statName(key)
  if SHORT[key] then return L[SHORT[key]] end
  if type(_G[key]) == "string" then return _G[key] end
  local name = key:gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
  return (name:gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- Every equipped item that adds any of `keys` (C_Item.GetItemStats keys): { {link, value}, ... } and the sum.
-- Enchants, gems and set bonuses are not in GetItemStats, so they land in the caller's "other" remainder.
function ns.gearStat(keys)
  local list, total = {}, 0
  for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
    local link = GetInventoryItemLink("player", slot)
    local stats = link and C_Item.GetItemStats(link)
    if stats then
      local v = 0
      for _, k in ipairs(keys) do v = v + (stats[k] or 0) end
      if v ~= 0 then
        list[#list + 1] = { link, v }
        total = total + v
      end
    end
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  return list, total
end

-- "+10 Str / +9 Agi" (the biggest `count` stats), plus "41.2 Dps" for weapons (dps); nil if none or not loaded yet
local function statsText(link, count, dps)
  local stats = C_Item.GetItemStats(link)
  if not stats then return end
  local list = {}
  for key, v in pairs(stats) do
    if not SKIP[key] and v ~= 0 then list[#list + 1] = { statName(key), math.floor(v + 0.5) } end
  end
  table.sort(list, function(a, b) return a[2] > b[2] end)
  local parts = {}
  for i = 1, math.min(#list, count) do parts[i] = ("%+d %s"):format(list[i][2], list[i][1]) end
  local d = stats.ITEM_MOD_DAMAGE_PER_SECOND_SHORT
  if dps and d then parts[#parts + 1] = L["%.1f Dps"]:format(d) end
  if #parts > 0 then return table.concat(parts, " / ") end
end

-- Enchant name from the item tooltip (line type "permanent enchant"), without its "Enchanted: " label.
local ENCHANT_LINE = Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent or 15

function ns.enchant(unit, slot)
  if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return end
  local data = C_TooltipInfo.GetInventoryItem(unit, slot)
  for _, line in ipairs(data and data.lines or {}) do
    local text = line.leftText
    if line.type == ENCHANT_LINE and text and not (issecretvalue and issecretvalue(text)) then
      return (text:gsub("^[^:]+:%s*", "")) -- "Enchanted: Crusader" -> "Crusader"
    end
  end
end

local function slotInfo(name)
  local ok, id, empty = pcall(GetInventorySlotInfo, name .. "Slot") -- errors for slots this client doesn't have
  if ok then return id, empty end
end

-- Pick up / equip / drop on the slot, as Blizzard's slots do. Only a fallback for a slot Blizzard has no button for
-- (see "Blizzard's slot buttons inside ours"): in combat the game blocks PickupInventoryItem from addon code.
local function pickup(self) PickupInventoryItem(self.slot) end

-- side: where the stats / enchant text goes: "right" of the icon, "left" of it, "topleft" or "topright" (above)
local function slotButton(view, name, side)
  local id, empty = slotInfo(name)
  if not id then return end
  local b = CreateFrame("Button", nil, view.parent)
  b:SetSize(SLOT_SIZE, SLOT_SIZE)
  b.slot, b.name, b.emptyTexture, b.label = id, name, empty, _G[name:upper() .. "SLOT"] or name
  b.border = b:CreateTexture(nil, "BACKGROUND")
  b.border:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate") -- on-use cooldown (trinkets, boots...)
  b.cooldown:SetAllPoints(b.icon)
  b.ilvl = ns.text(b, "NumberFontNormal")
  b.ilvlFont = { b.ilvl:GetFont() }
  -- item stats and enchant next to the slot; long text wraps onto more lines
  b.info = ns.text(b, "GameFontHighlightSmall")
  b.info:SetWordWrap(true)
  if side == "right" then
    b.info:SetPoint("LEFT", b, "RIGHT", 4, 0)
    b.info:SetJustifyH("LEFT")
  elseif side == "left" then
    b.info:SetPoint("RIGHT", b, "LEFT", -4, 0)
    b.info:SetJustifyH("RIGHT")
  elseif side == "topleft" then -- above the slot, growing to the left
    b.info:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 3)
    b.info:SetJustifyH("RIGHT")
  else -- "topright": above the slot, growing to the right
    b.info:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 3)
    b.info:SetJustifyH("LEFT")
  end
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not GameTooltip:SetInventoryItem(view.unit, self.slot) then GameTooltip:SetText(self.label) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self, button)
    local link = GetInventoryItemLink(view.unit, self.slot)
    if link and IsModifiedClick() and HandleModifiedItemClick(link) then return end
    if view.player and button == "LeftButton" then pickup(self) end
  end)
  if view.player then
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", pickup)
    b:SetScript("OnReceiveDrag", pickup)
  end
  view.slots[#view.slots + 1] = b
  return b
end

-- While a kit / enchant waits for a target: true if it can go on the item in this slot, false if not;
-- nil when nothing is waiting.
function ns.targetable(slot)
  if not SpellIsTargeting() then return nil end
  local loc = ItemLocation:CreateFromEquipmentSlot(slot)
  if not (loc and loc:IsValid() and C_Item.DoesItemExist(loc)) then return false end -- empty slot
  if C_Spell.TargetSpellIsEnchanting() then return C_Item.DoesItemMatchTargetEnchantingSpell(loc) and true or false end
  return SpellCanTargetItem() and true or false
end

-- Blizzard's slot buttons inside ours -----------------------------------------------------------------------------
-- In combat the game blocks picking up / equipping (PickupInventoryItem) from addon code, and using an item or
-- applying a kit to an equipped one is always protected. Blizzard's own slot buttons (CharacterTrinket0Slot...)
-- are plain, unprotected buttons whose untainted scripts do all of that, in combat too. So while our Character
-- tab is open, each one is borrowed (as ElvUI's skin does): parented to our slot, laid over it, invisible
-- (alpha 0 still takes the mouse). Clicks, drags, right-click use, kits, shift-click links and the tooltip are
-- Blizzard's; ours only draws. Not protected, so the window still moves and closes in combat. Given back on hide.

local borrowed = {} -- Blizzard button -> { parent, points } it had
-- The frame's own SetAlpha: ItemButtonMixin replaces it with one that only fades the icon, border and count.
local rawSetAlpha = getmetatable(UIParent).__index.SetAlpha

local function borrow(b)
  local blizz = _G["Character" .. b.name .. "Slot"]
  if not blizz or borrowed[blizz] then return end
  local saved = { parent = blizz:GetParent(), points = {} }
  for i = 1, blizz:GetNumPoints() do saved.points[i] = { blizz:GetPoint(i) } end
  borrowed[blizz] = saved
  blizz:SetParent(b)
  blizz:ClearAllPoints()
  blizz:SetAllPoints(b)
  rawSetAlpha(blizz, 0)
  if not b.hooked then -- light our slot while the mouse is on Blizzard's
    b.hooked = true
    blizz:HookScript("OnEnter", function() if borrowed[blizz] then b:LockHighlight() end end)
    blizz:HookScript("OnLeave", function() b:UnlockHighlight() end)
  end
end

local function giveBack()
  for blizz, saved in pairs(borrowed) do
    blizz:SetParent(saved.parent)
    blizz:ClearAllPoints()
    for _, p in ipairs(saved.points) do blizz:SetPoint(unpack(p)) end
    rawSetAlpha(blizz, 1)
    borrowed[blizz] = nil
  end
end

-- Fits the text in the space between two slots: lines of (size + 3) px.
local function maxLines()
  local n = ns.opt("gear.maxLines")
  if n > 0 then return n end
  return math.max(1, math.floor((SLOT_SIZE + GAP) / (ns.opt("textSize") + 3)))
end

local function updateSlot(b, unit)
  local tex = GetInventoryItemTexture(unit, b.slot)
  local link = GetInventoryItemLink(unit, b.slot)
  b.icon:SetTexture(tex or b.emptyTexture)
  b.icon:SetDesaturated(not tex)
  b.icon:SetAlpha(tex and 1 or 0.4)
  if unit == "player" and tex and ns.opt("gear.cooldowns") then
    CooldownFrame_Set(b.cooldown, GetInventoryItemCooldown(unit, b.slot))
  else
    b.cooldown:Clear()
  end
  -- while a kit / enchant waits for a target, slots it can't go on are greyed out (as in Blizzard's window)
  local grey = unit == "player" and ns.opt("gear.kitGrey") and ns.targetable(b.slot) == false
  if grey then
    b.icon:SetDesaturated(true)
    b.icon:SetVertexColor(0.35, 0.35, 0.35)
  elseif unit == "player" and ns.opt("gear.broken") and GetInventoryItemBroken(unit, b.slot) then
    b.icon:SetVertexColor(0.9, 0.2, 0.2)
  else
    b.icon:SetVertexColor(1, 1, 1)
  end
  local quality = tex and GetInventoryItemQuality(unit, b.slot)
  local r, g, bl = ns.qualityColor(quality)
  if ns.opt("borders") and not grey then b.border:SetColorTexture(r, g, bl) else b.border:SetColorTexture(ns.qualityColor()) end

  -- item level: position, size, color
  local pos = ns.opt("gear.ilvlPos")
  b.ilvl:ClearAllPoints()
  b.ilvl:SetPoint(pos, 0, pos == "TOP" and -3 or pos == "BOTTOM" and 3 or 0)
  local size = ns.opt("gear.ilvlSize")
  b.ilvl:SetFont(b.ilvlFont[1], size > 0 and size or b.ilvlFont[2], b.ilvlFont[3])
  if ns.opt("gear.ilvlQuality") then b.ilvl:SetTextColor(r, g, bl) else b.ilvl:SetTextColor(1, 1, 1) end
  local ilvl = link and ns.opt("itemLevel") and C_Item.GetDetailedItemLevelInfo(link)
  b.ilvl:SetText(ilvl and ilvl > 1 and ilvl or "")

  local font, _, flags = GameFontHighlightSmall:GetFont()
  b.info:SetFont(font, ns.opt("textSize"), ns.opt("gear.outline") and "OUTLINE" or flags)
  b.info:SetWidth(ns.opt("gear.textWidth"))
  b.info:SetMaxLines(maxLines())
  local lines = {}
  local stats = link and ns.opt("itemStats") and statsText(link, ns.opt("statCount"), ns.opt("gear.showDps"))
  if stats then
    local sr, sg, sb = r, g, bl
    if not ns.opt("gear.statsQuality") then sr, sg, sb = 1, 1, 1 end
    lines[#lines + 1] = L["|cff%02x%02x%02x%s|r"]:format(sr * 255, sg * 255, sb * 255, stats)
  end
  local enchant = link and ns.opt("enchants") and ns.enchant(unit, b.slot)
  if enchant then lines[#lines + 1] = ns.hex("enchant") .. enchant .. "|r" end
  b.info:SetText(table.concat(lines, "\n"))
end

-- Slots around the middle of parent (width ns.WIDTH). player = true allows picking up / equipping items.
-- Returns view; view.update(unit) redraws, view.slots are the buttons.
function ns.gear(parent, player)
  local view = { parent = parent, player = player, unit = "player", slots = {} }
  for i, name in ipairs(LEFT) do
    local b = slotButton(view, name, "right")
    if b then b:SetPoint("TOPLEFT", 10, TOP - (i - 1) * (SLOT_SIZE + GAP)) end
  end
  for i, name in ipairs(RIGHT) do
    local b = slotButton(view, name, "left")
    if b then b:SetPoint("TOPRIGHT", -10, TOP - (i - 1) * (SLOT_SIZE + GAP)) end
  end
  local bottom = {}
  -- off hand and ranged text sit above their slots, apart, clear of the Stats button at the bottom right
  local sides = { MainHand = "left", SecondaryHand = "topleft", Ranged = "topright" }
  for _, name in ipairs(BOTTOM) do bottom[#bottom + 1] = slotButton(view, name, sides[name]) end
  local rowWidth = #bottom * SLOT_SIZE + (#bottom - 1) * GAP
  for i, b in ipairs(bottom) do
    b:SetPoint("BOTTOMLEFT", (ns.WIDTH - rowWidth) / 2 + (i - 1) * (SLOT_SIZE + GAP), 10)
  end

  if player then parent:HookScript("OnHide", giveBack) end

  function view.update(unit)
    view.unit = unit
    for _, b in ipairs(view.slots) do updateSlot(b, unit) end
    if player then
      for _, b in ipairs(view.slots) do borrow(b) end
    end
  end
  return view
end

-- Character model: drag to turn, mouse wheel to zoom.
function ns.model(parent)
  local model = CreateFrame("PlayerModel", nil, parent)
  model:SetPoint("TOPLEFT", 10 + SLOT_SIZE + 8, TOP)
  model:SetPoint("BOTTOMRIGHT", -(10 + SLOT_SIZE + 8), 10 + SLOT_SIZE + 8)
  model.facing, model.zoom = 0, 0
  model:EnableMouse(true)
  model:EnableMouseWheel(true)
  model:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition() end)
  model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
  model:SetScript("OnUpdate", function(self)
    if not self.dragX then return end
    local x = GetCursorPosition()
    self.facing = self.facing + (x - self.dragX) / 80
    self.dragX = x
    self:SetFacing(self.facing)
  end)
  model:SetScript("OnMouseWheel", function(self, delta)
    if not ns.opt("char.modelZoom") then return end
    self.zoom = math.max(0, math.min(1, self.zoom + delta * 0.1))
    self:SetPortraitZoom(self.zoom)
  end)
  -- Clears first: SetUnit on a PlayerModel that already shows someone can keep parts of the old model.
  -- Out of view range the game has no model for the unit and hands back a stale one, so it stays empty.
  function model.setUnit(unit)
    model:ClearModel()
    if UnitIsVisible(unit) then model:SetUnit(unit) end
  end
  return model
end
