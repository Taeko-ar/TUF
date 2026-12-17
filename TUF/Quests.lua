-- Blizzard's quest tracker (ObjectiveTrackerFrame) in the TUF look, plus (each with its own option):
--   hide / show       the x on its header, /tuf quests, a key (Key Bindings > TUF), right-click on the minimap button;
--                     quests.handle leaves a small Quests button in its place
--   quests.hideCombat / hideInstance / hidePvP  hidden by itself there; showing it by hand lasts until you leave
--   quests.count      quests in the log / the most you can have, on the header
--   quests.progress   objectives under way (3/10) go from orange to the good color
--   quests.tooltip    hover a title: the quest's summary and what each click does
--   quests.menu       the "..." on the header: track all, only this zone's, none
--   quests.done       sound and text when a quest becomes ready to turn in
--   drag its header (or the Quests button) to move it; text size and height stay in Blizzard's Edit Mode
-- Never call the tracker's own methods (Hide, Show, Update, SetCollapsed...) or write its fields from here: the
-- tracker's later updates would run tainted and its quest item buttons would be blocked. So hiding is alpha 0 on
-- its header and modules (not on the tracker itself: DBM and BigWigs set that one in boss fights) with their mouse
-- off, and everything else is drawn after Blizzard's own update. The look needs /reload (quests.on); the rest is live.

local _, ns = ...
local L = ns.L

BINDING_NAME_TUF_TOGGLE_QUESTS = L["Hide or show the quest tracker"]

local T -- ObjectiveTrackerFrame, once set up
local bg, counter, hideButton, menuButton, handle

-- Share done in an objective's text ("3/10 Boar Meat", "Boar Meat: 3/10"): 0..1, or nil.
function ns.questProgress(text)
  local have, need = text:match("(%d[%d.,]*)%s*/%s*(%d[%d.,]*)")
  if not have then return end
  have, need = tonumber((have:gsub("[.,]", ""))), tonumber((need:gsub("[.,]", "")))
  if not have or not need or need == 0 then return end
  return math.min(1, have / need)
end

-- Hide / show ------------------------------------------------------------------------------------------------------

local auto, peek = false, false -- hidden by a rule now; shown by hand despite it
local inCombat = false

local function autoHide()
  if inCombat and ns.opt("quests.hideCombat") then return true end
  local _, kind = IsInInstance()
  if kind == "party" or kind == "raid" then return ns.opt("quests.hideInstance") end
  if kind == "pvp" or kind == "arena" then return ns.opt("quests.hidePvP") end
  return false
end

function ns.questsHidden()
  return ns.opt("quests.on") and (ns.db.questsHidden or (auto and not peek)) and true or false
end

local muted = setmetatable({}, { __mode = "k" }) -- frames whose mouse we turned off

-- A protected frame's mouse can't change in combat; PLAYER_REGEN_ENABLED runs this again.
local function canTouch(f) return not (InCombatLockdown() and f:IsProtected()) end

local function mute(f)
  if f:IsMouseEnabled() and canTouch(f) then
    muted[f] = true
    f:EnableMouse(false)
  end
  for _, c in ipairs({ f:GetChildren() }) do mute(c) end
end

-- Over other addons' frames (damage meters are on MEDIUM; Blizzard has the tracker on LOW, and puts it back when it
-- gives it a new parent).
local function raise()
  if T:GetFrameStrata() ~= "HIGH" and canTouch(T) then T:SetFrameStrata("HIGH") end
end

local function applyHidden()
  raise()
  local hidden = ns.questsHidden()
  local a = hidden and 0 or 1
  T.Header:SetAlpha(a)
  if hidden then mute(T.Header) end
  for _, m in ipairs(T.modules) do
    m:SetAlpha(a)
    if hidden then mute(m) end
  end
  if not hidden then
    for f in pairs(muted) do
      if canTouch(f) then
        f:EnableMouse(true)
        muted[f] = nil
      end
    end
  end
  bg:SetShown(not hidden)
  handle:SetShown(hidden and ns.opt("quests.handle"))
