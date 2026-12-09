-- Talents window: the three trees side by side (Forever's talents are one C_Traits tree per class with three
-- spec columns, tier gates of 5 points a row in the column, arrows that need the talent before them maxed).
-- Planning: clicks build a plan (an ordered list of picks, any length up to the max level's points) without
-- touching your talents; Learn spends your free points on the plan's next picks (C_Traits.PurchaseRank, then
-- CommitConfig). The plan is saved per character (ns.db.talentPlan); builds (ns.db.talentBuilds[CLASS]) are saved
-- for every character of the class. Picks are kept as trait definition IDs (stable across tree changes).
-- Import / export: the WowSims positional string ("0500032-05-3", TalentOrder.lua; a link whose last part is such a
-- string works too) and Blizzard's loadout string (read with Blizzard's own import code).
-- Reminder: with a free point, chat names the plan's next pick (login and level-up), and the window rings it.
-- Dual spec: Spec 1 / Spec 2 show each spec group (its own config: GetCombatConfigIDForSpecGroup) with its own plan
-- (ns.db.talentPlan["Name-Realm#group"]); Activate switches (C_SpecializationInfo.SetActiveSpecGroup). Learn: active only.
-- Blizzard's talent window (PlayerSpellsFrame) is not changed: we take over its key and menu button only.

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFTalentsFrame", UIParent, "BackdropTemplate")
f:SetSize(660, 560)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "talents")
ns.movable(f, "talents")
f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
f.title:SetText(TALENTS or "Talents")
ns.closeButton(f)

local COLUMN_W, GAP, TOP = 200, 12, -56
local POINTS_PER_ROW = 5

-- Inspect mode (ns.talentsInspect): { unit, name } of the inspected player; nil: your own talents.
local inspect
local restoreBlizzard -- Inspect section
local INSPECT_CONFIG = Constants and Constants.TraitConsts and Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID or -1

local function classFile() return select(2, UnitClass(inspect and inspect.unit or "player")) end
local function me() return (UnitName("player")) .. "-" .. GetRealmName() end

local function maxPoints()
  local maxLevel = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
  return math.max(0, maxLevel - 9)
end

-- Reading the tree ---------------------------------------------------------------------------------------------------

-- tree = { config, treeID, nodes = { [nodeID] = node }, byDef = { [definitionID] = node }, columns = { {name, nodes} },
--   granted (points the game has given: spent + free), spent }
-- node = { id, def, entry, spell, name, icon, max, rank (learned), col (1-3), row (0-based), x (0-based), edges }
local tree

-- Spec groups (dual spec): each has its own talent config. view: the group the window shows.
local S = C_SpecializationInfo
local function activeGroup() return S and S.GetActiveSpecGroup and S.GetActiveSpecGroup() or 1 end
local function groupConfig(group)
  local c = S and S.GetCombatConfigIDForSpecGroup and S.GetCombatConfigIDForSpecGroup(group)
  if type(c) == "number" then return c end
  if group == activeGroup() and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
    return C_ClassTalents.GetActiveConfigID()
  end
end
local function numGroups() return groupConfig(2) and 2 or 1 end
local view -- nil: the active group

