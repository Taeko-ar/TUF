-- Side panel mode "sets": the game's equipment sets. Click a set to select it, double-click to equip.
-- New saves what you wear now; Save overwrites the selected set with what you wear now. Every action asks first.

local _, ns = ...
local L = ns.L

local box = CreateFrame("Frame", nil, ns.side)
box:SetAllPoints()
box:Hide()
ns.sideModes.sets = box

local selected
local list

local function sets()
  local out = {}
  for _, id in ipairs(C_EquipmentSet.GetEquipmentSetIDs() or {}) do
    local name, icon, setID, isEquipped, numItems, _, _, numLost = C_EquipmentSet.GetEquipmentSetInfo(id)
    out[#out + 1] = { id = setID or id, name = name, icon = icon, equipped = isEquipped, items = numItems, lost = numLost }
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

local function equip(id)
  if InCombatLockdown() then
    ns.msg("can't change gear sets in combat.")
    return
  end
  C_EquipmentSet.UseEquipmentSet(id)
end

local function headIcon()
  return GetInventoryItemTexture("player", (GetInventorySlotInfo("HeadSlot"))) or 134400 -- question mark
end

local function askNew()
  ns.confirm("Name for the new equipment set (saves what you wear now):", function(name)
    if name ~= "" then C_EquipmentSet.CreateEquipmentSet(name, headIcon()) end
  end, { edit = true, maxLetters = 16, accept = "Save" })
end

-- Questions for set actions (also the bank's and the merchant's). optKey: an option that can turn the question
-- off (then run() goes at once).
function ns.confirmSet(text, run, optKey)
  if optKey and not ns.opt(optKey) then return run() end
  ns.confirm(text, function() run() end)
end

local function askEquip(s)
  ns.confirmSet(L["Equip the set \"%s\"?"]:format(s.name), function() equip(s.id) end, "sets.confirm")
end

local function askSave(s)
  ns.confirmSet(L["Overwrite the set \"%s\" with what you wear now?"]:format(s.name),
    function() C_EquipmentSet.SaveEquipmentSet(s.id) end, "sets.confirm")
end

local function askDelete(s)
  ns.confirmSet(L["Delete the set \"%s\"?"]:format(s.name), function() C_EquipmentSet.DeleteEquipmentSet(s.id) end, "sets.confirm")
end

local function init(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT", 2, 0)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.name = ns.text(row, "GameFontHighlightSmall")
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 4)
  row.name:SetPoint("RIGHT", -2, 4)
  row.name:SetJustifyH("LEFT")
  row.info = ns.text(row, "GameFontDisableSmall")
  row.info:SetPoint("LEFT", row.icon, "RIGHT", 6, -6)
  row:SetScript("OnClick", function(self)
    selected = self.item.id
    box.update()
  end)
  row:SetScript("OnDoubleClick", function(self) if ns.opt("sets.doubleClick") then askEquip(self.item) end end)
end

local function draw(row, s)
  row.icon:SetTexture(s.icon)
  row.name:SetText(s.name)
  if s.id == selected then row.name:SetTextColor(ns.color("accent")) else row.name:SetTextColor(1, 1, 1) end
  if s.lost and s.lost > 0 then
    row.info:SetText(ns.hex("bad") .. L["%d missing"]:format(s.lost) .. "|r")
  else
    row.info:SetText(s.equipped and (ns.hex("good") .. L["equipped"] .. "|r") or L["%d items"]:format(s.items or 0))
  end
end

local title = ns.text(box, "GameFontHighlight")
title:SetPoint("TOP", 0, -8)
title:SetText(L["Equipment Sets"])

list = ns.list(box, 28, init, draw)
list:SetPoint("TOPLEFT", 6, -28)
list:SetPoint("BOTTOMRIGHT", -2, 64)

local function selectedSet()
  for _, s in ipairs(list.items) do
    if s.id == selected then return s end
  end
end

local buttons = {
  { "Equip", function() local s = selectedSet(); if s then askEquip(s) end end },
  { "New", askNew },
  { "Save", function() local s = selectedSet(); if s then askSave(s) end end },
  { "Delete", function() local s = selectedSet(); if s then askDelete(s) end end },
}
for i, def in ipairs(buttons) do
  local b = ns.button(box, def[1], 76, 22, def[2])
  local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
  b:SetPoint("BOTTOMLEFT", 6 + col * 80, 34 - row * 26)
end

local none = ns.text(box, "GameFontDisableSmall")
none:SetPoint("TOP", 0, -40)
none:SetText(L["No sets yet. Click New."])

function box.update()
  local items = sets()
  local found
  for _, s in ipairs(items) do if s.id == selected then found = true end end
  if not found then -- select the equipped set, else the first
    selected = items[1] and items[1].id
    for _, s in ipairs(items) do if s.equipped then selected = s.id end end
  end
  list.set(items)
  none:SetShown(#items == 0)
end