end

-- Spot -------------------------------------------------------------------------------------------------------------
-- What you drag is mover, a frame of ours; the tracker is anchored to it. Blizzard places the tracker again on each
-- of its updates, so we anchor it again after each (by the frame type's own SetPoint, not the tracker's, which
-- would run Edit Mode's code from here). Blizzard makes it as tall as its parent plus the y offset of its anchor:
-- pin cancels out the offset that gives it the room from its top to the bottom of the screen.

local mover, pin
local home -- Blizzard's own anchor, to go back to: SetPoint's arguments
local rawClear = getmetatable(UIParent).__index.ClearAllPoints

local function keepHome(...) home = { n = select("#", ...), ... } end

local function anchor()
  if not canTouch(T) then return end
  local y = math.max(100, (mover:GetTop() or 500) - 20) - T:GetParent():GetHeight()
  pin:ClearAllPoints()
  pin:SetPoint("TOPRIGHT", mover, "TOPRIGHT", 0, -y)
  T:SetClampedToScreen(false) -- it is much taller than what it shows: clamped, it stops far above the bottom
  rawClear(T)
  ns.setPoint(T, "TOPRIGHT", pin, "TOPRIGHT", 0, y)
end

local function moved() return ns.db.positions and ns.db.positions.quests ~= nil end

local function place()
  if moved() and not mover.tufMoving then
    ns.placeSaved(mover, "quests")
    anchor()
  end
end

-- Reset position: Blizzard's spot again.
local function goHome()
  if not T or not canTouch(T) or home.n == 0 then return end -- not placed by Blizzard yet: it will be
  T:SetClampedToScreen(true)
  rawClear(T)
  ns.setPoint(T, unpack(home, 1, home.n))
end

ns.window("quests", { label = "Quest tracker", blizzard = true, place = goHome })

local function setupMove(...)
  mover = CreateFrame("Frame", nil, UIParent)
  mover:SetSize(260, 32)
  pin = CreateFrame("Frame", nil, UIParent)
  pin:SetSize(1, 1)
  keepHome(T:GetPoint(1))
  function mover.canDrag()
    if not canTouch(T) then return false end
    if not moved() then -- start from where Blizzard has it
      mover:ClearAllPoints()
      mover:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", T:GetRight(), T:GetTop())
    end
    anchor()
    return true
  end
  mover.onMoved = place
  for _, grip in ipairs({ ... }) do
    ns.movable(mover, "quests", grip)
  end
  mover:EnableMouse(false)
  hooksecurefunc(T, "SetPoint", function(_, ...)
    keepHome(...)
    raise()
    if mover.tufMoving then anchor() else place() end
  end)
  -- Moved or reset in Edit Mode: that spot wins
  hooksecurefunc(T, "OnDragStart", function()
    if not T.isDragging then return end
    ns.db.positions.quests = nil
    T:SetClampedToScreen(true)
  end)
  hooksecurefunc(T, "ResetToDefaultPosition", function()
    ns.db.positions.quests = nil
    goHome()
  end)
end

-- Look -------------------------------------------------------------------------------------------------------------

-- Blizzard's +/- button: our box, a minus, and a bar that makes it a plus while collapsed.
local function skinToggle(b)
  if b.tufVertical then return end
  ns.skinButton(b)
  for i = 1, 2 do
    local line = b.tufBox:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.85, 0.85, 0.85, 1)
    line:SetSize(i == 1 and 8 or 2, i == 1 and 2 or 8)
    line:SetPoint("CENTER")
    if i == 2 then b.tufVertical = line end
  end
end

-- Art is hidden with Hide(), not alpha: the header's AddAnim sets its alpha back to 1.
local function skinHeader(h, collapsed)
  for _, k in ipairs({ "Background", "Glow", "Shine" }) do
    if h[k] then h[k]:Hide() end
  end
  if not h.tufLine then
    h.tufLine = h:CreateTexture(nil, "BACKGROUND")
    h.tufLine:SetPoint("BOTTOMLEFT", 0, 2)
    h.tufLine:SetPoint("BOTTOMRIGHT", 0, 2)
    ns.flatDivider(h.tufLine)
    skinToggle(h.MinimizeButton)
  end
  h.MinimizeButton.tufVertical:SetShown(collapsed and true or false)
