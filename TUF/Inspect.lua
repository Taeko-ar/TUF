-- Inspect window: other players' gear in the same style (slots, item levels, enchants, model, average item level).
-- Blizzard's InspectFrame still opens and closes as usual (so inspect, Esc and taint behave normally); it is made
-- invisible: alpha 0 and scale 0.01, a dot. Alpha alone isn't enough: its 3D model (InspectModelFrame) ignores the
-- frame's alpha and stayed visible, and the invisible frame still caught clicks and showed slot tooltips.

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFInspectFrame", UIParent, "BackdropTemplate")
f:SetSize(ns.WIDTH, ns.HEIGHT)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "inspect")
ns.movable(f, "inspect")
-- default spot: where Blizzard's inspect window would be (the left panel spot)
local function place()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
end
ns.window("inspect", { label = "Inspect window", frames = { f }, place = place })

local name = ns.title(ns.text(f, "GameFontNormal"))
name:SetPoint("TOP", 0, -8)

ns.closeButton(f, function() HideUIPanel(InspectFrame) end)

local body = CreateFrame("Frame", nil, f)
body:SetPoint("TOPLEFT", 0, -26)
body:SetPoint("BOTTOMRIGHT")

local level = ns.text(body, "GameFontNormal")
level:SetPoint("TOP", 0, -2)
local guild = ns.text(body, "GameFontHighlightSmall")
guild:SetPoint("TOP", 0, -26)

local gear = ns.gear(body, false)
local model = ns.model(body)
model:SetFrameLevel(body:GetFrameLevel() + 1)
for _, b in ipairs(gear.slots) do b:SetFrameLevel(model:GetFrameLevel() + 2) end
local ilvl = ns.text(body, "GameFontHighlightSmall")
ilvl:SetPoint("BOTTOMLEFT", model, "BOTTOMLEFT", 4, 4)

local unit, guid

local function update()
  -- unit is a token ("target", "mouseover"): once it points at someone else, keep showing who was inspected
  if not unit or not UnitExists(unit) or UnitGUID(unit) ~= guid then return end
  name:SetText(UnitPVPName(unit) or UnitName(unit))
  local className, classFile = UnitClass(unit)
  local color = classFile and RAID_CLASS_COLORS[classFile]
  level:SetText(L["Level %d %s |c%s%s|r"]:format(UnitLevel(unit), UnitRace(unit) or "",
    color and color.colorStr or "ffffffff", className or ""))
  local guildName = GetGuildInfo(unit)
  guild:SetText(guildName and ns.opt("inspect.guild") and ("<" .. guildName .. ">") or "")
  gear.update(unit)
  model:SetShown(ns.opt("inspect.model"))
  if ns.opt("inspect.model") then model.setUnit(unit) end
  local avg = ns.opt("inspect.ilvl") and C_PaperDollInfo.GetInspectItemLevel and C_PaperDollInfo.GetInspectItemLevel(unit)
  ilvl:SetText(avg and avg > 0 and L["iLevel: %%.%df"]:format(ns.opt("char.ilvlDecimals")):format(avg) or "")
end

local function hideBlizzard(hide)
  InspectFrame:SetAlpha(hide and 0 or 1)
  InspectFrame:SetScale(hide and 0.01 or 1)
end

local function hook()
  InspectFrame:HookScript("OnShow", function()
    if not ns.opt("replaceInspect") then
      hideBlizzard(false)
      return
    end
    unit = InspectFrame.unit
    guid = unit and UnitGUID(unit)
    hideBlizzard(true)
    if not ns.placeSaved(f, "inspect") then place() end
    f:Show()
    update()
  end)
  InspectFrame:HookScript("OnHide", function() f:Hide() end)
end

table.insert(ns.applyFns, function()
  if not ns.opt("replaceInspect") and f:IsShown() then -- turned off while inspecting: back to Blizzard's
    f:Hide()
    hideBlizzard(false)
  elseif f:IsShown() then
    update()
  end
end)

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("INSPECT_READY")
events:RegisterEvent("UNIT_INVENTORY_CHANGED")
events:RegisterEvent("UNIT_MODEL_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == "Blizzard_InspectUI" then hook() end
  elseif f:IsShown() and (event == "INSPECT_READY" or arg1 == unit) then
    update()
  end
end)

local isLoaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
if isLoaded("Blizzard_InspectUI") then hook() end
