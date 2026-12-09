-- Gossip window and quest greeting body: greeting text, then one row per quest and option (game icon in a box, text,
-- arrow), drawn by us over Blizzard's panel (its buttons stay underneath, covered). Header, close and Goodbye stay
-- Blizzard's, restyled by Npc.lua. Rows call the same functions Blizzard's buttons do.
-- Edit mode shows a checkbox per quest: unticked quests are hidden for this character at this NPC
-- (SavedVariablesPerCharacter TUFCharDB: hiddenQuests[npcID][questID] = true). "Show hidden" brings them back dimmed.

local _, ns = ...
local L = ns.L

-- Blizzard's body area measured from screenshots: options "gossip.top", "gossip.bottom", "gossip.side" tune it if
-- the panel covers the header or Goodbye (both windows). Rows: "gossip.row" px high, "gossip.gap" px apart.

local ICON = "Interface\\GossipFrame\\"

local function questIcon(active, complete, repeatable)
  if active then return ICON .. (complete and "ActiveQuestIcon" or "IncompleteQuestIcon") end
  return ICON .. (repeatable and "DailyQuestIcon" or "AvailableQuestIcon")
end

-- frame: Blizzard's window (placing, dragging, level). parent: shows and hides the panel with it.
-- data(): greeting text and entries { text, icon, run, quest = key for hiding (quests only) }.
local function build(frame, parent, data)
  local panel = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  panel.noStrip = true -- Npc.lua's skin leaves it alone
  panel:SetFrameLevel(frame:GetFrameLevel() + 20)
  panel:EnableMouse(true)
  ns.npcMovable(frame, panel) -- drag the panel's empty space to move the window
  ns.flat(panel)
  ns.border(panel, "none")

  local edit, showHidden = false, false
  local refresh

  local greeting = ns.text(panel, "GameFontHighlight")
  local greetingFont = { greeting:GetFont() }
  greeting:SetPoint("TOPLEFT", 10, -10)
  greeting:SetPoint("TOPRIGHT", -10, -10)
  greeting:SetJustifyH("LEFT")
  greeting:SetSpacing(2)

  local label = ns.text(panel, "GameFontDisableSmall")
  label:SetJustifyH("LEFT")

  local editButton = ns.button(panel, "Edit", 44, 20, function()
    edit = not edit
    refresh()
  end)
  editButton:SetPoint("BOTTOMLEFT", 4, 4)
  local showButton = ns.button(panel, "", 110, 20, function()
    showHidden = not showHidden
    refresh()
  end)
  showButton:SetPoint("LEFT", editButton, "RIGHT", 4, 0)

  local rows = {}
  local function row(i)
    if rows[i] then return rows[i] end
    local b = ns.button(panel, "", 10, 30)
    b.check = CreateFrame("Frame", nil, b, "BackdropTemplate")
    ns.flat(b.check, "button")
    b.check:SetSize(14, 14)
    b.check:SetPoint("LEFT", 4, 0)
    b.check.fill = b.check:CreateTexture(nil, "ARTWORK")
    b.check.fill:SetPoint("TOPLEFT", 3, -3)
    b.check.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    b.box = CreateFrame("Frame", nil, b, "BackdropTemplate")
    ns.flat(b.box, "bar")
    b.box:SetSize(22, 22)
    b.icon = b.box:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("CENTER")
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
    b.text:SetPoint("RIGHT", -20, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetFontObject("GameFontHighlight")
    b.arrow = ns.text(b, "GameFontDisable")
    b.arrow:SetPoint("RIGHT", -8, 0)
    b.arrow:SetText(">")
    b:SetScript("OnClick", function(self) self.run() end)
    rows[i] = b
    return b
  end

  function refresh()
    local side = ns.opt("gossip.side")
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", frame, "TOPLEFT", side, ns.opt("gossip.top"))
    panel:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -side, ns.opt("gossip.bottom"))
    panel:SetShown(ns.npcOn("gossip.on"))
    local size = ns.opt("gossip.textSize")
    greeting:SetFont(greetingFont[1], size > 0 and size or greetingFont[2], greetingFont[3])
    local text, all = data()
    greeting:SetText(text or "")

    local hidden = ns.npcSet("hiddenQuests")
    local entries, numQuests, numHidden = {}, 0, 0
    for _, e in ipairs(all) do
      e.hidden = e.quest ~= nil and hidden[e.quest] == true
      if e.quest then numQuests = numQuests + 1 end
      if e.hidden then numHidden = numHidden + 1 end
      if edit and e.quest or not edit and (showHidden or not e.hidden) then entries[#entries + 1] = e end
    end
    if numQuests == 0 then edit = false end

    editButton:SetShown(numQuests > 0)
    editButton.text:SetText(L[edit and "Done" or "Edit"])
    ns.select(editButton, edit)
    showButton:SetShown(not edit and numHidden > 0)
    showButton.text:SetText(showHidden and L["Hide hidden"] or L["Show hidden (%d)"]:format(numHidden))

    local showLabel = edit or ns.opt("gossip.label")
    label:SetText(edit and L["Untick quests to hide them. Saved for %s only, at this NPC."]:format(UnitName("player"))
      or L["OPTIONS"])
    label:SetShown(#entries > 0 and showLabel)
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", greeting, "BOTTOMLEFT", 0, -14)
    label:SetPoint("RIGHT", panel, "RIGHT", -10, 0)
    label:SetHeight(showLabel and 0 or 1) -- 0: its own height; hidden, rows move up under the greeting

    local rh, gap = ns.opt("gossip.row"), ns.opt("gossip.gap")
    for i, e in ipairs(entries) do
      local b = row(i)
      b:SetHeight(rh)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", label, "BOTTOMLEFT", -4, -6 - (i - 1) * (rh + gap))
      b:SetPoint("RIGHT", panel, "RIGHT", -6, 0)
      b.check:SetShown(edit)
      b.check.fill:SetColorTexture(ns.color("accent"))
      b.check.fill:SetShown(not e.hidden)
      b.box:ClearAllPoints()
      b.box:SetPoint("LEFT", edit and 22 or 4, 0)
      b.text:SetText(e.text or "")
      b.icon:SetTexture(e.icon)
      b.arrow:SetShown(not edit)
      b:SetAlpha(e.hidden and 0.45 or 1)
      b.run = edit and function()
        hidden[e.quest] = not hidden[e.quest] or nil
        refresh()
      end or e.run
      b:Show()
    end
    for i = #entries + 1, #rows do rows[i]:Hide() end
  end

  local function update() if parent:IsVisible() then refresh() end end
  parent:HookScript("OnShow", refresh)
  frame:HookScript("OnHide", function() edit = false end)
  table.insert(ns.applyFns, update)
  return panel, update
end

-- Hidden quests, out of sight of other addons too ------------------------------------------------------------------
-- Auto-quest addons (Leatrix Plus, Questie, Polestar) pick the first quest the game lists. Refusing a hidden one left
-- them stuck, so while the panel is on these functions list only the quests not hidden, with their indexes renumbered.
-- Our own panel reads the originals (real). ponytail: replacing Blizzard functions taints them; they aren't
-- protected, so nothing is blocked. If TaintWatch ever blames them, hook each auto-quest addon instead.

local function questKey(id, title) return (id and id > 0) and id or title end

local real, realGossip = {}, {}
local INDEXED = {
  { count = "GetNumAvailableQuests", key = function(i)
      local info = { real.GetAvailableQuestInfo and real.GetAvailableQuestInfo(i) } -- 3: repeatable, 5: quest ID
      return questKey(info[5], real.GetAvailableTitle(i))
    end,
    per = { "GetAvailableTitle", "GetAvailableQuestInfo", "GetAvailableLevel", "IsAvailableQuestTrivial",
      "SelectAvailableQuest" } },
  { count = "GetNumActiveQuests", key = function(i)
      return questKey(real.GetActiveQuestID and real.GetActiveQuestID(i), real.GetActiveTitle(i))
    end,
    per = { "GetActiveTitle", "GetActiveQuestID", "GetActiveLevel", "IsActiveQuestTrivial", "SelectActiveQuest" } },
}
for _, api in ipairs(INDEXED) do
  real[api.count] = _G[api.count]
  for _, name in ipairs(api.per) do real[name] = _G[name] end
end

local function hiddenNow() return ns.npcOn("gossip.on") and ns.npcSet("hiddenQuests") end

-- Real indexes of the quests not hidden.
local function shown(api)
  local list, hidden = {}, hiddenNow()
  for i = 1, real[api.count]() do
    if not (hidden and hidden[api.key(i)]) then list[#list + 1] = i end
  end
  return list
end

for _, api in ipairs(INDEXED) do
  if real[api.count] then
    _G[api.count] = function() return #shown(api) end
    for _, name in ipairs(api.per) do
      local f = real[name]
      if f then _G[name] = function(i, ...) return f(shown(api)[i] or 0, ...) end end
    end
  end
end

for _, name in ipairs({ "GetAvailableQuests", "GetActiveQuests" }) do
  local f = C_GossipInfo[name]
  realGossip[name] = f
  C_GossipInfo[name] = function(...)
    local list, hidden = f(...), hiddenNow()
    if not list or not hidden then return list end
    local out = {}
    for _, q in ipairs(list) do
      if not hidden[q.questID or q.title] then out[#out + 1] = q end
    end
    return out
  end
end

-- Gossip window -------------------------------------------------------------------------------------------------

local gossip, gossipUpdate = build(GossipFrame, GossipFrame, function()
  local entries = {}
  for _, q in ipairs(realGossip.GetAvailableQuests() or {}) do
    entries[#entries + 1] = { quest = q.questID or q.title, text = q.title, icon = questIcon(false, false, q.repeatable),
      run = function() C_GossipInfo.SelectAvailableQuest(q.questID) end }
  end
  for _, q in ipairs(realGossip.GetActiveQuests() or {}) do
    entries[#entries + 1] = { quest = q.questID or q.title, text = q.title, icon = questIcon(true, q.isComplete),
      run = function() C_GossipInfo.SelectActiveQuest(q.questID) end }
  end
  for _, o in ipairs(C_GossipInfo.GetOptions() or {}) do
    entries[#entries + 1] = { text = o.name, icon = o.icon, run = function()
      if o.gossipOptionID then C_GossipInfo.SelectOption(o.gossipOptionID)
      else C_GossipInfo.SelectOptionByIndex(o.orderIndex) end
    end }
  end
  return C_GossipInfo.GetText(), entries
end)
gossip:RegisterEvent("GOSSIP_SHOW")
gossip:SetScript("OnEvent", gossipUpdate)

-- Quest greeting (an NPC with only quests: QuestFrame's greeting panel) --------------------------------------------

local greeting, greetingUpdate = build(QuestFrame, QuestFrameGreetingPanel, function()
  local entries = {}
  for i = 1, real.GetNumAvailableQuests() do
    local title = real.GetAvailableTitle(i)
    local info = { real.GetAvailableQuestInfo and real.GetAvailableQuestInfo(i) } -- 3: repeatable, 5: quest ID
    entries[#entries + 1] = { quest = questKey(info[5], title), text = title, icon = questIcon(false, false, info[3]),
      run = function() real.SelectAvailableQuest(i) end }
  end
  for i = 1, real.GetNumActiveQuests() do
    local title, complete = real.GetActiveTitle(i)
    local id = real.GetActiveQuestID and real.GetActiveQuestID(i)
    entries[#entries + 1] = { quest = questKey(id, title), text = title, icon = questIcon(true, complete),
      run = function() real.SelectActiveQuest(i) end }
  end
  return GetGreetingText(), entries
end)
greeting:RegisterEvent("QUEST_GREETING")
greeting:SetScript("OnEvent", greetingUpdate)