end

-- The round quest button: its icon stays, on a square box, lit while that quest is the one followed on the map.
local function skinPOI(b, followed)
  for _, k in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "Glow" }) do
    if b[k] then b[k]:SetAlpha(0) end -- each time: Blizzard's UpdateButtonAlpha sets it back
  end
  if not b.tufBox then ns.hoverBorder(b, ns.backdrop(b, "button")) end
  b.tufSelected = followed or nil
  ns.border(b.tufBox, followed and "accent" or "normal")
end

local function skinItem(b)
  if b.tufBox then return end
  ns.stripKeys(b, "NormalTexture")
  local pushed = b:GetPushedTexture()
  if pushed then pushed:SetAlpha(0) end
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  ns.hoverBorder(b, ns.backdrop(b, "button", 1, 1, 1, 1))
end

local function skinBars(bars)
  for _, holder in pairs(bars or {}) do
    local bar = holder.Bar
    if bar and bar.BorderLeft then -- the plain bars; bonus objectives have their own art
      if not bar.tufBox then
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        ns.strip(bar, { [bar:GetStatusBarTexture()] = true })
        ns.backdrop(bar, "bar", 1, 1, 1, 1)
      end
      bar:SetStatusBarColor(ns.color("accent"))
    end
  end
end

-- Objective lines: Blizzard's color, or ours for one under way. Lines are reused, so each is painted every time.
local function paintLines(block)
  local good = { ns.color("good") }
  for _, line in pairs(block.usedLines or {}) do
    local fs = line.Text
    local style = fs and fs.colorStyle
    if style then
      local text = fs:GetText()
      local share = ns.opt("quests.progress") and not block.isHighlighted and text
        and not (issecretvalue and issecretvalue(text)) and ns.questProgress(text)
      if share and share > 0 and share < 1 then
        local function mix(from, to) return from + (to - from) * share end
        fs:SetTextColor(mix(1, good[1]), mix(0.6, good[2]), mix(0.2, good[3]))
      else
        fs:SetTextColor(style.r, style.g, style.b)
      end
    end
  end
end

local function updateCount()
  local _, n = C_QuestLog.GetNumQuestLogEntries()
  local max = C_QuestLog.GetMaxNumQuestsCanAccept()
  local text = n .. "/" .. max
  counter:SetText(text)
  counter:SetTextColor(ns.color(n >= max and "bad" or "title"))
  counter:SetShown(ns.opt("quests.count"))
  handle.text:SetText(L["Quests"] .. (ns.opt("quests.count") and "  " .. text or ""))
  handle:SetWidth(handle.text:GetStringWidth() + 20)
end

-- Everything drawn on the tracker; runs after each of Blizzard's updates and on every option change.
local function paint()
  if not T then return end
  skinHeader(T.Header, T.isCollapsed)
  ns.title(T.Header.Text)
  local last = T.Header
  for _, m in ipairs(T.modules) do
    skinHeader(m.Header, m.isCollapsed)
    m.Header.Text:SetTextColor(ns.color("accent"))
    for _, blocks in pairs(m.usedBlocks or {}) do
      for _, block in pairs(blocks) do
        if block.poiButton then skinPOI(block.poiButton, block.poiIsSuperTracked) end
        if block.ItemButton then skinItem(block.ItemButton) end
        paintLines(block)
      end
    end
    skinBars(m.usedProgressBars)
    skinBars(m.usedTimerBars)
    if m:IsShown() then last = m end
  end
  local a = ns.opt("quests.alpha")
  if bg.tufAlpha ~= a then
    bg.tufAlpha = a
    ns.flat(bg, "window", a)
    ns.border(bg, a == 0 and "none" or "normal")
  end
  bg:ClearAllPoints()
  bg:SetPoint("TOPLEFT", T.Header, -12, 0)
  bg:SetPoint("TOPRIGHT", T.Header, 8, 0)
  bg:SetPoint("BOTTOM", last, 0, last == T.Header and 0 or -10)
  menuButton:SetShown(ns.opt("quests.menu"))
  counter:ClearAllPoints()
  counter:SetPoint("RIGHT", ns.opt("quests.menu") and menuButton or hideButton, "LEFT", -6, 0)
  updateCount()
  applyHidden()
