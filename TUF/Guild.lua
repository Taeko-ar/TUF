-- Guild window: roster, message of the day and guild info. Blizzard's guild window (CommunitiesFrame) is left
-- untouched: we take over the guild key (J) and cover the Guild button on the menu bar, only while you are in a
-- guild, so the guild finder and communities still open Blizzard's window. Members come from C_Club (the guild
-- is a club); the old GetGuildRosterInfo isn't used anywhere in Forever's own UI.

local _, ns = ...
local L = ns.L

local f = CreateFrame("Frame", "TUFGuildFrame", UIParent, "BackdropTemplate")
f:SetSize(620, 500)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "guild")
ns.movable(f, "guild")

local function place()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end

f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
ns.closeButton(f)

local function db()
  ns.db.guild = ns.db.guild or {}
  return ns.db.guild
end

local function club() return C_Club.GetGuildClubId() end

-- Popups -------------------------------------------------------------------------------------------------------

-- One-line text prompt in our style, over the guild window: prompt(label, text, maxLetters, onAccept).
-- Enter or Accept saves, Esc or Cancel closes.
local pr = CreateFrame("Frame", "TUFGuildPrompt", f, "BackdropTemplate")
pr:SetSize(300, 92)
pr:SetPoint("CENTER")
pr:SetFrameLevel(f:GetFrameLevel() + 50)
pr:EnableMouse(true)
pr:Hide()
ns.flat(pr, "card")
ns.border(pr, "hover")
pr.label = ns.text(pr, "GameFontNormal")
pr.label:SetPoint("TOP", 0, -10)
pr.box = CreateFrame("EditBox", nil, pr, "BackdropTemplate")
ns.flat(pr.box, "button")
pr.box:SetPoint("TOPLEFT", 12, -32)
pr.box:SetPoint("TOPRIGHT", -12, -32)
pr.box:SetHeight(22)
pr.box:SetAutoFocus(false)
pr.box:SetFontObject("ChatFontNormal")
pr.box:SetTextInsets(6, 6, 0, 0)
local function accept()
  local text = strtrim(pr.box:GetText() or "")
  pr:Hide()
  pr.onAccept(text)
end
pr.box:SetScript("OnEnterPressed", accept)
pr.box:SetScript("OnEscapePressed", function() pr:Hide() end)
local ok = ns.button(pr, ACCEPT, 90, 22, accept)
ok:SetPoint("BOTTOMRIGHT", pr, "BOTTOM", -4, 10)
ok.text:SetTextColor(ns.color("accent"))
ns.button(pr, CANCEL, 90, 22, function() pr:Hide() end):SetPoint("BOTTOMLEFT", pr, "BOTTOM", 4, 10)

local function prompt(label, text, maxLetters, onAccept)
  pr.label:SetText(label)
  pr.box:SetMaxLetters(maxLetters)
  pr.box:SetText(text or "")
  pr.onAccept = onAccept
  pr:Show()
  pr.box:SetFocus()
  pr.box:HighlightText()
end

local function editMotd()
  prompt("Guild message of the day:", C_GuildInfo.GetMOTD() or "", 128, function(text) C_GuildInfo.SetMOTD(text) end)
end

-- C_GuildInfo.SetNote is protected on Forever (ADDON_ACTION_FORBIDDEN), like guild invite: only Blizzard's own
-- guild window can change notes, so "Edit note" opens it.
local function editNote()
  ns.msg("the game lets only its own guild window change notes: right-click the member there.")
  f:Hide()
  ToggleGuildFrame()
end
-- Guild invite is forbidden to addon code (Midnight): the Invite button opens Blizzard's own "Add member" popup.

-- Top: rank and online count, message of the day, guild info ---------------------------------------------------

local sub = ns.text(f, "GameFontHighlightSmall")
sub:SetPoint("TOP", 0, -26)

local motdLabel = ns.text(f, "GameFontNormalSmall")
motdLabel:SetPoint("TOPLEFT", 12, -46)
motdLabel:SetText(L["Message of the day"])
local motdEdit = ns.button(f, "Edit", 40, 16, editMotd)
motdEdit:SetPoint("LEFT", motdLabel, "RIGHT", 8, 0)
local motd = ns.text(f, "GameFontHighlightSmall")
motd:SetPoint("TOPLEFT", 12, -62)
motd:SetPoint("RIGHT", f, "RIGHT", -12, 0)
motd:SetJustifyH("LEFT")
motd:SetMaxLines(2)
motd:SetTextColor(0.4, 1, 0.4)