-- Lowest value and grid step of node positions. Values closer than a third of the widest gap are one grid line
-- (another player's tree, read through the inspect config, has nodes a little off the grid: with the smallest
-- gap as the step, rows came out huge and most nodes fell off the window); the step is the median gap between lines.
local function gridStep(values)
  local v = {}
  for i, x in ipairs(values) do v[i] = x end
  table.sort(v)
  local widest = 0
  for i = 2, #v do widest = math.max(widest, v[i] - v[i - 1]) end
  local lines = {}
  for i = 1, #v do
    if i == 1 or v[i] - v[i - 1] > widest / 3 then lines[#lines + 1] = v[i] end
  end
  local gaps = {}
  for i = 2, #lines do gaps[#gaps + 1] = lines[i] - lines[i - 1] end
  table.sort(gaps)
  return v[1] or 0, gaps[math.ceil(#gaps / 2)]
end

local function readTree(group)
  group = group or view or activeGroup()
  local config = inspect and INSPECT_CONFIG or groupConfig(group)
  local info = config and C_Traits.GetConfigInfo(config)
  local treeID = info and info.treeIDs and info.treeIDs[1]
  if not treeID then return nil end
  local t = { config = config, treeID = treeID, nodes = {}, byDef = {}, columns = {}, group = group,
    active = not inspect and group == activeGroup() }
  local list = {}
  for _, id in ipairs(C_Traits.GetTreeNodes(treeID) or {}) do
    local n = C_Traits.GetNodeInfo(config, id)
    -- same nodes Blizzard's window draws: no hidden sub-tree selection nodes
    if n and n.ID and n.ID ~= 0 and n.isVisible ~= false and (n.maxRanks or 0) > 0
      and not (Enum and Enum.TraitNodeType and n.type == Enum.TraitNodeType.SubTreeSelection) then
      local entry = (n.activeEntry and n.activeEntry.entryID) or (n.entryIDs and n.entryIDs[1])
      local e = entry and C_Traits.GetEntryInfo(config, entry)
      local d = e and e.definitionID and C_Traits.GetDefinitionInfo(e.definitionID)
      local spell = d and d.spellID
      local name = d and d.overrideName and d.overrideName ~= "" and d.overrideName or (spell and C_Spell.GetSpellName(spell))
      local node = { id = id, def = e and e.definitionID, entry = entry, spell = spell, name = name or "?",
        icon = d and d.overrideIcon or (spell and C_Spell.GetSpellTexture(spell)), max = n.maxRanks,
        rank = n.activeRank or n.ranksPurchased or 0, posX = n.posX or 0, posY = n.posY or 0, edges = {} }
      for _, edge in ipairs(n.visibleEdges or {}) do node.edges[#node.edges + 1] = edge.targetNode end
      t.nodes[id] = node
      if node.def then t.byDef[node.def] = node end
      list[#list + 1] = node
    end
  end
  if #list == 0 then return nil end

  -- columns: from TalentOrder.lua (the tree each definition is in); a node it doesn't know goes by its x
  local order = ns.TALENT_ORDER and ns.TALENT_ORDER[classFile()]
  local colOf = {}
  for c, defs in ipairs(order or {}) do
    t.columns[c] = { name = defs.name, nodes = {} }
    for _, def in ipairs(defs) do colOf[def] = c end
  end
  local xs = {}
  for _, node in ipairs(list) do xs[#xs + 1] = node.posX end
  table.sort(xs)
  local minX, maxX = xs[1], xs[#xs]
  for _, node in ipairs(list) do
    node.col = colOf[node.def] or math.min(3, math.floor((node.posX - minX) / math.max(1, maxX - minX + 1) * 3) + 1)
    t.columns[node.col] = t.columns[node.col] or { name = L["Tree %d"]:format(node.col), nodes = {} }
    table.insert(t.columns[node.col].nodes, node)
  end

  -- rows and x inside each column: grid steps from the positions
  local ys = {}
  for _, node in ipairs(list) do ys[#ys + 1] = node.posY end
  local y0, stepY = gridStep(ys)
  for _, column in pairs(t.columns) do
    local xs2 = {}
    for _, node in ipairs(column.nodes) do xs2[#xs2 + 1] = node.posX end
    local x0, stepX = gridStep(xs2)
    for _, node in ipairs(column.nodes) do
      node.row = math.floor((node.posY - y0) / (stepY or 1) + 0.5)
      node.x = math.floor((node.posX - x0) / (stepX or stepY or 1) + 0.5)
    end
  end
  -- incoming arrows
  for _, node in ipairs(list) do
    for _, target in ipairs(node.edges) do
      local to = t.nodes[target]
      if to then
        to.from = to.from or {}
        to.from[#to.from + 1] = node
      end
    end
  end

  t.spent = 0
  for _, node in ipairs(list) do t.spent = t.spent + node.rank end
  local granted
  for _, c in ipairs(C_Traits.GetTreeCurrencyInfo(config, treeID, false) or {}) do
    if type(c.quantity) == "number" then granted = (granted or 0) + c.quantity + (c.spent or 0) end
  end
  t.granted = granted or math.max(0, UnitLevel(inspect and inspect.unit or "player") - 9)
  t.free = math.max(0, t.granted - t.spent)
  return t
end

-- The plan --------------------------------------------------------------------------------------------------------

local function planStore()
  ns.db.talentPlan = ns.db.talentPlan or {}
  return ns.db.talentPlan
end

-- Plan: list of definition IDs, one per point, in order.
-- one plan per spec group: "Name-Realm#group" (the first version kept one per character: it becomes group 1's)
local function planKey()
  local store, key = planStore(), me() .. "#" .. (tree and tree.group or 1)
  if store[me()] and not store[me() .. "#1"] then store[me() .. "#1"], store[me()] = store[me()], nil end
  return key
end
local learnedPicks -- below
-- inspecting: the plan is what they learned, and nothing is saved
local function plan() return inspect and learnedPicks() or planStore()[planKey()] end
local function setPlan(picks) if not inspect then planStore()[planKey()] = picks end end

-- Learned ranks as picks, row by row in each column (a valid order).
function learnedPicks()
  local picks = {}
  for c = 1, #tree.columns do
    local nodes = {}
    for _, node in ipairs(tree.columns[c].nodes) do nodes[#nodes + 1] = node end
    table.sort(nodes, function(a, b) return a.row < b.row or (a.row == b.row and a.x < b.x) end)
    for _, node in ipairs(nodes) do
      for _ = 1, node.rank do picks[#picks + 1] = node.def end
    end
  end
  return picks
end

-- Replays picks under the tree's rules: ranks per node, points per column, and bad[i] = reason for a pick that
-- breaks one (unknown talent, over max, tier gate, arrow, over the max points).
local function replay(picks)
  local ranks, colPts, bad = {}, {}, {}
  for i, def in ipairs(picks) do
    local node = tree.byDef[def]
    if not node then
      bad[i] = L["not in the tree"]
    else
      local have = ranks[node.id] or 0
      if have >= node.max then bad[i] = L["already maxed"]
      elseif (colPts[node.col] or 0) < node.row * POINTS_PER_ROW then
        bad[i] = L["needs %d points in %s"]:format(node.row * POINTS_PER_ROW, L[tree.columns[node.col].name])
      elseif i > maxPoints() then bad[i] = L["more points than the max level gives"]
      elseif node.from then
        local open = false
        for _, src in ipairs(node.from) do
          if (ranks[src.id] or 0) >= src.max then open = true end
        end
        if not open then bad[i] = L["needs %s maxed"]:format(node.from[1].name) end
      end
      if not bad[i] then
        ranks[node.id] = have + 1
        colPts[node.col] = (colPts[node.col] or 0) + 1
      end
    end
  end
  return ranks, colPts, bad
end

-- The plan's picks that learned ranks don't cover yet, in order: { {i, node, rank} } (only picks without errors).
local function pending()
  local picks = plan() or {}
  local _, _, bad = replay(picks)
  local used, out = {}, {}
  for i, def in ipairs(picks) do
    local node = tree.byDef[def]
    if node and not bad[i] then
      used[node.id] = (used[node.id] or 0) + 1
      if used[node.id] > node.rank then out[#out + 1] = { i = i, node = node, rank = used[node.id] } end
    end
  end
  return out
end

-- Drawing ------------------------------------------------------------------------------------------------------------

local buttons, lines, headers = {}, {}, {}
local refresh -- set below

local function nodeButton(i)
  local b = buttons[i]
  if b then return b end
  b = CreateFrame("Button", nil, f, "BackdropTemplate")
  ns.flat(b, "bar")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.rank = ns.text(b, "NumberFontNormalSmall")
  b.rank:SetPoint("BOTTOMRIGHT", 4, -4)
  b.rankBg = b:CreateTexture(nil, "OVERLAY", nil, -1)
  b.rankBg:SetColorTexture(0, 0, 0, 0.8)
  b.rankBg:SetPoint("TOPLEFT", b.rank, "TOPLEFT", -2, 1)
  b.rankBg:SetPoint("BOTTOMRIGHT", b.rank, "BOTTOMRIGHT", 2, -1)
  b.ring = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.ring:SetPoint("TOPLEFT", -3, 3)
  b.ring:SetPoint("BOTTOMRIGHT", 3, -3)
  b.ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 2 })
  b:SetScript("OnClick", function(self, button)
    if inspect then return end
    local node = self.node
    local picks = plan() or {}
    if button == "RightButton" then
      for k = #picks, 1, -1 do
        if picks[k] == node.def then table.remove(picks, k); break end
      end
    else
      picks[#picks + 1] = node.def
      local _, _, bad = replay(picks)
      if bad[#picks] then
        table.remove(picks)
        ns.msg(L["talents: %s: %s"]:format(node.name, bad[#picks + 1]))
        UIErrorsFrame:AddMessage(bad[#picks + 1], 1, 0.1, 0.1)
      end
    end
    setPlan(picks)
    refresh()
  end)
  b:SetScript("OnEnter", function(self)
    local node = self.node
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local shownRank = math.max(1, IsShiftKeyDown() and math.min(node.max, node.rank + 1) or node.rank)
    if GameTooltip.SetTraitEntry and node.entry then
      GameTooltip:SetTraitEntry(node.entry, shownRank)
    elseif node.spell then
      GameTooltip:SetSpellByID(node.spell)
    else
      GameTooltip:SetText(node.name, 1, 1, 1)
    end
    GameTooltip:AddLine(L["Learned %d / %d, plan %d"]:format(node.rank, node.max, self.planned or 0), 1, 0.82, 0)
    if node.rank < node.max then GameTooltip:AddLine(L["Shift: next rank"], 0.5, 0.5, 0.5) end
    if self.order then GameTooltip:AddLine(L["Plan picks: "] .. self.order, 0.6, 0.8, 1, true) end
    if not inspect then
      GameTooltip:AddLine(L["Click: add to the plan. Right-click: take the last one off"], 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  buttons[i] = b
  return b
end

local function line(i)
  local l = lines[i]
  if not l then
    l = f:CreateLine(nil, "BACKGROUND")
    l:SetThickness(2)
    lines[i] = l
  end
  return l
end

local function header(c)
  local h = headers[c]
  if not h then
    h = ns.text(f, "GameFontNormal")
    headers[c] = h
  end
  return h
end

local pointsText = ns.text(f, "GameFontHighlight")
pointsText:SetPoint("TOPLEFT", 12, -30)
local nextText = ns.text(f, "GameFontHighlightSmall")
nextText:SetPoint("TOPRIGHT", -12, -32)

local function drawTree()
  local size = ns.opt("talents.icon")
  local cell = size + 12
  local picks = plan() or {}
  local planned, colPts, bad = replay(picks)
  local nextNode = pending()[1]
  local badCount = 0
  for _ in pairs(bad) do badCount = badCount + 1 end
  local orders = {}
  for i, def in ipairs(picks) do
    orders[def] = (orders[def] and (orders[def] .. ", ") or "") .. i
  end

  local colW = math.max(COLUMN_W, 4 * cell)
  local width = 3 * colW + 2 * GAP + 24
  local rows = 0
  local k, li = 0, 0
  for c, column in ipairs(tree.columns) do
    local left = 12 + (c - 1) * (colW + GAP)
    local h = header(c)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", left, TOP)
    local learned = 0
    for _, node in ipairs(column.nodes) do learned = learned + node.rank end
    h:SetText(L["%s  |cffffffff%d|r%s"]:format(L[column.name], learned,
      (colPts[c] or 0) ~= learned and L[" |cff66ff66(plan %d)|r"]:format(colPts[c] or 0) or ""))
    h:Show()
    for _, node in ipairs(column.nodes) do
      k = k + 1
      local b = nodeButton(k)
      b.node = node
      b:SetSize(size, size)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", left + node.x * cell + 6, TOP - 22 - node.row * cell)
      node.button = b
      rows = math.max(rows, node.row + 1)
      b.icon:SetTexture(node.icon)
      local p = planned[node.id] or 0
      b.planned, b.order = p, orders[node.def]
      local gateOk = (colPts[c] or 0) >= node.row * POINTS_PER_ROW
      b.icon:SetDesaturated(node.rank == 0 and p == 0 and not gateOk)
      b.icon:SetVertexColor(1, 1, 1)
      if p > node.rank then
        b.rank:SetText(L["%d|cff66ff66+%d|r/%d"]:format(node.rank, p - node.rank, node.max))
      elseif p < node.rank then
        b.rank:SetText(L["|cffff5555%d|r/%d"]:format(node.rank, node.max)) -- learned beyond the plan
      else
        b.rank:SetText(("%d/%d"):format(node.rank, node.max))
      end
      if node.rank >= node.max then b:SetBackdropBorderColor(1, 0.82, 0, 1)
      elseif node.rank > 0 then b:SetBackdropBorderColor(0.2, 1, 0.2, 1)
      elseif p > 0 then b:SetBackdropBorderColor(0.4, 0.8, 1, 1)
      else ns.border(b, "normal") end
      local isNext = nextNode and nextNode.node == node and tree.free > 0
      b.ring:SetShown(isNext and true or false)
      if isNext then b.ring:SetBackdropBorderColor(ns.color("accent")) end
      b:Show()
    end
  end
  for i = k + 1, #buttons do buttons[i]:Hide() end
  for c = #tree.columns + 1, #headers do headers[c]:Hide() end

  -- arrows: a line from each talent to the one it opens
  if ns.opt("talents.arrows") then
    for _, node in pairs(tree.nodes) do
      for _, target in ipairs(node.edges) do
        local to = tree.nodes[target]
        if to and to.button and node.button then
          li = li + 1
          local l = line(li)
          l:SetStartPoint("BOTTOM", node.button, 0, 0)
          l:SetEndPoint("TOP", to.button, 0, 0)
          local open = (planned[node.id] or 0) >= node.max
          l:SetColorTexture(open and 1 or 0.4, open and 0.82 or 0.4, open and 0 or 0.4, 0.9)
          l:Show()
        end
      end
    end
  end
  for i = li + 1, #lines do lines[i]:Hide() end

  f:SetSize(width, -TOP + 22 + rows * cell + 60)
  if inspect then
    pointsText:SetText(L["Points: %d spent."]:format(tree.spent))
    return
  end
  pointsText:SetText(L["Points: %d free, %d spent of %d.  Plan: %d / %d%s"]:format(tree.free, tree.spent, tree.granted,
    #picks, maxPoints(), badCount > 0 and L["  |cffff5555%d picks break the rules (hover)|r"]:format(badCount) or ""))
  if nextNode then
    nextText:SetText(L["Next: |cffffffff%s|r rank %d"]:format(nextNode.node.name, nextNode.rank))
  else
    nextText:SetText(#picks > 0 and "|cff66ff66" .. L["Plan done"] .. "|r" or L["Click talents to plan"])
  end
end

-- Buttons: learn, plan, builds, import / export ----------------------------------------------------------------------

local function learn()
  if InCombatLockdown() then return ns.msg("talents: not in combat.") end
  if not tree.active then return ns.msg("talents: this spec isn't active. Activate it first.") end
  local todo = pending()
  local n = math.min(#todo, tree.free)
  if n == 0 then return ns.msg("talents: nothing to learn (no free points, or the plan is done).") end
  local names = {}
  for i = 1, n do names[#names + 1] = todo[i].node.name end
  local function go()
    for i = 1, n do
      local ok, res = pcall(C_Traits.PurchaseRank, tree.config, todo[i].node.id)
      if not ok or res == false then
        ns.msg(L["talents: the game refused %s (%s). Stopped."]:format(todo[i].node.name, tostring(ok and res or res)))
        n = i - 1
        break
      end
    end
    if n > 0 then
      local ok, res = pcall(C_Traits.CommitConfig, tree.config)
      if not ok or res == false then ns.msg(L["talents: commit failed: %s"]:format(tostring(res))) end
    end
  end
  if ns.opt("talents.confirm") then
    ns.confirm(L["Learn %d talent point%s?\n%s"]:format(n, n > 1 and "s" or "", table.concat(names, ", ")), go,
      { accept = "Learn" })
  else
    go()
  end
end

local learnBtn = ns.button(f, "Learn", 80, 22, learn)
learnBtn:SetPoint("BOTTOMRIGHT", -12, 12)
ns.select(learnBtn, true)

local blizz = ns.button(f, "Blizzard window", 110, 22, function()
  f:Hide()
  if PlayerSpellsUtil and PlayerSpellsUtil.OpenToClassTalentsTab then PlayerSpellsUtil.OpenToClassTalentsTab()
  elseif ToggleTalentFrame then ToggleTalentFrame() end
end)
blizz:SetPoint("RIGHT", learnBtn, "LEFT", -6, 0)

local function builds()
  ns.db.talentBuilds = ns.db.talentBuilds or {}
  ns.db.talentBuilds[classFile()] = ns.db.talentBuilds[classFile()] or {}
  return ns.db.talentBuilds[classFile()]
end

local function copy(t)
  local c = {}
  for i, v in ipairs(t) do c[i] = v end
  return c
end

-- WowSims positional string <-> picks
local function exportSims(picks)
  local order = ns.TALENT_ORDER and ns.TALENT_ORDER[classFile()]
  if not order then return nil end
  local ranks = {}
  for _, def in ipairs(picks) do ranks[def] = (ranks[def] or 0) + 1 end
  local trees = {}
  for t, defs in ipairs(order) do
    local digits = {}
    for i, def in ipairs(defs) do digits[i] = tostring(math.min(9, ranks[def] or 0)) end
    trees[t] = (table.concat(digits):gsub("0+$", ""))
  end
  return (table.concat(trees, "-"):gsub("%-+$", ""))
end

-- picks from per-definition ranks, in a valid order (column by column, row by row)
local function picksFromRanks(ranks)
  local nodes = {}
  for def, r in pairs(ranks) do
    local node = tree.byDef[def]
    if node and r > 0 then nodes[#nodes + 1] = { node = node, r = math.min(r, node.max) } end
  end
  table.sort(nodes, function(a, b)
    if a.node.col ~= b.node.col then return a.node.col < b.node.col end
    if a.node.row ~= b.node.row then return a.node.row < b.node.row end
    return a.node.x < b.node.x
  end)
  local picks = {}
  for _, n in ipairs(nodes) do
    for _ = 1, n.r do picks[#picks + 1] = n.node.def end
  end
  return picks
end

local function importSims(text)
  local order = ns.TALENT_ORDER and ns.TALENT_ORDER[classFile()]
  local str = text:match("([%d%-]+)%s*$")
  if not order or not str then return nil end
  local ranks, t = {}, 1
  for part in (str .. "-"):gmatch("([^%-]*)%-") do
    local defs = order[t]
    if not defs then break end
    for i = 1, #part do
      local def = defs[i]
      if def then ranks[def] = tonumber(part:sub(i, i)) end
    end
    t = t + 1
  end
  return picksFromRanks(ranks)
end

-- Blizzard's loadout string, read with its own import code (Blizzard_PlayerSpells, loaded on demand).
local function importBlizzard(text)
  if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_PlayerSpells") end
  local tf = PlayerSpellsFrame and PlayerSpellsFrame.TalentsFrame
  if not (tf and tf.ReadLoadoutHeader and ExportUtil) then return nil, L["Blizzard's import code isn't there"] end
  local ok, picks = pcall(function()
    local stream = ExportUtil.MakeImportDataStream(text)
    local fine = tf:ReadLoadoutHeader(stream)
    if not fine then error("not a loadout string") end
    local content = tf:ReadLoadoutContent(stream, tree.treeID)
    local entries = tf:ConvertToImportLoadoutEntryInfo(tree.config, tree.treeID, content)
    local ranks = {}
    for _, e in ipairs(entries or {}) do
      local node = tree.nodes[e.nodeID]
      if node and node.def then ranks[node.def] = e.ranksPurchased or 0 end
    end
    return picksFromRanks(ranks)
  end)
  if not ok then return nil, tostring(picks) end
  return picks
end

local function importText(text)
  text = strtrim(text or "")
  if text == "" then return end
  local picks, err
  if text:match("^[%d%-]+$") or text:find("/") then picks = importSims(text) else picks, err = importBlizzard(text) end
  if not picks then return ns.msg(L["talents: couldn't read that string"] .. (err and (": " .. err) or ".")) end
  setPlan(picks)
  ns.msg(L["talents: imported %d points into the plan."]:format(#picks))
  refresh()
end

local menuBtn
menuBtn = ns.button(f, "Plan / builds", 110, 22, function()
  local items = { { text = "Plan", title = true },
    { text = "Plan = what I learned", func = function() setPlan(learnedPicks()); refresh() end },
    { text = "Clear the plan", func = function() setPlan({}); refresh() end },
    { text = "Remove the picks that break the rules", func = function()
      local picks = plan() or {}
      local _, _, bad = replay(picks)
      local keep = {}
      for i, def in ipairs(picks) do if not bad[i] then keep[#keep + 1] = def end end
      setPlan(keep)
      refresh()
    end },
    { text = L["Builds (%s)"]:format(UnitClass("player")), title = true },
    { text = "Save the plan as a build...", func = function()
      ns.confirm("Build name:", function(name)
        if name == "" then return end
        local list = builds()
        for _, b in ipairs(list) do
          if b.name == name then b.picks = copy(plan() or {}); refresh(); return end
        end
        list[#list + 1] = { name = name, picks = copy(plan() or {}) }
      end, { edit = true, maxLetters = 40, accept = SAVE or "Save" })
    end } }
  for idx, b in ipairs(builds()) do
    items[#items + 1] = { text = L["Load: %s (%d)"]:format(b.name, #b.picks), func = function()
      setPlan(copy(b.picks))
      refresh()
    end }
    items[#items + 1] = { text = L["    delete %s"]:format(b.name), func = function()
      ns.confirm(L["Delete the build %s?"]:format(b.name), function() table.remove(builds(), idx) end,
        { accept = DELETE or "Delete" })
    end }
  end
  items[#items + 1] = { text = "Import / export", title = true }
  items[#items + 1] = { text = "Import a string or link...", func = function()
    ns.confirm("Paste a WowSims talent string (or a link ending in one) or a Blizzard loadout string:", importText,
      { edit = true, accept = "Import" })
  end }
  items[#items + 1] = { text = "Export the plan (WowSims string)", func = function()
    ns.confirm("WowSims string of the plan (Ctrl+C):", nil, { edit = true, text = exportSims(plan() or {}) or "" })
  end }
  items[#items + 1] = { text = "Export what I learned (Blizzard loadout string)", func = function()
    local ok, s = pcall(C_Traits.GenerateImportString, tree.config)
    ns.confirm("Blizzard loadout string (Ctrl+C):", nil, { edit = true, text = ok and s or "" })
  end }
  ns.menu(menuBtn, items)
end)
menuBtn:SetPoint("BOTTOMLEFT", 12, 12)

-- Spec buttons: show a spec (plan it), Activate switches to it (C_SpecializationInfo.SetActiveSpecGroup).
local specButtons = {}
for g = 1, 2 do
  local b = ns.button(f, L["Spec %d"]:format(g), 70, 22, function()
    view = g
    refresh()
  end)
  b:SetPoint("LEFT", g == 1 and menuBtn or specButtons[1], "RIGHT", 6, 0)
  specButtons[g] = b
end
local activate = ns.button(f, "Activate", 80, 22, function()
  if InCombatLockdown() then return ns.msg("talents: not in combat.") end
  local g = view
  ns.confirm(L["Switch to spec %d?"]:format(g), function()
    local ok, err = pcall(S.SetActiveSpecGroup, g)
    if not ok then ns.msg(L["talents: the game refused the switch (%s). Use Blizzard's window."]:format(tostring(err))) end
  end, { accept = "Activate" })
end)
activate:SetPoint("LEFT", specButtons[2], "RIGHT", 6, 0)

local empty = ns.text(f, "GameFontDisable")
empty:SetPoint("CENTER")
empty:SetText(L["Talents aren't available yet."])

refresh = function()
  if not f:IsShown() then return end
  local groups = numGroups()
  if view and (view > groups or view == activeGroup()) then view = nil end
  tree = readTree()
  local shown = view or activeGroup()
  f.title:SetText(inspect and ("%s - %s"):format(TALENTS or "Talents", inspect.name or "?") or TALENTS or "Talents")
  for g, b in ipairs(specButtons) do
    b:SetShown(groups > 1 and not inspect)
    b.text:SetText(L["Spec %d%s"]:format(g, g == activeGroup() and L[" (active)"] or ""))
    b:SetWidth(b.text:GetStringWidth() + 20)
    ns.select(b, g == shown)
  end
  activate:SetShown(groups > 1 and shown ~= activeGroup() and S and S.SetActiveSpecGroup ~= nil and not inspect)
  empty:SetShown(tree == nil)
  pointsText:SetShown(tree ~= nil)
  for _, w in ipairs({ learnBtn, menuBtn, nextText }) do w:SetShown(tree ~= nil and not inspect) end
  blizz:SetShown(not inspect)
  if not tree then
    for _, b in ipairs(buttons) do b:Hide() end
    return
  end
  if not plan() then setPlan(learnedPicks()) end
  drawTree()
end

ns.window("talents", { label = "Talents window", frames = { f }, esc = "TUFTalentsFrame", place = function()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

function ns.talentsToggle()
  if f:IsShown() then
    f:Hide()
    return
  end
  ns.placeSaved(f, "talents")
  f:Show()
  PlaySound(SOUNDKIT.TALENT_SCREEN_OPEN or 840)
  refresh()
end

-- Reminder: the plan's next pick, while a point is free -------------------------------------------------------------

local function remind()
  if not ns.opt("talents.remind") or inspect then return end
  tree = readTree(activeGroup())
  if not tree or tree.free == 0 or not plan() then return end
  local todo = pending()
  if #todo == 0 then return end
  local names = {}
  for i = 1, math.min(tree.free, #todo) do names[#names + 1] = todo[i].node.name end
  ns.msg(L["talents: %d free point%s. Plan: %s. Learn them in the talents window (%s)."]:format(tree.free,
    tree.free > 1 and "s" or "", table.concat(names, ", "), GetBindingKey("TOGGLETALENTS") or "N"))
end

-- Key and menu button ---------------------------------------------------------------------------------------------------

local owner = CreateFrame("Frame")
local toggleButton = CreateFrame("Button", "TUFToggleTalents", UIParent)
toggleButton:SetScript("OnClick", ns.talentsToggle)

local bound
local function bindKeys()
  local on = ns.opt("replaceTalents") and ns.opt("talents.bindKey")
  local keys = on and table.concat({ GetBindingKey("TOGGLETALENTS") }, ",") or "off"
  if keys == bound or InCombatLockdown() then return end -- PLAYER_REGEN_ENABLED tries again
  bound = keys
  ClearOverrideBindings(owner)
  if keys == "off" then return end
  for _, key in ipairs({ GetBindingKey("TOGGLETALENTS") }) do
    SetOverrideBindingClick(owner, false, key, "TUFToggleTalents")
  end
end

local cover
local function coverMenuButton()
  local mb = _G.PlayerSpellsMicroButton or _G.TalentMicroButton
  if not mb or cover then return end
  cover = CreateFrame("Button", "TUFTalentsMenuCover", mb)
  cover:SetAllPoints(mb)
  cover:SetFrameLevel(mb:GetFrameLevel() + 5)
  cover:SetScript("OnClick", ns.talentsToggle)
  cover:SetScript("OnEnter", function(self)
    mb:LockHighlight()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(TALENTS or "Talents", 1, 1, 1)
    GameTooltip:Show()
  end)
  cover:SetScript("OnLeave", function()
    mb:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

local function update()
  bindKeys()
  if cover then cover:SetShown(ns.opt("replaceTalents") and ns.opt("talents.menuCover")) end
  if not ns.opt("replaceTalents") then f:Hide() end
end

table.insert(ns.applyFns, function()
  update()
  refresh()
end)

-- Inspect ----------------------------------------------------------------------------------------------------------
-- Blizzard's "Inspect talents" (unit menu) opens PlayerSpellsFrame on the inspected player
-- (PlayerSpellsUtil.OpenToClassTalentsTab(unit)). We show ours, read-only, on the inspect config, and keep
-- Blizzard's open but invisible (alpha 0, scale 0.01, like the inspect window): closing either closes both.
-- In combat Blizzard's stays as it is (its scale can't change then).

local blizzHidden
local function hideBlizzard(hide)
  if InCombatLockdown() or not PlayerSpellsFrame then return end
  blizzHidden = hide
  PlayerSpellsFrame:SetAlpha(hide and 0 or 1)
  PlayerSpellsFrame:SetScale(hide and 0.01 or 1)
end

-- Blizzard's back to normal unless it is still showing our inspect (run after combat too).
function restoreBlizzard()
  if blizzHidden and not (inspect and PlayerSpellsFrame:IsShown()) then hideBlizzard(false) end
end

function ns.talentsInspect(unit)
  inspect = { unit = unit, name = UnitName(unit) }
  view = nil
  ns.placeSaved(f, "talents")
  f:Show()
  refresh()
end

f:HookScript("OnHide", function()
  if not inspect then return end
  inspect = nil
  if PlayerSpellsFrame and PlayerSpellsFrame:IsShown() and not InCombatLockdown() then HideUIPanel(PlayerSpellsFrame) end
  restoreBlizzard()
end)

if PlayerSpellsUtil and PlayerSpellsUtil.OpenToClassTalentsTab then
  local hooked
  hooksecurefunc(PlayerSpellsUtil, "OpenToClassTalentsTab", function(unit)
    if not PlayerSpellsFrame then return end
    if not hooked then
      hooked = true
      PlayerSpellsFrame:HookScript("OnHide", function()
        if inspect then f:Hide() end
        restoreBlizzard()
      end)
    end
    if unit and ns.opt("replaceTalents") and not InCombatLockdown() then
      hideBlizzard(true)
      ns.talentsInspect(unit)
    else
      restoreBlizzard()
    end
  end)
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_LEVEL_UP",
  "TRAIT_CONFIG_UPDATED", "TRAIT_TREE_CURRENCY_INFO_UPDATED", "TRAIT_NODE_CHANGED", "PLAYER_TALENT_UPDATE",
  "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_SPECIALIZATION_CHANGED", "INSPECT_READY" }) do
  events:RegisterEvent(e)
end
local queued = false
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    coverMenuButton()
    update()
    C_Timer.After(14, remind)
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then restoreBlizzard() end
  if event == "UPDATE_BINDINGS" or event == "PLAYER_REGEN_ENABLED" then update() return end
  if event == "PLAYER_LEVEL_UP" then C_Timer.After(2, remind) end
  if queued or not f:IsShown() then return end
  queued = true -- many events arrive together: one redraw
  C_Timer.After(0.2, function()
    queued = false
    refresh()
  end)
end)

-- for test_talents.lua (project folder)
ns.talentsTest = { readTree = readTree, gridStep = gridStep, replay = replay, exportSims = exportSims, importSims = importSims,
  setTree = function(t) tree = t end }
