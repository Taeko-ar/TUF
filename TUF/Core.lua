-- TUF core: the window, its tabs along the bottom, key bindings (C, reputation, currency, PvP), options,
-- the theme (colors of every flat box, border and gold label), the window registry (size, opacity, lock and saved
-- spot of every window) and helpers shared by the other files. Blizzard's own character window is left untouched;
-- we only take over its keys and cover the Character button on the menu bar.

local addonName, ns = ...
local L = ns.L

local WIDTH, HEIGHT = 420, 470
ns.WIDTH, ns.HEIGHT = WIDTH, HEIGHT

-- Saved settings (SavedVariables TUFDB): positions {[window key] = {point, x, y}}, tab, side
-- ("stats"/"sets"/false), pets ("pets"/"mounts"), statsOpen {[categoryID] = true}, opt (options).
-- Replaced by the saved table on ADDON_LOADED.
local DEFAULTS = { side = "stats", pets = "pets" }
ns.db = CopyTable(DEFAULTS)

-- Options (ns.db.opt, changed in the settings window, Settings.lua). Colors are {r, g, b}.
-- Per-window overrides (own.<key>, scale.<key>, alpha.<key>, windowAlpha.<key>, lock.<key>) have no default:
-- ns.winOpt falls back to the global value.
ns.OPTION_DEFAULTS = {
  -- general
  lock = false, scale = 1, alpha = 0.94, windowAlpha = 1, strata = "HIGH", clamp = true, escClose = true,
  optionsButton = true, debug = false, minimap = true,
  -- theme
  ["color.bg"] = { 0.04, 0.04, 0.05 }, ["color.button"] = { 0.08, 0.08, 0.09 },
  ["color.card"] = { 0.065, 0.065, 0.075 }, ["color.bar"] = { 0.1, 0.1, 0.12 },
  ["color.border"] = { 0.25, 0.25, 0.28 }, ["color.hover"] = { 0.6, 0.6, 0.65 },
  ["color.accent"] = { 1, 0.82, 0 }, ["color.title"] = { 1, 1, 1 },
  ["color.good"] = { 0.13, 1, 0.13 }, ["color.bad"] = { 1, 0.25, 0.25 },
  -- character window
  replaceCharacter = true, ["char.bindChar"] = true, ["char.bindRep"] = true, ["char.bindCurrency"] = true,
  ["char.bindPvP"] = true, ["char.menuCover"] = true, ["char.catch"] = true, ["char.cOpens"] = "character",
  ["char.model"] = true, ["char.modelZoom"] = true, ["char.titlePicker"] = true, ["char.avgIlvl"] = true,
  ["char.ilvlDecimals"] = 1, ["char.side"] = "remember", ["char.sideWidth"] = 170,
  ["tab.Pets"] = true, ["tab.Reputation"] = true, ["tab.Skills"] = true, ["tab.Currency"] = true,
  ["tab.PvP"] = true, ["tab.Statistics"] = true,
  -- gear slots (character and inspect)
  itemLevel = true, borders = true, itemStats = true, statCount = 3, enchants = true, textSize = 9,
  ["gear.ilvlSize"] = 0, ["gear.ilvlPos"] = "TOP", ["gear.ilvlQuality"] = false, ["gear.showDps"] = true,
  ["gear.statsQuality"] = true, ["color.enchant"] = { 0.15, 1, 0.15 }, ["gear.textWidth"] = 110,
  ["gear.maxLines"] = 0, ["gear.outline"] = false, ["gear.cooldowns"] = true, ["gear.broken"] = true,
  ["gear.kitGrey"] = true,
  -- side panel
  statSources = false, ["side.stats"] = true, ["side.sets"] = true, ["stats.base"] = true, ["stats.melee"] = true,
  ["stats.ranged"] = true, ["stats.spell"] = true, ["stats.defenses"] = true, ["stats.resist"] = true,
  ["stats.colors"] = true, ["stats.tips"] = true, ["sets.confirm"] = true, ["sets.doubleClick"] = true,
  -- other tabs
  ["pets.cols"] = 6, ["pets.rows"] = 3, ["pets.doubleClick"] = true, ["pets.model"] = true,
  ["rep.numbers"] = "hover", ["rep.barWidth"] = 110, ["rep.row"] = 20, ["rep.watchClick"] = true,
  ["skills.row"] = 20, ["color.skill"] = { 0.1, 0.1, 0.55 },
  ["currency.hideZero"] = false, ["currency.gold"] = true, ["currency.row"] = 20,
  ["pvp.logo"] = true, ["pvp.weekly"] = true,
  ["statistics.row"] = 18,
  -- inspect
  replaceInspect = true, ["inspect.guild"] = true, ["inspect.model"] = true, ["inspect.ilvl"] = true,
  -- guild
  replaceGuild = true, ["guild.bindKey"] = true, ["guild.menuCover"] = true, ["guild.colLevel"] = true,
  ["guild.colZone"] = true, ["guild.colRank"] = true, ["guild.colNote"] = true, ["guild.motd"] = true,
  ["guild.info"] = true, ["guild.infoLines"] = 3, ["guild.officerNote"] = true, ["guild.width"] = 620,
  ["guild.height"] = 500, ["guild.row"] = 18,
  -- professions, crafting and prices
  replaceProfessions = true, ["prof.width"] = 760, ["prof.height"] = 560, ["prof.spells"] = true,
  ["craft.listWidth"] = 300, ["craft.row"] = 18, ["craft.count"] = true, ["craft.prices"] = true,
  ["craft.reagentPrices"] = true, ["craft.buyVsCraft"] = true, ["craft.source"] = true, ["craft.bank"] = true,
  ["craft.warband"] = true, ["color.diff0"] = { 1, 0.5, 0.25 }, ["color.diff1"] = { 1, 1, 0 },
  ["color.diff2"] = { 0.25, 0.75, 0.25 }, ["color.diff3"] = { 0.55, 0.55, 0.55 },
  priceSource = "both", ["price.cut"] = 0.05, ["price.maxAge"] = 0,
  -- trainer
  replaceTrainer = true, ["trainer.profit"] = true, ["trainer.payback"] = true, ["trainer.reqs"] = true,
  ["trainer.confirmAll"] = true, ["trainer.width"] = 560, ["trainer.height"] = 520, ["trainer.row"] = 34,
  -- mail
  replaceMail = true, ["mail.altStorage"] = true, ["mail.hideStorage"] = true, ["mail.hideIcon"] = true,
  ["mail.remind"] = true, ["mail.remindDays"] = 3, ["mail.remindScreen"] = true,
  ["mail.prices"] = true, ["mail.groupAH"] = true, ["mail.width"] = 620, ["mail.height"] = 480, ["mail.row"] = 30,
  -- friends
  replaceFriends = true, ["friends.bnet"] = true, ["friends.who"] = true, ["friends.sync"] = true,
  ["friends.syncIgnore"] = true, ["friends.alertSound"] = true, ["friends.alertScreen"] = true,
  ["friends.alertLogout"] = true, ["friends.alertLevel"] = true, ["friends.alertZone"] = true,
  ["friends.width"] = 470, ["friends.height"] = 420, ["friends.row"] = 18,
  -- spellbook
  replaceSpells = true, ["spells.bindKey"] = true, ["spells.menuCover"] = true, ["spells.allRanks"] = false,
  ["spells.cost"] = true, ["spells.notOnBar"] = true, ["spells.nextRank"] = true, ["spells.levelUp"] = true,
  ["spells.pet"] = true, ["spells.professions"] = true, ["spells.trainerList"] = true,
  ["spells.width"] = 520, ["spells.height"] = 560, ["spells.row"] = 34,
  -- talents
  replaceTalents = true, ["talents.bindKey"] = true, ["talents.menuCover"] = true, ["talents.confirm"] = true,
  ["talents.remind"] = true, ["talents.arrows"] = true, ["talents.icon"] = 36,
  -- NPC windows: npc.on turns off every change to gossip, quest, merchant and trainer windows at once
  ["npc.on"] = true,
  ["merchant.on"] = true, ["merchant.group"] = true, ["merchant.level"] = true, ["merchant.stock"] = true,
  ["merchant.confirm"] = true, ["merchant.strip"] = true, ["merchant.row"] = 30, ["merchant.top"] = -32,
  ["merchant.bottom"] = 84, ["merchant.side"] = 8,
  ["gossip.on"] = true, ["gossip.label"] = true, ["gossip.row"] = 30, ["gossip.gap"] = 4, ["gossip.textSize"] = 0,
  ["gossip.top"] = -30, ["gossip.bottom"] = 36, ["gossip.side"] = 6,
  ["npc.skin"] = true, ["npc.buttons"] = true, ["npc.contrast"] = true, ["npc.move"] = true,
  -- flight master
  ["taxi.on"] = true, ["taxi.sort"] = "time", ["taxi.times"] = true, ["taxi.estimates"] = true,
  ["taxi.cost"] = true, ["taxi.stops"] = true, ["taxi.map"] = "remember", ["taxi.width"] = 340,
  ["taxi.height"] = 480, ["taxi.row"] = 34,
  -- bank, Bagnon
  ["bank.on"] = true, ["bank.bagnon"] = true, ["bank.window"] = true, ["bank.confirm"] = true,
  ["bank.warband"] = true, ["bagnon.skin"] = true, ["menu.on"] = true,
  -- Blizzard's Options, AddOn list and Macros windows
  ["options.on"] = true, ["options.lastPage"] = true, ["options.move"] = true, ["options.changed"] = true,
  ["options.cvar"] = true, ["options.pages"] = true, ["options.esc"] = true,
  ["addons.on"] = true, ["addons.profiles"] = true, ["addons.count"] = true, ["addons.metrics"] = true,
  ["addons.tools"] = true, ["addons.only"] = true, ["addons.shift"] = true,
  ["macros.on"] = true, ["macros.width"] = 120, ["macros.height"] = 160, ["macros.search"] = true,
  ["macros.highlight"] = true, ["macros.tools"] = true, ["macros.counts"] = true, ["macros.unsaved"] = true,
  ["macros.iconSearch"] = true,
  -- quest tracker
  ["quests.on"] = true, ["quests.alpha"] = 0.6, ["quests.handle"] = true, ["quests.hideCombat"] = false,
  ["quests.hideInstance"] = false, ["quests.hidePvP"] = false, ["quests.count"] = true, ["quests.progress"] = true,
  ["quests.tooltip"] = true, ["quests.menu"] = true, ["quests.done"] = true,
  -- profession cooldown alarm
  cdAlarm = true, cdInterval = 5, ["cd.salt"] = true, ["cd.mooncloth"] = true, ["cd.transmute"] = true,
  ["cd.sound"] = true, ["cd.soundKit"] = "RAID_WARNING", ["cd.channel"] = "Master", ["cd.size"] = 36,
  ["cd.x"] = 0, ["cd.y"] = -120, ["color.cd1"] = { 1, 0.1, 0.1 }, ["color.cd2"] = { 1, 0.9, 0 },
  ["cd.flash"] = 0.8, ["cd.snooze"] = 60, ["cd.delay"] = 10, ["cd.snoozeButton"] = true, ["cd.combat"] = true,
}