local infoLabel = ns.text(f, "GameFontNormalSmall")
infoLabel:SetPoint("TOPLEFT", 12, -92)
infoLabel:SetText(L["Guild info"])
local info = ns.text(f, "GameFontHighlightSmall")
info:SetPoint("TOPLEFT", 12, -108)
info:SetPoint("RIGHT", f, "RIGHT", -12, 0)
info:SetJustifyH("LEFT")
info:SetJustifyV("TOP")
info:SetMaxLines(3)
-- shortcut: info shows 3 lines, the rest on hover, and is edited in Blizzard's window (it is multi-line and a
-- one-line popup would lose the line breaks); add an in-window editor if that gets annoying
local infoHover = CreateFrame("Frame", nil, f)
infoHover:SetPoint("TOPLEFT", infoLabel, "TOPLEFT")
infoHover:SetPoint("BOTTOMRIGHT", info, "BOTTOMRIGHT")
infoHover:SetScript("OnEnter", function(self)
  if InCombatLockdown() then return end -- protected in combat
  local text = C_GuildInfo.GetInfoText()
  if not text or text == "" then return end
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:SetText(L["Guild info"], 1, 1, 1)
  GameTooltip:AddLine(text, nil, nil, nil, true)
  GameTooltip:Show()
end)
infoHover:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- Roster -------------------------------------------------------------------------------------------------------

-- key, label, width, option (nil: always shown). The note takes the width left; placed by layout().
local COLUMNS = {
  { "name", NAME or "Name", 120 },
  { "level", LEVEL_ABBR or "Lvl", 30, "guild.colLevel" },
  { "zone", ZONE or "Zone", 140, "guild.colZone" },
  { "rank", RANK or "Rank", 100, "guild.colRank" },
  { "note", "Note", 0, "guild.colNote" },
}
local GAP = 6

local list
local headers = {}

local function sortBy(key)
  if db().sort == key then db().desc = not db().desc else db().sort, db().desc = key, nil end
  ns.guildRefresh()
end

for i, c in ipairs(COLUMNS) do
  local b = CreateFrame("Button", nil, f)
  b:SetHeight(16)
  b.text = ns.text(b, "GameFontNormalSmall")
  b.text:SetPoint("LEFT")
  b.text:SetText(L[c[2]])
  b:SetScript("OnClick", function() sortBy(c[1]) end)
  b:SetScript("OnEnter", function(self) self.text:SetTextColor(ns.color("title")) end)
  b:SetScript("OnLeave", function(self) self.text:SetTextColor(ns.color("accent")) end)
  headers[i] = b
end

