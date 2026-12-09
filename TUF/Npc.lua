-- NPC windows (gossip, quest, merchant) in the TUF look: Blizzard's frames stay, their art is hidden
-- and a flat dark box with the flat close button goes behind them. Buttons (items, options, tabs, Goodbye, page
-- arrows) keep their own look. Light text comes from the game's quest text contrast setting (4 = dark).
-- Everything here is undone at once when the look (npc.skin) or the whole NPC windows module (npc.on) goes off.

local _, ns = ...

-- What the look changed, to undo it: texture -> its alpha before, our frames, font string -> its color before.
local saved, added, recolored = {}, {}, {}

local function hide(t)
  if not t then return end
  if saved[t] == nil then saved[t] = t:GetAlpha() end
  t:SetAlpha(0)
end

-- Hides every texture of f and its child frames, except inside buttons, sliders, edit boxes and models.
local function strip(f)
  for _, r in ipairs({ f:GetRegions() }) do
    if r:IsObjectType("Texture") then hide(r) end
  end
  for _, c in ipairs({ f:GetChildren() }) do
    if not c.noStrip and not (c:IsObjectType("Button") or c:IsObjectType("Slider") or c:IsObjectType("EditBox")
        or c:IsObjectType("Model") or c:IsObjectType("ModelScene")) then
      strip(c)
    end
  end
end