function ns.opt(key)
  local v = ns.db.opt and ns.db.opt[key]
  if v == nil then return ns.OPTION_DEFAULTS[key] end
  return v
end

-- An NPC window option: off while the NPC windows module (npc.on) is off.
function ns.npcOn(key) return ns.opt("npc.on") and ns.opt(key) end

-- This character's saved set for the NPC being talked to: TUFCharDB[name][npcID] (hidden merchant items, hidden
-- quests). No NPC: a throwaway table.
function ns.npcSet(name)
  local guid = UnitGUID("npc")
  local npc = guid and tonumber((select(6, strsplit("-", guid)))) -- one value: tonumber's 2nd argument is the base
  if not npc then return {} end
  TUFCharDB = TUFCharDB or {}
  TUFCharDB[name] = TUFCharDB[name] or {}
  TUFCharDB[name][npc] = TUFCharDB[name][npc] or {}
  return TUFCharDB[name][npc]
end

-- Your characters (every one logged in since this was added): ns.db.chars["Name-Realm"] = {name, surname, realm,
-- class, level, seen, money}. Mail (alts' mail is storage, send menu, gold total) and friends use it.
function ns.saveChar()
  local name, surname = UnitName("player")
  local realm = GetRealmName()
  if not name or name == UNKNOWNOBJECT or not realm then return end
  ns.db.chars = ns.db.chars or {}
  ns.db.chars[name .. "-" .. realm] = { name = name, surname = surname ~= "" and surname or nil, realm = realm,
    class = select(2, UnitClass("player")), level = UnitLevel("player"), seen = time(), money = GetMoney() }
end

-- Big line of text near the top of the screen (mail expiry, friend alerts). Click hides it; gone after secs
-- (default 15). A new one replaces the old. Our own frame: RaidWarningFrame gets tainted (see Cooldowns.lua).
local notice
function ns.notice(text, r, g, b, secs)
  if not notice then
    notice = CreateFrame("Button", nil, UIParent)
    notice:SetSize(900, 60)
    notice:SetPoint("TOP", 0, -200)
    notice:SetFrameStrata("HIGH")
    notice.text = ns.text(notice, "GameFontNormalHuge", 26)
    notice.text:SetPoint("TOP")
    notice.text:SetWidth(900)
    notice.sub = ns.text(notice, "GameFontHighlightSmall")
    notice.sub:SetPoint("TOP", notice.text, "BOTTOM", 0, -4)
    notice.sub:SetText(L["Click to hide"])
    notice:SetScript("OnClick", notice.Hide)
  end
  notice.text:SetText(L[text])
  notice.text:SetTextColor(r or 1, g or 0.35, b or 0.35)
  notice:Show()
  notice.token = (notice.token or 0) + 1
  local token = notice.token
  C_Timer.After(secs or 15, function() if notice.token == token then notice:Hide() end end)
end

-- Is this name (as mail and chat show it: "Name", "Name-Realm" or "Name Surname") one of your characters?
function ns.isAlt(who)
  if not who or not ns.db.chars then return false end
  local base, realm = strsplit("-", who)
  base = base:lower()
  for _, c in pairs(ns.db.chars) do
    if not realm or realm == c.realm:gsub("%s", "") or realm == c.realm then
      if base == c.name:lower() or (c.surname and base == (c.name .. " " .. c.surname):lower()) then return true end
    end
  end
  return false
end

ns.applyFns = {} -- run by ns.apply() after an option changes

function ns.setOpt(key, value)
  ns.db.opt = ns.db.opt or {}
  ns.db.opt[key] = value
  ns.apply()
end

function ns.apply()
  for _, fn in ipairs(ns.applyFns) do fn() end
end

-- Profiles: TUFDB.profiles[name] = options, TUFDB.profileOf["Name - Realm"] = that character's profile (new
-- characters: "Default"). ns.db.opt is the active profile's table; it isn't saved on its own (cleared at logout).
local function charKey() return (UnitName("player") or "?") .. " - " .. (GetRealmName() or "?") end

