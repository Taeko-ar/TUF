-- Mail window: replaces Blizzard's MailFrame the way Professions.lua does (Blizzard's still opens at the mailbox and
-- stays open, made invisible: hiding it for real ends the mailbox). Three tabs:
--   Inbox: the mail list (auction mail grouped, AH value, days left), the open mail on the right, "Open all".
--   Send:  recipient menu (alts, recent, friends), money / COD, 12 attachment slots (right-clicking a bag item
--          attaches it: Blizzard's send tab is kept selected underneath), "Send all of this item" (bulk send).
--   Alts:  every character's mailbox as saved at its last visit, with days left.
-- Storage mail: mail kept in the mailbox on purpose. It is hidden from the Inbox view, skipped by "Open all", does
-- not light the new-mail icon (when the game says who sent the new mail) and can be re-sent to reset its 30 days.
-- Rules (ns.db.mailStorage): one mail (sender + subject + first item + money: mail has no ID, so a returned or
-- re-sent mail loses the mark), every mail from a sender, every mail with an item, and (option) all your alts.
-- Expiry reminder: at login, chat lines and a line on screen for mail on any character that expires in fewer than
-- "mail.remindDays" days (from each character's last mailbox visit).

local _, ns = ...
local L = ns.L

local MAX_IN = tonumber(ATTACHMENTS_MAX_RECEIVE) or 16
local MAX_OUT = tonumber(ATTACHMENTS_MAX_SEND) or 12
local LIST_W = 300

local f = CreateFrame("Frame", "TUFMailFrame", UIParent, "BackdropTemplate")
f:SetSize(620, 480)
f:SetPoint("TOPLEFT", 40, -110)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
ns.windowBg(f, "mail")
ns.movable(f, "mail")
f.title = ns.title(ns.text(f, "GameFontNormal"))
f.title:SetPoint("TOP", 0, -8)
f.title:SetText(MAIL_LABEL or "Mail")
ns.closeButton(f)

local function me() return (UnitName("player")) .. "-" .. GetRealmName() end

local function store()
  ns.db.mailStorage = ns.db.mailStorage or {}
  local s = ns.db.mailStorage
  s.mails, s.senders, s.items = s.mails or {}, s.senders or {}, s.items or {}
  return s
end

-- Reading the inbox ------------------------------------------------------------------------------------------------

-- Auction house mail: the invoice type (sold / won) or the subject ("Auction expired: %s", ...).
local AH = {}
for _, d in ipairs({ { "AUCTION_SOLD_MAIL_SUBJECT", "Sold" }, { "AUCTION_WON_MAIL_SUBJECT", "Won" },
  { "AUCTION_EXPIRED_MAIL_SUBJECT", "Expired" }, { "AUCTION_REMOVED_MAIL_SUBJECT", "Cancelled" },
  { "AUCTION_OUTBID_MAIL_SUBJECT", "Outbid" } }) do
  local g = _G[d[1]]
  if type(g) == "string" then
    local p = g:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%s", ".+")
    AH[#AH + 1] = { "^" .. p, d[2] }
  end
end
local INVOICE = { seller = "Sold", buyer = "Won", seller_temp_invoice = "Sold" }

local function ahKind(i, subject)
  local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
  if invoice and INVOICE[invoice] then return INVOICE[invoice] end
  for _, a in ipairs(AH) do
    if subject:find(a[1]) then return a[2] end
  end
end

local function isStorage(m)
  local s = store()
  if s.mails[m.key] or s.senders[m.sender:lower()] then return true end
  if ns.opt("mail.altStorage") and ns.isAlt(m.sender) then return true end
  for _, it in ipairs(m.items) do
    if it.id and s.items[it.id] then return true end
  end
  return false
end

-- Is new mail from this sender storage? (Only the sender rules: the game names senders of unread mail, not items.)
local function storageSender(sender)
  return store().senders[sender:lower()] or (ns.opt("mail.altStorage") and ns.isAlt(sender))
end

-- Mail i: { i, sender, subject, money, cod, daysLeft, wasRead, items = { {a, id, name, tex, count, link} }, value,
-- kind (auction mail: "Sold", "Won", ...), key, storage }
local function read(i)
  local _, _, sender, subject, money, cod, daysLeft, numItems, wasRead, wasReturned, _, canReply = GetInboxHeaderInfo(i)
  if not daysLeft then return end
  local m = { i = i, sender = sender or UNKNOWN or "?", subject = subject or "", money = money or 0, cod = cod or 0,
    daysLeft = daysLeft, wasRead = wasRead, wasReturned = wasReturned, canReply = canReply, items = {}, value = 0 }
  if numItems and numItems > 0 then
    for a = 1, MAX_IN do
      local name, id, tex, count = GetInboxItem(i, a)
      if name or id then
        m.items[#m.items + 1] = { a = a, id = id, name = name, tex = tex, count = count or 1, link = GetInboxItemLink(i, a) }
        local p = id and ns.price(id)
        if p then m.value = m.value + p * (count or 1) end
      end
    end
  end
  m.kind = ahKind(i, m.subject)
  m.key = table.concat({ m.sender, m.subject, m.items[1] and m.items[1].id or 0, m.money }, "|")
  m.storage = isStorage(m)
  return m
end

local function inbox()
  local out = {}
  local n, total = GetInboxNumItems()
  n = n or 0
  for i = 1, n do
    local m = read(i)
    if m then out[#out + 1] = m end
  end
  return out, n, total or n
end

-- This character's mailbox for the Alts tab and the expiry reminder: ns.db.mail["Name-Realm"].
local function saveInbox(mails, total)
  ns.db.mail = ns.db.mail or {}
  local now, saved = time(), {}
  for _, m in ipairs(mails) do
    local items = {}
    for _, it in ipairs(m.items) do items[#items + 1] = { id = it.id, name = it.name, count = it.count } end
    saved[#saved + 1] = { sender = m.sender, subject = m.subject, money = m.money, items = items,
      expires = now + m.daysLeft * 86400, storage = m.storage or nil, kind = m.kind }
  end
  ns.db.mail[me()] = { scanned = now, total = total, mails = saved }
end

local function daysText(days)
  if days >= 1 then return math.floor(days) .. " d" end
  return math.max(0, math.floor(days * 24)) .. " h"
end

local function daysColor(fs, days)
  if days < ns.opt("mail.remindDays") then fs:SetTextColor(ns.color("bad"))
  elseif days < 7 then fs:SetTextColor(1, 0.82, 0)
  else fs:SetTextColor(0.6, 0.6, 0.6) end
end

local function itemsText(items)
  if #items == 0 then return "" end
  local first = items[1]
  local name = first.name or (first.id and C_Item.GetItemNameByID(first.id)) or "?"
  local s = name .. (first.count > 1 and (" x" .. first.count) or "")
  if #items > 1 then s = s .. (" +%d"):format(#items - 1) end
  return s
end

-- Bags -------------------------------------------------------------------------------------------------------------

local function freeSlots()
  local n = 0
  for bag = 0, NUM_BAG_SLOTS or 4 do
    local free, family = C_Container.GetContainerNumFreeSlots(bag)
    if family == 0 then n = n + (free or 0) end
  end
  return n
end

-- Unlocked stacks of an item in the bags: { {bag, slot, count} }, biggest first.
local function stacks(id)
  local out = {}
  for bag = 0, NUM_BAG_SLOTS or 4 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == id and not info.isLocked then out[#out + 1] = { bag, slot, info.stackCount or 1 } end
    end
  end
  table.sort(out, function(a, b) return a[3] > b[3] end)
  return out
end

-- Put stacks of item id into the empty send slots. limit (optional): only stacks that fit in what is left of it.
-- Returns the count attached.
-- ponytail: a limit is met with whole stacks only; stacks that merged in the bags may leave a few items behind.
local function attach(id, limit)
  local n, used = 0, {}
  local list = stacks(id)
  for s = 1, MAX_OUT do
    if not GetSendMailItem(s) then
      local pick
      for k, st in ipairs(list) do
        if not used[k] and (not limit or st[3] <= limit - n) then pick = k; break end
      end
      if not pick then break end
      used[pick] = true
      C_Container.PickupContainerItem(list[pick][1], list[pick][2])
      ClickSendMailItemButton(s)
      n = n + list[pick][3]
    end
  end
  ClearCursor()
  return n
end

-- Blizzard's mail tab underneath (1 inbox, 2 send): with send selected, right-clicking a bag item attaches it.
local blizzShown -- the tab we last selected there; clicking it again would replay its sound
local function blizzTab(n)
  if n == blizzShown then return end
  if MailFrame and MailFrame:IsShown() and MailFrameTab_OnClick then
    blizzShown = n
    pcall(MailFrameTab_OnClick, nil, n)
  end
end

local function pending() return C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() end

-- Layout: tabs, panels -------------------------------------------------------------------------------------------

local panels, tabButtons, view = {}, {}, "inbox"
local refresh -- set below

for i, def in ipairs({ { "inbox", INBOX or "Inbox" }, { "send", SENDMAIL or "Send" }, { "alts", "Alts" } }) do
  local b = ns.button(f, def[2], 70, 22, function()
    view = def[1]
    refresh()
  end)
  b:SetPoint("TOPLEFT", 10 + (i - 1) * 74, -28)
  tabButtons[def[1]] = b
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", 10, -56)
  p:SetPoint("BOTTOMRIGHT", -10, 44)
  p:Hide()
  panels[def[1]] = p
end

local status = ns.text(f, "GameFontHighlightSmall")
status:SetPoint("BOTTOMLEFT", 12, 18)

-- Gold on all your characters (ns.db.chars[].money, saved at login and on PLAYER_MONEY; others as of their last
-- login). Hover lists them.
local gold = CreateFrame("Frame", nil, f)
gold:SetSize(200, 22)
gold:SetPoint("TOPRIGHT", -12, -28)
gold.text = ns.text(gold, "GameFontHighlightSmall")
gold.text:SetPoint("RIGHT")
gold:SetScript("OnEnter", function(self)
  local list = {}
  for key, c in pairs(ns.db.chars or {}) do
    if c.money then list[#list + 1] = { key, c.money } end
  end
  table.sort(list, function(x, y) return x[2] > y[2] end)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOMLEFT")
  for _, c in ipairs(list) do GameTooltip:AddDoubleLine(c[1], ns.money(c[2]), 1, 1, 1, 1, 1, 1) end
  GameTooltip:Show()
end)
gold:SetScript("OnLeave", GameTooltip_Hide)
local function updateGold()
  local sum = 0
  for _, c in pairs(ns.db.chars or {}) do sum = sum + (c.money or 0) end
  gold.text:SetText(L["All characters: "] .. ns.money(sum))
end

local toBlizzard = false
local blizz = ns.button(f, "Blizzard window", 110, 22, function()
  toBlizzard = true
  f:Hide()
end)
blizz:SetPoint("BOTTOMRIGHT", -12, 12)

-- Inbox ------------------------------------------------------------------------------------------------------------

local ip = panels.inbox
local filter, search, selectedKey = "inbox", "", nil

local filterButtons = {}
for i, def in ipairs({ { "inbox", "Inbox" }, { "storage", "Storage" }, { "all", "All" } }) do
  local b = ns.button(ip, def[2], 64, 20, function()
    filter = def[1]
    refresh()
  end)
  b:SetPoint("TOPLEFT", (i - 1) * 68, 0)
  filterButtons[def[1]] = b
end
local searchBox = ns.editBox(ip, LIST_W - 3 * 68 - 4, "Search", function(text)
  search = text
  refresh()
end)
searchBox:SetPoint("TOPLEFT", 3 * 68, 0)

local function matches(m)
  if search == "" then return true end
  for _, v in ipairs({ m.sender, m.subject }) do
    if v:lower():find(search, 1, true) then return true end
  end
  for _, it in ipairs(m.items) do
    if it.name and it.name:lower():find(search, 1, true) then return true end
  end
  return false
end

local detail -- right side, made below
local function selectMail(m)
  selectedKey = m and m.key
  detail.show(m)
end

-- Right-click menu of a mail: take, return / delete, storage rules, refresh.
local refreshMail -- set below
local function mailMenu(owner, m)
  local s = store()
  local items = { { text = m.sender, title = true } }
  local function add(text, func) items[#items + 1] = { text = text, func = func } end
  if m.money > 0 or #m.items > 0 then
    add("Take all", function()
      if m.cod > 0 then
        ns.confirm(L["Pay %s COD to take this mail?"]:format(ns.money(m.cod)), function() AutoLootMailItem(m.i) end)
      else
        AutoLootMailItem(m.i)
      end
    end)
  end
  if m.canReply then add("Reply", function() ns.mailReply(m) end) end
  if InboxItemCanDelete(m.i) then
    add(DELETE or "Delete", function()
      local lose = (m.money > 0 or #m.items > 0) and "\n" .. L["Its money and items are lost."] or ""
      ns.confirm(L["Delete this mail from %s?%s"]:format(m.sender, lose), function() DeleteInboxItem(m.i) end,
        { accept = DELETE or "Delete" })
    end)
  elseif not m.wasReturned then
    add("Return to sender", function()
      ns.confirm(L["Return this mail to %s?"]:format(m.sender), function() ReturnInboxItem(m.i) end)
    end)
  end
  items[#items + 1] = { text = "Storage", title = true }
  items[#items + 1] = { text = "Keep this mail as storage", checked = function() return s.mails[m.key] end,
    func = function() s.mails[m.key] = not s.mails[m.key] or nil; refresh() end }
  items[#items + 1] = { text = L["All mail from %s"]:format(m.sender), checked = function() return s.senders[m.sender:lower()] end,
    func = function() s.senders[m.sender:lower()] = not s.senders[m.sender:lower()] or nil; refresh() end }
  local seen = {}
  for _, it in ipairs(m.items) do
    if it.id and not seen[it.id] then
      seen[it.id] = true
      items[#items + 1] = { text = L["All mail with %s"]:format(it.name or "?"), checked = function() return s.items[it.id] end,
        func = function() s.items[it.id] = not s.items[it.id] or nil; refresh() end }
    end
  end
  if m.storage and (m.money > 0 or #m.items > 0) and m.cod == 0 then
    add("Re-send (resets its 30 days)", function() refreshMail(m) end)
  end
  ns.menu(owner, items, true)
end

local function initRow(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(26, 26)
  row.icon:SetPoint("LEFT", 4, 0)
  row.sender = ns.text(row, "GameFontHighlightSmall")
  row.sender:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 6, -1)
  row.sender:SetPoint("RIGHT", -110, 0)
  row.sender:SetJustifyH("LEFT")
  row.sender:SetWordWrap(false)
  row.subject = ns.text(row, "GameFontDisableSmall")
  row.subject:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 6, 1)
  row.subject:SetPoint("RIGHT", -110, 0)
  row.subject:SetJustifyH("LEFT")
  row.subject:SetWordWrap(false)
  row.days = ns.text(row, "GameFontHighlightSmall")
  row.days:SetPoint("TOPRIGHT", -4, -4)
  row.money = ns.text(row, "GameFontHighlightSmall")
  row.money:SetPoint("BOTTOMRIGHT", -4, 4)
  row.head = ns.text(row, "GameFontNormalSmall")
  row.head:SetPoint("LEFT", 4, 0)
  row.sel = row:CreateTexture(nil, "BACKGROUND")
  row.sel:SetAllPoints()
  row.sel:SetColorTexture(1, 1, 1, 0.08)
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button)
    local m = self.item
    if not m or m.header then return end
    if button == "RightButton" then mailMenu(self, m) else selectMail(m) end
    refresh()
  end)
  row:SetScript("OnEnter", function(self)
    local m = self.item
    if not m or m.header then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(m.sender, 1, 1, 1)
    if m.subject ~= "" then GameTooltip:AddLine(m.subject, 1, 0.82, 0, true) end
    for _, it in ipairs(m.items) do
      GameTooltip:AddDoubleLine((it.link or it.name or "?") .. (it.count > 1 and (" x" .. it.count) or ""),
        ns.opt("mail.prices") and it.id and ns.price(it.id) and ns.money(ns.price(it.id) * it.count) or "", 1, 1, 1, 1, 1, 1)
    end
    if m.money > 0 then GameTooltip:AddLine(ns.money(m.money), 1, 1, 1) end
    if m.cod > 0 then GameTooltip:AddLine(L["COD: "] .. ns.money(m.cod), 1, 0.3, 0.3) end
    GameTooltip:AddLine(L["%s left"]:format(daysText(m.daysLeft)), 0.7, 0.7, 0.7)
    if m.storage then GameTooltip:AddLine(L["Storage mail"], 0.4, 0.8, 1) end
    GameTooltip:AddLine(L["Click to read, right-click for options"], 0.5, 0.5, 0.5)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function drawRow(row, m)
  local header = m.header and true or false
  row.head:SetShown(header)
  for _, w in ipairs({ row.icon, row.sender, row.subject, row.days, row.money }) do w:SetShown(not header) end
  row.sel:SetShown(not header and m.key == selectedKey)
  if header then
    row.head:SetText(m.text)
    return
  end
  row.icon:SetTexture(m.items[1] and m.items[1].tex or (m.money > 0 and "Interface\\Icons\\INV_Misc_Coin_01")
    or "Interface\\Icons\\INV_Letter_15")
  row.icon:SetDesaturated(m.wasRead and #m.items == 0 and m.money == 0)
  row.sender:SetText((m.storage and "|cff66ccff[S]|r " or "") .. (m.kind and ("|cffffd100" .. L[m.kind] .. "|r  ") or "")
    .. m.sender)
  if m.wasRead then row.sender:SetTextColor(0.75, 0.75, 0.75) else row.sender:SetTextColor(1, 1, 1) end
  local sub = itemsText(m.items)
  row.subject:SetText(sub ~= "" and (m.subject ~= "" and (m.subject .. "  -  " .. sub) or sub) or m.subject)
  row.days:SetText(daysText(m.daysLeft))
  daysColor(row.days, m.daysLeft)
  local money = m.cod > 0 and ("|cffff5555" .. L["COD"] .. "|r " .. ns.money(m.cod)) or (m.money > 0 and ns.money(m.money))
    or (ns.opt("mail.prices") and m.value > 0 and ("|cff999999~|r" .. ns.money(m.value))) or ""
  row.money:SetText(money)
end

local list = ns.list(ip, function() return ns.opt("mail.row") end, initRow, drawRow)
list:SetPoint("TOPLEFT", 0, -26)
list:SetPoint("BOTTOMLEFT", 0, 0)
list:SetWidth(LIST_W)

-- Open mail (right side) ------------------------------------------------------------------------------------------

detail = CreateFrame("Frame", nil, ip, "BackdropTemplate")
ns.flat(detail, "card")
detail:SetPoint("TOPLEFT", LIST_W + 10, 0)
detail:SetPoint("BOTTOMRIGHT")
detail.from = ns.text(detail, "GameFontNormal")
detail.from:SetPoint("TOPLEFT", 10, -10)
detail.from:SetPoint("RIGHT", -10, 0)
detail.from:SetJustifyH("LEFT")
detail.subject = ns.text(detail, "GameFontHighlight")
detail.subject:SetPoint("TOPLEFT", 10, -28)
detail.subject:SetPoint("RIGHT", -10, 0)
detail.subject:SetJustifyH("LEFT")
detail.days = ns.text(detail, "GameFontHighlightSmall")
detail.days:SetPoint("TOPLEFT", 10, -46)
detail.body = ns.text(detail, "GameFontHighlightSmall")
detail.body:SetPoint("TOPLEFT", 10, -66)
detail.body:SetPoint("RIGHT", -10, 0)
detail.body:SetJustifyH("LEFT")
detail.body:SetJustifyV("TOP")
detail.body:SetHeight(140)
detail.money = ns.text(detail, "GameFontHighlight")
detail.money:SetPoint("TOPLEFT", 10, -214)
detail.takeMoney = ns.button(detail, "Take money", 90, 20, function()
  if detail.m then TakeInboxMoney(detail.m.i) end
end)
detail.takeMoney:SetPoint("TOPRIGHT", -10, -210)

detail.slots = {}
for a = 1, MAX_IN do
  local b = CreateFrame("Button", nil, detail, "BackdropTemplate")
  ns.flat(b, "bar")
  b:SetSize(36, 36)
  b:SetPoint("TOPLEFT", 10 + ((a - 1) % 6) * 40, -240 - math.floor((a - 1) / 6) * 40)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.count = ns.text(b, "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b:SetScript("OnEnter", function(self)
    if not self.it then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetInboxItem(detail.m.i, self.it.a)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    local m, it = detail.m, self.it
    if not (m and it) then return end
    if IsModifiedClick("CHATLINK") and it.link then ChatEdit_InsertLink(it.link) return end
    if m.cod > 0 then
      ns.confirm(L["Pay %s COD to take %s?"]:format(ns.money(m.cod), it.link or it.name or "?"),
        function() TakeInboxItem(m.i, it.a) end)
    else
      TakeInboxItem(m.i, it.a)
    end
  end)
  detail.slots[a] = b
end

detail.take = ns.button(detail, "Take all", 80, 22, function()
  local m = detail.m
  if not m then return end
  if m.cod > 0 then
    ns.confirm(L["Pay %s COD to take this mail?"]:format(ns.money(m.cod)), function() AutoLootMailItem(m.i) end)
  else
    AutoLootMailItem(m.i)
  end
end)
detail.take:SetPoint("BOTTOMLEFT", 10, 10)
detail.reply = ns.button(detail, REPLY_MESSAGE or "Reply", 70, 22, function() if detail.m then ns.mailReply(detail.m) end end)
detail.reply:SetPoint("LEFT", detail.take, "RIGHT", 6, 0)
detail.more = ns.button(detail, "More", 70, 22, function(self) if detail.m then mailMenu(self, detail.m) end end)
detail.more:SetPoint("LEFT", detail.reply, "RIGHT", 6, 0)

detail.empty = ns.text(detail, "GameFontDisable")
detail.empty:SetPoint("CENTER")
detail.empty:SetText(L["Click a mail to read it"])

function detail.show(m)
  detail.m = m
  local on = m ~= nil
  for _, w in ipairs({ detail.from, detail.subject, detail.days, detail.body, detail.money, detail.take,
    detail.reply, detail.more }) do
    w:SetShown(on)
  end
  detail.empty:SetShown(not on)
  for a = 1, MAX_IN do detail.slots[a]:Hide() end
  detail.takeMoney:Hide()
  if not m then return end
  detail.from:SetText((m.storage and "|cff66ccff[" .. L["Storage"] .. "]|r " or "") .. m.sender)
  detail.subject:SetText(m.subject)
  detail.days:SetText(L["%s left"]:format(daysText(m.daysLeft)) .. (m.kind and ("   |cffffd100" .. L["Auction: %s"]:format(L[m.kind]) .. "|r") or ""))
  daysColor(detail.days, m.daysLeft)
  local body = GetInboxText(m.i) -- marks it read, as opening it in Blizzard's window does
  detail.body:SetText(body or "")
  local money = {}
  if m.money > 0 then money[#money + 1] = ns.money(m.money) end
  if m.cod > 0 then money[#money + 1] = "|cffff5555" .. L["COD"] .. " " .. ns.money(m.cod) .. "|r" end
  if ns.opt("mail.prices") and m.value > 0 then money[#money + 1] = "|cff999999" .. L["AH value %s"]:format(ns.money(m.value)) .. "|r" end
  detail.money:SetText(table.concat(money, "   "))
  detail.takeMoney:SetShown(m.money > 0)
  for _, it in ipairs(m.items) do
    local b = detail.slots[it.a]
    if b then
      b.it = it
      b.icon:SetTexture(it.tex)
      b.count:SetText(it.count > 1 and it.count or "")
      local q = it.link and C_Item.GetItemQualityByID(it.link)
      b:SetBackdropBorderColor(ns.qualityColor(q))
      b:Show()
    end
  end
  for a = 1, MAX_IN do
    if not detail.slots[a]:IsShown() then detail.slots[a].it = nil end
  end
  detail.take:SetShown(m.money > 0 or #m.items > 0)
  detail.reply:SetShown(m.canReply and true or false)
end

-- Open all -----------------------------------------------------------------------------------------------------------
-- One action at a time: the server answers each before the next (C_Mail.IsCommandPending), never a loop in one frame.

local collector = CreateFrame("Frame")
local collecting, lastAct = nil, 0

local function wanted(m, mode)
  if m.storage or m.cod > 0 then return false end
  if mode == "ah" and not m.kind then return false end
  if mode == "gold" then return m.money > 0 end
  return m.money > 0 or #m.items > 0
end

local function stopCollect(msg)
  collecting = nil
  collector:SetScript("OnUpdate", nil)
  collector:UnregisterEvent("UI_ERROR_MESSAGE")
  if msg then ns.msg(L["mail: %s"]:format(L[msg])) end
  refresh()
end

local function collectStep()
  if not f:IsShown() then return stopCollect() end
  if pending() or GetTime() - lastAct < 0.4 then return end
  local n, total = GetInboxNumItems()
  n = n or 0
  for i = n, 1, -1 do -- from the end: taking the last thing deletes a mail and moves the ones after it
    local m = read(i)
    if m and wanted(m, collecting) then
      if m.money > 0 then
        TakeInboxMoney(i)
      else
        if freeSlots() == 0 then return stopCollect("bags are full.") end
        TakeInboxItem(i, m.items[1].a)
      end
      lastAct = GetTime()
      return
    end
  end
  stopCollect(total and total > n and L["done. %d more mails wait on the server: close and open the mailbox again."]
    :format(total - n) or "done.")
end

collector:SetScript("OnEvent", function(_, _, _, msg)
  if msg == ERR_INV_FULL or msg == ERR_ITEM_MAX_COUNT then stopCollect("bags are full.") end
end)

local function collect(mode)
  if collecting then return stopCollect("stopped.") end
  collecting, lastAct = mode, 0
  collector:RegisterEvent("UI_ERROR_MESSAGE")
  collector:SetScript("OnUpdate", collectStep)
  refresh()
end

local openAll = ns.button(f, "Open all", 80, 22, function() collect("all") end)
local takeGold = ns.button(f, "Gold only", 80, 22, function() collect("gold") end)
local takeAH = ns.button(f, "Auction mail", 90, 22, function() collect("ah") end)
openAll:SetPoint("BOTTOMLEFT", 10, 12)
takeGold:SetPoint("LEFT", openAll, "RIGHT", 6, 0)
takeAH:SetPoint("LEFT", takeGold, "RIGHT", 6, 0)
status:ClearAllPoints()
status:SetPoint("LEFT", takeAH, "RIGHT", 12, 0)
status:SetPoint("RIGHT", blizz, "LEFT", -12, 0)
status:SetJustifyH("LEFT")

-- Send ---------------------------------------------------------------------------------------------------------------

local sp = panels.send
local function label(parent, text, x, y)
  local t = ns.text(parent, "GameFontNormalSmall")
  t:SetPoint("TOPLEFT", x, y)
  t:SetText(L[text])
  return t
end

label(sp, "To", 0, -4)
local toBox = ns.editBox(sp, 220)
toBox:SetPoint("TOPLEFT", 60, 0)
local toMenu
toMenu = ns.button(sp, "v", 22, 20, function()
  local items, seen = {}, {}
  local function add(name, color)
    if not name or seen[name:lower()] then return end
    seen[name:lower()] = true
    items[#items + 1] = { text = (color or "") .. name, func = function() toBox:SetText(name) end }
  end
  items[#items + 1] = { text = "Your characters", title = true }
  local realm, self = GetRealmName(), UnitName("player")
  local chars = {}
  for _, c in pairs(ns.db.chars or {}) do
    if c.realm == realm and c.name ~= self then chars[#chars + 1] = c end
  end
  table.sort(chars, function(a, b) return a.name < b.name end)
  for _, c in ipairs(chars) do
    local cc = c.class and RAID_CLASS_COLORS[c.class]
    add(c.name, cc and ("|c" .. cc.colorStr) or nil)
  end
  if ns.db.mailRecent and #ns.db.mailRecent > 0 then
    items[#items + 1] = { text = "Recent", title = true }
    for _, n in ipairs(ns.db.mailRecent) do add(n) end
  end
  local friends = {}
  for i = 1, C_FriendList.GetNumFriends() or 0 do
    local info = C_FriendList.GetFriendInfoByIndex(i)
    if info and info.name then friends[#friends + 1] = info.name end
  end
  if #friends > 0 then
    items[#items + 1] = { text = FRIENDS or "Friends", title = true }
    table.sort(friends)
    for _, n in ipairs(friends) do add(n) end
  end
  ns.menu(toMenu, items)
end)
toMenu:SetPoint("LEFT", toBox, "RIGHT", 4, 0)

label(sp, "Subject", 0, -30)
local subjectBox = ns.editBox(sp, 340)
subjectBox:SetPoint("TOPLEFT", 60, -26)
subjectBox:SetMaxLetters(64)

local bodyBg = CreateFrame("Frame", nil, sp, "BackdropTemplate")
ns.flat(bodyBg, "button")
bodyBg:SetPoint("TOPLEFT", 0, -54)
bodyBg:SetSize(400, 150)
local bodyBox = CreateFrame("EditBox", nil, bodyBg)
bodyBox:SetMultiLine(true)
bodyBox:SetAutoFocus(false)
bodyBox:SetFontObject("ChatFontNormal")
bodyBox:SetPoint("TOPLEFT", 6, -6)
bodyBox:SetPoint("BOTTOMRIGHT", -6, 6)
bodyBox:SetMaxLetters(500)
bodyBox:SetScript("OnEscapePressed", bodyBox.ClearFocus)
bodyBg:EnableMouse(true)
bodyBg:SetScript("OnMouseDown", function() bodyBox:SetFocus() end)

-- money: gold / silver / copper boxes, sent as money or as COD
label(sp, "Money", 0, -216)
local coinBoxes = {}
for i, unit in ipairs({ "g", "s", "c" }) do
  local e = ns.editBox(sp, 60)
  e:SetNumeric(true)
  e:SetMaxLetters(i == 1 and 6 or 2)
  e:SetPoint("TOPLEFT", 60 + (i - 1) * 84, -212)
  local u = ns.text(sp, "GameFontHighlightSmall")
  u:SetPoint("LEFT", e, "RIGHT", 4, 0)
  u:SetText(unit)
  coinBoxes[i] = e
end
local codCheck = CreateFrame("CheckButton", nil, sp, "UICheckButtonTemplate")
codCheck:SetSize(22, 22)
codCheck:SetPoint("TOPLEFT", 320, -210)
local codText = ns.text(sp, "GameFontHighlightSmall")
codText:SetPoint("LEFT", codCheck, "RIGHT", 0, 0)
codText:SetText(L["COD (they pay)"])

local function copper()
  local g, s, c = (tonumber(coinBoxes[1]:GetText()) or 0), (tonumber(coinBoxes[2]:GetText()) or 0),
    (tonumber(coinBoxes[3]:GetText()) or 0)
  return g * 10000 + s * 100 + c
end

label(sp, "Items (right-click a bag item, or drop it on a slot; right-click a slot to take it out)", 0, -244)
local sendSlots = {}
for s = 1, MAX_OUT do
  local b = CreateFrame("Button", nil, sp, "BackdropTemplate")
  ns.flat(b, "bar")
  b:SetSize(36, 36)
  b:SetPoint("TOPLEFT", ((s - 1) % 6) * 40, -262 - math.floor((s - 1) / 6) * 40)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 1, -1)
  b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
  b.count = ns.text(b, "NumberFontNormal")
  b.count:SetPoint("BOTTOMRIGHT", -2, 2)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnClick", function(_, button) ClickSendMailItemButton(s, button == "RightButton") end)
  b:SetScript("OnReceiveDrag", function() ClickSendMailItemButton(s) end)
  b:SetScript("OnDragStart", function() ClickSendMailItemButton(s) end)
  b:SetScript("OnEnter", function(self)
    if not GetSendMailItem(s) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetSendMailItem(s)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  sendSlots[s] = b
end

local postage = ns.text(sp, "GameFontHighlightSmall")
postage:SetPoint("TOPLEFT", 260, -270)
postage:SetPoint("RIGHT", sp, "RIGHT", 0, 0)
postage:SetJustifyH("LEFT")

local function remember(name)
  ns.db.mailRecent = ns.db.mailRecent or {}
  local r = ns.db.mailRecent
  for i = #r, 1, -1 do
    if r[i]:lower() == name:lower() then table.remove(r, i) end
  end
  table.insert(r, 1, name)
  while #r > 10 do table.remove(r) end
end

local function firstItemName()
  for s = 1, MAX_OUT do
    local name = GetSendMailItem(s)
    if name then return name end
  end
end

local function sendMail(to, subject, body, money, cod)
  if cod and cod > 0 then SetSendMailCOD(cod) elseif money and money > 0 then SetSendMailMoney(money) end
  remember(to)
  SendMail(to, subject, body or "")
end

local function clearSend()
  subjectBox:SetText("")
  bodyBox:SetText("")
  for i = 1, 3 do coinBoxes[i]:SetText("") end
  codCheck:SetChecked(false)
end

local function sendClicked()
  local to = strtrim(toBox:GetText() or "")
  if to == "" then return ns.msg("mail: who to? Fill in To.") end
  local subject = strtrim(subjectBox:GetText() or "")
  if subject == "" then subject = firstItemName() or "-" end
  local money = copper()
  local cod = codCheck:GetChecked() and money or 0
  if cod > 0 and not firstItemName() then return ns.msg("mail: COD needs an item attached.") end
  sendMail(to, subject, bodyBox:GetText(), cod > 0 and 0 or money, cod)
end

-- Bulk send: every unlocked stack of the item in slot 1 goes, 12 stacks a mail, one mail after the other.
local bulk
local function bulkStep()
  if not bulk then return end
  attach(bulk.id)
  if not firstItemName() then
    ns.msg(L["mail: sent %d mails of %s to %s."]:format(bulk.sent, bulk.name, bulk.to))
    bulk = nil
    return
  end
  bulk.sent = bulk.sent + 1
  sendMail(bulk.to, bulk.name, "")
end

local function bulkClicked()
  local to = strtrim(toBox:GetText() or "")
  local link = GetSendMailItemLink(1)
  local id = link and C_Item.GetItemInfoInstant(link)
  if to == "" or not id then return ns.msg("mail: fill in To and put the item in the first slot.") end
  local total = GetSendMailItem(1) and select(4, GetSendMailItem(1)) or 0
  local st = stacks(id)
  for _, s in ipairs(st) do total = total + s[3] end
  local stacksLeft = #st + 1
  local mailsNeeded = math.ceil(stacksLeft / MAX_OUT)
  local name = GetSendMailItem(1)
  -- postage is charged per attached stack: what the one stack in slot 1 costs now, times the stacks
  ns.confirm(L["Send all %d %s to %s?\n%d mails; postage about %s."]:format(total, name, to, mailsNeeded,
    ns.money((GetSendMailPrice() or 0) * stacksLeft)), function()
    bulk = { to = to, id = id, name = name, sent = 0 }
    bulkStep()
  end)
end

local sendBtn = ns.button(sp, SEND_LABEL or "Send", 90, 22, sendClicked)
sendBtn:SetPoint("TOPLEFT", 260, -300)
ns.select(sendBtn, true)
local bulkBtn = ns.button(sp, "Send all of this item", 150, 22, bulkClicked)
bulkBtn:SetPoint("LEFT", sendBtn, "RIGHT", 6, 0)
local clearBtn = ns.button(sp, "Clear", 70, 22, function()
  for s = 1, MAX_OUT do
    if GetSendMailItem(s) then ClickSendMailItemButton(s, true) end
  end
  clearSend()
end)
clearBtn:SetPoint("TOPLEFT", sendBtn, "BOTTOMLEFT", 0, -6)

local function drawSend()
  for s = 1, MAX_OUT do
    local b = sendSlots[s]
    local name, _, tex, count = GetSendMailItem(s)
    b.icon:SetTexture(name and tex or nil)
    b.count:SetText(name and count and count > 1 and count or "")
    local link = name and GetSendMailItemLink(s)
    if link then b:SetBackdropBorderColor(ns.qualityColor(C_Item.GetItemQualityByID(link))) else ns.border(b, "normal") end
  end
  postage:SetText(L["Postage: "] .. ns.money(GetSendMailPrice() or 0))
end

function ns.mailReply(m)
  view = "send"
  toBox:SetText(m.sender)
  local re = (MAIL_REPLY_PREFIX or "RE:") .. " "
  subjectBox:SetText((m.subject:sub(1, #re) == re and "" or re) .. m.subject)
  refresh()
  bodyBox:SetFocus()
end

-- Re-send a storage mail: take it all, then mail the same items and money back to an alt (resets its 30 days).
-- Sent to the sender when that is one of your other characters, else asks who.
refreshMail = function(m)
  local function run(to)
    if not to or to == "" then return end
    local want, money, subject = {}, m.money, m.subject ~= "" and m.subject or L["Storage"]
    for _, it in ipairs(m.items) do
      if it.id then want[it.id] = (want[it.id] or 0) + it.count end
    end
    AutoLootMailItem(m.i)
    local started = GetTime()
    local ticker
    ticker = C_Timer.NewTicker(0.5, function()
      if pending() or GetTime() - started < 1.5 then
        if GetTime() - started > 15 then ticker:Cancel(); ns.msg("mail: re-send gave up waiting for the server.") end
        return
      end
      ticker:Cancel()
      view = "send"
      refresh()
      for id, count in pairs(want) do attach(id, count) end
      if money > 0 then SetSendMailMoney(money) end
      if firstItemName() or money > 0 then
        remember(to)
        SendMail(to, subject, "")
        ns.msg(L["mail: re-sent \"%s\" to %s."]:format(subject, to))
      end
    end)
  end
  local mine = UnitName("player")
  if ns.isAlt(m.sender) and m.sender:lower() ~= mine:lower() then
    ns.confirm(L["Take this mail and send it again to %s?\nResets its 30 days; costs postage."]:format(m.sender),
      function() run(m.sender) end)
  else
    ns.confirm("Take this mail and send it again to which character?", run, { edit = true, maxLetters = 48 })
  end
end

-- Alts -------------------------------------------------------------------------------------------------------------

local ap = panels.alts
local altSearch = ""
local altBox = ns.editBox(ap, 200, "Search", function(text)
  altSearch = text
  refresh()
end)
altBox:SetPoint("TOPLEFT", 0, 0)
local altNote = ns.text(ap, "GameFontDisableSmall")
altNote:SetPoint("LEFT", altBox, "RIGHT", 10, 0)
altNote:SetText(L["Saved at each character's last mailbox visit."])

local altList = ns.list(ap, 20, function(row)
  row.left = ns.text(row, "GameFontHighlightSmall")
  row.left:SetPoint("LEFT", 6, 0)
  row.left:SetPoint("RIGHT", -160, 0)
  row.left:SetJustifyH("LEFT")
  row.left:SetWordWrap(false)
  row.right = ns.text(row, "GameFontHighlightSmall")
  row.right:SetPoint("RIGHT", -6, 0)
end, function(row, it)
  if it.header then
    row.left:SetText(it.text)
    row.left:SetTextColor(ns.color("accent"))
    row.right:SetText(it.right or "")
    row.right:SetTextColor(0.6, 0.6, 0.6)
    return
  end
  local s = it.mail
  row.left:SetText("   " .. (s.storage and "|cff66ccff[S]|r " or "") .. s.sender .. "  |cff999999" .. s.subject
    .. "|r  " .. itemsText(s.items) .. (s.money > 0 and ("  " .. ns.money(s.money)) or ""))
  row.left:SetTextColor(1, 1, 1)
  local left = (s.expires - time()) / 86400
  if left <= 0 then
    row.right:SetText(L["expired"])
    row.right:SetTextColor(0.5, 0.5, 0.5)
  else
    row.right:SetText(daysText(left))
    daysColor(row.right, left)
  end
end)
altList:SetPoint("TOPLEFT", 0, -26)
altList:SetPoint("BOTTOMRIGHT")

local function altItems()
  local out, names = {}, {}
  for key in pairs(ns.db.mail or {}) do names[#names + 1] = key end
  table.sort(names)
  for _, key in ipairs(names) do
    local box = ns.db.mail[key]
    local shown = {}
    for _, s in ipairs(box.mails or {}) do
      local text = (s.sender .. " " .. s.subject .. " " .. itemsText(s.items)):lower()
      if altSearch == "" or text:find(altSearch, 1, true) or key:lower():find(altSearch, 1, true) then
        shown[#shown + 1] = s
      end
    end
    table.sort(shown, function(a, b) return a.expires < b.expires end)
    out[#out + 1] = { header = true, text = ("%s  (%d)"):format(key, #(box.mails or {})), right = L["scanned %s"]:format(ns.ago(box.scanned)) }
    for _, s in ipairs(shown) do out[#out + 1] = { mail = s } end
  end
  return out
end

-- Drawing ------------------------------------------------------------------------------------------------------------

refresh = function()
  if not f:IsShown() then return end
  f:SetSize(ns.opt("mail.width"), ns.opt("mail.height"))
  for k, p in pairs(panels) do p:SetShown(k == view) end
  for k, b in pairs(tabButtons) do ns.select(b, k == view) end
  for _, b in ipairs({ openAll, takeGold, takeAH }) do b:SetShown(view == "inbox") end
  blizzTab(view == "send" and 2 or 1)
  openAll.text:SetText(L[collecting == "all" and "Stop" or "Open all"])
  takeGold.text:SetText(L[collecting == "gold" and "Stop" or "Gold only"])
  takeAH.text:SetText(L[collecting == "ah" and "Stop" or "Auction mail"])
  updateGold()

  local all, n, total = inbox()

  saveInbox(all, total)

  if view == "inbox" then
    for k, b in pairs(filterButtons) do ns.select(b, k == filter) end
    local ah, normal, storage, ahMoney = {}, {}, 0, 0
    for _, m in ipairs(all) do
      if m.storage then storage = storage + 1 end
      local show = (filter == "all") or (filter == "storage" and m.storage) or (filter == "inbox" and not (m.storage
        and ns.opt("mail.hideStorage")))
      if show and matches(m) then
        if m.kind and ns.opt("mail.groupAH") then
          ah[#ah + 1] = m
          ahMoney = ahMoney + m.money
        else
          normal[#normal + 1] = m
        end
      end
    end
    local items = {}
    if #ah > 0 then
      items[#items + 1] = { header = true, text = L["Auction house (%d)   %s"]:format(#ah, ahMoney > 0 and ns.money(ahMoney) or "") }
      for _, m in ipairs(ah) do items[#items + 1] = m end
      if #normal > 0 then items[#items + 1] = { header = true, text = L["Mail (%d)"]:format(#normal) } end
    end
    for _, m in ipairs(normal) do items[#items + 1] = m end
    list.set(items)
    local sel
    for _, m in ipairs(all) do
      if m.key == selectedKey then sel = m; break end
    end
    detail.show(sel)
    if not sel then selectedKey = nil end
    status:SetText(L["%d mails, %d storage%s"]:format(n, storage,
      total > n and L[", %d more on the server"]:format(total - n) or ""))
  elseif view == "send" then
    drawSend()
    status:SetText("")
  else
    altList.set(altItems())
    status:SetText("")
  end
end

-- Blizzard's window -------------------------------------------------------------------------------------------------

local function hideBlizzard(hide)
  MailFrame:SetAlpha(hide and 0 or 1)
  MailFrame:SetScale(hide and 0.01 or 1)
  if OpenMailFrame then
    OpenMailFrame:SetAlpha(hide and 0 or 1)
    OpenMailFrame:SetScale(hide and 0.01 or 1)
  end
end

local function cover()
  toBlizzard, blizzShown = false, nil
  if not ns.opt("replaceMail") then
    hideBlizzard(false)
    return
  end
  hideBlizzard(true)
  ns.placeSaved(f, "mail")
  view, selectedKey = "inbox", nil
  f:Show()
  CheckInbox()
  refresh()
end

f:SetScript("OnHide", function()
  if collecting then stopCollect() end
  bulk = nil
  if toBlizzard then
    hideBlizzard(false)
    blizzTab(1)
  elseif MailFrame and MailFrame:IsShown() then
    HideUIPanel(MailFrame) -- closing ours ends the mailbox, as closing Blizzard's does
  end
end)

local hooked = false
local function hook()
  if hooked or not MailFrame then return end
  hooked = true
  MailFrame:HookScript("OnShow", cover)
  MailFrame:HookScript("OnHide", function()
    toBlizzard = false
    f:Hide()
  end)
end

ns.window("mail", { label = "Mail window", frames = { f }, place = function()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
end })

-- New-mail icon ------------------------------------------------------------------------------------------------------
-- Hidden while every sender the game names for the unread mail is a storage sender (alts, "all mail from X").

local function mailIcon()
  return (MinimapCluster and MinimapCluster.IndicatorFrame and MinimapCluster.IndicatorFrame.MailFrame)
    or _G.MiniMapMailFrame
end

local function updateIcon()
  local icon = mailIcon()
  if not icon then return end
  local hide = false
  if ns.opt("mail.hideIcon") and HasNewMail() and GetLatestThreeSenders then
    local senders = { GetLatestThreeSenders() }
    hide = #senders > 0
    for _, s in ipairs(senders) do
      if not storageSender(s) then hide = false end
    end
  end
  icon:SetAlpha(hide and 0 or 1)
end

-- Expiry reminder ----------------------------------------------------------------------------------------------------


local function remind()
  if not ns.opt("mail.remind") or not ns.db.mail then return end
  local limit, now = ns.opt("mail.remindDays") * 86400, time()
  local count, chars = 0, 0
  for key, box in pairs(ns.db.mail) do
    local soon, gone = {}, 0
    for _, s in ipairs(box.mails or {}) do
      local left = s.expires - now
      if left <= 0 then gone = gone + 1 elseif left < limit then soon[#soon + 1] = s end
    end
    if #soon > 0 or gone > 0 then
      chars = chars + 1
      count = count + #soon
      table.sort(soon, function(a, b) return a.expires < b.expires end)
      local parts = {}
      for i = 1, math.min(3, #soon) do
        local s = soon[i]
        parts[#parts + 1] = ("%s (%s)"):format(itemsText(s.items) ~= "" and itemsText(s.items) or s.subject,
          daysText((s.expires - now) / 86400))
      end
      ns.msg(L["mail on |cffffffff%s|r: %d expiring soon%s%s"]:format(key, #soon,
        #parts > 0 and (": " .. table.concat(parts, ", ")) or "",
        gone > 0 and L[" |cff999999(%d expired since the last visit: returned or deleted)|r"]:format(gone) or ""))
    end
  end
  if count > 0 and ns.opt("mail.remindScreen") then
    ns.notice(L["%d MAIL%s EXPIRING ON %d CHARACTER%s"]:format(count, count > 1 and "S" or "", chars,
      chars > 1 and "S" or ""))
  end
end

-- Events -------------------------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "ADDON_LOADED", "MAIL_INBOX_UPDATE", "MAIL_SEND_INFO_UPDATE",
  "MAIL_SEND_SUCCESS", "MAIL_FAILED", "UPDATE_PENDING_MAIL", "BAG_UPDATE_DELAYED", "PLAYER_MONEY" }) do
  events:RegisterEvent(e)
end
local queued = false
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
    hook()
    if event == "PLAYER_LOGIN" then
      C_Timer.After(12, remind)
      C_Timer.After(5, updateIcon)
    end
    return
  end
  if event == "UPDATE_PENDING_MAIL" then updateIcon() return end
  if event == "PLAYER_MONEY" then
    ns.saveChar()
    if f:IsShown() then updateGold() end
    return
  end
  if event == "MAIL_SEND_SUCCESS" then
    clearSend()
    if bulk then C_Timer.After(0.5, bulkStep) end
  elseif event == "MAIL_FAILED" and bulk then
    ns.msg("mail: bulk send stopped (the game refused a mail).")
    bulk = nil
  end
  if queued or not f:IsShown() then return end
  queued = true -- many events arrive together: one redraw
  C_Timer.After(0.1, function()
    queued = false
    refresh()
  end)
end)

table.insert(ns.applyFns, function()
  updateIcon()
  if not MailFrame then return end
  if not ns.opt("replaceMail") and f:IsShown() then
    toBlizzard = true
    f:Hide()
  elseif ns.opt("replaceMail") and MailFrame:IsShown() and not f:IsShown() then
    cover()
  else
    refresh()
  end
end)

hook()