local function skin(f)
  strip(f)
  if not f.tufBg then
    f.tufBg = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.tufBg.noStrip = true -- strip() runs on every show: it would hide our own box's backdrop too
    f.tufBg:SetAllPoints()
    f.tufBg:SetFrameLevel(f:GetFrameLevel())
    ns.windowBg(f.tufBg, "npc")
    added[#added + 1] = f.tufBg
  end
  f.tufBg:Show()
  local close = f.CloseButton or _G[f:GetName() .. "CloseButton"]
  if close then -- Blizzard's button stays (invisible) so its own close logic runs
    close:SetAlpha(0)
    close:EnableMouse(false)
    if not f.tufClose then
      f.tufClose = ns.closeButton(f, function() close:Click() end)
      added[#added + 1] = f.tufClose
    end
    f.tufClose:Show()
  end
end

-- Blizzard's look back: every hidden texture, the close buttons and the label colors.
local function unskin()
  for t, a in pairs(saved) do t:SetAlpha(a) end
  wipe(saved)
  for _, fr in ipairs(added) do fr:Hide() end
  for fs, c in pairs(recolored) do fs:SetTextColor(c[1], c[2], c[3], c[4]) end
  wipe(recolored)
  for _, f in ipairs({ GossipFrame, QuestFrame, MerchantFrame }) do
    local close = f.CloseButton or _G[f:GetName() .. "CloseButton"]
    if close then
      close:SetAlpha(1)
      close:EnableMouse(true)
    end
  end
end

-- Buttons -------------------------------------------------------------------------------------------------------
-- A flat box (ns.flat) behind each button, border lit on hover, like ns.button. gap = px left free above and below,
-- so stacked gossip options read as separate rows.

local function flatBehind(b, x, gap)
  if b.tufBg then return b.tufBg:Show() end
  local bg = CreateFrame("Frame", nil, b, "BackdropTemplate")
  bg:SetPoint("TOPLEFT", -x, gap)
  bg:SetPoint("BOTTOMRIGHT", x, -gap)
  bg:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
  ns.flat(bg, "button")
  b:HookScript("OnEnter", function() ns.border(bg, "hover") end)
  b:HookScript("OnLeave", function() ns.border(bg, "normal") end)
  b.tufBg = bg
  added[#added + 1] = bg
end

-- Blizzard's three-piece panel buttons (Goodbye, Accept, Decline, Complete) and tabs: art hidden, gold label.
local function panelButton(b)
  hide(b:GetNormalTexture()); hide(b:GetPushedTexture()); hide(b:GetDisabledTexture()); hide(b:GetHighlightTexture())
  for _, key in ipairs({ "Left", "Middle", "Right", "LeftActive", "MiddleActive", "RightActive",
    "LeftHighlight", "MiddleHighlight", "RightHighlight" }) do -- the last six are tab art
    hide(b[key])
  end
  flatBehind(b, 0, 0)
  local fs = b:GetFontString()
  if fs then
    recolored[fs] = recolored[fs] or { fs:GetTextColor() }
    fs:SetTextColor(ns.color("accent"))
  end
end

-- Gossip and quest-greeting options (an icon from the game plus text): one row each, with a gap between rows.
-- 2 px inside the button: quest greeting buttons start 5 px from the window's edge, so a wider box touched it.
local function optionButton(b)
  hide(b:GetHighlightTexture())
  flatBehind(b, -2, -2)
end

local function styleButtons(f)
  for _, c in ipairs({ f:GetChildren() }) do
    if not c.noStrip then
      if c:IsObjectType("Button") then
        if c.Left and c.Middle and c.Right then panelButton(c)
        elseif c.Icon and c:GetFontString() then optionButton(c) end
      end
      styleButtons(c)
    end
  end
end

-- Movable (option "npc.move"): gossip, quest and merchant share one saved spot ("npc"), so going from gossip to a
-- vendor or a quest doesn't jump. Blizzard places them on every show, so they go back there a frame later.
-- Dragged by their header (and by our panels over Merchant.lua / Gossip.lua, which register the same way).
local function canMove() return ns.npcOn("npc.move") end
local function makeMovable(f)
  ns.movable(f, "npc")
  f.canDrag = canMove
  f:HookScript("OnShow", function(self)
    C_Timer.After(0, function() if ns.npcOn("npc.move") then ns.placeSaved(self, "npc") end end)
  end)
end
ns.npcMovable = function(f, handle)
  ns.movable(f, "npc", handle)
  f.canDrag = canMove
end

-- place: nothing to do, Blizzard places them until one is dragged again
ns.window("npc", { label = "Gossip, quest and merchant", blizzard = true,
  frames = { GossipFrame, QuestFrame, MerchantFrame }, place = function() end,
  on = function() return ns.opt("npc.on") end })

-- questTextContrast is a game setting that outlives the addon: its value before we set 4 is kept in
-- ns.db.contrastWas and put back when the option or the module goes off.
local function contrast()
  local cur = C_CVar.GetCVar("questTextContrast")
  if not cur then return end
  if not ns.db.contrastKept then -- older versions set 4 without keeping the old value: assume Blizzard's default
    ns.db.contrastKept = true
    if cur == "4" then ns.db.contrastWas = ns.db.contrastWas or "0" end
  end
  if ns.npcOn("npc.contrast") then
    if cur ~= "4" then
      ns.db.contrastWas = cur
      C_CVar.SetCVar("questTextContrast", "4")
    end
  elseif ns.db.contrastWas then
    C_CVar.SetCVar("questTextContrast", ns.db.contrastWas)
    ns.db.contrastWas = nil
  end
end

local function skinOn() return ns.npcOn("npc.skin") end
local function buttonsOn() return skinOn() and ns.opt("npc.buttons") end

-- While the module is on, gossip, quest and merchant sit on the TUF windows' layer (option "strata") and come to
-- the front when clicked, like ours; off: Blizzard's layer back.
local blizzLayer = {}
local function layer()
  for _, f in ipairs({ GossipFrame, QuestFrame, MerchantFrame }) do
    if not blizzLayer[f] then blizzLayer[f] = { f:GetFrameStrata(), f:IsToplevel() } end
    if ns.opt("npc.on") then
      f:SetFrameStrata(ns.opt("strata"))
      f:SetToplevel(true)
    else
      f:SetFrameStrata(blizzLayer[f][1])
      f:SetToplevel(blizzLayer[f][2])
    end
  end
end

-- Live on/off from the settings window, for the windows open now (the others follow on their next show).
local function applyLook()
  layer()
  contrast()
  unskin()
  for _, f in ipairs({ GossipFrame, QuestFrame, MerchantFrame }) do
    if skinOn() and f:IsShown() then
      skin(f)
      if buttonsOn() then styleButtons(f) end
    end
  end
end
table.insert(ns.applyFns, applyLook)

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE",
  "MERCHANT_SHOW" }) do
  ev:RegisterEvent(e)
end
ev:SetScript("OnEvent", function(_, event)
  if event ~= "PLAYER_LOGIN" then -- option buttons are made after the event: style them next frame
    if not buttonsOn() then return end
    C_Timer.After(0, function()
      for _, f in ipairs({ GossipFrame, QuestFrame, MerchantFrame }) do
        if f:IsShown() then styleButtons(f) end
      end
    end)
    return
  end
  contrast()
  for _, f in ipairs({ GossipFrame, QuestFrame, MerchantFrame }) do
    makeMovable(f)
    f:HookScript("OnShow", function(self) if skinOn() then skin(self) end end)
  end
end)