function ns.profile()
  local name = ns.db.profileOf and ns.db.profileOf[charKey()]
  return name and ns.db.profiles[name] and name or "Default"
end

function ns.profileNames()
  local list = {}
  for name in pairs(ns.db.profiles) do list[#list + 1] = name end
  table.sort(list)
  return list
end

-- Switches this character to profile name, made if new: empty (all defaults), or a copy of copyFrom's options.
function ns.setProfile(name, copyFrom)
  if not ns.db.profiles[name] then
    ns.db.profiles[name] = copyFrom and CopyTable(ns.db.profiles[copyFrom] or {}) or {}
  end
  ns.db.profileOf[charKey()] = name
  ns.db.opt = ns.db.profiles[name]
  ns.apply()
end

-- Deletes a profile (not Default); characters on it go back to Default.
function ns.deleteProfile(name)
  if name == "Default" then return end
  for char, p in pairs(ns.db.profileOf) do
    if p == name then ns.db.profileOf[char] = nil end
  end
  ns.db.profiles[name] = nil
  ns.setProfile(ns.profile())
end

local EXPORT_PREFIX = "TUF1:"

-- The active profile's options as text: CBOR, compressed, base64.
function ns.exportOptions()
  local E = C_EncodingUtil
  return EXPORT_PREFIX .. E.EncodeBase64(E.CompressString(E.SerializeCBOR(ns.db.opt or {})))
end

-- Replaces the active profile's options with an exported text. Pasted text is untrusted: only string keys with
-- a boolean, number, string or {numbers} value are kept, and a known option keeps only its default's type.
-- Returns the options taken, or nil and why not.
function ns.importOptions(text)
  local E = C_EncodingUtil
  text = strtrim(text or "")
  if text:sub(1, #EXPORT_PREFIX) ~= EXPORT_PREFIX then return nil, L["not a TUF export"] end
  local ok, data = pcall(function()
    return E.DeserializeCBOR(E.DecompressString(E.DecodeBase64(text:sub(#EXPORT_PREFIX + 1))))
  end)
  if not ok or type(data) ~= "table" then return nil, L["the text is damaged"] end
  local clean, n = {}, 0
  for k, v in pairs(data) do
    local t, default = type(v), ns.OPTION_DEFAULTS[k]
    local valid = type(k) == "string" and (t == "boolean" or t == "number" or t == "string" or t == "table")
    if valid and t == "table" then
      for i, x in pairs(v) do
        if type(i) ~= "number" or type(x) ~= "number" then valid = false end
      end
    end
    if valid and default ~= nil and type(default) ~= t then valid = false end
    if valid then
      clean[k] = v
      n = n + 1
    end
  end
  wipe(ns.db.opt)
  for k, v in pairs(clean) do ns.db.opt[k] = v end
  ns.apply()
  return n
end

function ns.msg(text)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffTUF|r: " .. L[text]) -- print() shows nothing on this client
end

-- Chat line only with the Debug option on.
function ns.debug(text)
  if ns.opt("debug") then ns.msg("|cff888888debug:|r " .. text) end
end

-- Theme ----------------------------------------------------------------------------------------------------------

-- r, g, b of a theme or option color ("accent" reads the option "color.accent").
function ns.color(name)
  local c = ns.opt("color." .. name) or { 1, 1, 1 }
  return c[1], c[2], c[3]
end

-- "|cffrrggbb" of a color, for text with color codes.
function ns.hex(name)
  local r, g, b = ns.color(name)
  return L["|cff%02x%02x%02x"]:format(r * 255 + 0.5, g * 255 + 0.5, b * 255 + 0.5)
end

local themed = setmetatable({}, { __mode = "k" }) -- flat box -> {role, a, win}
local accentTexts = setmetatable({}, { __mode = "k" }) -- gold labels, recolored when the accent changes
local titleTexts = setmetatable({}, { __mode = "k" })
local lastAccent = { ns.color("accent") }

local BORDER = { normal = "border", hover = "hover", accent = "accent" }
local function paintBorder(f)
  local state = f.tufBorder or "normal"
  if state == "none" then f:SetBackdropBorderColor(0, 0, 0, 0); return end
  local r, g, b = ns.color(BORDER[state] or "border")
  f:SetBackdropBorderColor(r, g, b, 1)
end

-- Border state of a flat box: "normal", "hover", "accent" (selected) or "none".
function ns.border(f, state)
  f.tufBorder = state
  paintBorder(f)
end

local function paint(f)
  local t = themed[f]
  local r, g, b = ns.color(t.role == "window" and "bg" or t.role)
  local a = t.win and ns.winOpt(t.win, "alpha") or t.a or 1
  f:SetBackdropColor(r, g, b, a)
  paintBorder(f)
end

-- Flat box with a 1 px border in the theme's colors. role: "window" (default), "button" (buttons, edit boxes),
-- "card" (tabs, cards, popups) or "bar" (bars, sliders, icon boxes); a: background alpha (default 1).
function ns.flat(f, role, a)
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  themed[f] = { role = role or "window", a = a }
  paint(f)
end

-- A window's background: its alpha follows that window's background opacity option (ns.winOpt(key, "alpha")).
function ns.windowBg(f, key)
  if not themed[f] then ns.flat(f) end
  themed[f].win = key
  paint(f)
end

local GOLD_TEMPLATES = { GameFontNormal = true, GameFontNormalSmall = true, GameFontNormalLarge = true,
  GameFontNormalHuge = true, GameFontNormalMed3 = true }

function ns.text(parent, template, size)
  template = template or "GameFontHighlightSmall"
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  if size then
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
  end
  if GOLD_TEMPLATES[template] then
    accentTexts[fs] = true
    fs:SetTextColor(ns.color("accent"))
  end
  return fs
end

-- A window title: drawn in the theme's title color.
function ns.title(fs)
  titleTexts[fs] = true
  fs:SetTextColor(ns.color("title"))
  return fs
end

local function near(a, b) return math.abs(a - b) < 0.01 end

function ns.applyTheme()
  for f in pairs(themed) do paint(f) end
  local r, g, b = ns.color("accent")
  if not (near(r, lastAccent[1]) and near(g, lastAccent[2]) and near(b, lastAccent[3])) then
    for fs in pairs(accentTexts) do
      local cr, cg, cb = fs:GetTextColor()
      -- only labels still in the old accent (a selected tab or a white name was set on purpose)
      if near(cr, lastAccent[1]) and near(cg, lastAccent[2]) and near(cb, lastAccent[3]) then fs:SetTextColor(r, g, b) end
    end
    lastAccent = { r, g, b }
  end
  for fs in pairs(titleTexts) do fs:SetTextColor(ns.color("title")) end
end

-- Item quality color (r, g, b); grey for none.
function ns.qualityColor(q)
  local c = q and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  return 0.3, 0.3, 0.3
end

-- Small flat button with a centered label. ns.select(b, on) keeps its border in the accent color.
function ns.button(parent, label, w, h, onClick)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  ns.flat(b, "button")
  b:SetSize(w, h or 20)
  b.text = ns.text(b, "GameFontNormalSmall")
  b.text:SetPoint("CENTER")
  b.text:SetText(L[label])
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self) ns.border(self, "hover") end)
  b:SetScript("OnLeave", function(self) ns.border(self, self.tufSelected and "accent" or "normal") end)
  return b
end

function ns.select(b, on)
  b.tufSelected = on or nil
  ns.border(b, on and "accent" or "normal")
end

-- Flat close button for the top right corner; onClick defaults to hiding parent.
function ns.closeButton(parent, onClick)
  local b = ns.button(parent, "", 20, 20, onClick or function() parent:Hide() end)
  b:SetPoint("TOPRIGHT", -4, -4)
  -- the X is two crossed lines, so it sits exactly in the middle (a font "x" sits low)
  for _, angle in ipairs({ 45, -45 }) do
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.85, 0.85, 0.85, 1)
    line:SetSize(12, 2)
    line:SetPoint("CENTER")
    line:SetRotation(math.rad(angle))
  end
  return b
end

-- Thin horizontal bar (reputation, skills, PvP rank).
function ns.bar(parent)
  local bar = CreateFrame("StatusBar", nil, parent, "BackdropTemplate")
  ns.flat(bar, "bar")
  bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
  bar.text = ns.text(bar, "GameFontHighlightSmall")
  bar.text:SetPoint("CENTER")
  return bar
end

-- One-line edit box in the flat style, with a grey hint while empty; onChange(text) as you type.
function ns.editBox(parent, w, hintText, onChange)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  ns.flat(e, "button")
  e:SetSize(w or 100, 20)
  e:SetAutoFocus(false)
  e:SetFontObject("ChatFontNormal")
  e:SetTextInsets(6, 6, 0, 0)
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  if hintText then
    e.hint = ns.text(e, "GameFontDisableSmall")
    e.hint:SetPoint("LEFT", 6, 0)
    e.hint:SetText(L[hintText])
  end
  if onChange then
    e:SetScript("OnTextChanged", function(self)
      local text = strtrim(self:GetText() or "")
      if self.hint then self.hint:SetShown(text == "") end
      onChange(text:lower())
    end)
  end
  return e
end

-- Scroll bar thumb that can be dragged: a Button w px wide, its bar 4 px on the right side. travel(): pixels it
-- can move; get(): its position 0..1; set(frac) scrolls there. thumb.paint() recolors it (hover / dragging).
function ns.thumb(parent, w, travel, get, set)
  local t = CreateFrame("Button", nil, parent)
  t:SetWidth(w)
  t:SetFrameLevel(parent:GetFrameLevel() + 10)
  local bar = t:CreateTexture(nil, "OVERLAY")
  bar:SetPoint("TOPRIGHT")
  bar:SetPoint("BOTTOMRIGHT")
  bar:SetWidth(4)
  function t.paint()
    bar:SetColorTexture(ns.color((t.over or t.dragging) and "accent" or "hover"))
    bar:SetAlpha((t.over or t.dragging) and 1 or 0.7)
  end
  local function cursorY() return select(2, GetCursorPosition()) / t:GetEffectiveScale() end
  local function stop()
    t.dragging = nil
    t:SetScript("OnUpdate", nil)
    t.paint()
  end
  t:SetScript("OnMouseDown", function(_, button)
    if button ~= "LeftButton" then return end
    local y0, f0 = cursorY(), get()
    t.dragging = true
    t.paint()
    t:SetScript("OnUpdate", function()
      local room = travel()
      if room > 0 then set(math.max(0, math.min(1, f0 + (y0 - cursorY()) / room))) end
    end)
  end)
  t:SetScript("OnMouseUp", stop)
  t:SetScript("OnHide", stop)
  t:SetScript("OnEnter", function() t.over = true; t.paint() end)
  t:SetScript("OnLeave", function() t.over = nil; t.paint() end)
  t.paint()
  return t
end

-- Esc closes f (and only f: not the other windows Esc closes, as UISpecialFrames would); Enter calls onEnter.
-- In combat the key can't be kept from the game, so there Esc also reaches it.
local function escapeKeys(f, onEnter)
  f:EnableKeyboard(true)
  f:SetScript("OnShow", function(self) if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end end)
  f:SetScript("OnKeyDown", function(self, key)
    local mine = key == "ESCAPE" or (key == "ENTER" and onEnter ~= nil)
    if not InCombatLockdown() then self:SetPropagateKeyboardInput(not mine) end
    if key == "ESCAPE" then self:Hide() elseif mine then onEnter() end
  end)
end

-- Confirmation in the TUF look; one at a time (a new question replaces the old one). onAccept() runs on
-- Accept or Enter. opts: accept (button label), edit (an edit box: onAccept(text)), text (its starting text,
-- selected, e.g. a string to copy), maxLetters.
local dialog
function ns.confirm(text, onAccept, opts)
  opts = opts or {}
  if not dialog then
    local d = CreateFrame("Frame", "TUFDialog", UIParent, "BackdropTemplate")
    dialog = d
    ns.flat(d, "window", 0.97)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:SetToplevel(true)
    d:SetWidth(360)
    d:SetPoint("TOP", 0, -180)
    d:EnableMouse(true)
    d:Hide()
    d.text = ns.text(d, "GameFontHighlight")
    d.text:SetPoint("TOP", 0, -20)
    d.text:SetWidth(320)
    d.edit = ns.editBox(d, 240)
    d.edit:SetPoint("TOP", d.text, "BOTTOM", 0, -12)
    function d.accept()
      local run, value = d.onAccept, strtrim(d.edit:GetText() or "")
      d:Hide()
      if run then run(value) end
    end
    d.edit:SetScript("OnEnterPressed", d.accept)
    d.edit:SetScript("OnEscapePressed", function() d:Hide() end)
    d.yes = ns.button(d, ACCEPT or "Accept", 120, 22, d.accept)
    d.yes:SetPoint("BOTTOMRIGHT", d, "BOTTOM", -4, 14)
    ns.select(d.yes, true)
    d.no = ns.button(d, CANCEL or "Cancel", 120, 22, function() d:Hide() end)
    d.no:SetPoint("BOTTOMLEFT", d, "BOTTOM", 4, 14)
    escapeKeys(d, d.accept)
    d:HookScript("OnShow", function() PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end)
  end
  local d = dialog
  d.onAccept = onAccept
  d.text:SetText(L[text])
  d.yes.text:SetText(L[opts.accept or ACCEPT or "Accept"])
  d.edit:SetShown(opts.edit and true or false)
  d.edit:SetMaxLetters(opts.maxLetters or 0)
  d.edit:SetText(opts.text or "")
  d:SetHeight(20 + d.text:GetStringHeight() + (opts.edit and 32 or 0) + 18 + 22 + 14)
  d:Hide()
  d:Show()
  if opts.edit then
    d.edit:SetFocus()
    d.edit:HighlightText()
  end
end

-- Menu in the TUF look, under owner (atCursor: at the mouse, for right-click menus). items:
-- { {text, func, checked = function, title = true, disabled = true}, ... }. Clicking owner again, an item, outside
-- the menu or Esc closes it. Long menus scroll.
local menu
local MENU_ROW, MENU_ROWS = 20, 20
function ns.menu(owner, items, atCursor)
  if not menu then
    local m = CreateFrame("Frame", "TUFMenu", UIParent, "BackdropTemplate")
    menu = m
    ns.flat(m, "card")
    m:SetFrameStrata("FULLSCREEN_DIALOG")
    m:SetToplevel(true)
    m:SetClampedToScreen(true)
    m:EnableMouse(true)
    m:Hide()
    m.measure = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m.measure:Hide()
    m.list = ns.list(m, MENU_ROW, function(row)
      row.check = row:CreateTexture(nil, "ARTWORK")
      row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
      row.check:SetDesaturated(true)
      row.check:SetSize(18, 18)
      row.check:SetPoint("LEFT", 2, 0)
      row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      row.text:SetPoint("LEFT", 22, 0)
      row.text:SetPoint("RIGHT", -4, 0)
      row.text:SetJustifyH("LEFT")
      row.text:SetWordWrap(false)
      row:SetScript("OnClick", function(self)
        local it = self.item
        if not it or it.title or it.disabled then return end
        m:Hide()
        if it.func then it.func() end
      end)
    end, function(row, it)
      row.text:SetText(L[it.text])
      if it.title then row.text:SetTextColor(ns.color("accent"))
      elseif it.disabled then row.text:SetTextColor(0.5, 0.5, 0.5)
      else row.text:SetTextColor(1, 1, 1) end
      row.check:SetVertexColor(ns.color("accent"))
      row.check:SetShown(it.checked ~= nil and it.checked() and true or false)
      row:GetHighlightTexture():SetAlpha((it.title or it.disabled) and 0 or 1)
    end)
    m.list:SetPoint("TOPLEFT", 4, -4)
    m.list:SetPoint("BOTTOMRIGHT", -4, 4)
    escapeKeys(m)
    m:HookScript("OnShow", function() m:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    m:SetScript("OnHide", function() m:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    m:SetScript("OnEvent", function()
      if not m:IsMouseOver() and not (m.owner and m.owner:IsMouseOver()) then m:Hide() end
    end)
  end
  local m = menu
  if m:IsShown() and m.owner == owner then -- the button that opened it: close
    m:Hide()
    return
  end
  m.owner = owner
  local w = atCursor and 0 or owner:GetWidth()
  for _, it in ipairs(items) do
    m.measure:SetText(L[it.text])
    w = math.max(w, m.measure:GetStringWidth() + 40)
  end
  m:SetSize(math.min(w, 400), math.min(#items, MENU_ROWS) * MENU_ROW + 8)
  m:ClearAllPoints()
  if atCursor then
    local x, y = GetCursorPosition()
    local s = UIParent:GetEffectiveScale()
    m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
  else
    m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  end
  m.list.offset = 0
  m.list.set(items)
  m:Show()
end

-- Builds a menu like MenuUtil.CreateContextMenu (root:CreateTitle, root:CreateButton(...):SetEnabled), in our look.
function ns.contextMenu(owner, build, atCursor)
  local items, root = {}, {}
  function root.CreateTitle(_, text) items[#items + 1] = { text = text, title = true } end
  function root.CreateButton(_, text, func)
    local it = { text = text, func = func }
    items[#items + 1] = it
    return { SetEnabled = function(_, on) it.disabled = not on or nil end }
  end
  build(owner, root)
  ns.menu(owner, items, atCursor)
end

-- Scrolling list: rows of rowH px filling the box (rowH may be a function, read on every redraw, so a row height
-- option applies at once); init(row) once per row, draw(row, item) per shown item. box:set(items) shows a new list;
-- the mouse wheel scrolls. template (optional): the rows' template ("SecureActionButtonTemplate"): such a list
-- can't redraw in combat (it stays as it was; redraw again after combat).
function ns.list(parent, rowH, init, draw, template)
  local box = CreateFrame("Frame", nil, parent)
  box.secure = template ~= nil
  box.rows, box.items, box.offset, box.maxOffset, box.travel = {}, {}, 0, 0, 0
  local thumb = ns.thumb(box, 8, function() return box.travel end,
    function() return box.maxOffset > 0 and box.offset / box.maxOffset or 0 end,
    function(frac)
      box.offset = math.floor(frac * box.maxOffset + 0.5)
      box.redraw()
    end)

  function box.redraw()
    if box.secure and InCombatLockdown() then return end
    local rh = type(rowH) == "function" and rowH() or rowH
    -- + 0.01: a box sized to exactly n rows can come back a hair short (UI scale); plain floor lost the last row
    local n = math.max(0, math.floor(box:GetHeight() / rh + 0.01))
    local maxOffset = math.max(0, #box.items - n)
    box.offset = math.max(0, math.min(box.offset, maxOffset))
    for i = 1, n do
      local row = box.rows[i]
      if not row then
        row = CreateFrame("Button", nil, box, template)
        -- Secure rows act on the mouse release (they register Up clicks); nil would follow the
        -- ActionButtonUseKeyDown CVar and, when it's on, ignore every release
        if template then row:SetAttribute("useOnKeyDown", false) end
        row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
        row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.06)
        init(row)
        box.rows[i] = row
      end
      row:SetHeight(rh)
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * rh)
      row:SetPoint("TOPRIGHT", -8, -(i - 1) * rh)
      local item = box.items[i + box.offset]
      row.item = item
      row:SetShown(item ~= nil)
      if item then draw(row, item) end
    end
    for i = n + 1, #box.rows do box.rows[i]:Hide() end
    box.maxOffset = maxOffset
    thumb:SetShown(maxOffset > 0)
    if maxOffset > 0 then
      local h = box:GetHeight()
      local th = math.max(20, h * n / #box.items)
      box.travel = h - th
      thumb:SetHeight(th)
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPRIGHT", 0, -(h - th) * box.offset / maxOffset)
      thumb.paint()
    end
  end

  function box.set(items)
    box.items = items
    box.redraw()
  end

  box:EnableMouseWheel(true)
  box:SetScript("OnMouseWheel", function(_, delta)
    box.offset = box.offset - delta * 3
    box.redraw()
  end)
  box:SetScript("OnSizeChanged", box.redraw)
  return box
end

-- Windows ----------------------------------------------------------------------------------------------------------
-- ns.window(key, def) registers a window. def: label (settings window), frames (scaled and faded with the
-- window's options), blizzard (Blizzard's own frames: global size and transparency don't apply, only their own
-- override), on (returns whether its module is on: own settings apply only then), place (puts it on its default
-- spot; Reset position), esc (frame name closed by Esc).

ns.windows = {}
ns.windowOrder = {}

function ns.window(key, def)
  def.frames = def.frames or {}
  ns.windows[key] = def
  ns.windowOrder[#ns.windowOrder + 1] = key
  return def
end

-- A window option ("scale", "alpha", "windowAlpha", "lock"): the window's own value when its override is on,
-- else the global one (Blizzard's frames keep 100% size and no transparency).
-- A window's own settings count only while its module is on (def.on, if any).
local function ownOn(key)
  local w = ns.windows[key]
  return ns.opt("own." .. key) and (not (w and w.on) or w.on())
end

function ns.winOpt(key, name)
  if ownOn(key) then
    local v = ns.opt(name .. "." .. key)
    if v ~= nil then return v end
  end
  local w = ns.windows[key]
  if w and w.blizzard and (name == "scale" or name == "windowAlpha") then return 1 end
  return ns.opt(name)
end

-- Drag f by handle (default f itself) unless locked; the spot is saved in ns.db.positions[key].
-- ns.placeSaved(f, key) puts f there again and says whether there was one. For windows that Blizzard places
-- (gossip, quest, merchant), call it on show, a frame later, after Blizzard's own placing.
-- f.canDrag (optional): returns false to refuse a drag. f.onMoved (optional): called after a drag.
function ns.movable(f, key, handle)
  handle = handle or f
  f:SetMovable(true)
  f:SetClampedToScreen(ns.opt("clamp"))
  handle:EnableMouse(true)
  handle:RegisterForDrag("LeftButton")
  handle:SetScript("OnDragStart", function()
    if ns.winOpt(key, "lock") or (f.canDrag and not f.canDrag()) then return end
    f.tufMoving = true
    f:StartMoving()
  end)
  handle:SetScript("OnDragStop", function()
    if not f.tufMoving then return end
    f.tufMoving = nil
    f:StopMovingOrSizing()
    local point, _, _, x, y = f:GetPoint()
    ns.db.positions = ns.db.positions or {}
    ns.db.positions[key] = { point, x, y }
    if f.onMoved then f.onMoved() end
  end)
end

-- The frame type's own SetPoint, past per-frame hooks: MoveAny hooks Blizzard windows' SetPoint (gossip, taxi...)
-- and snaps them back to its own saved spot on every call.
local rawSetPoint = getmetatable(UIParent).__index.SetPoint
function ns.setPoint(f, ...) rawSetPoint(f, ...) end

function ns.placeSaved(f, key)
  local p = ns.db.positions and ns.db.positions[key]
  if not p then return false end
  f:ClearAllPoints()
  ns.setPoint(f, p[1], UIParent, p[1], p[2], p[3])
  return true
end

-- Forget a window's saved spot and put it back on its default one; no key: every window.
function ns.resetPosition(key)
  ns.db.positions = ns.db.positions or {}
  for _, k in ipairs(ns.windowOrder) do
    if not key or k == key then
      ns.db.positions[k] = nil
      local w = ns.windows[k]
      if w.place then w.place() end
    end
  end
end

-- Esc closes these frames (by name) while the escClose option is on.
local function setEsc(name, on)
  for i = #UISpecialFrames, 1, -1 do
    if UISpecialFrames[i] == name then
      if on then return end
      table.remove(UISpecialFrames, i)
    end
  end
  if on then tinsert(UISpecialFrames, name) end
end

local function applyWindows()
  for _, key in ipairs(ns.windowOrder) do
    local w = ns.windows[key]
    -- Blizzard's frames are only touched while their override is on (and once more to undo it), so another
    -- addon's size for them (MoveAny...) stays
    local touch = not w.blizzard or ownOn(key) or w.touched
    if w.blizzard then w.touched = ownOn(key) end
    for _, f in ipairs(touch and w.frames or {}) do
      f:SetScale(ns.winOpt(key, "scale"))
      f:SetAlpha(ns.winOpt(key, "windowAlpha"))
      if not w.blizzard then
        f:SetFrameStrata(ns.opt("strata"))
        f:SetClampedToScreen(ns.opt("clamp"))
      end
    end
    if w.esc then setEsc(w.esc, ns.opt("escClose")) end
    if w.apply then w.apply() end
  end
end

-- Window -------------------------------------------------------------------------------------------------------

local frame = CreateFrame("Frame", "TUFFrame", UIParent, "BackdropTemplate")
ns.frame = frame
frame:SetSize(WIDTH, HEIGHT)
frame:SetPoint("CENTER", -200, 40)
frame:SetFrameStrata("HIGH")
frame:SetToplevel(true)
frame:Hide()
ns.flat(frame)
ns.windowBg(frame, "character")
ns.movable(frame, "character")
ns.window("character", { label = "Character window", frames = { frame }, esc = "TUFFrame",
  place = function()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", -200, 40)
  end })

frame.title = ns.title(ns.text(frame, "GameFontNormal"))
frame.title:SetPoint("TOP", 0, -8)

ns.closeButton(frame)

function ns.setTitle(text) frame.title:SetText(L[text]) end

-- Tabs ---------------------------------------------------------------------------------------------------------

ns.tabs = {}
local current

-- Character is always on; the others follow their "tab.<name>" option.
function ns.tabOn(tab)
  return tab ~= nil and (tab.name == "Character" or ns.opt("tab." .. tab.name) ~= false)
end

-- name: tab label; build(panel) once on first show; refresh(panel) on every show and on ns.refresh().
function ns.addTab(name, build, refresh)
  local panel = CreateFrame("Frame", nil, frame)
  panel:SetPoint("TOPLEFT", 0, -26)
  panel:SetPoint("BOTTOMRIGHT")
  panel:Hide()
  local tab = { name = name, panel = panel, build = build, refresh = refresh }
  local i = #ns.tabs + 1
  ns.tabs[i] = tab

  local b = CreateFrame("Button", nil, frame, "BackdropTemplate")
  tab.button = b
  b:SetHeight(24)
  ns.flat(b, "card", 0.95)
  b.label = ns.text(b, "GameFontNormalSmall")
  b.label:SetPoint("CENTER")
  b.label:SetText(L[name])
  b:SetScript("OnClick", function() ns.show(i) end)
  b:SetScript("OnEnter", function() if current ~= i then b.label:SetTextColor(ns.color("title")) end end)
  b:SetScript("OnLeave", function() if current ~= i then b.label:SetTextColor(ns.color("accent")) end end)

  ns.layoutTabs()
  return tab
end

-- Shown tabs fill the width under the window; each gets its label's width plus an equal share of the space left,
-- so long labels (Reputation, Statistics) fit inside their tab.
function ns.layoutTabs()
  local shown, textW = {}, 0
  for _, t in ipairs(ns.tabs) do
    local on = ns.tabOn(t)
    t.button:SetShown(on)
    if on then
      shown[#shown + 1] = t
      textW = textW + t.button.label:GetStringWidth()
    end
  end
  local n = #shown
  local pad = (WIDTH - (n - 1) * 2 - textW) / math.max(n, 1)
  local x = 0
  for _, t in ipairs(shown) do
    local w = t.button.label:GetStringWidth() + pad
    t.button:SetWidth(w)
    t.button:ClearAllPoints()
    t.button:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", x, -2)
    x = x + w + 2
  end
end

local function refreshTab(tab)
  if tab.refresh then tab.refresh(tab.panel) end
end

function ns.show(i)
  i = i or current or ns.db.tab or 1
  if not ns.tabOn(ns.tabs[i]) then i = 1 end -- turned off: the Character tab
  local tab = ns.tabs[i]
  if not tab then return end
  if not tab.built then
    tab.built = true
    if tab.build then tab.build(tab.panel) end
  end
  for k, t in ipairs(ns.tabs) do
    t.panel:SetShown(k == i)
    if k == i then
      t.button.label:SetTextColor(ns.color("title"))
      ns.border(t.button, "hover")
    else
      t.button.label:SetTextColor(ns.color("accent"))
      ns.border(t.button, "normal")
    end
  end
  current = i
  ns.db.tab = i
  ns.layoutTabs() -- label widths are only exact once the font has loaded
  frame:Show()
  refreshTab(tab)
end

function ns.toggle(i)
  if frame:IsShown() and (not i or i == current) then
    frame:Hide()
  else
    ns.show(i)
  end
end

-- Redraw the open tab; many events can arrive at once, so it waits a moment and draws once.
local pending = false
function ns.refresh()
  if pending or not frame:IsShown() then return end
  pending = true
  C_Timer.After(0.1, function()
    pending = false
    if frame:IsShown() and current then refreshTab(ns.tabs[current]) end
  end)
end

-- Redraw a tab when any of these events fire while it is open.
function ns.watch(tab, ...)
  local f = CreateFrame("Frame")
  for _, e in ipairs({ ... }) do f:RegisterEvent(e) end
  f:SetScript("OnEvent", function() if tab.panel:IsVisible() then ns.refresh() end end)
end

function ns.tabIndex(name)
  for i, t in ipairs(ns.tabs) do
    if t.name == name then return i end
  end
end

-- Key bindings ---------------------------------------------------------------------------------------------------
-- The keys bound to Blizzard's character / reputation / currency / PvP windows click our hidden buttons instead,
-- each only while its option and its tab are on (else that key opens Blizzard's window as usual).

local BINDINGS = {
  TOGGLECHARACTER0 = { "Character", "char.bindChar" },
  TOGGLECHARACTER2 = { "Reputation", "char.bindRep" },
  TOGGLECURRENCY = { "Currency", "char.bindCurrency" },
  TOGGLECHARACTER4 = { "PvP", "char.bindPvP" },
}

local function bindingOn(def)
  return ns.opt("replaceCharacter") and ns.opt(def[2]) and ns.tabOn(ns.tabs[ns.tabIndex(def[1])])
end

local owner = CreateFrame("Frame")
local bound -- what we bound last time; setting overrides can fire UPDATE_BINDINGS again
local function bindKeys()
  local keys = {}
  for binding, def in pairs(BINDINGS) do
    if bindingOn(def) then keys[#keys + 1] = binding .. "=" .. table.concat({ GetBindingKey(binding) }, ",") end
  end
  table.sort(keys)
  keys = table.concat(keys, ";") .. ns.opt("char.cOpens")
  if keys == bound then return end
  if InCombatLockdown() then
    owner:RegisterEvent("PLAYER_REGEN_ENABLED") -- override bindings can't change in combat
    return
  end
  bound = keys
  ClearOverrideBindings(owner)
  for binding, def in pairs(BINDINGS) do
    if bindingOn(def) then
      local tabName = def[1]
      local name = "TUFToggle" .. tabName
      local b = _G[name] or CreateFrame("Button", name, UIParent)
      b:SetScript("OnClick", function()
        if tabName == "Character" and ns.opt("char.cOpens") == "last" then ns.toggle() else ns.toggle(ns.tabIndex(tabName)) end
      end)
      for _, key in ipairs({ GetBindingKey(binding) }) do
        SetOverrideBindingClick(owner, false, key, name)
      end
    end
  end
end

-- Character button on the menu bar: an invisible button of ours on top of it opens this window instead.
-- Blizzard's button itself is not changed (no taint).
local function coverMenuButton()
  local mb = CharacterMicroButton
  if not mb or _G.TUFMenuCover then return end
  local cover = CreateFrame("Button", "TUFMenuCover", mb)
  cover:SetAllPoints(mb)
  cover:SetFrameLevel(mb:GetFrameLevel() + 5)
  cover:SetScript("OnClick", function() ns.toggle(ns.tabIndex("Character")) end)
  cover:SetScript("OnEnter", function(self)
    mb:LockHighlight()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(MicroButtonTooltipText and MicroButtonTooltipText(CHARACTER_BUTTON, "TOGGLECHARACTER0")
      or CHARACTER_BUTTON or "Character Info", 1, 1, 1)
    GameTooltip:Show()
  end)
  cover:SetScript("OnLeave", function()
    mb:UnlockHighlight()
    GameTooltip:Hide()
  end)
end

-- The game itself also opens Blizzard's character window (armor / repair kits wait for you to click a gear
-- slot; the reputation bar; ...). Swap it for ours, on the matching tab (if that tab is on). Next frame, so
-- Blizzard's ShowUIPanel finishes first.
local BLIZZARD_PAGES = { ReputationFrame = "Reputation", TokenFrame = "Currency", PVPRankFrame = "PvP",
  SkillsFrame = "Skills" }
local function hookCharacterFrame()
  if not CharacterFrame then return end
  CharacterFrame:HookScript("OnShow", function()
    if not (ns.opt("replaceCharacter") and ns.opt("char.catch")) then return end
    local tabName = "Character"
    for frameName, name in pairs(BLIZZARD_PAGES) do
      if _G[frameName] and _G[frameName]:IsShown() then tabName = name end
    end
    if not ns.tabOn(ns.tabs[ns.tabIndex(tabName)]) then return end -- that tab is off: Blizzard's window stays
    C_Timer.After(0, function()
      if CharacterFrame:IsShown() then HideUIPanel(CharacterFrame) end
      ns.show(ns.tabIndex(tabName))
    end)
  end)
end

-- Saved spots from before the window registry, moved into ns.db.positions.
local OLD_POSITIONS = { pos = "character", profPos = "professions", trainerPos = "trainer", guildPos = "guild",
  bankPos = "bank" }

owner:RegisterEvent("ADDON_LOADED")
owner:RegisterEvent("PLAYER_LOGIN")
owner:RegisterEvent("PLAYER_LOGOUT")
owner:RegisterEvent("UPDATE_BINDINGS")
owner:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= addonName then return end
    TUFDB = TUFDB or {}
    for k, v in pairs(DEFAULTS) do
      if TUFDB[k] == nil then TUFDB[k] = v end
    end
    ns.db = TUFDB
    ns.db.profiles = ns.db.profiles or { Default = ns.db.opt or {} } -- the old single set becomes Default
    ns.db.profiles.Default = ns.db.profiles.Default or {}
    ns.db.profileOf = ns.db.profileOf or {}
    ns.db.opt = ns.db.profiles[ns.profile()]
    ns.db.positions = ns.db.positions or {}
    for old, key in pairs(OLD_POSITIONS) do
      if ns.db[old] then
        ns.db.positions[key] = ns.db.positions[key] or ns.db[old]
        ns.db[old] = nil
      end
    end
    ns.placeSaved(frame, "character")
    return
  end
  if event == "PLAYER_LOGOUT" then
    ns.db.opt = nil -- saved in ns.db.profiles; a second reference would be saved as a second copy
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then owner:UnregisterEvent("PLAYER_REGEN_ENABLED") end
  if event == "PLAYER_LOGIN" then
    ns.saveChar()
    coverMenuButton()
    hookCharacterFrame()
    ns.apply()
  end
  bindKeys()
end)

-- Options that change every window and the theme; the other files add their own to ns.applyFns.
table.insert(ns.applyFns, function()
  ns.applyTheme()
  applyWindows()
  ns.layoutTabs()
  if current and not ns.tabOn(ns.tabs[current]) and frame:IsShown() then ns.show(1) end
  if TUFMenuCover then TUFMenuCover:SetShown(ns.opt("replaceCharacter") and ns.opt("char.menuCover")) end
  bindKeys()
  ns.refresh()
end)

SLASH_TUF1 = "/tuf"
SlashCmdList.TUF = function(msg)
  msg = strtrim(msg or ""):lower()
  if msg == "" or msg == "settings" then
    ns.openSettings()
  elseif msg == "quests" then
    ns.toggleQuests()
  elseif msg == "test" then
    ns.testCooldownAlarm()
  elseif msg == "cd" or msg:find("^cd ") then
    ns.cooldownCommand(strtrim(msg:sub(3)))
  else
    ns.toggle()
  end
end
