-- Friends window: replaces Forever's SocialUIFrame (and the classic FriendsFrame) the way Mail.lua does (O, the
-- Social button and anything else that opens it: Blizzard's opens, is made invisible, and ours shows on top; closing
-- ours closes it). Only its friends list is ours: opened on another page (raid, group...) Blizzard's stays, and
-- "Blizzard window" shows it.
-- Tabs: Friends (character friends and, with the Battle.net icon, Battle.net friends), Who, Ignore.
-- Extras (TUFDB): long notes shared by all your characters (friendNotes), "last seen" from our own sightings
-- (friendSeen), watched friends with login / logout / level / zone alerts (friendWatch), and alt sync: each
-- character's friend and ignore lists are saved (friendLists["Name-Realm"]); at login the ones your other
-- characters on this realm have and this one lacks are offered in one question. friendSkip: names never offered.
-- friendRemoved: friends you removed on one character, offered for removal on the others.

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFFriendsFrame", UIParent, "BackdropTemplate")
f:SetSize(470, 420)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "friends")
ns.movable(f, "friends")
f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
f.title:SetText(FRIENDS or "Friends")
ns.closeButton(f)

local function db(key)
  ns.db[key] = ns.db[key] or {}
  return ns.db[key]
end

local function me() return (UnitName("player")) .. "-" .. GetRealmName() end
local function lower(name) return (name or ""):lower() end

-- Class file ("MAGE") from a localized class name ("Mage"), for class colors.
local classFiles
local function classColor(className)
  if not classFiles then
    classFiles = {}
    for i = 1, GetNumClasses and GetNumClasses() or 0 do
      local name, file = GetClassInfo(i)
      if name and file then classFiles[name] = file end
    end
    for file, name in pairs(LOCALIZED_CLASS_NAMES_MALE or {}) do classFiles[name] = file end
    for file, name in pairs(LOCALIZED_CLASS_NAMES_FEMALE or {}) do classFiles[name] = file end
  end
  local file = className and (classFiles[className] or className:upper())
  return file and RAID_CLASS_COLORS[file]
end

local function paintName(fs, className, online)
  local c = online and classColor(className)
  if not online then fs:SetTextColor(0.5, 0.5, 0.5)
  elseif c then fs:SetTextColor(c.r, c.g, c.b)
  else fs:SetTextColor(1, 1, 1) end
end

local function whisper(name)
  if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(name) else ChatFrame_SendTell(name) end
end
local function bnWhisper(accountName)
  if ChatFrameUtil and ChatFrameUtil.SendBNetTell then ChatFrameUtil.SendBNetTell(accountName)
  elseif ChatFrame_SendBNetTell then ChatFrame_SendBNetTell(accountName) end
end

local function seenText(t)
  if not t then return "" end
  return L["seen %s"]:format(ns.ago(t))
end

-- Layout: tabs, panels, columns ----------------------------------------------------------------------------------

local panels, tabButtons, view = {}, {}, "friends"
local refresh -- set below
local TABS = { { "friends", FRIENDS or "Friends" }, { "who", WHO or "Who", "friends.who" }, { "ignore", IGNORE or "Ignore" } }

for _, def in ipairs(TABS) do
  local b = ns.button(f, def[2], 76, 22, function()
    view = def[1]
    refresh()
  end)
  tabButtons[def[1]] = b
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", 10, -56)
  p:SetPoint("BOTTOMRIGHT", -10, 44)
  p:Hide()
  panels[def[1]] = p
end

local function layoutTabs()
  local x = 10
  for _, def in ipairs(TABS) do
    local on = not def[3] or ns.opt(def[3])
    tabButtons[def[1]]:SetShown(on)
    if on then
      tabButtons[def[1]]:SetPoint("TOPLEFT", x, -28)
      x = x + 80
    elseif view == def[1] then
      view = "friends"
    end
  end
end

local status = ns.text(f, "GameFontHighlightSmall")
local toBlizzard = false
local blizz = ns.button(f, "Blizzard window", 110, 22, function()
  toBlizzard = true
  f:Hide()
end)
blizz:SetPoint("BOTTOMRIGHT", -12, 12)

