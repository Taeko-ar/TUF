-- Game menu (Esc) in the TUF look: Blizzard's GameMenuFrame and its buttons stay (Log Out and Exit Game keep
-- Blizzard's own click handlers), their art is hidden and flat boxes go behind. "Edit" at the top right: click
-- buttons to hide or show them (saved by label in TUFDB.menuHidden, all characters); Return to Game can't be hidden.
-- Option "menu.on" off: Blizzard's menu as it comes, every button shown.
-- Buttons: Blizzard's come from a pool rebuilt on every show (InitButtons). Other addons add their own children of
-- the menu: EllesmereUI (EUI builds too) places 1-3 under Shop in its Layout hook and pushes Blizzard's down;
-- Polestar adds one (in the layout, or under EllesmereUI's with a spacer) that copies its neighbour's look plus
-- an inset of its own. So after every Layout (our hook, made at the first show: after theirs) we place every
-- button ourselves: the pool's in layout order, the addons' under Shop (Options without a shop), hidden ones left
-- out, and set the menu's height. A hidden button's section gap goes to the next shown one.

local _, ns = ...
local L = ns.L

local M = GameMenuFrame
if not M or not M.InitButtons then return end

local ROW = 28 -- button height (Blizzard's: 36)
local styled = {} -- pool button -> {w, h} before we touched it
local editing = false
local bg, title, editButton

local function on() return ns.opt("menu.on") end
local function hidden() ns.db.menuHidden = ns.db.menuHidden or {}; return ns.db.menuHidden end
local function art(b, a)
  for _, k in ipairs({ "Left", "Right", "Center" }) do
    if b[k] then b[k]:SetAlpha(a) end
  end
  local hl = b:GetHighlightTexture()
  if hl then hl:SetAlpha(a) end
end

local function frame()
  if bg then return end
  bg = CreateFrame("Frame", nil, M, "BackdropTemplate")
  bg:SetAllPoints()
  bg:SetFrameLevel(M:GetFrameLevel())
  ns.windowBg(bg, "gamemenu")
  title = ns.title(ns.text(bg, "GameFontNormal"))
  title:SetPoint("TOP", 0, -10)
  title:SetText(MAINMENU_BUTTON or "Game Menu")
  editButton = ns.button(M, "Edit", 50, 18, function()
    editing = not editing
    ns.applyGameMenu()
  end)
  editButton:SetPoint("TOPRIGHT", -6, -6)
  editButton:SetFrameLevel(M:GetFrameLevel() + 10)
  M:HookScript("OnHide", function() editing = false end)
end

-- Our look on one button, and in edit mode a cover that catches its clicks.
local function style(b)
  if not styled[b] then
    styled[b] = { b:GetSize() }
    b.tufBg = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.tufBg:SetAllPoints()
    b.tufBg:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
    ns.flat(b.tufBg, "button")
    b:HookScript("OnEnter", function() if b.tufBg:IsShown() then ns.border(b.tufBg, "hover") end end)
    b:HookScript("OnLeave", function() ns.border(b.tufBg, "normal") end)
    b.tufCover = CreateFrame("Button", nil, b)
    b.tufCover:SetAllPoints()
    b.tufCover:SetFrameLevel(b:GetFrameLevel() + 5)
    b.tufCover.state = ns.text(b.tufCover, "GameFontHighlightSmall") -- "Shown" / "Hidden" at the right end
    b.tufCover.state:SetPoint("RIGHT", -6, 0)
    b.tufCover:SetScript("OnClick", function()
      local text = b:GetText()
      if not text then return end
      hidden()[text] = not hidden()[text] or nil
      ns.applyGameMenu()
    end)
    b.tufCover:SetScript("OnEnter", function()
      ns.border(b.tufBg, "hover")
      GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
      GameTooltip:SetText(L[hidden()[b:GetText() or ""] and "Hidden: click to show" or "Click to hide"])
      GameTooltip:Show()
    end)
    b.tufCover:SetScript("OnLeave", function()
      ns.border(b.tufBg, "accent") -- the cover shows only in edit mode, where every box is lit
      GameTooltip:Hide()
    end)
  end
  art(b, 0)
  b:SetHeight(ROW)
  b.tufBg:Show()
end

-- Other frames on an addon's button (Polestar's inset): faded while ours is on.
local function others(b, a)
  for _, c in ipairs({ b:GetChildren() }) do
    if c ~= b.tufBg and c ~= b.tufCover then c:SetAlpha(a) end
  end
end

local function unstyle(b)
  art(b, 1)
  others(b, 1)
  b:SetSize(styled[b][1], styled[b][2])
  b.tufBg:Hide()
  b.tufCover:Hide()
  b:SetAlpha(1)
end

-- Addons' buttons on the menu, in this order; others after them by name.
local RANK = { "_GameMenuButton$", "_UnlockMenuButton$", "_ReloadMenuButton$", "^PolestarGameMenuButton$" }
local function rank(b)
  local name = b:GetName() or ""
  for i, pat in ipairs(RANK) do
    if name:find(pat) then return i, name end
  end
  return #RANK + 1, name
end

-- Every button of the menu in order: the pool's by layoutIndex, the addons' (shown by their addon, or hidden by
-- us) right after Shop / Options. Also: which are the addons'.
local function buttons()
  local list, pool = {}, {}
  for b in M.buttonPool:EnumerateActive() do
    list[#list + 1] = b
    pool[b] = true
  end
  table.sort(list, function(a, b) return (a.layoutIndex or 0) < (b.layoutIndex or 0) end)
  local extra = {}
  for _, c in ipairs({ M:GetChildren() }) do
    if c:IsObjectType("Button") and not pool[c] and c ~= editButton and (c:IsShown() or c.tufHiddenByUs)
        and (c:GetText() or "") ~= "" then
      extra[#extra + 1] = c
    end
  end
  table.sort(extra, function(a, b)
    local ra, na = rank(a)
    local rb, nb = rank(b)
    if ra ~= rb then return ra < rb end
    return na < nb
  end)
  local at = 0 -- after Shop, else Options
  for i, b in ipairs(list) do
    local t = b:GetText()
    if t == BLIZZARD_STORE or (t == GAMEMENU_OPTIONS and at == 0) then at = i end
  end
  for i, b in ipairs(extra) do table.insert(list, at + i, b) end
  local isExtra = {}
  for _, b in ipairs(extra) do isExtra[b] = true end
  return list, isExtra
end

local TOP, BOTTOM, SECTION, GAP = 36, 16, 20, 4 -- under our title; the menu's section gap; between addon buttons

-- Look, hidden buttons and places. Run after every Layout of the menu (Blizzard's, then the addons' hooks).
local function apply()
  local skin = on()
  frame()
  bg:SetShown(skin)
  editButton:SetShown(skin)
  editButton.text:SetText(L[editing and "Done" or "Edit"])
  title:SetText(editing and L["Click to hide or show"] or MAINMENU_BUTTON or "Game Menu")
  M.Border:SetAlpha(skin and 0 or 1)
  M.Header:SetAlpha(skin and 0 or 1)
  local list, isExtra = buttons()
  local y, carry, prevExtra = TOP, nil, false
  for _, b in ipairs(list) do
    local text = b:GetText() or ""
    local hide = skin and not editing and b ~= M.closeButton and hidden()[text] or false
    if skin then style(b) elseif styled[b] then unstyle(b) end
    if styled[b] then
      if isExtra[b] then others(b, skin and 0 or 1) end
      b.tufCover:SetShown(skin and editing and b ~= M.closeButton)
      local off = hidden()[text]
      b.tufCover.state:SetText(L[off and "Hidden" or "Shown"])
      b.tufCover.state:SetTextColor(ns.color(off and "bad" or "good"))
      ns.border(b.tufBg, skin and editing and b ~= M.closeButton and "accent" or "normal")
      b:SetAlpha(skin and editing and off and 0.35 or 1)
    end
    b:SetShown(not hide)
    if isExtra[b] then b.tufHiddenByUs = hide or nil end
    -- its gap: Blizzard's (kept from InitButtons), a section before the addons' first button, GAP between them
    local gap = isExtra[b] and (prevExtra and GAP or SECTION) or (b.tufPad or 0)
    if hide then
      carry = math.max(carry or 0, gap)
    elseif skin then
      y = y + math.max(gap, carry or 0)
      carry = nil
      b:ClearAllPoints()
      b:SetPoint("TOP", M, "TOP", 0, -y)
      y = y + b:GetHeight()
    end
    if not hide then prevExtra = isExtra[b] or false end
  end
  if skin then M:SetHeight(y + BOTTOM) end
end

hooksecurefunc(M, "InitButtons", function()
  for b in M.buttonPool:EnumerateActive() do b.tufPad = b.topPadding or false end -- Blizzard's gaps of this build
end)
-- Our Layout hook is made at the first show, so it runs after EllesmereUI's and Polestar's (made at login).
local hooked
M:HookScript("OnShow", function()
  if not hooked then
    hooked = true
    hooksecurefunc(M, "Layout", apply)
  end
  apply()
end)

function ns.applyGameMenu()
  if M:IsShown() then M:Layout() end -- Blizzard's layout, the addons' hooks, then ours
end

table.insert(ns.applyFns, ns.applyGameMenu)

function ns.showAllMenuButtons()
  ns.db.menuHidden = nil
  ns.applyGameMenu()
end
