-- Trainer window: replaces Blizzard's ClassTrainerFrame the same way Professions.lua does (Blizzard's still opens,
-- shrunk to an invisible dot; closing ours closes it). Class and profession trainers. For profession recipes each
-- row also shows the craft profit (Prices.lua) and how many crafts pay back the training cost.

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFTrainerFrame", UIParent, "BackdropTemplate")
f:SetSize(560, 520)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "trainer")
ns.movable(f, "trainer")
ns.window("trainer", { label = "Trainer window", frames = { f }, place = function()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
ns.closeButton(f, function() HideUIPanel(ClassTrainerFrame) end)

local selected -- trainer service index
local search = ""

local function db()
  ns.db.trainer = ns.db.trainer or {}
  return ns.db.trainer
end

-- Top: skill bar (profession trainers), search, filters -------------------------------------------------------

local skill = ns.bar(f)
skill:SetPoint("TOPLEFT", 12, -30)
skill:SetPoint("TOPRIGHT", -12, -30)
skill:SetHeight(16)
skill:SetStatusBarColor(0.1, 0.45, 0.1)

local searchBox = ns.editBox(f, 150, "Search", function(text)
  search = text
  ns.trainerRefresh()
end)
searchBox:SetPoint("TOPLEFT", 12, -52)

-- Blizzard's own filter flags (they decide what GetNumTrainerServices lists)
local function filterCheck(filter, label, x)
  local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  cb:SetSize(22, 22)
  cb:SetPoint("TOPLEFT", x, -51)
  local t = ns.text(f, "GameFontHighlightSmall")
  t:SetPoint("LEFT", cb, "RIGHT", 0, 0)
  t:SetText(L[label])
  cb:SetScript("OnClick", function(self) SetTrainerServiceTypeFilter(filter, self:GetChecked() and true or false) end)
  cb:SetScript("OnShow", function(self) self:SetChecked(GetTrainerServiceTypeFilter(filter)) end)
  return cb
end
local filters = {
  filterCheck("available", "Available", 170),
  filterCheck("unavailable", "Unavailable", 250),
  filterCheck("used", "Known", 340),
}

local sortCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
sortCheck:SetSize(22, 22)
sortCheck:SetPoint("TOPLEFT", 410, -51)
local sortText = ns.text(f, "GameFontHighlightSmall")
sortText:SetPoint("LEFT", sortCheck, "RIGHT", 0, 0)
sortText:SetText(L["Sort by profit"])

-- List ---------------------------------------------------------------------------------------------------------

local list

local function init(row)
  row.toggle = ns.text(row, "GameFontNormal")
  row.toggle:SetPoint("LEFT", 2, 0)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 4, 0)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  row.cost = ns.text(row, "GameFontHighlightSmall")
  row.cost:SetPoint("TOPRIGHT", -4, -4)
  row.profit = ns.text(row, "GameFontHighlightSmall")
  row.profit:SetPoint("BOTTOMRIGHT", -4, 4)
  row.name = ns.text(row, "GameFontNormal")
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
  row.name:SetPoint("RIGHT", row.cost, "LEFT", -8, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.sub = ns.text(row, "GameFontHighlightSmall")
  row.sub:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 0)
  row.sub:SetPoint("RIGHT", row.profit, "LEFT", -8, 0)
  row.sub:SetJustifyH("LEFT")
  row.sub:SetWordWrap(false)
  row:SetScript("OnClick", function(self)
    local d = self.item
    if d.category then
      db().collapsed = db().collapsed or {}
      db().collapsed[d.category] = not db().collapsed[d.category] or nil
    else
      selected = d.index
      SelectTrainerService(d.index)
    end
    ns.trainerRefresh()
  end)
  row:SetScript("OnEnter", function(self)
    if not self.item or not self.item.index then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetTrainerService(self.item.index)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function draw(row, d)
  local header = d.category ~= nil
  row.toggle:SetText(header and ((db().collapsed or {})[d.category] and "+" or "-") or "")
  row.icon:SetShown(not header)
  row.cost:SetText(header and "" or d.costText)
  row.profit:SetText(header and "" or d.profitText)
  row.sub:SetText(header and "" or d.sub)
  row.name:ClearAllPoints()
  if header then
    row.name:SetPoint("LEFT", 16, 0)
    row.name:SetText(d.category)
    row.name:SetTextColor(ns.color("accent"))
    return
  end
  row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 0)
  row.name:SetPoint("RIGHT", row.cost, "LEFT", -8, 0)
  row.icon:SetTexture(d.icon)
  row.icon:SetDesaturated(d.type == "unavailable")
  local mark = d.index == selected and "> " or ""
  row.name:SetText(mark .. d.name)
  if d.type == "available" then
    row.name:SetTextColor(0.25, 1, 0.25)
  elseif d.type == "used" then
    row.name:SetTextColor(0.6, 0.6, 0.6)
  else
    row.name:SetTextColor(0.9, 0.3, 0.3)
  end
end

list = ns.list(f, function() return ns.opt("trainer.row") end, init, draw)
list:SetPoint("TOPLEFT", 12, -80)
list:SetPoint("BOTTOMRIGHT", -8, 44)

-- requirement text, as Blizzard builds it: level, skill rank, abilities
local function requirements(i, reqLevel, type)
  if type == "used" then return ITEM_SPELL_KNOWN or "Already known" end
  local parts = {}
  if reqLevel and reqLevel > 1 then parts[#parts + 1] = L["Level %d"]:format(reqLevel) end
  local skillName, rank = GetTrainerServiceSkillReq(i)
  if skillName then parts[#parts + 1] = ("%s (%d)"):format(skillName, rank) end
  for k = 1, GetTrainerServiceNumAbilityReq(i) or 0 do
    local ability = GetTrainerServiceAbilityReq(i, k)
    if ability then parts[#parts + 1] = ability end
  end
  return #parts > 0 and L["Requires: %s"]:format(table.concat(parts, ", ")) or ""
end

-- recipe spell ID of a trainer service (profession trainers), from its tooltip data
local function recipeOf(i)
  local data = C_TooltipInfo and C_TooltipInfo.GetTrainerService and C_TooltipInfo.GetTrainerService(i)
  return data and data.id
end

local function rows()
  local items, money, step = {}, GetMoney(), GetTrainerServiceStepIndex()
  local profTrainer = IsTradeskillTrainer()
  local collapsed = db().collapsed or {}
  local entries = {}
  for i = 1, GetNumTrainerServices() or 0 do
    local name, type, icon, reqLevel, subText, category = GetTrainerServiceInfo(i)
    if name and (search == "" or name:lower():find(search, 1, true)) then
      local cost = GetTrainerServiceCost(i) or 0
      local d = { index = i, name = name .. (subText and subText ~= "" and (" (" .. subText .. ")") or ""),
        type = type, icon = icon, cost = cost, category = nil, group = category, step = i == step }
      d.sub = ns.opt("trainer.reqs") and requirements(i, reqLevel, type) or ""
      d.costText = (type ~= "used" and cost > 0) and ((money >= cost and "" or ns.hex("bad")) .. ns.money(cost)) or ""
      d.profitText = ""
      if profTrainer and i ~= step and ns.opt("trainer.profit") then
        local recipe = recipeOf(i)
        local v = recipe and ns.recipeValue(recipe)
        if v and v.profit then
          d.profit = v.profit
          local color = v.profit >= 0 and ns.hex("good") or ns.hex("bad")
          local text = L["Profit %s%s%s|r"]:format(color, v.profit < 0 and "-" or "", ns.money(math.abs(v.profit)))
          if v.profit > 0 and cost > 0 and type ~= "used" and ns.opt("trainer.payback") then
            text = text .. L["  pays back in %d"]:format(math.ceil(cost / v.profit))
          end
          d.profitText = text
        end
      end
      entries[#entries + 1] = d
    end
  end
  if db().sortProfit then
    table.sort(entries, function(a, b) return (a.profit or -math.huge) > (b.profit or -math.huge) end)
    return entries
  end
  local last
  for _, d in ipairs(entries) do
    local group = d.group ~= "" and d.group or nil
    if group and group ~= last then
      last = group
      items[#items + 1] = { category = group }
    end
    if not (group and collapsed[group]) then items[#items + 1] = d end
  end
  return items
end

-- Bottom: money, Train, Train all ------------------------------------------------------------------------------

local money = ns.text(f, "GameFontHighlight")
money:SetPoint("BOTTOMLEFT", 14, 16)

local function available(i)
  local _, type = GetTrainerServiceInfo(i)
  return type == "available" and (GetTrainerServiceCost(i) or 0) <= GetMoney()
end

-- learning a new profession takes a profession slot: ask first, like Blizzard's window
local function isNewProfession(i)
  return IsTradeskillTrainer() and select(2, GetTrainerServiceCost(i))
end

local function train(i)
  if not i or not available(i) then return end
  if isNewProfession(i) then
    ns.confirm(L["Learn %s? It takes one of your profession slots."]:format(GetTrainerServiceSkillLine(i) or L["this profession"]),
      function() BuyTrainerService(i) end, { accept = "Learn" })
    return
  end
  BuyTrainerService(i)
end

-- Train all: one service per TRAINER_UPDATE (indexes change after each one), highest first; new professions skipped
local queue, lastBought
local function trainNext()
  if not queue then return end
  for i = GetNumTrainerServices() or 0, 1, -1 do
    if available(i) and not isNewProfession(i) then
      local name = GetTrainerServiceInfo(i)
      if name == lastBought then return end -- the last one isn't processed yet: wait for the next update
      lastBought = name
      BuyTrainerService(i)
      return
    end
  end
  queue, lastBought = nil, nil
end

local function startAll()
  queue = true
  trainNext()
end

local trainAll = ns.button(f, "Train all", 90, 22, function()
  local total, n = 0, 0
  for i = 1, GetNumTrainerServices() or 0 do
    if available(i) and not isNewProfession(i) then
      total, n = total + (GetTrainerServiceCost(i) or 0), n + 1
    end
  end
  if n == 0 then return end
  if ns.opt("trainer.confirmAll") then
    ns.confirm(L["Learn everything available (%d, %s)?"]:format(n, ns.money(total)), startAll, { accept = "Train all" })
  else
    startAll()
  end
end)
trainAll:SetPoint("BOTTOMRIGHT", -12, 12)
local trainButton = ns.button(f, "Train", 90, 22, function() train(selected) end)
trainButton:SetPoint("RIGHT", trainAll, "LEFT", -6, 0)

-- Window -------------------------------------------------------------------------------------------------------

function ns.trainerRefresh()
  if not f:IsShown() then return end
  local unit = C_Trainer.GetTrainerType() == Enum.TrainerType.Pet and "pet" or "npc"
  f.title:SetText(UnitName(unit) or "")
  local profTrainer = IsTradeskillTrainer()
  skill:SetShown(profTrainer)
  if profTrainer then
    local rank, maxRank, mod = GetTrainerTradeskillRankValues()
    skill:SetMinMaxValues(0, math.max(maxRank or 1, 1))
    skill:SetValue(rank or 0)
    skill.text:SetText(("%d / %d%s"):format(rank or 0, maxRank or 0, (mod or 0) ~= 0 and (" (%+d)"):format(mod) or ""))
  end
  sortCheck:SetShown(profTrainer)
  sortText:SetShown(profTrainer)
  sortCheck:SetChecked(db().sortProfit)
  for _, cb in ipairs(filters) do cb:GetScript("OnShow")(cb) end -- Blizzard's window can change them too
  list.set(rows())
  money:SetText(GetMoneyString(GetMoney(), true))
  trainButton:SetEnabled(selected ~= nil and available(selected))
end

sortCheck:SetScript("OnClick", function(self)
  db().sortProfit = self:GetChecked() and true or nil
  ns.trainerRefresh()
end)

local function hideBlizzard(hide)
  ClassTrainerFrame:SetAlpha(hide and 0 or 1)
  ClassTrainerFrame:SetScale(hide and 0.01 or 1)
end

local function cover()
  if not ns.npcOn("replaceTrainer") then
    hideBlizzard(false)
    return
  end
  hideBlizzard(true)
  ns.placeSaved(f, "trainer")
  selected = GetTrainerSelectionIndex()
  f:Show()
  ns.trainerRefresh()
end

local function hook()
  ClassTrainerFrame:HookScript("OnShow", cover)
  ClassTrainerFrame:HookScript("OnHide", function()
    f:Hide()
    queue, lastBought = nil, nil
  end)
end

table.insert(ns.applyFns, function()
  f:SetSize(ns.opt("trainer.width"), ns.opt("trainer.height"))
  if not ClassTrainerFrame then return end
  if not ns.npcOn("replaceTrainer") and f:IsShown() then -- turned off while open: back to Blizzard's
    f:Hide()
    hideBlizzard(false)
  elseif ns.npcOn("replaceTrainer") and ClassTrainerFrame:IsShown() and not f:IsShown() then
    cover()
  else
    ns.trainerRefresh()
  end
end)

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRAINER_UPDATE", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED" }) do
  events:RegisterEvent(e)
end
local pending = false
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == "Blizzard_TrainerUI" then hook() end
    return
  end
  if event == "TRAINER_UPDATE" and queue then trainNext() end
  if pending or not f:IsShown() then return end
  pending = true
  C_Timer.After(0.1, function()
    pending = false
    ns.trainerRefresh()
  end)
end)

local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
if isLoaded("Blizzard_TrainerUI") then hook() end