-- Shown columns and their x and width: { {key, x, width} } (note gets what is left of the row).
local function columns()
  local out, x = {}, 8
  local rowW = ns.opt("guild.width") - 16 - 8 - 8 -- list insets, row inset, a margin
  for i, c in ipairs(COLUMNS) do
    if not c[4] or ns.opt(c[4]) then
      local w = c[3] > 0 and c[3] or math.max(40, rowW - x)
      out[#out + 1] = { key = c[1], x = x, w = w, index = i }
      x = x + w + GAP
    end
  end
  return out
end

local OFFLINE = { [Enum.ClubMemberPresence.Offline] = true, [Enum.ClubMemberPresence.Unknown] = true }

-- "3 d", "5 h", "< 1 h" from the member's lastOnline* fields (time since, not a date)
local function lastOnline(m)
  local days = (m.lastOnlineYear or 0) * 365 + (m.lastOnlineMonth or 0) * 30 + (m.lastOnlineDay or 0)
  if days > 0 then return days .. " d" end
  if (m.lastOnlineHour or 0) > 0 then return m.lastOnlineHour .. " h" end
  return "< 1 h"
end

local function classColor(m)
  local c = m.classID and C_CreatureInfo.GetClassInfo(m.classID)
  return c and RAID_CLASS_COLORS[c.classFile]
end

local function cell(row, key)
  local t = ns.text(row, "GameFontHighlightSmall")
  t:SetJustifyH("LEFT")
  t:SetWordWrap(false)
  row[key] = t
end

local function placeCells(row)
  for _, c in ipairs(COLUMNS) do row[c[1]]:Hide() end
  for _, c in ipairs(columns()) do
    local t = row[c.key]
    t:ClearAllPoints()
    t:SetPoint("LEFT", c.x, 0)
    t:SetWidth(c.w)
    t:Show()
  end
end

-- Right-click menu: only what your rank allows (same checks as Blizzard's GuildRoster.lua).
local function menu(row)
  local m = row.item
  local cid = club()
  local me = cid and C_Club.GetMemberInfoForSelf(cid)
  local myRank = me and me.guildRankOrder or 99
  local rank, lastRank = m.guildRankOrder or 0, GuildControlGetNumRanks() or 0
  ns.contextMenu(row, function(_, root)
    root:CreateTitle(m.name)
    if not m.isSelf then
      root:CreateButton(WHISPER or "Whisper", function() ChatFrameUtil.SendTell(m.name) end)
      root:CreateButton(INVITE or "Invite to group", function() C_PartyInfo.InviteUnit(m.name) end)
    end
    if m.isSelf or CanEditPublicNote() then
      root:CreateButton("Edit note (Blizzard window)", editNote)
    end
    if C_GuildInfo.CanEditOfficerNote() then
      root:CreateButton("Edit officer note (Blizzard window)", editNote)
    end
    if CanGuildPromote() and rank > myRank + 1 then
      root:CreateButton("Promote", function() C_GuildInfo.Promote(m.name) end)
    end
    if CanGuildDemote() and rank < lastRank and rank > myRank then
      root:CreateButton("Demote", function() C_GuildInfo.Demote(m.name) end)
    end
    if CanGuildRemove() and rank > myRank then
      root:CreateButton("Remove from guild", function() ns.confirm(L["Remove %s from the guild?"]:format(m.name),
        function() C_GuildInfo.Uninvite(m.name) end, { accept = REMOVE or "Remove" }) end)
    end
  end, true)
end

local function init(row)
  for _, c in ipairs(COLUMNS) do cell(row, c[1]) end
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button) if button == "RightButton" then menu(self) end end)
  row:SetScript("OnEnter", function(self)
    local m = self.item
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = classColor(m)
    GameTooltip:SetText(m.name, c and c.r or 1, c and c.g or 1, c and c.b or 1)
    local cls = m.classID and C_CreatureInfo.GetClassInfo(m.classID)
    GameTooltip:AddLine(L["Level %d %s"]:format(m.level or 0, cls and cls.className or ""), 1, 1, 1)
    GameTooltip:AddLine(m.guildRank or "", 1, 0.82, 0)
    if m.online then
      GameTooltip:AddLine(m.zone or "", 1, 1, 1)
    else
      GameTooltip:AddLine(L["Last online %s ago"]:format(lastOnline(m)), 0.6, 0.6, 0.6)
    end
    if m.memberNote and m.memberNote ~= "" then GameTooltip:AddLine(L["Note: "] .. m.memberNote, 1, 1, 1, true) end
    if ns.opt("guild.officerNote") and C_GuildInfo.CanViewOfficerNote() and m.officerNote and m.officerNote ~= "" then
      GameTooltip:AddLine(L["Officer note: "] .. m.officerNote, 0.4, 0.8, 1, true)
    end
    GameTooltip:AddLine(L["Right-click for options"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function draw(row, m)
  placeCells(row)
  local c = classColor(m)
  row.name:SetText(m.name)
  if not m.online then
    row.name:SetTextColor(0.5, 0.5, 0.5)
  elseif c then
    row.name:SetTextColor(c.r, c.g, c.b)
  else
    row.name:SetTextColor(1, 1, 1)
  end
  row.level:SetText(m.level or "")
  row.zone:SetText(m.online and (m.zone or "") or lastOnline(m))
  row.rank:SetText(m.guildRank or "")
  row.note:SetText(m.memberNote or "")
  local grey = not m.online
  for _, key in ipairs({ "level", "zone", "rank", "note" }) do
    row[key]:SetTextColor(grey and 0.5 or 1, grey and 0.5 or 1, grey and 0.5 or 1)
  end
end

list = ns.list(f, function() return ns.opt("guild.row") end, init, draw)

-- Message of the day, guild info and the roster from the top down, as far as the options show them.
local function layout()
  f:SetSize(ns.opt("guild.width"), ns.opt("guild.height"))
  local y = -46
  local showMotd, showInfo = ns.opt("guild.motd"), ns.opt("guild.info")
  for _, w in ipairs({ motdLabel, motd }) do w:SetShown(showMotd) end
  if showMotd then
    motdLabel:SetPoint("TOPLEFT", 12, y)
    motd:SetPoint("TOPLEFT", 12, y - 16)
    y = y - 46
  end
  for _, w in ipairs({ infoLabel, info, infoHover }) do w:SetShown(showInfo) end
  if showInfo then
    local lines = ns.opt("guild.infoLines")
    infoLabel:SetPoint("TOPLEFT", 12, y)
    info:SetPoint("TOPLEFT", 12, y - 16)
    info:SetMaxLines(lines)
    y = y - 16 - lines * 13 - 13
  end
  for _, b in ipairs(headers) do b:Hide() end
  for _, c in ipairs(columns()) do
    local b = headers[c.index]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", c.x + 10, y)
    b:SetWidth(c.w)
    b:Show()
  end
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", 10, y - 18)
  list:SetPoint("BOTTOMRIGHT", -6, 42)
end

-- Bottom: show offline, invite, Blizzard's window ----------------------------------------------------------------

local offline = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
offline:SetSize(22, 22)
offline:SetPoint("BOTTOMLEFT", 10, 12)
local offlineText = ns.text(f, "GameFontHighlightSmall")
offlineText:SetPoint("LEFT", offline, "RIGHT", 0, 0)
offlineText:SetText(L["Show offline"])
offline:SetScript("OnClick", function(self)
  db().offline = self:GetChecked() and true or nil
  ns.guildRefresh()
end)

-- Search (name, class, zone, rank, note) and rank filter; both last until /reload.
local search, rankFilter = "", nil
local searchBox = ns.editBox(f, 140, "Search", function(text)
  search = text
  ns.guildRefresh()
end)
searchBox:SetPoint("LEFT", offlineText, "RIGHT", 12, 0)

local ranks = {} -- { {order, name} } seen in the roster, filled by members()
local rankButton
rankButton = ns.button(f, "All ranks", 100, 20, function()
  local items = { { text = "All ranks", checked = function() return not rankFilter end,
    func = function() rankFilter = nil; ns.guildRefresh() end } }
  for _, r in ipairs(ranks) do
    items[#items + 1] = { text = r[2], checked = function() return rankFilter == r[2] end,
      func = function() rankFilter = r[2]; ns.guildRefresh() end }
  end
  ns.menu(rankButton, items)
end)
rankButton:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)

local function matches(m)
  if rankFilter and m.guildRank ~= rankFilter then return false end
  if search == "" then return true end
  local cls = m.classID and C_CreatureInfo.GetClassInfo(m.classID)
  for _, v in ipairs({ m.name, cls and cls.className, m.online and m.zone, m.guildRank, m.memberNote }) do
    if v and v:lower():find(search, 1, true) then return true end
  end
  return false
end

local blizz = ns.button(f, "Blizzard window", 110, 22, function()
  f:Hide()
  ToggleGuildFrame() -- news, perks, guild info editing, ranks
end)
blizz:SetPoint("BOTTOMRIGHT", -12, 12)
local invite = ns.button(f, "Invite", 70, 22, function() StaticPopup_Show("ADD_GUILDMEMBER") end)
invite:SetPoint("RIGHT", blizz, "LEFT", -6, 0)

-- Data ---------------------------------------------------------------------------------------------------------

local SORT = {
  name = function(m) return m.name or "" end,
  level = function(m) return m.level or 0 end,
  zone = function(m) return m.online and (m.zone or "") or "~" end, -- offline last
  rank = function(m) return m.guildRankOrder or 99 end,
  note = function(m) return m.memberNote or "" end,
}

-- returns shown members (sorted), online count, total
local function members()
  local cid = club()
  local all, shown, online = {}, {}, 0
  for _, id in ipairs(cid and C_Club.GetClubMembers(cid) or {}) do
    local m = C_Club.GetMemberInfo(cid, id)
    if m and m.name then
      m.online = not OFFLINE[m.presence or 0]
      if m.online then online = online + 1 end
      all[#all + 1] = m
      if (m.online or db().offline) and matches(m) then shown[#shown + 1] = m end
    end
  end
  local seen = {}
  wipe(ranks)
  for _, m in ipairs(all) do
    if m.guildRank and not seen[m.guildRank] then
      seen[m.guildRank] = true
      ranks[#ranks + 1] = { m.guildRankOrder or 99, m.guildRank }
    end
  end
  table.sort(ranks, function(a, b) return a[1] < b[1] end)
  local key, desc = SORT[db().sort or "rank"] or SORT.rank, db().desc
  table.sort(shown, function(a, b)
    local x, y = key(a), key(b)
    if x == y then return a.name < b.name end
    if desc then return x > y end
    return x < y
  end)
  return shown, online, #all
end

-- In combat the roster comes back as secret values and the guild info text is protected. Out of combat the
-- window is drawn even while closed (roster events, Guild section below), so in combat it shows the last roster;
-- it redraws when combat ends.
local afterCombat = CreateFrame("Frame")
afterCombat:SetScript("OnEvent", function(self)
  self:UnregisterAllEvents()
  ns.guildRefresh()
end)

function ns.guildRefresh()
  if not IsInGuild() then
    f:Hide()
    return
  end
  if InCombatLockdown() then
    afterCombat:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  local guildName, rankName = GetGuildInfo("player")
  f.title:SetText(guildName or GUILD or "Guild")
  local shown, online, total = members()
  sub:SetText(L["%s   %d / %d online"]:format(rankName or "", online, total))
  motd:SetText(C_GuildInfo.GetMOTD() or "")
  layout()
  motdEdit:SetShown(ns.opt("guild.motd") and CanEditMOTD())
  info:SetText(C_GuildInfo.GetInfoText() or "")
  invite:SetShown(CanGuildInvite())
  offline:SetChecked(db().offline)
  rankButton.text:SetText(rankFilter or L["All ranks"])
  list.set(shown)
end

function ns.guildToggle()
  if f:IsShown() then
    f:Hide()
    return
  end
  ns.placeSaved(f, "guild")
  f:Show()
  C_GuildInfo.GuildRoster() -- ask the server for fresh data; GUILD_ROSTER_UPDATE redraws
  ns.guildRefresh()
end


-- Key and menu button ------------------------------------------------------------------------------------------
-- Only while in a guild: otherwise J and the button open Blizzard's guild finder as usual.

local owner = CreateFrame("Frame")
local toggleButton = CreateFrame("Button", "TUFToggleGuild", UIParent)
toggleButton:SetScript("OnClick", ns.guildToggle)

local function active() return ns.opt("replaceGuild") and IsInGuild() end

local bound -- keys we bound last time
local function bindKeys()
  local keys = active() and ns.opt("guild.bindKey") and table.concat({ GetBindingKey("TOGGLEGUILDTAB") }, ",") or "off"
  if keys == bound then return end
  if InCombatLockdown() then
    owner:RegisterEvent("PLAYER_REGEN_ENABLED") -- override bindings can't change in combat
    return
  end
  bound = keys
  ClearOverrideBindings(owner)
  if keys == "off" then return end
  for _, key in ipairs({ GetBindingKey("TOGGLEGUILDTAB") }) do
    SetOverrideBindingClick(owner, false, key, "TUFToggleGuild")
  end
end

local cover
local function coverMenuButton()
  local mb = GuildMicroButton
  if not mb or cover then return end
  cover = CreateFrame("Button", "TUFGuildMenuCover", mb)
  cover:SetAllPoints(mb)
  cover:SetFrameLevel(mb:GetFrameLevel() + 5)
  cover:SetScript("OnClick", ns.guildToggle)
  cover:SetScript("OnEnter", function(self)
    mb:LockHighlight()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(MicroButtonTooltipText and MicroButtonTooltipText(GUILD, "TOGGLEGUILDTAB") or GUILD or "Guild", 1, 1, 1)
    GameTooltip:Show()
  end)
  cover:SetScript("OnLeave", function()
    mb:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

local function update()
  if cover then cover:SetShown(active() and ns.opt("guild.menuCover")) end
  bindKeys()
  if not active() then f:Hide() end
end

ns.window("guild", { label = "Guild window", frames = { f }, place = place, esc = "TUFGuildFrame",
  apply = function()
    update()
    ns.guildRefresh()
  end })

local pending = false
for _, e in ipairs({ "PLAYER_LOGIN", "UPDATE_BINDINGS", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "GUILD_MOTD",
  "GUILD_RANKS_UPDATE", "CLUB_MEMBERS_UPDATED", "CLUB_MEMBER_UPDATED", "CLUB_MEMBER_PRESENCE_UPDATED" }) do
  owner:RegisterEvent(e)
end
owner:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    coverMenuButton()
    if IsInGuild() then C_GuildInfo.GuildRoster() end -- fill the roster before the window is first opened
  end
  if event == "PLAYER_REGEN_ENABLED" then owner:UnregisterEvent("PLAYER_REGEN_ENABLED") end
  if event == "PLAYER_LOGIN" or event == "UPDATE_BINDINGS" or event == "PLAYER_GUILD_UPDATE"
    or event == "PLAYER_REGEN_ENABLED" then
    update()
  end
  if pending or not active() then return end
  pending = true -- many events arrive together: one redraw
  C_Timer.After(0.1, function()
    pending = false
    ns.guildRefresh()
  end)
end)
