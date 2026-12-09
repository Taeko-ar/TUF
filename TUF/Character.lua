-- Character tab: gear slots (Gear.lua) around the model, name / level / class, title picker, average item level,
-- and the Stats / Sets buttons for the side panel (Stats.lua, Sets.lua).

local _, ns = ...
local L = ns.L

-- Title picker: the current title, a list of known titles on click. SetCurrentTitle is protected (blocked from
-- addon code), so each row is a secure button running Blizzard's /settitle <name> (no name: no title). The list
-- opens only out of combat and closes when combat starts.
local picker
local function titleMenu(owner)
  if InCombatLockdown() then return end
  if not picker then
    picker = CreateFrame("Frame", "TUFTitlePicker", UIParent, "BackdropTemplate")
    ns.flat(picker, "card")
    picker:SetFrameStrata("FULLSCREEN_DIALOG")
    picker:SetToplevel(true)
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    picker:Hide()
    tinsert(UISpecialFrames, "TUFTitlePicker")
    picker.list = ns.list(picker, 20, function(row)
      row:RegisterForClicks("LeftButtonUp")
      row:SetAttribute("type", "macro")
      row:HookScript("OnClick", function() if not InCombatLockdown() then picker:Hide() end end)
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", 8, 0)
      row.text:SetPoint("RIGHT", -4, 0)
      row.text:SetJustifyH("LEFT")
      row.text:SetWordWrap(false)
    end, function(row, t)
      row:SetAttribute("macrotext", (SLASH_SET_TITLE1 or "/settitle") .. (t.id > 0 and " " .. t.name or ""))
      row.text:SetText(t.name)
      local cur = GetCurrentTitle() or -1
      if t.id == cur or (t.id < 0 and cur <= 0) then
        row.text:SetTextColor(ns.color("accent"))
      else
        row.text:SetTextColor(1, 1, 1)
      end
    end, "SecureActionButtonTemplate")
    picker.list:SetPoint("TOPLEFT", 4, -4)
    picker.list:SetPoint("BOTTOMRIGHT", -4, 4)
    picker:SetScript("OnShow", function(self)
      self:RegisterEvent("GLOBAL_MOUSE_DOWN")
      self:RegisterEvent("PLAYER_REGEN_DISABLED") -- before lockdown: still allowed to hide
    end)
    picker:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    picker:SetScript("OnEvent", function(self, event)
      if event == "PLAYER_REGEN_DISABLED" or not (self:IsMouseOver() or self.owner:IsMouseOver()) then self:Hide() end
    end)
  end
  if picker:IsShown() then
    picker:Hide()
    return
  end
  local titles = {}
  for i = 1, GetNumTitles() do
    if IsTitleKnown(i) then
      local name, isPlayerTitle = GetTitleName(i)
      if name and isPlayerTitle then titles[#titles + 1] = { name = strtrim(name), id = i } end
    end
  end
  table.sort(titles, function(a, b) return a.name < b.name end)
  table.insert(titles, 1, { name = PLAYER_TITLE_NONE, id = -1 })
  picker.owner = owner
  picker:SetSize(owner:GetWidth(), math.min(#titles, 15) * 20 + 8)
  picker:ClearAllPoints()
  picker:SetPoint("TOP", owner, "BOTTOM", 0, -2)
  picker:Show()
  picker.list.offset = 0
  picker.list.set(titles)
end

local function hasTitles()
  for i = 1, GetNumTitles() do
    if IsTitleKnown(i) and select(2, GetTitleName(i)) then return true end
  end
  return false
end

local function currentTitle()
  local id = GetCurrentTitle()
  if id and id > 0 and IsTitleKnown(id) then return strtrim((GetTitleName(id))) end
  return PLAYER_TITLE_NONE
end

local ui = {}

local function sideButtons()
  local mode = ns.sideMode()
  ui.stats.text:SetText(L["Stats"] .. (mode == "stats" and " <" or " >"))
  ui.sets.text:SetText(L["Sets"] .. (mode == "sets" and " <" or " >"))
  ui.stats:SetShown(ns.opt("side.stats"))
  ui.sets:SetShown(ns.opt("side.sets"))
end

-- Side panel mode when the tab opens: the last one used, or the one picked in the settings.
local function startSide()
  local pick = ns.opt("char.side")
  if pick == "remember" then return ns.sideMode() end
  if pick == "closed" then return nil end
  return pick
end

local function build(panel)
  ui.level = ns.text(panel, "GameFontNormal")
  ui.level:SetPoint("TOP", 0, -2)

  ui.title = ns.button(panel, "", 170, 20, titleMenu)
  ui.title:SetPoint("TOP", 0, -22)
  ui.title.text:SetFontObject("GameFontHighlightSmall")

  ui.gear = ns.gear(panel, true)
  ui.model = ns.model(panel)
  ui.model:SetFrameLevel(panel:GetFrameLevel() + 1) -- under the slot buttons and their enchant text
  for _, b in ipairs(ui.gear.slots) do b:SetFrameLevel(ui.model:GetFrameLevel() + 2) end

  ui.ilvl = ns.text(panel, "GameFontHighlightSmall")
  ui.ilvl:SetPoint("BOTTOMLEFT", ui.model, "BOTTOMLEFT", 4, 4)

  local function toggle(mode)
    ns.setSide(ns.sideMode() ~= mode and mode or nil)
    sideButtons()
  end
  ui.sets = ns.button(panel, "", 50, 20, function() toggle("sets") end)
  ui.sets:SetPoint("TOPRIGHT", -10, -22)
  ui.stats = ns.button(panel, "", 56, 20, function() toggle("stats") end)
  ui.stats:SetPoint("BOTTOMRIGHT", -10, 18)
  sideButtons()

  panel:HookScript("OnShow", function() ns.setSide(startSide()) end)
  panel:HookScript("OnHide", function()
    ns.hideSide()
    ui.model.unitSet = false -- reload the model next time
  end)
end

local function refresh()
  ns.setTitle(UnitPVPName("player") or UnitName("player"))
  local className, classFile = UnitClass("player")
  local color = RAID_CLASS_COLORS[classFile]
  ui.level:SetText(L["Level %d %s |c%s%s|r"]:format(UnitLevel("player"), UnitRace("player"),
    color and color.colorStr or "ffffffff", className))
  ui.title.text:SetText(currentTitle())
  ui.title:SetShown(ns.opt("char.titlePicker") and hasTitles())
  ui.gear.update("player")
  local _, equipped = GetAverageItemLevel()
  ui.ilvl:SetShown(ns.opt("char.avgIlvl"))
  ui.ilvl:SetText(L["iLevel: %%.%df"]:format(ns.opt("char.ilvlDecimals")):format(equipped or 0))
  ui.model:SetShown(ns.opt("char.model"))
  if ns.opt("char.model") and not ui.model.unitSet then
    ui.model.setUnit("player")
    ui.model.unitSet = true
  end
  sideButtons()
  ns.updateSide()
end

local tab = ns.addTab("Character", build, refresh)


local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED", "UNIT_INVENTORY_CHANGED", "UNIT_STATS",
  "UNIT_ATTACK_POWER", "UNIT_RANGED_ATTACK_POWER", "UNIT_DAMAGE", "UNIT_ATTACK_SPEED", "UNIT_RESISTANCES",
  "UNIT_AURA", "COMBAT_RATING_UPDATE", "PLAYER_LEVEL_UP", "KNOWN_TITLES_UPDATE", "UNIT_NAME_UPDATE",
  "UPDATE_INVENTORY_DURABILITY", "UNIT_MODEL_CHANGED", "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED",
  -- a kit / enchant starts or stops waiting for a target: redraw the slot highlights
  "CURRENT_SPELL_CAST_CHANGED", "UPDATE_SPELL_TARGET_ITEM_CONTEXT", "ENCHANT_SPELL_SELECTED", "ENCHANT_SPELL_COMPLETED",
  "BAG_UPDATE_COOLDOWN" }) do
  events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, unit)
  if event:find("^UNIT_") and unit ~= "player" then return end
  if not tab.panel:IsVisible() then return end
  if event == "UNIT_MODEL_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED" then ui.model.unitSet = false end
  ns.refresh()
end)
