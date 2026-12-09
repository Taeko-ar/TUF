-- Flight master: a list of the flight points you can fly to instead of the map. Blizzard's TaxiFrame still opens
-- and closes as usual (the flight session needs it); it is made invisible and unclickable, and this window covers
-- it. "Map" shows Blizzard's map in our own box beside the list (again hides it; remembered). Click a row or a
-- node on the map to fly (TakeTaxiNode).
-- Sorted by flight time, shortest first (unknown times last, by zone). Drag to move; the spot is saved ("taxi").
-- Flight times come from Polestar when it is loaded (its global Polestar.Maps.FlightSeconds): this character's
-- recorded time of that exact flight, else an estimate from its travel data, shown with "≈".

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFTaxiFrame", UIParent, "BackdropTemplate")
f:SetSize(340, 480)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "taxi")
ns.movable(f, "taxi")

local title = ns.title(ns.text(f, "GameFontNormal"))
title:SetPoint("TOP", 0, -8)
title:SetText(L["Flight Master"])
ns.closeButton(f, function() CloseTaxiMap() end)

local here = ns.text(f, "GameFontHighlightSmall")
here:SetPoint("TOPLEFT", 10, -32)
here:SetPoint("TOPRIGHT", -10, -32)
here:SetJustifyH("LEFT")

local search = ""
local refresh, place

local searchBox = ns.editBox(f, 100, "Search", function(text)
  search = text
  refresh()
end)
searchBox:SetPoint("TOPLEFT", 8, -50)
searchBox:SetPoint("TOPRIGHT", -60, -50)

-- Map window: our flat box beside the list, as tall as it. While it is open, Blizzard's TaxiFrame is moved into a
-- clipping frame inside it and scaled so its map (TaxiRouteMap: picture, route lines, node buttons) fills the
-- clip: Blizzard's own drawing, so nodes stay on the picture; its border, title and close button fall outside the
-- clip and aren't drawn. Only the node buttons take clicks (their own click flies); the rest of TaxiFrame is
-- mouse-off. Closed, TaxiFrame goes back to UIParent, invisible (hiding it would end the visit).
local PAD, HEAD = 6, 28
local mapWin = CreateFrame("Frame", nil, f, "BackdropTemplate")
mapWin:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
mapWin:SetPoint("BOTTOMLEFT", f, "BOTTOMRIGHT", 4, 0)
mapWin:EnableMouse(true)
mapWin:Hide()
ns.windowBg(mapWin, "taxi")
local mapTitle = ns.title(ns.text(mapWin, "GameFontNormal"))
mapTitle:SetPoint("TOP", 0, -8)
mapTitle:SetText(L["Flight Map"])
local clip = CreateFrame("Frame", nil, mapWin)
clip:SetPoint("TOPLEFT", PAD, -HEAD)
clip:SetPoint("BOTTOMRIGHT", -PAD, PAD)
clip:SetClipsChildren(true)

local function routeMap() return _G.TaxiRouteMap or TaxiFrame.TaxiRouteMap end

local function nodeButtons(fn)
  local i = 1
  while _G["TaxiButton" .. i] do fn(_G["TaxiButton" .. i]); i = i + 1 end
end