end

function ns.toggleQuests()
  if not T then
    ns.msg("The quest tracker module is off.")
    return
  end
  if ns.questsHidden() then
    ns.db.questsHidden, peek = nil, true
  elseif auto then
    peek = false -- back to hidden by its rule
  else
    ns.db.questsHidden = true
  end
  paint()
end
TUF_ToggleQuests = ns.toggleQuests -- Bindings.xml

-- Track all / this zone / none ---------------------------------------------------------------------------------------

-- The log's quests: { {id, title, zone = in the current zone}, ... }.
local function logQuests()
  local list, header = {}, nil
  for i = 1, (C_QuestLog.GetNumQuestLogEntries()) do
    local q = C_QuestLog.GetInfo(i)
    if q and q.isHeader then
      header = q.title
    elseif q and not q.isHidden and not q.isTask and not q.isBounty then
      list[#list + 1] = { id = q.questID, title = q.title, zone = q.isOnMap or header == GetRealZoneText() }
    end
  end
  return list
end

-- which: "all", "zone" or "none".
function ns.trackQuests(which)
  local add, remove, any = {}, {}, false
  for _, q in ipairs(logQuests()) do
    local want = which == "all" or (which == "zone" and q.zone)
    local watched = C_QuestLog.GetQuestWatchType(q.id) ~= nil
    any = any or want
    if want and not watched then add[#add + 1] = q.id end
    if watched and not want then remove[#remove + 1] = q.id end
  end
  if which == "zone" and not any then
    ns.msg("no quests of this zone in your log.")
    return
  end
  for _, id in ipairs(remove) do C_QuestLog.RemoveQuestWatch(id) end -- first: the game caps how many are tracked
  for _, id in ipairs(add) do C_QuestLog.AddQuestWatch(id) end
end

-- Ready to turn in -------------------------------------------------------------------------------------------------

local complete = {} -- quest ID -> was complete at the last look
local ready = false -- the log settles a few seconds after login; nothing is announced before
local function checkDone()
  for _, q in ipairs(logQuests()) do
    local now = C_QuestLog.IsComplete(q.id) and true or false
    if now and complete[q.id] == false and ready and ns.opt("quests.on") and ns.opt("quests.done") then
      PlaySound(SOUNDKIT.IG_QUEST_LIST_COMPLETE or 878)
      local r, g, b = ns.color("good")
      ns.notice(L["Ready to turn in: %s"]:format(q.title), r, g, b, 5)
    end
    complete[q.id] = now
  end
end

-- Tooltip on a quest's title --------------------------------------------------------------------------------------

local function titleEnter(_, block)
  if not ns.opt("quests.tooltip") then return end
  local index = C_QuestLog.GetLogIndexForQuestID(block.id)
  if not index then return end
  local r, g, b = ns.color("accent")
  if not IsInGroup() then -- in a group Blizzard's tooltip is up already: the party's progress
    GameTooltip:SetOwner(block, "ANCHOR_NONE")
    GameTooltip:SetPoint("TOPRIGHT", block, "TOPLEFT", -36, 0)
    GameTooltip:SetText(C_QuestLog.GetTitleForQuestID(block.id) or "", 1, 1, 1)
  end
  local _, summary = GetQuestLogQuestText(index)
  if summary and summary ~= "" then GameTooltip:AddLine(summary, r, g, b, true) end
  GameTooltip:AddLine(" ")
  for _, line in ipairs({ "Click: quest details", "Shift-click: stop tracking", "Right-click: menu" }) do
    GameTooltip:AddLine(L[line], 0.6, 0.6, 0.6)
  end
  GameTooltip:Show()
end

-- Setup ------------------------------------------------------------------------------------------------------------

local function tip(b, title, line)
  b:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(L[title], 1, 1, 1)
    local r, g, bl = ns.color("accent")
    GameTooltip:AddLine(L[line], r, g, bl, true)
    GameTooltip:Show()
  end)
  b:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function setup()
  T = ObjectiveTrackerFrame
  if not (T and T.Header and T.modules and ObjectiveTrackerContainerMixin) then T = nil; return end
  bg = CreateFrame("Frame", nil, T, "BackdropTemplate")
  bg:SetFrameLevel(T:GetFrameLevel())

  hideButton = ns.closeButton(T.Header, ns.toggleQuests)
  hideButton:SetSize(18, 18)
  hideButton:ClearAllPoints()
  hideButton:SetPoint("RIGHT", T.Header.MinimizeButton, "LEFT", -4, 0)
  tip(hideButton, "Hide the quest tracker",
    "To show it again: the Quests button left here, /tuf quests, its key, or right-click the TUF minimap button.")
  menuButton = ns.button(T.Header, "...", 22, 18, function(self)
    ns.menu(self, {
      { text = "Track", title = true },
      { text = "All quests", func = function() ns.trackQuests("all") end },
      { text = "Only this zone's quests", func = function() ns.trackQuests("zone") end },
      { text = "None", func = function() ns.trackQuests("none") end },
      { text = "Settings", func = function() ns.openSettings("Quest tracker") end },
    })
  end)
  menuButton:SetPoint("RIGHT", hideButton, "LEFT", -4, 0)
  counter = ns.text(T.Header, "GameFontHighlightSmall")

  -- A child of the tracker: gone when Blizzard, DBM or BigWigs hide it
  handle = ns.button(T, "Quests", 80, 20, ns.toggleQuests)
  handle:SetPoint("TOPRIGHT", T.Header, "TOPRIGHT", 0, -6)
  handle:SetFrameLevel(T:GetFrameLevel() + 20)
  tip(handle, "Quest tracker", "Click to show")

  local grip = CreateFrame("Frame", nil, T.Header) -- the header, under its buttons
  grip:SetAllPoints()
  grip:SetFrameLevel(T.Header:GetFrameLevel())
  setupMove(grip, handle)

  -- The container mixin's Update, not the frame's: the frame's dirty updates hold the original, which calls this one
  hooksecurefunc(ObjectiveTrackerContainerMixin, "Update", function(container)
    if container == T then paint() end
  end)
  for _, name in ipairs({ "QuestObjectiveTracker", "CampaignQuestObjectiveTracker" }) do
    local m = _G[name]
    if m and m.OnBlockHeaderEnter then
      hooksecurefunc(m, "OnBlockHeaderEnter", titleEnter)
      hooksecurefunc(m, "OnBlockHeaderLeave", function(_, block) paintLines(block) end)
    end
  end
  paint()
end

local function update()
  local now = autoHide() and true or false
  if now ~= auto then auto, peek = now, false end
  place()
  paint()
end

local events = CreateFrame("Frame")
local queued = false
events:SetScript("OnEvent", function(_, event)
  if event == "QUEST_LOG_UPDATE" then -- comes in bursts
    if queued then return end
    queued = true
    C_Timer.After(0.2, function()
      queued = false
      checkDone()
    end)
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then inCombat = true end
  if event == "PLAYER_REGEN_ENABLED" then inCombat = false end
  update()
end)

ns.atLogin(function()
  if not ns.opt("quests.on") then return end
  ns.whenLoaded("Blizzard_ObjectiveTracker", function()
    setup()
    if not T then return end
    inCombat = InCombatLockdown()
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
      "ZONE_CHANGED_NEW_AREA", "QUEST_LOG_UPDATE" }) do
      events:RegisterEvent(e)
    end
    C_Timer.After(5, function()
      checkDone()
      ready = true
    end)
    table.insert(ns.applyFns, update)
    update()
  end)
end)