-- Column headers that sort: columns(panel, defs, sortKey) -> headers; defs = { {key, label, width} } (width 0: the
-- rest). Returns place(list) to put the headers and the list under them, and x / w of each column.
local function columns(panel, defs, store)
  local heads = {}
  for i, c in ipairs(defs) do
    local b = CreateFrame("Button", nil, panel)
    b:SetHeight(16)
    b.text = ns.text(b, "GameFontNormalSmall")
    b.text:SetPoint("LEFT")
    b.text:SetText(L[c[2]])
    b:SetScript("OnClick", function()
      if store.sort == c[1] then store.desc = not store.desc else store.sort, store.desc = c[1], nil end
      refresh()
    end)
    b:SetScript("OnEnter", function(self) self.text:SetTextColor(ns.color("title")) end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(ns.color("accent")) end)
    heads[i] = b
  end
  local function geometry(width)
    local out, x = {}, 8
    for _, c in ipairs(defs) do
      local w = c[3] > 0 and c[3] or math.max(40, width - x - 16)
      out[c[1]] = { x = x, w = w }
      x = x + w + 6
    end
    return out
  end
  local function place(y, width)
    local g = geometry(width)
    for i, c in ipairs(defs) do
      heads[i]:ClearAllPoints()
      heads[i]:SetPoint("TOPLEFT", g[c[1]].x, y)
      heads[i]:SetWidth(g[c[1]].w)
    end
    return g
  end
  return place
end

local function sortList(items, store, keys, default)
  local key = keys[store.sort or default] or keys[default]
  table.sort(items, function(a, b)
    if a.online ~= b.online then return a.online and true or false end -- online first
    local x, y = key(a), key(b)
    if x == y then return lower(a.name) < lower(b.name) end
    if store.desc then return x > y end
    return x < y
  end)
end

local function cells(row, keys)
  for _, k in ipairs(keys) do
    local t = ns.text(row, "GameFontHighlightSmall")
    t:SetJustifyH("LEFT")
    t:SetWordWrap(false)
    row[k] = t
  end
end

local function placeCells(row, g, keys)
  for _, k in ipairs(keys) do
    local t, c = row[k], g[k]
    t:ClearAllPoints()
    t:SetPoint("LEFT", c.x, 0)
    t:SetWidth(c.w)
  end
end

-- Prompt for a name or a note, in our dialog.
local function ask(text, onAccept, maxLetters)
  ns.confirm(text, function(value) if value and value ~= "" then onAccept(value) end end,
    { edit = true, maxLetters = maxLetters or 0 })
end

-- Friends ------------------------------------------------------------------------------------------------------------

local fp = panels.friends
local fSearch = ""
local fSort = {}
local F_COLS = { { "star", "", 12 }, { "name", NAME or "Name", 110 }, { "level", LEVEL_ABBR or "Lvl", 24 },
  { "class", CLASS or "Class", 70 }, { "zone", ZONE or "Zone", 140 }, { "note", "Note", 0 } }
local F_KEYS = { "star", "name", "level", "class", "zone", "note" }
local fPlace = columns(fp, F_COLS, fSort)
local fGeom

-- Battle.net friends join this list (friends.bnet), with the Battle.net icon before the name. Shown name: the
-- character when they play WoW, else the account. A character friend who is also a Battle.net friend playing that
-- character is one row, with the icon. fr.char: a character friend; fr.bn: the Battle.net account.
local BN_ICON = "|TInterface\\FriendsFrame\\Battlenet-Battleneticon:14:14:0:0|t "
local CLIENTS = { WoW = "WoW", BSAp = "App", App = "App" }

local function bnFriends()
  local out = {}
  for i = 1, BNGetNumFriends and BNGetNumFriends() or 0 do
    local a = C_BattleNet.GetFriendAccountInfo(i)
    if a then
      local g = a.gameAccountInfo or {}
      out[#out + 1] = { name = a.accountName or a.battleTag or "?", battleTag = a.battleTag, note = a.note,
        online = g.isOnline and true or false, char = g.characterName, realm = g.realmName, level = g.characterLevel,
        className = g.className, area = g.areaName or g.richPresence, client = g.clientProgram, afk = a.isAFK or g.isGameAFK,
        dnd = a.isDND or g.isGameBusy, lastOnline = a.lastOnlineTime, wowProject = g.wowProjectID }
    end
  end
  return out
end