-- Everything of TaxiFrame but the node buttons goes mouse-off (its frames would eat the nodes' clicks).
-- mouseOn() undoes it, for a visit with the flight master list turned off.
local mouseWasOn = {}
local function mouseOff(fr)
  if fr:IsMouseEnabled() then mouseWasOn[fr] = true end
  fr:EnableMouse(false)
  for _, c in ipairs({ fr:GetChildren() }) do
    if not (c:GetName() or ""):match("^TaxiButton%d") then mouseOff(c) end
  end
end
local function mouseOn()
  for fr in pairs(mouseWasOn) do fr:EnableMouse(true) end
  mouseWasOn = {}
end

local function placeMap()
  local rm = routeMap()
  if not (rm and rm:GetHeight() > 0 and rm:GetLeft() and TaxiFrame:GetLeft()) then return end
  -- our box takes the map's shape; TaxiFrame (child of clip) is scaled so its map is as tall as the clip
  local innerH = f:GetHeight() - HEAD - PAD
  mapWin:SetWidth(innerH * rm:GetWidth() / rm:GetHeight() + 2 * PAD)
  TaxiFrame:SetScale(innerH / rm:GetHeight())
  local dx, dy = rm:GetLeft() - TaxiFrame:GetLeft(), TaxiFrame:GetTop() - rm:GetTop() -- TaxiFrame units
  TaxiFrame:ClearAllPoints()
  ns.setPoint(TaxiFrame, "TOPLEFT", clip, "TOPLEFT", -dx, dy)
end

local function showMap(on)
  if on then
    mapWin:Show()
    TaxiFrame:SetParent(clip)
    TaxiFrame:SetFrameStrata(ns.opt("strata")) -- the layer of its TUF window
    TaxiFrame:SetFrameLevel(mapWin:GetFrameLevel() + 2)
    placeMap()
  elseif TaxiFrame:GetParent() == clip then
    TaxiFrame:SetParent(UIParent) -- before mapWin hides: hiding with it would close the flight master
    TaxiFrame:SetScale(1)
    mapWin:Hide()
  else
    mapWin:Hide()
  end
  nodeButtons(function(b) b:EnableMouse(on) end)
  TaxiFrame:SetAlpha(on and 1 or 0)
end

-- Blizzard's panel layout (and MoveAny) move TaxiFrame when other windows open: put it back.
hooksecurefunc(TaxiFrame, "SetPoint", function()
  C_Timer.After(0, function() if mapWin:IsVisible() then placeMap() end end)
end)

local function toggleMap(on)
  ns.db.taxiMap = on -- remembered for the next flight master
  showMap(on)
end
-- Map at the start of a visit: option "taxi.map" ("remember", "open", "closed")
local function startMap()
  local pick = ns.opt("taxi.map")
  if pick == "remember" then return ns.db.taxiMap == true end
  return pick == "open"
end
ns.closeButton(mapWin, function() toggleMap(false) end)
ns.button(f, "Map", 46, 20, function() toggleMap(not mapWin:IsShown()) end):SetPoint("TOPRIGHT", -8, -50)

-- Rows ----------------------------------------------------------------------------------------------------------

local function init(row)
  row:SetScript("OnClick", function(self) if self.item then TakeTaxiNode(self.item.index) end end)
  row.sep = row:CreateTexture(nil, "BACKGROUND")
  row.sep:SetColorTexture(0.15, 0.15, 0.17, 1)
  row.sep:SetHeight(1)
  row.sep:SetPoint("BOTTOMLEFT")
  row.sep:SetPoint("BOTTOMRIGHT")
  row.cost = ns.text(row, "GameFontHighlightSmall")
  row.cost:SetPoint("TOPRIGHT", -4, -4)
  row.time = ns.text(row, "GameFontDisableSmall")
  row.time:SetPoint("BOTTOMRIGHT", -4, 4)
  row.name = ns.text(row, "GameFontHighlight")
  row.name:SetPoint("TOPLEFT", 6, -3)
  row.name:SetPoint("RIGHT", row.cost, "LEFT", -6, 0)
  row.name:SetJustifyH("LEFT")
  row.name:SetWordWrap(false)
  row.zone = ns.text(row, "GameFontDisableSmall")
  row.zone:SetPoint("BOTTOMLEFT", 6, 4)
  row.zone:SetPoint("RIGHT", row.cost, "LEFT", -6, 0)
  row.zone:SetJustifyH("LEFT")
end

local function draw(row, it)
  row.name:SetText(it.name)
  local stops = ns.opt("taxi.stops") and it.stops > 1 and ("  ·  " .. L[it.stops > 2 and "%d stops" or "%d stop"]:format(it.stops - 1)) or ""
  row.zone:SetText(it.zone .. stops)
  row.cost:SetText(ns.opt("taxi.cost") and ns.money(it.cost) or "")
  row.time:SetText(it.time or "")
end

local list = ns.list(f, function() return ns.opt("taxi.row") end, init, draw)
list:SetPoint("TOPLEFT", 6, -76)
list:SetPoint("BOTTOMRIGHT", -4, 8)

-- Data ----------------------------------------------------------------------------------------------------------

-- "2:35" (recorded) or "≈ 2:35" (estimate), from Polestar; nil without it or when it has no data.
local function flightTime(fromFull, toFull)
  local M = Polestar and Polestar.Maps
  if not (ns.opt("taxi.times") and M and M.FlightSeconds and M.TaxiNodeByName and fromFull) then return nil end
  local ok, secs, source = pcall(function()
    local faction = M.Faction and M.Faction() or nil
    return M.FlightSeconds(M.TaxiNodeByName(fromFull, faction), M.TaxiNodeByName(toFull, faction),
      fromFull:match("^([^,]+)") , toFull:match("^([^,]+)"))
  end)
  if not ok or not secs or (source == "estimate" and not ns.opt("taxi.estimates")) then return nil end
  return (source == "estimate" and "≈ " or "") .. ("%d:%02d"):format(secs / 60, secs % 60), secs
end

-- "Flame Crest, Burning Steppes" -> "Flame Crest", "Burning Steppes"
local function split(full)
  local name, zone = full:match("^(.-), (.+)$")
  return name or full, zone or ""
end

function refresh()
  if not f:IsShown() then return end
  local items, from = {}, nil
  for i = 1, NumTaxiNodes() do
    if TaxiNodeGetType(i) == "CURRENT" then from = TaxiNodeName(i) end
  end
  for i = 1, NumTaxiNodes() do
    local full = TaxiNodeName(i)
    local kind = TaxiNodeGetType(i)
    if kind == "CURRENT" then
      here:SetText(L["You are at %s"]:format("|cffffffff" .. full .. "|r"))
    elseif kind == "REACHABLE" and (search == "" or full:lower():find(search, 1, true)) then
      local name, zone = split(full)
      items[#items + 1] = { index = i, name = name, zone = zone, cost = TaxiNodeCost(i) or 0,
        stops = GetNumRoutes and GetNumRoutes(i) or 1 }
      items[#items].time, items[#items].secs = flightTime(from, full)
    end
  end
  -- option "taxi.sort": "time" (unknown last), "cost", "zone" or "name"; ties by zone, then name
  local by = ns.opt("taxi.sort")
  table.sort(items, function(a, b)
    if by == "time" and (a.secs or math.huge) ~= (b.secs or math.huge) then
      return (a.secs or math.huge) < (b.secs or math.huge)
    end
    if by == "cost" and a.cost ~= b.cost then return a.cost < b.cost end
    if by ~= "name" and a.zone ~= b.zone then return a.zone < b.zone end
    return a.name < b.name
  end)
  list.set(items)
end

-- Open / close ----------------------------------------------------------------------------------------------------

local ev = CreateFrame("Frame")
ev:RegisterEvent("TAXIMAP_OPENED")
ev:RegisterEvent("TAXIMAP_CLOSED")
ev:SetScript("OnEvent", function(_, event)
  if event == "TAXIMAP_CLOSED" then
    f:Hide()
    if TaxiFrame:GetParent() == clip then -- back to UIParent for Blizzard's next open
      TaxiFrame:SetParent(UIParent)
      TaxiFrame:SetScale(1)
    end
    return
  end
  C_Timer.After(0, function() -- Blizzard makes the node buttons on show: disable them after it
    if not TaxiFrame:IsShown() then return end
    if not ns.opt("taxi.on") then -- Blizzard's map as usual (undo what an earlier visit changed)
      mouseOn()
      nodeButtons(function(b) b:EnableMouse(true) end)
      TaxiFrame:SetAlpha(1)
      return
    end
    mouseOff(TaxiFrame)
    if not ns.placeSaved(f, "taxi") then place() end
    searchBox:SetText("")
    f:Show()
    showMap(startMap())
    refresh()
  end)
end)
function place()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) -- where Blizzard opens side panels
end
ns.window("taxi", { label = "Flight master window", frames = { f }, place = place, esc = "TUFTaxiFrame",
  apply = function()
    f:SetSize(ns.opt("taxi.width"), ns.opt("taxi.height"))
    if mapWin:IsVisible() then placeMap() end
    refresh()
  end })

f:SetScript("OnHide", function()
  if TaxiFrame:IsShown() then CloseTaxiMap() end -- Esc or close: end the visit (and the map with it)
end)
