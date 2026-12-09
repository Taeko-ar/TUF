-- Pets tab: your companions and mounts. Pick one in the grid to see its model, then Summon / Dismiss.

local _, ns = ...
local L = ns.L

local ICON = 36
local MAX_COLS, MAX_ROWS = 8, 3
local function perPage() return ns.opt("pets.cols") * ns.opt("pets.rows") end

local mode = "pets" -- or "mounts"; saved in ns.db.pets
local page, selected = 1, {}
local ui = {}

local function pets()
  local out = {}
  for i = 1, C_PetJournal.GetNumPets() or 0 do
    local petID, _, isOwned, customName, _, _, _, name, icon = C_PetJournal.GetPetInfoByIndex(i)
    if isOwned and petID then out[#out + 1] = { id = petID, name = customName or name, icon = icon } end
  end
  return out
end

local function mounts()
  local out = {}
  for i = 1, C_MountJournal.GetNumDisplayedMounts() or 0 do
    local name, spellID, icon, isActive, _, _, _, _, _, _, isCollected, mountID = C_MountJournal.GetDisplayedMountInfo(i)
    if isCollected and mountID then
      out[#out + 1] = { id = mountID, index = i, name = name, icon = icon, spellID = spellID, active = isActive }
    end
  end
  return out
end

local function isActive(item)
  if mode == "mounts" then return item.active end
  return C_PetJournal.GetSummonedPetGUID() == item.id
end

local function showModel(item)
  local displayID
  if mode == "mounts" then
    displayID = C_MountJournal.GetMountInfoExtraByID(item.id)
  else
    displayID = select(6, C_PetJournal.GetPetInfoByPetID(item.id))
  end
  if displayID and displayID > 0 then ui.model:SetDisplayInfo(displayID) else ui.model:ClearModel() end
end

local function summon()
  local item = ui.item
  if not item then return end
  if mode == "mounts" then
    if item.active then C_MountJournal.Dismiss() else C_MountJournal.SummonByID(item.id) end
  else
    C_PetJournal.SummonPetByGUID(item.id) -- summons, or dismisses the one already out
  end
  C_Timer.After(0.5, ns.refresh)
end

local function build(panel)
  ui.petsTab = ns.button(panel, "Companions", 110, 22, function() ns.db.pets = "pets"; page = 1; ns.refresh() end)
  ui.petsTab:SetPoint("TOPRIGHT", panel, "TOP", -4, -6)
  ui.mountsTab = ns.button(panel, "Mounts", 110, 22, function() ns.db.pets = "mounts"; page = 1; ns.refresh() end)
  ui.mountsTab:SetPoint("TOPLEFT", panel, "TOP", 4, -6)

  local model = CreateFrame("PlayerModel", nil, panel)
  ui.model = model
  model:SetPoint("TOPLEFT", 20, -36)
  model:SetPoint("TOPRIGHT", -20, -36)
  model:SetHeight(170)
  model.facing = 0
  model:EnableMouse(true)
  model:SetScript("OnMouseDown", function(self) self.dragX = GetCursorPosition() end)
  model:SetScript("OnMouseUp", function(self) self.dragX = nil end)
  model:SetScript("OnUpdate", function(self)
    if not self.dragX then return end
    local x = GetCursorPosition()
    self.facing = self.facing + (x - self.dragX) / 80
    self.dragX = x
    self:SetFacing(self.facing)
  end)

  ui.name = ns.text(panel, "GameFontNormal")
  ui.name:SetPoint("TOP", model, "BOTTOM", 0, -4)
  ui.summon = ns.button(panel, "Summon", 150, 22, summon)
  ui.summon:SetPoint("TOP", ui.name, "BOTTOM", 0, -6)

  ui.slots = {}
  for i = 1, MAX_COLS * MAX_ROWS do -- placed by refresh, as many as the columns and rows options ask
    local b = CreateFrame("Button", nil, panel, "BackdropTemplate")
    ns.flat(b, "button")
    b:SetSize(ICON, ICON)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b:SetScript("OnClick", function(self)
      if not self.item then return end
      selected[mode] = self.item.id
      ns.refresh()
    end)
    b:RegisterForDrag("LeftButton") -- drag onto an action bar
    b:SetScript("OnDragStart", function(self)
      if not self.item then return end
      if self.item.index then C_MountJournal.Pickup(self.item.index) else C_PetJournal.PickupPet(self.item.id) end
    end)
    b:SetScript("OnDoubleClick", function(self)
      if not self.item or not ns.opt("pets.doubleClick") then return end
      selected[mode] = self.item.id
      ui.item = self.item
      summon()
    end)
    b:SetScript("OnEnter", function(self)
      if not self.item then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if self.item.spellID and GameTooltip.SetMountBySpellID then
        GameTooltip:SetMountBySpellID(self.item.spellID)
      else
        GameTooltip:SetText(self.item.name, 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    ui.slots[i] = b
  end

  ui.page = ns.text(panel, "GameFontHighlightSmall")
  ui.page:SetPoint("BOTTOM", 0, 14)
  ui.prev = ns.button(panel, "<", 22, 20, function() page = page - 1; ns.refresh() end)
  ui.prev:SetPoint("RIGHT", ui.page, "LEFT", -10, 0)
  ui.next = ns.button(panel, ">", 22, 20, function() page = page + 1; ns.refresh() end)
  ui.next:SetPoint("LEFT", ui.page, "RIGHT", 10, 0)
  ui.none = ns.text(panel, "GameFontDisable")
  ui.none:SetPoint("TOP", 0, -290)
end

local function refresh()
  mode = ns.db.pets == "mounts" and "mounts" or "pets" -- saved choice
  ns.setTitle(mode == "mounts" and (MOUNTS or "Mounts") or (COMPANIONS or "Companions"))
  ui.petsTab.text:SetTextColor(ns.color(mode == "pets" and "title" or "accent"))
  ui.mountsTab.text:SetTextColor(ns.color(mode == "mounts" and "title" or "accent"))

  local cols = ns.opt("pets.cols")
  local per = perPage()
  local gridW = cols * ICON + (cols - 1) * 4
  for i, b in ipairs(ui.slots) do
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", b:GetParent(), "TOP", -gridW / 2 + col * (ICON + 4), -270 - row * (ICON + 4))
    b:SetShown(i <= per)
  end

  local items = mode == "mounts" and mounts() or pets()
  local pages = math.max(1, math.ceil(#items / per))
  page = math.max(1, math.min(page, pages))

  ui.item = nil
  for _, item in ipairs(items) do
    if item.id == selected[mode] then ui.item = item end
  end
  ui.item = ui.item or items[1]
  for i, b in ipairs(ui.slots) do
    local item = i <= per and items[(page - 1) * per + i] or nil
    b.item = item
    b.icon:SetTexture(item and item.icon or nil)
    ns.border(b, item and ui.item and item.id == ui.item.id and "accent" or "normal")
  end

  ui.none:SetText(#items == 0 and L[mode == "mounts" and "No mounts yet." or "No companions yet."] or "")
  ui.model:SetShown(ui.item ~= nil and ns.opt("pets.model"))
  ui.summon:SetShown(ui.item ~= nil)
  ui.name:SetText(ui.item and ui.item.name or "")
  if ui.item then
    showModel(ui.item)
    ui.summon.text:SetText(L[isActive(ui.item) and "Dismiss" or "Summon"])
  end
  ui.page:SetText(L["Page %d of %d"]:format(page, pages))
  ui.prev:SetEnabled(page > 1)
  ui.next:SetEnabled(page < pages)
end

local tab = ns.addTab("Pets", build, refresh)
ns.watch(tab, "COMPANION_UPDATE", "PET_JOURNAL_LIST_UPDATE", "NEW_MOUNT_ADDED", "MOUNT_JOURNAL_USABILITY_CHANGED",
  "PLAYER_MOUNT_DISPLAY_CHANGED")