local function bnMenu(row, a)
  local items = { { text = a.name, title = true } }
  if a.online then
    items[#items + 1] = { text = WHISPER or "Whisper", func = function() bnWhisper(a.name) end }
    if a.client == "WoW" and a.char and a.wowProject == WOW_PROJECT_ID then
      items[#items + 1] = { text = INVITE or "Invite to group", func = function()
        C_PartyInfo.InviteUnit(a.char .. (a.realm and a.realm ~= GetRealmName() and ("-" .. a.realm:gsub("%s", "")) or ""))
      end }
    end
  end
  ns.menu(row, items, true)
end

local function bnTooltip(a)
  GameTooltip:AddLine(a.name .. (a.battleTag and ("  |cffb3b3b3" .. a.battleTag .. "|r") or ""), 0.51, 0.77, 1)
  if a.online and a.char then
    GameTooltip:AddLine(("%s%s %s"):format(a.char, a.level and a.level > 0 and (" - " .. L["level %d"]:format(a.level)) or "",
      a.className or ""), 1, 1, 1)
  end
  if a.area then GameTooltip:AddLine(a.area, 1, 1, 1, true) end
  if not a.online and a.lastOnline and a.lastOnline > 0 then
    GameTooltip:AddLine(L["Last online "] .. ns.ago(a.lastOnline), 0.6, 0.6, 0.6)
  end
  if a.note and a.note ~= "" then GameTooltip:AddLine(L["Note: "] .. a.note, 1, 1, 1, true) end
end

local function friendNote(fr)
  if not fr.char then return fr.notes or "" end
  local tuf = db("friendNotes")[lower(fr.name)]
  local game = fr.notes and fr.notes ~= "" and fr.notes or nil
  if tuf and game then return game .. "  |cff66ccff" .. tuf .. "|r" end
  return game or (tuf and ("|cff66ccff" .. tuf .. "|r")) or ""
end

local function friendMenu(row, fr)
  local watch = db("friendWatch")
  local items = { { text = fr.name, title = true } }
  local function add(text, func, checked) items[#items + 1] = { text = text, func = func, checked = checked } end
  if fr.online then
    add(WHISPER or "Whisper", function() whisper(fr.name) end)
    add(INVITE or "Invite to group", function() C_PartyInfo.InviteUnit(fr.name) end)
  end
  add("Watch (alerts)", function() watch[lower(fr.name)] = not watch[lower(fr.name)] or nil; refresh() end,
    function() return watch[lower(fr.name)] end)
  add("Game note (48 letters)", function()
    ask(L["Game note for %s:"]:format(fr.name), function(v) C_FriendList.SetFriendNotes(fr.name, v) end, 48)
  end)
  add("TUF note (all your characters)", function()
    ask(L["TUF note for %s (empty: none):"]:format(fr.name), function(v) db("friendNotes")[lower(fr.name)] = v; refresh() end)
  end)
  if db("friendNotes")[lower(fr.name)] then
    add("Clear TUF note", function() db("friendNotes")[lower(fr.name)] = nil; refresh() end)
  end
  add(REMOVE_FRIEND or "Remove friend", function()
    ns.confirm(L["Remove %s from your friends?\nYour other characters won't be offered %s again."]:format(fr.name, fr.name),
      function()
        db("friendSkip")[lower(fr.name)] = true
        db("friendRemoved")[lower(fr.name)] = true
        C_FriendList.RemoveFriend(fr.name)
      end, { accept = REMOVE or "Remove" })
  end)
  ns.menu(row, items, true)
end

local fList = ns.list(fp, function() return ns.opt("friends.row") end, function(row)
  cells(row, F_KEYS)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    local fr = self.item
    if button == "RightButton" then
      if fr.char then friendMenu(self, fr) else bnMenu(self, fr.bn) end
    elseif fr.online then
      if fr.char then whisper(fr.name) else bnWhisper(fr.bn.name) end
    end
  end)
  row:SetScript("OnEnter", function(self)
    local fr = self.item
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if not fr.char then
      GameTooltip:SetText(" ")
      GameTooltip:ClearLines()
      bnTooltip(fr.bn)
      GameTooltip:AddLine(L["Click: whisper. Right-click: options"], 0.5, 0.5, 0.5)
      GameTooltip:Show()
      return
    end
    local c = classColor(fr.className)
    GameTooltip:SetText(fr.name, c and c.r or 1, c and c.g or 1, c and c.b or 1)
    if fr.level and fr.level > 0 then
      GameTooltip:AddLine(L["Level %d %s"]:format(fr.level, fr.className or ""), 1, 1, 1)
    end
    if fr.online then
      GameTooltip:AddLine(fr.area or "", 1, 1, 1)
      if fr.afk then GameTooltip:AddLine(CHAT_FLAG_AFK or "AFK", 1, 0.5, 0) end
      if fr.dnd then GameTooltip:AddLine(CHAT_FLAG_DND or "DND", 1, 0.3, 0.3) end
    else
      local seen = db("friendSeen")[lower(fr.name)]
      GameTooltip:AddLine(seen and (seen.area and L["Last seen online %s in %s"]:format(ns.ago(seen.t), seen.area)
        or L["Last seen online %s"]:format(ns.ago(seen.t))) or L["Offline"], 0.6, 0.6, 0.6)
    end
    if fr.notes and fr.notes ~= "" then GameTooltip:AddLine(L["Note: "] .. fr.notes, 1, 1, 1, true) end
    local tuf = db("friendNotes")[lower(fr.name)]
    if tuf then GameTooltip:AddLine(L["TUF note: "] .. tuf, 0.4, 0.8, 1, true) end
    if db("friendWatch")[lower(fr.name)] then GameTooltip:AddLine(L["Watched: alerts on"], 1, 0.82, 0) end
    if fr.bn then bnTooltip(fr.bn) end
    GameTooltip:AddLine(L["Click: whisper. Right-click: options"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end, function(row, fr)
  placeCells(row, fGeom, F_KEYS)
  row.star:SetText(fr.char and db("friendWatch")[lower(fr.name)] and "|cffffd100*|r" or "")
  row.name:SetText((fr.bn and BN_ICON or "") .. fr.name .. (fr.afk and " |cffff8000<AFK>|r" or fr.dnd and " |cffff4444<DND>|r" or ""))
  paintName(row.name, fr.className, fr.online)
  if fr.online and not fr.className then row.name:SetTextColor(0.51, 0.77, 1) end
  row.level:SetText(fr.level and fr.level > 0 and fr.level or "")
  row.class:SetText(fr.className or "")
  local seen = fr.char and db("friendSeen")[lower(fr.name)]
  local t = seen and seen.t or (fr.bn and fr.bn.lastOnline and fr.bn.lastOnline > 0 and fr.bn.lastOnline)
  row.zone:SetText(fr.online and (fr.area or "") or seenText(t))
  row.note:SetText(friendNote(fr))
  local grey = fr.online and 1 or 0.5
  for _, k in ipairs({ "level", "class", "zone", "note" }) do row[k]:SetTextColor(grey, grey, grey) end
end)

local showOffline = CreateFrame("CheckButton", nil, fp, "UICheckButtonTemplate")
showOffline:SetSize(22, 22)
showOffline:SetPoint("TOPLEFT", 0, 2)
local showOfflineText = ns.text(fp, "GameFontHighlightSmall")
showOfflineText:SetPoint("LEFT", showOffline, "RIGHT", 0, 0)
showOfflineText:SetText(L["Show offline"])
showOffline:SetScript("OnClick", function(self)
  db("friendsView").offline = self:GetChecked() and true or nil
  refresh()
end)
local fSearchBox = ns.editBox(fp, 110, "Search", function(text)
  fSearch = text
  refresh()
end)
fSearchBox:SetPoint("LEFT", showOfflineText, "RIGHT", 12, 0)
local addFriend = ns.button(fp, ADD_FRIEND or "Add friend", 90, 20, function()
  ask("Add friend (name):", function(v) C_FriendList.AddFriend(v) end, 48)
end)
addFriend:SetPoint("TOPRIGHT", 0, 0)
local syncBtn
syncBtn = ns.button(fp, "From alts", 80, 20, function() ns.friendSyncMenu(syncBtn) end)
syncBtn:SetPoint("RIGHT", addFriend, "LEFT", -6, 0)

local F_SORT = {
  star = function(fr) return fr.char and db("friendWatch")[lower(fr.name)] and 0 or 1 end,
  name = function(fr) return lower(fr.name) end,
  level = function(fr) return fr.level or 0 end,
  class = function(fr) return fr.className or "" end,
  zone = function(fr) return fr.area or "" end,
  note = function(fr) return friendNote(fr) end,
}

local function friends()
  local out, byName = {}, {}
  for i = 1, C_FriendList.GetNumFriends() or 0 do
    local info = C_FriendList.GetFriendInfoByIndex(i)
    if info and info.name then
      out[#out + 1] = { char = true, name = info.name, level = info.level, className = info.className, area = info.area,
        notes = info.notes, online = info.connected and true or false, afk = info.afk, dnd = info.dnd }
      byName[lower(info.name)] = out[#out]
    end
  end
  if not ns.opt("friends.bnet") then return out end
  for _, a in ipairs(bnFriends()) do
    local inWoW = a.online and a.client == "WoW" and a.char and a.char ~= "" and a.char
    local fr = inWoW and a.wowProject == WOW_PROJECT_ID and byName[lower(inWoW)]
    if fr then
      fr.bn = a
    else
      out[#out + 1] = { bn = a, name = inWoW or a.name, level = inWoW and a.level, className = inWoW and a.className,
        area = a.online and (a.area or CLIENTS[a.client or ""] or a.client) or nil, notes = a.note, online = a.online,
        afk = a.afk, dnd = a.dnd }
    end
  end
  return out
end

local function drawFriends()
  local all = friends()
  local shown, online = {}, 0
  for _, fr in ipairs(all) do
    if fr.online then online = online + 1 end
    local text = lower(fr.name .. " " .. (fr.bn and fr.bn.name or "") .. " " .. (fr.className or "") .. " " .. (fr.area or "") .. " " .. friendNote(fr))
    if (fr.online or db("friendsView").offline) and (fSearch == "" or text:find(fSearch, 1, true)) then
      shown[#shown + 1] = fr
    end
  end
  sortList(shown, fSort, F_SORT, "name")
  showOffline:SetChecked(db("friendsView").offline)
  fGeom = fPlace(-26, fp:GetWidth())
  fList:ClearAllPoints()
  fList:SetPoint("TOPLEFT", 0, -44)
  fList:SetPoint("BOTTOMRIGHT")
  fList.set(shown)
  status:SetText(L["%d / %d online"]:format(online, #all))
end

-- Who ----------------------------------------------------------------------------------------------------------------

local wp = panels.who
local wSort = {}
local whoClass, whoResults, whoPending = nil, {}, false
local W_COLS = { { "name", NAME or "Name", 100 }, { "level", LEVEL_ABBR or "Lvl", 24 }, { "class", CLASS or "Class", 60 },
  { "race", RACE or "Race", 70 }, { "zone", ZONE or "Zone", 120 }, { "guild", GUILD or "Guild", 0 } }
local W_KEYS = { "name", "level", "class", "race", "zone", "guild" }
local wPlace = columns(wp, W_COLS, wSort)
local wGeom

local whoName = ns.editBox(wp, 80, "Name")
whoName:SetPoint("TOPLEFT", 0, 0)
local whoMin = ns.editBox(wp, 34, "1")
whoMin:SetNumeric(true)
whoMin:SetMaxLetters(2)
whoMin:SetPoint("LEFT", whoName, "RIGHT", 6, 0)
local whoMax = ns.editBox(wp, 34, "60")
whoMax:SetNumeric(true)
whoMax:SetMaxLetters(2)
whoMax:SetPoint("LEFT", whoMin, "RIGHT", 4, 0)
local whoClassBtn
whoClassBtn = ns.button(wp, "Any class", 76, 20, function()
  local items = { { text = "Any class", checked = function() return not whoClass end,
    func = function() whoClass = nil; whoClassBtn.text:SetText(L["Any class"]) end } }
  for i = 1, GetNumClasses and GetNumClasses() or 0 do
    local name = GetClassInfo(i)
    if name then
      items[#items + 1] = { text = name, checked = function() return whoClass == name end,
        func = function() whoClass = name; whoClassBtn.text:SetText(name) end }
    end
  end
  ns.menu(whoClassBtn, items)
end)
whoClassBtn:SetPoint("LEFT", whoMax, "RIGHT", 6, 0)
local whoZone = ns.editBox(wp, 80, "Zone")
whoZone:SetPoint("LEFT", whoClassBtn, "RIGHT", 6, 0)
local hereBtn = ns.button(wp, "Here", 40, 20, function() whoZone:SetText(GetRealZoneText() or "") end)
hereBtn:SetPoint("LEFT", whoZone, "RIGHT", 4, 0)

local function whoSend()
  local parts = {}
  local name = strtrim(whoName:GetText() or "")
  if name ~= "" then parts[#parts + 1] = ('n-"%s"'):format(name) end
  local lo, hi = tonumber(whoMin:GetText()), tonumber(whoMax:GetText())
  if lo or hi then parts[#parts + 1] = ("%d-%d"):format(lo or 1, hi or (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60)) end
  if whoClass then parts[#parts + 1] = ('c-"%s"'):format(whoClass) end
  local zone = strtrim(whoZone:GetText() or "")
  if zone ~= "" then parts[#parts + 1] = ('z-"%s"'):format(zone) end
  if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
  C_FriendList.SendWho(table.concat(parts, " "), Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social)
  whoPending = true
  status:SetText(L["Searching..."])
end
local whoGo = ns.button(wp, SEARCH or "Search", 56, 20, whoSend)
whoGo:SetPoint("LEFT", hereBtn, "RIGHT", 6, 0)
ns.select(whoGo, true)
for _, e in ipairs({ whoName, whoMin, whoMax, whoZone }) do
  e:SetScript("OnEnterPressed", function(self) self:ClearFocus(); whoSend() end)
  e:SetScript("OnTextChanged", function(self) if self.hint then self.hint:SetShown(self:GetText() == "") end end)
end

local wList = ns.list(wp, function() return ns.opt("friends.row") end, function(row)
  cells(row, W_KEYS)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    local w = self.item
    if button ~= "RightButton" then return whisper(w.name) end
    ns.menu(self, {
      { text = w.name, title = true },
      { text = WHISPER or "Whisper", func = function() whisper(w.name) end },
      { text = INVITE or "Invite to group", func = function() C_PartyInfo.InviteUnit(w.name) end },
      { text = ADD_FRIEND or "Add friend", func = function() C_FriendList.AddFriend(w.name) end },
      { text = IGNORE or "Ignore", func = function() C_FriendList.AddIgnore(w.name) end },
    }, true)
  end)
end, function(row, w)
  placeCells(row, wGeom, W_KEYS)
  row.name:SetText(w.name)
  paintName(row.name, w.className, true)
  row.level:SetText(w.level or "")
  row.class:SetText(w.className or "")
  row.race:SetText(w.race or "")
  row.zone:SetText(w.area or "")
  row.guild:SetText(w.guild or "")
end)

local W_SORT = {
  name = function(w) return lower(w.name) end, level = function(w) return w.level or 0 end,
  class = function(w) return w.className or "" end, race = function(w) return w.race or "" end,
  zone = function(w) return w.area or "" end, guild = function(w) return w.guild or "" end,
}

local function readWho()
  wipe(whoResults)
  for i = 1, C_FriendList.GetNumWhoResults() or 0 do
    local w = C_FriendList.GetWhoInfo(i)
    if w and w.fullName then
      whoResults[#whoResults + 1] = { name = w.fullName, level = w.level, className = w.classStr, race = w.raceStr,
        area = w.area, guild = w.fullGuildName, online = true }
    end
  end
end

local function drawWho()
  sortList(whoResults, wSort, W_SORT, "name")
  wGeom = wPlace(-26, wp:GetWidth())
  wList:ClearAllPoints()
  wList:SetPoint("TOPLEFT", 0, -44)
  wList:SetPoint("BOTTOMRIGHT")
  wList.set(whoResults)
  status:SetText(whoPending and L["Searching..."] or L["%d results"]:format(#whoResults))
end

-- Ignore -------------------------------------------------------------------------------------------------------------

local gp = panels.ignore
local addIgnore = ns.button(gp, "Ignore a player", 120, 20, function()
  ask("Ignore (name):", function(v) C_FriendList.AddIgnore(v) end, 48)
end)
addIgnore:SetPoint("TOPLEFT", 0, 0)
local gList = ns.list(gp, function() return ns.opt("friends.row") end, function(row)
  cells(row, { "name" })
  row.name:SetPoint("LEFT", 8, 0)
  row.name:SetPoint("RIGHT", -8, 0)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self)
    local name = self.item.name
    ns.menu(self, { { text = name, title = true }, { text = UNIGNORE_QUICK or "Remove from ignore", func = function()
      db("friendSkip")["ignore:" .. lower(name)] = true
      C_FriendList.DelIgnore(name)
    end } }, true)
  end)
end, function(row, it) row.name:SetText(it.name) end)
gList:SetPoint("TOPLEFT", 0, -26)
gList:SetPoint("BOTTOMRIGHT")

local function ignores()
  local out = {}
  for i = 1, C_FriendList.GetNumIgnores() or 0 do
    local name = C_FriendList.GetIgnoreName(i)
    if name then out[#out + 1] = { name = name } end
  end
  table.sort(out, function(a, b) return lower(a.name) < lower(b.name) end)
  return out
end

local function drawIgnore()
  local list = ignores()
  gList.set(list)
  status:SetText(L["%d ignored (right-click to remove)"]:format(#list))
end

-- Drawing ------------------------------------------------------------------------------------------------------------

refresh = function()
  if not f:IsShown() then return end
  f:SetSize(ns.opt("friends.width"), ns.opt("friends.height"))
  layoutTabs()
  for k, p in pairs(panels) do p:SetShown(k == view) end
  for k, b in pairs(tabButtons) do ns.select(b, k == view) end
  if view == "friends" then drawFriends()
  elseif view == "who" then drawWho()
  else drawIgnore() end
end

status:SetPoint("BOTTOMLEFT", 12, 18)
status:SetPoint("RIGHT", blizz, "LEFT", -12, 0)
status:SetJustifyH("LEFT")

-- Blizzard's window --------------------------------------------------------------------------------------------------

-- The Blizzard frame we cover: Forever's SocialUIFrame (O, the Social button) or the classic FriendsFrame.
-- host: the one open under ours now.
local host

local function hideBlizzard(frame, hide)
  if not frame then return end
  frame:SetAlpha(hide and 0 or 1)
  frame:SetScale(hide and 0.01 or 1)
end

-- Ours takes the friends list only: another page of the frame (raid, group finder...) stays Blizzard's.
local function friendsPage(frame)
  if frame == _G.SocialUIFrame then return frame.FriendsList and frame.FriendsList:IsVisible() end
  return not ((RaidFrame and RaidFrame:IsVisible()) or (RaidParentFrame and RaidParentFrame:IsVisible()))
end

local function cover(frame)
  toBlizzard = false
  if not ns.opt("replaceFriends") then
    hideBlizzard(frame, false)
    return
  end
  hideBlizzard(frame, true)
  -- next frame: Blizzard picks its page after showing
  C_Timer.After(0, function()
    if not frame:IsShown() then return end
    if not friendsPage(frame) then
      hideBlizzard(frame, false)
      return
    end
    host = frame
    if WhoFrame and WhoFrame:IsVisible() and ns.opt("friends.who") then view = "who" end
    ns.placeSaved(f, "friends")
    f:Show()
    C_FriendList.ShowFriends()
    refresh()
  end)
end

f:SetScript("OnHide", function()
  local frame = host
  host = nil
  if toBlizzard then
    hideBlizzard(frame, false)
  elseif frame and frame:IsShown() then
    HideUIPanel(frame)
  end
end)

local hooked = {}
local function hook()
  for _, name in ipairs({ "SocialUIFrame", "FriendsFrame" }) do
    local frame = _G[name]
    if frame and not hooked[name] then
      hooked[name] = true
      frame:HookScript("OnShow", function() cover(frame) end)
      frame:HookScript("OnHide", function()
        hideBlizzard(frame, false)
        if host == frame then
          toBlizzard = false
          f:Hide()
        end
      end)
    end
  end
end

ns.window("friends", { label = "Friends window", frames = { f }, place = function()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

-- Saved lists, last seen, alerts ------------------------------------------------------------------------------------

local last -- [lower name] = {online, level, area}, from the previous FRIENDLIST_UPDATE (nil: not read yet)

local function alert(text, screen)
  ns.msg(text)
  if screen and ns.opt("friends.alertScreen") then ns.notice(text, 1, 0.82, 0, 6) end
  if screen and ns.opt("friends.alertSound") then PlaySound(SOUNDKIT.TELL_MESSAGE or 3081) end
end

local function onFriendList()
  local list = friends()
  local saved = { friends = {}, ignores = {}, v = 2 } -- v 2: character friends only (v 1 also saved Battle.net ones)
  local seen, watch, now = db("friendSeen"), db("friendWatch"), {}
  for _, fr in ipairs(list) do
    local key = lower(fr.name)
    if fr.char then saved.friends[fr.name] = fr.notes or "" end
    if fr.online then seen[key] = { t = time(), area = fr.area } end
    now[key] = { online = fr.online, level = fr.level, area = fr.area }
    local was = last and last[key]
    if was and watch[key] then
      if fr.online and not was.online then
        alert(L["|cffffffff%s|r is online%s."]:format(fr.name, fr.area and (" (" .. fr.area .. ")") or ""), true)
      elseif not fr.online and was.online and ns.opt("friends.alertLogout") then
        alert(L["|cffffffff%s|r went offline."]:format(fr.name), true)
      elseif fr.online and was.online then
        if ns.opt("friends.alertLevel") and fr.level and was.level and fr.level > was.level then
          alert(L["|cffffffff%s|r reached level %d."]:format(fr.name, fr.level))
        end
        if ns.opt("friends.alertZone") and fr.area and was.area and fr.area ~= was.area then
          alert(L["|cffffffff%s|r is now in %s."]:format(fr.name, fr.area))
        end
      end
    end
  end
  last = now
  for _, it in ipairs(ignores()) do saved.ignores[it.name] = true end
  db("friendLists")[me()] = saved
end

-- Zone and level only change for us when we ask: poll while anyone is watched.
C_Timer.NewTicker(60, function()
  if next(db("friendWatch")) then C_FriendList.ShowFriends() end
end)

-- Alt sync: friends and ignored players of your other characters on this realm that this one lacks.
local function missing()
  local realm, mine = GetRealmName(), db("friendLists")[me()]
  if not mine then return {}, {} end
  local have, haveIg, skip = {}, {}, db("friendSkip")
  for name in pairs(mine.friends or {}) do have[lower(name)] = true end
  for name in pairs(mine.ignores or {}) do haveIg[lower(name)] = true end
  local addF, addI, seenF, seenI = {}, {}, {}, {}
  local self = lower(UnitName("player"))
  for key, list in pairs(db("friendLists")) do
    if key ~= me() and key:sub(-#realm - 1) == "-" .. realm and list.v == 2 then
      for name in pairs(list.friends or {}) do
        local k = lower(name)
        if not have[k] and not skip[k] and not seenF[k] and k ~= self and not ns.isAlt(name) then
          seenF[k] = true
          addF[#addF + 1] = name
        end
      end
      if ns.opt("friends.syncIgnore") then
        for name in pairs(list.ignores or {}) do
          local k = lower(name)
          if not haveIg[k] and not skip["ignore:" .. k] and not seenI[k] and not k:find(" ") then -- space: not a character
            seenI[k] = true
            addI[#addI + 1] = name
          end
        end
      end
    end
  end
  table.sort(addF)
  table.sort(addI)
  return addF, addI
end

-- Friends here that you removed on another character: offered for removal too. Not friendSkip: "never offer" only
-- means not adding them here, and the character that has them keeps them.
local function removed()
  local out, gone = {}, db("friendRemoved")
  for name in pairs((db("friendLists")[me()] or {}).friends or {}) do
    if gone[lower(name)] then out[#out + 1] = name end
  end
  return out
end

local function addAll(list, fn)
  for i, name in ipairs(list) do
    C_Timer.After(i * 0.3, function() fn(name) end) -- one a moment: the server drops quick bursts
  end
end

function ns.friendSyncAsk(manual)
  local addF, addI = missing()
  local rem = removed()
  if #addF == 0 and #addI == 0 and #rem == 0 then
    if manual then ns.msg("friends: nothing missing from your other characters on this realm.") end
    return
  end
  local lines = {}
  if #addF > 0 then lines[#lines + 1] = L["Add %d friends: %s"]:format(#addF, table.concat(addF, ", ")) end
  if #addI > 0 then lines[#lines + 1] = L["Ignore %d players: %s"]:format(#addI, table.concat(addI, ", ")) end
  if #rem > 0 then lines[#lines + 1] = L["Remove %d friends removed on another character: %s"]:format(#rem,
    table.concat(rem, ", ")) end
  ns.confirm(L["From your other characters:"] .. "\n\n" .. table.concat(lines, "\n\n") .. "\n\n" ..
    L["Cancel: ask again next login. On the Friends tab, From alts: never offer a name."], function()
    addAll(addF, function(n) C_FriendList.AddFriend(n) end)
    addAll(addI, function(n) C_FriendList.AddIgnore(n) end)
    addAll(rem, function(n) C_FriendList.RemoveFriend(n) end)
  end, { accept = "Apply" })
end

-- "From alts" button: apply all (the login question), or never offer one name again.
function ns.friendSyncMenu(owner)
  local addF, addI = missing()
  local rem = removed()
  local skip = db("friendSkip")
  local items = { { text = "Apply all...", func = function() ns.friendSyncAsk(true) end,
    disabled = #addF + #addI + #rem == 0 } }
  if #addF + #addI > 0 then items[#items + 1] = { text = "Never offer (click a name)", title = true } end
  for _, n in ipairs(addF) do
    items[#items + 1] = { text = n, func = function() skip[lower(n)] = true end }
  end
  for _, n in ipairs(addI) do
    items[#items + 1] = { text = L["%s (ignore)"]:format(n), func = function() skip["ignore:" .. lower(n)] = true end }
  end
  ns.menu(owner, items)
end

-- Adding someone again (any way: ours, Blizzard's, /friend) takes them off the never-offer list.
hooksecurefunc(C_FriendList, "AddFriend", function(name)
  if not name then return end
  db("friendSkip")[lower(name)] = nil
  db("friendRemoved")[lower(name)] = nil
end)
hooksecurefunc(C_FriendList, "AddIgnore", function(name)
  if name then db("friendSkip")["ignore:" .. lower(name)] = nil end
end)

-- Events -------------------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "FRIENDLIST_UPDATE", "IGNORELIST_UPDATE", "WHO_LIST_UPDATE",
  "BN_FRIEND_INFO_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE", "BN_FRIEND_ACCOUNT_OFFLINE", "BN_FRIEND_LIST_SIZE_CHANGED" }) do
  events:RegisterEvent(e)
end
local queued, loginDone = false, false
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
    hook()
    if event == "PLAYER_LOGIN" then
      C_FriendList.ShowFriends()
      C_Timer.After(15, function()
        loginDone = true
        onFriendList()
        if ns.opt("friends.sync") then ns.friendSyncAsk(false) end
      end)
    end
    return
  end
  if event == "FRIENDLIST_UPDATE" or event == "IGNORELIST_UPDATE" then
    if loginDone or last == nil then onFriendList() end
  elseif event == "WHO_LIST_UPDATE" then
    whoPending = false
    readWho()
    if f:IsShown() and ns.opt("friends.who") then view = "who" end
  end
  if queued or not f:IsShown() then return end
  queued = true -- many events arrive together: one redraw
  C_Timer.After(0.1, function()
    queued = false
    refresh()
  end)
end)

table.insert(ns.applyFns, function()
  if not ns.opt("replaceFriends") and f:IsShown() then
    toBlizzard = true
    f:Hide()
    return
  end
  if ns.opt("replaceFriends") and not f:IsShown() then
    for _, name in ipairs({ "SocialUIFrame", "FriendsFrame" }) do
      if _G[name] and _G[name]:IsShown() then return cover(_G[name]) end
    end
  end
  refresh()
end)

hook()
