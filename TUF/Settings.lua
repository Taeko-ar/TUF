-- Settings window (/tuf, or the Settings button on the Statistics tab), laid out like Blizzard's Options:
-- the modules in groups on the left, the open module's options on the right, one per row (label, then its control
-- in a column), under section headings. Every change applies at once and is saved in TUFDB.opt (defaults
-- in ns.OPTION_DEFAULTS, Core.lua); options marked "reload" take effect after /reload. Search filters the modules.

local _, ns = ...
local L = ns.L

local W, H = 900, 660
local NAV_W = 190
local CONTENT_W = W - 12 - NAV_W - 14 - 14 - 14 -- right area minus the scroll bar
local LABEL_X = 16 -- labels
local INDENT = 20 -- sub-options (they depend on the option above)
local CONTROL_X = 340 -- checkboxes, sliders, menus, swatches
local CONTROL_W = 220
local ROW_H = 30

local f = CreateFrame("Frame", "TUFSettingsFrame", UIParent, "BackdropTemplate")
f:SetSize(W, H)
f:SetPoint("CENTER")
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:Hide()
-- Same layer as the other TUF windows, so a click brings whichever is clicked to the front
f:HookScript("OnShow", function() f:SetFrameStrata(ns.opt("strata")) end)
ns.flat(f, "window", 0.97)
ns.movable(f, "settings")
tinsert(UISpecialFrames, "TUFSettingsFrame")
ns.window("settings", { label = "Settings window", place = function()
  f:ClearAllPoints()
  f:SetPoint("CENTER")
end })

local title = ns.title(ns.text(f, "GameFontNormalLarge"))
title:SetText(L["TUF Settings"])
-- the close button stays where every TUF window has it (same X as the character window); the title and the
-- search box are centered on it
local closeX = ns.closeButton(f)
closeX:SetPoint("TOPRIGHT", -10, -10) -- 6 px more room at the top than the other windows
title:SetPoint("LEFT", f, "TOPLEFT", 16, -20)

-- Controls -------------------------------------------------------------------------------------------------------

local pages, current = {}, nil
local needsReload = false
local footer -- reload notice, made below

local function tooltip(owner, label, tip)
  owner:SetScript("OnEnter", function(self)
    if not tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L[label], 1, 1, 1)
    local r, g, b = ns.color("accent")
    GameTooltip:AddLine(L[tip], r, g, b, true)
    GameTooltip:Show()
  end)
  owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function plain(v) return tostring(v) end
local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end
local function px(v) return v .. " px" end
local function secs(v) return v .. " s" end
local function mins(v) return v .. " min" end
local function orDefault(v) return v == 0 and "Default" or tostring(v) end
local function orAuto(v) return v == 0 and "Auto" or tostring(v) end

local Page = {}
Page.__index = Page

-- group: heading in the module list; desc: grey line under the page title
local function newPage(group, name, desc)
  local p = setmetatable({ group = group, name = name, desc = desc, y = 0, keys = {}, refreshers = {},
    search = (name .. " " .. (desc or "") .. " " .. L[name] .. " " .. L[desc or ""]):lower(), build = {} }, Page)
  pages[#pages + 1] = p
  return p
end

function Page:add(fn) self.build[#self.build + 1] = fn end
function Page:index(...)
  for _, s in ipairs({ ... }) do self.search = self.search .. " " .. s:lower() .. " " .. L[s]:lower() end
end

local function depOn(dep)
  if dep == nil then return true end
  if type(dep) == "function" then return dep() end
  return ns.opt(dep) and true or false
end

-- A row greys out while its dep (option key or function) is off; its tooltip still shows.
function Page:watch(frame, opts, refresh)
  self.refreshers[#self.refreshers + 1] = function()
    local on = depOn(opts.dep)
    frame:SetAlpha(on and 1 or 0.4)
    if frame.SetEnabled then frame:SetEnabled(on) end
    if refresh then refresh(on) end
  end
end

local function getter(key, opts) return opts.get or function() return ns.opt(key) end end
local function setter(key, opts)
  return function(v)
    if opts.reload then
      needsReload = true
      footer.update()
    end
    ns.setOpt(key, v)
  end
end

-- One option's row: its label on the left (indented for a sub-option: opts.sub, or a dep on the option heading
-- this section's group), its control at CONTROL_X. Hover lights the row and shows the tooltip.
function Page:newRow(parent, label, tip, opts)
  local indent = (opts.sub or (opts.dep ~= nil and opts.dep == self.parentKey)) and INDENT or 0
  local row = CreateFrame("Button", nil, parent)
  row:SetPoint("TOPLEFT", 0, self.y)
  row:SetWidth(CONTENT_W)
  row:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  row:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.04)
  local text = ns.text(row, "GameFontNormal")
  text:SetPoint("LEFT", LABEL_X + indent, 0)
  text:SetWidth(CONTROL_X - LABEL_X - indent - 16)
  text:SetJustifyH("LEFT")
  text:SetText(L[label] .. (opts.reload and "  |cffff8000(" .. L["reload"] .. ")|r" or ""))
  local h = math.max(ROW_H, text:GetStringHeight() + 12)
  row:SetHeight(h)
  self.y = self.y - h
  tooltip(row, label, tip)
  return row, indent
end

-- Section heading.
function Page:header(text)
  self:index(text)
  self:add(function(parent)
    self.parentKey = nil
    self.y = self.y - (self.y == 0 and 2 or 18)
    local h = ns.title(ns.text(parent, "GameFontHighlightLarge"))
    h:SetPoint("TOPLEFT", 4, self.y)
    h:SetText(L[text])
    self.y = self.y - 26
  end)
end

function Page:note(text)
  self:index(text)
  self:add(function(parent)
    local t = ns.text(parent, "GameFontDisableSmall")
    t:SetPoint("TOPLEFT", LABEL_X, self.y - 6)
    t:SetWidth(CONTENT_W - 2 * LABEL_X)
    t:SetJustifyH("LEFT")
    t:SetText(L[text])
    self.y = self.y - t:GetStringHeight() - 14
  end)
end

-- Checkbox. opts: dep (greyed while off), sub (indented), reload, get / set (other than the option itself).
-- A checkbox that isn't indented heads the rows after it: those that depend on it are indented under it.
function Page:check(key, label, tip, opts)
  opts = opts or {}
  if key then self.keys[#self.keys + 1] = key end
  self:index(label, tip or "")
  self:add(function(parent)
    local row, indent = self:newRow(parent, label, tip, opts)
    if indent == 0 then self.parentKey = key end
    local box = CreateFrame("Frame", nil, row, "BackdropTemplate")
    ns.flat(box, "button")
    box:SetSize(20, 20)
    box:SetPoint("LEFT", CONTROL_X, 0)
    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    mark:SetDesaturated(true)
    mark:SetSize(26, 26)
    mark:SetPoint("CENTER", 1, 0)
    local get, set = getter(key, opts), opts.set or setter(key, opts)
    row:SetScript("OnClick", function() set(not get()) end)
    row:HookScript("OnEnter", function() ns.border(box, "hover") end)
    row:HookScript("OnLeave", function() ns.border(box, "normal") end)
    self:watch(row, opts, function()
      mark:SetVertexColor(ns.color("accent"))
      mark:SetShown(get() and true or false)
    end)
  end)
end

-- Slider for a number option; fmt turns the value into its label. Drag or click the bar.
function Page:slider(key, label, lo, hi, step, fmt, tip, opts)
  opts = opts or {}
  self.keys[#self.keys + 1] = key
  self:index(label, tip or "")
  self:add(function(parent)
    local row = self:newRow(parent, label, tip, opts)
    local s = CreateFrame("Slider", nil, row, "BackdropTemplate")
    ns.flat(s, "bar")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(CONTROL_W, 8)
    s:SetPoint("LEFT", CONTROL_X, 0)
    s:SetThumbTexture("Interface\\Buttons\\WHITE8x8")
    local thumb = s:GetThumbTexture()
    thumb:SetSize(10, 18)
    s:SetMinMaxValues(lo, hi)
    s:SetValueStep(step)
    s:SetObeyStepOnDrag(true)
    local value = ns.text(row, "GameFontHighlight")
    value:SetPoint("LEFT", s, "RIGHT", 14, 0)
    local get, set = getter(key, opts), setter(key, opts)
    local function round(v)
      v = math.floor((v - lo) / step + 0.5) * step + lo
      return math.floor(v * 1000 + 0.5) / 1000
    end
    s:SetScript("OnValueChanged", function(_, v, userInput)
      v = round(v)
      value:SetText(L[fmt(v)])
      if userInput and v ~= get() then set(v) end
    end)
    tooltip(s, label, tip)
    self:watch(row, opts, function(on)
      s:SetEnabled(on)
      thumb:SetVertexColor(ns.color("accent"))
      local v = get() or lo
      s:SetValue(v)
      value:SetText(L[fmt(v)])
    end)
  end)
end

-- A "v" drawn with two lines at the right end of a menu button (a font "v" sits low and differs per font).
local function chevron(b)
  for i, angle in ipairs({ -45, 45 }) do
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.8, 0.8, 0.8, 1)
    line:SetSize(7, 2)
    line:SetPoint("CENTER", b, "RIGHT", i == 1 and -16 or -12, 0)
    line:SetRotation(math.rad(angle))
  end
end

-- Pick one of choices { {value, label}, ... } from a menu.
-- choices: { {value, label}, ... }, or a function returning them (read on every click and redraw).
function Page:choice(key, label, choices, tip, opts)
  opts = opts or {}
  if key then self.keys[#self.keys + 1] = key end
  self:index(label, tip or "")
  local list = type(choices) == "function" and choices or function() return choices end
  if type(choices) == "table" then
    for _, c in ipairs(choices) do self:index(c[2]) end
  end
  self:add(function(parent)
    local row = self:newRow(parent, label, tip, opts)
    local get, set = getter(key, opts), opts.set or setter(key, opts)
    local b = ns.button(row, "", CONTROL_W, 22, nil)
    b:SetPoint("LEFT", CONTROL_X, 0)
    b.text:SetFontObject("GameFontHighlightSmall")
    b.text:ClearAllPoints()
    b.text:SetPoint("LEFT", 8, 0)
    b.text:SetPoint("RIGHT", -24, 0)
    b.text:SetJustifyH("LEFT")
    chevron(b)
    b:SetScript("OnClick", function(button)
      local items = {}
      for _, c in ipairs(list()) do
        items[#items + 1] = { text = c[2], checked = function() return get() == c[1] end, func = function() set(c[1]) end }
      end
      ns.menu(button, items)
    end)
    self:watch(row, opts, function(on)
      b:SetEnabled(on)
      local cur = get()
      b.text:SetText(tostring(cur))
      for _, c in ipairs(list()) do
        if c[1] == cur then b.text:SetText(L[c[2]]) end
      end
    end)
  end)
end

local function pickColor(key)
  if not ColorPickerFrame and C_AddOns and C_AddOns.LoadAddOn then C_AddOns.LoadAddOn("Blizzard_ColorPickerFrame") end
  local old = ns.opt(key)
  ColorPickerFrame:SetFrameStrata("FULLSCREEN_DIALOG") -- over this window
  ColorPickerFrame:SetupColorPickerAndShow({
    r = old[1], g = old[2], b = old[3],
    swatchFunc = function()
      local r, g, b = ColorPickerFrame:GetColorRGB()
      ns.setOpt(key, { r, g, b })
    end,
    cancelFunc = function() ns.setOpt(key, old) end,
  })
end

-- Color swatch for a "color.x" option; click the row to pick.
function Page:color(key, label, tip, opts)
  opts = opts or {}
  self.keys[#self.keys + 1] = key
  self:index(label, tip or "")
  self:add(function(parent)
    local row = self:newRow(parent, label, (tip and (L[tip] .. "\n\n") or "") .. L["Click to pick a color."], opts)
    local sw = CreateFrame("Frame", nil, row, "BackdropTemplate")
    ns.flat(sw, "button")
    sw:SetSize(40, 18)
    sw:SetPoint("LEFT", CONTROL_X, 0)
    local fill = sw:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    row:SetScript("OnClick", function() pickColor(key) end)
    row:HookScript("OnEnter", function() ns.border(sw, "hover") end)
    row:HookScript("OnLeave", function() ns.border(sw, "normal") end)
    self:watch(row, opts, function()
      local v = ns.opt(key)
      fill:SetColorTexture(v[1], v[2], v[3])
    end)
  end)
end

function Page:colors(list)
  for _, c in ipairs(list) do self:color(c[1], c[2], c[3]) end
end

-- A row of buttons: list { {label, onClick, tip}, ... }
function Page:buttons(list)
  for _, def in ipairs(list) do self:index(def[1]) end
  self:add(function(parent)
    local x, y = LABEL_X, self.y - 4
    for _, def in ipairs(list) do
      local b = ns.button(parent, def[1], 90, 22, function() def[2]() end)
      local w = math.max(90, b.text:GetStringWidth() + 24)
      if x + w > CONTENT_W then
        x, y = LABEL_X, y - 28
      end
      b:SetWidth(w)
      b:SetPoint("TOPLEFT", x, y)
      if def[3] then
        tooltip(b, def[1], def[3])
        b:HookScript("OnEnter", function(button) ns.border(button, "hover") end)
        b:HookScript("OnLeave", function(button) ns.border(button, "normal") end)
      end
      x = x + w + 8
    end
    self.y = y - 32
  end)
end

-- Free-form block: build(parent, y) draws it and returns its height and a refresh function (or nil).
function Page:custom(build)
  self:add(function(parent)
    local h, refresh = build(parent, self.y)
    if refresh then self.refreshers[#self.refreshers + 1] = refresh end
    self.y = self.y - h
  end)
end

-- Size, opacity, lock and saved spot of one window (ns.windows[key]); alphaOnly: just its background opacity.
function Page:window(key, alphaOnly)
  local own = "own." .. key
  local function get(name) return function() return ns.winOpt(key, name) end end
  self:header("Window")
  self:check(own, "Own settings for this window",
    "Off: this window follows the General page (Blizzard's own windows keep 100% size and no transparency). " ..
    "On: the values below apply to it alone.")
  if not alphaOnly then
    self:slider("scale." .. key, "Size", 0.5, 1.6, 0.05, pct, "Scale of the whole window.", { dep = own, get = get("scale") })
  end
  self:slider("alpha." .. key, "Background opacity", 0, 1, 0.01, pct,
    "Opacity of the dark background only; text, icons and buttons stay solid.", { dep = own, get = get("alpha") })
  if alphaOnly then return end
  self:slider("windowAlpha." .. key, "Transparency (whole window)", 0.2, 1, 0.05, pct,
    "Fades everything in the window, text and icons too.", { dep = own, get = get("windowAlpha") })
  self:check("lock." .. key, "Locked in place", "Can't be dragged while locked.", { dep = own, get = get("lock") })
  self:buttons({ { "Reset position", function() ns.resetPosition(key) end, "Back to its default spot on the screen." } })
end

-- Pages -------------------------------------------------------------------------------------------------------

local SIDE_CHOICES = { { "remember", "The last one used" }, { "stats", "Stats" }, { "sets", "Equipment sets" },
  { "closed", "Closed" } }

local p = newPage("General", "General", "Defaults for every TUF window. Each window can override size, " ..
  "opacity and lock on its own page.")
p:header("All windows")
p:slider("scale", "Size", 0.6, 1.5, 0.05, pct, "Scale of the TUF windows (character, inspect, guild, " ..
  "professions, trainer, flight master, bank sets). Blizzard's own windows (gossip, quest, merchant) keep 100%.")
p:slider("alpha", "Background opacity", 0, 1, 0.01, pct, "Opacity of the dark background of every window, also " ..
  "the box behind gossip, quest and merchant windows and the Taeko Bagnon skin. Text and icons stay solid.")
p:slider("windowAlpha", "Transparency (whole window)", 0.2, 1, 0.05, pct, "Fades whole windows, text and icons too.")
p:check("lock", "Lock windows in place", "No window can be dragged (unless its own page overrides it).")
p:choice("strata", "Window layer", { { "MEDIUM", "Medium (under most windows)" }, { "HIGH", "High (default)" },
  { "DIALOG", "Dialog (over almost everything)" } }, "Which windows ours sit above or below.")
p:check("clamp", "Keep windows on screen", "Windows can't be dragged past the screen edges.")
p:check("minimap", "Minimap button", "Click: open or close this window. Right-click: " ..
  "hide or show the quest tracker. Drag: move it around the minimap.")
p:check("escClose", "Esc closes TUF windows", "Character, guild and flight master windows. Off: close " ..
  "them with their X or their key.")
p:buttons({ { "Reset all positions", function() ns.resetPosition() end, "Every window back to its default spot." } })

p = newPage("General", "Theme", "Colors of every flat box, border and label of TUF, live.")
p:header("Presets")
local THEME_KEYS = { "bg", "button", "card", "bar", "border", "hover", "accent", "title", "good", "bad" }
local PRESETS = {
  ["Midnight blue"] = { bg = { 0.03, 0.05, 0.09 }, button = { 0.06, 0.09, 0.15 }, card = { 0.05, 0.07, 0.12 },
    bar = { 0.08, 0.11, 0.18 }, border = { 0.2, 0.27, 0.4 }, hover = { 0.45, 0.6, 0.9 }, accent = { 0.45, 0.75, 1 } },
  Graphite = { bg = { 0.09, 0.09, 0.09 }, button = { 0.14, 0.14, 0.14 }, card = { 0.12, 0.12, 0.12 },
    bar = { 0.17, 0.17, 0.17 }, border = { 0.32, 0.32, 0.32 }, hover = { 0.7, 0.7, 0.7 } },
  Crimson = { bg = { 0.07, 0.03, 0.03 }, button = { 0.13, 0.06, 0.06 }, card = { 0.1, 0.05, 0.05 },
    bar = { 0.16, 0.07, 0.07 }, border = { 0.4, 0.18, 0.18 }, hover = { 0.85, 0.4, 0.4 }, accent = { 1, 0.55, 0.35 } },
}
local function preset(name)
  ns.db.opt = ns.db.opt or {}
  for _, k in ipairs(THEME_KEYS) do ns.db.opt["color." .. k] = name and PRESETS[name][k] or nil end
  ns.apply()
end
p:buttons({
  { "Dark (default)", function() preset(nil) end, "The original colors." },
  { "Midnight blue", function() preset("Midnight blue") end },
  { "Graphite", function() preset("Graphite") end },
  { "Crimson", function() preset("Crimson") end },
})
p:header("Colors")
p:colors({
  { "color.bg", "Window background" }, { "color.button", "Buttons, boxes" }, { "color.card", "Tabs, cards" },
  { "color.bar", "Bars, sliders" }, { "color.border", "Borders" }, { "color.hover", "Hover border" },
  { "color.accent", "Labels (gold)", "Headings, tab names, labels and selected borders." },
  { "color.title", "Window titles" }, { "color.good", "Good", "Buffed stats, profit, savings." },
  { "color.bad", "Bad", "Lowered stats, losses, missing items, not affordable." },
})

p = newPage("General", "Profiles", "Each character uses its own profile; new characters start on Default.")
p:header("Profile")
p:choice(nil, "This character's profile", function()
  local list = {}
  for _, name in ipairs(ns.profileNames()) do list[#list + 1] = { name, name } end
  return list
end, "Switching changes every setting at once.", { get = ns.profile, set = function(name) ns.setProfile(name) end })
local function askName(text, onName)
  ns.confirm(text, function(name)
    if name == "" then return end
    if ns.db.profiles[name] then
      ns.msg(L["a profile named %s already exists."]:format(name))
      return
    end
    onName(name)
  end, { edit = true, accept = "Create", maxLetters = 40 })
end
p:buttons({
  { "New", function() askName("Name of the new profile (all settings at their defaults):",
    function(name) ns.setProfile(name) end) end, "A profile with every setting at its default." },
  { "Copy", function() askName(L["Name of the copy of %s:"]:format(ns.profile()),
    function(name) ns.setProfile(name, ns.profile()) end) end, "A new profile with this one's settings." },
  { "Delete", function()
    local name = ns.profile()
    if name == "Default" then
      ns.msg("the Default profile can't be deleted.")
      return
    end
    ns.confirm(L["Delete the profile %s? Characters on it go back to Default."]:format(name),
      function() ns.deleteProfile(name) end, { accept = "Delete" })
  end, "Deletes this profile (not Default)." },
})
p:header("Export / Import")
p:note("The active profile's settings as text, to share or to move to another account.")
p:buttons({
  { "Export", function()
    if not C_EncodingUtil then return ns.msg("this client can't export.") end
    ns.confirm("Copy this text (Ctrl+C):", function() end, { edit = true, text = ns.exportOptions(), accept = CLOSE or "Close" })
  end, "Shows the text to copy." },
  { "Import", function()
    if not C_EncodingUtil then return ns.msg("this client can't import.") end
    ns.confirm(L["Paste an exported text (Ctrl+V). It replaces the settings of the profile %s."]:format(ns.profile()),
      function(text)
        local n, why = ns.importOptions(text)
        if n then ns.msg(L["imported %d settings into %s."]:format(n, ns.profile()))
        else ns.msg(L["import failed: %s."]:format(why)) end
      end, { edit = true, accept = "Import" })
  end, "Replaces this profile's settings with a pasted text." },
})

p = newPage("Character", "Character window", "TUF' character window: gear, stats, sets, pets, " ..
  "reputation, skills, currency, PvP and statistics.")
p:header("Module")
p:check("replaceCharacter", "Enabled",
  "TUF instead of Blizzard's character window. Off: the keys and the menu button open Blizzard's window again, at once. /tuf still opens ours.")
local onChar = "replaceCharacter"
p:header("What opens it")
p:check("char.bindChar", "Character key (C)", nil, { dep = onChar })
p:check("char.bindRep", "Reputation key", nil, { dep = onChar })
p:check("char.bindCurrency", "Currency key", nil, { dep = onChar })
p:check("char.bindPvP", "PvP key", nil, { dep = onChar })
p:check("char.menuCover", "Character button on the menu bar", nil, { dep = onChar })
p:check("char.catch", "When the game opens Blizzard's window", "Armor and repair kits waiting for a slot, the " ..
  "reputation bar, ...: our window opens on the matching tab instead.", { dep = onChar })
p:choice("char.cOpens", "The character key opens", { { "character", "The Character tab" },
  { "last", "The last tab used" } }, nil, { dep = onChar })
p:header("Tabs")
for _, name in ipairs({ "Pets", "Reputation", "Skills", "Currency", "PvP", "Statistics" }) do
  p:check("tab." .. name, name, "Off: the tab is gone, and its key (if any) opens Blizzard's window.")
end
p:header("Character tab")
p:check("char.model", "3D model")
p:check("char.modelZoom", "Mouse wheel zooms the model", nil, { dep = "char.model" })
p:check("char.titlePicker", "Title picker")
p:check("char.avgIlvl", "Average item level")
p:slider("char.ilvlDecimals", "Item level decimals", 0, 2, 1, plain, "Also used by the inspect window.")
p:choice("char.side", "Side panel when the tab opens", SIDE_CHOICES)
p:slider("char.sideWidth", "Side panel width", 140, 280, 5, px)
p:window("character")

p = newPage("Character", "Gear slots", "The slots around the model, in the character and inspect windows.")
p:header("Item level")
p:check("itemLevel", "Item level on each slot")
p:slider("gear.ilvlSize", "Text size", 0, 20, 1, orDefault, nil, { dep = "itemLevel" })
p:choice("gear.ilvlPos", "Position", { { "TOP", "Top" }, { "CENTER", "Middle" }, { "BOTTOM", "Bottom" } }, nil,
  { dep = "itemLevel" })
p:check("gear.ilvlQuality", "In the item's quality color", nil, { dep = "itemLevel" })
p:header("Border")
p:check("borders", "Border in the item's quality color")
p:header("Text next to each slot")
p:check("itemStats", "Item stats (+10 Str / +9 Agi)")
p:slider("statCount", "Stats per item", 1, 6, 1, plain, "The biggest ones.", { dep = "itemStats" })
p:check("gear.showDps", "Weapon damage per second", nil, { dep = "itemStats" })
p:check("gear.statsQuality", "Stats in the quality color", "Off: white.", { dep = "itemStats" })
p:check("enchants", "Enchant name")
p:color("color.enchant", "Enchant color", nil, { dep = "enchants" })
p:slider("textSize", "Text size", 7, 14, 1, plain)
p:slider("gear.textWidth", "Text width", 70, 180, 5, px, "Longer text wraps onto the next line.")
p:slider("gear.maxLines", "Lines per slot", 0, 6, 1, orAuto, "Auto: as many as fit between two slots, so the " ..
  "text of one slot never runs into the next. Longer text ends with ...")
p:check("gear.outline", "Outlined text", "Easier to read over the model.")
p:header("Slot state")
p:check("gear.cooldowns", "Cooldown swipe on items with a use")
p:check("gear.broken", "Broken items in red")
p:check("gear.kitGrey", "Grey out slots a waiting kit can't go on", nil)
p:header("Clicks")
p:note("Clicks and drags on the slots go to Blizzard's own slot buttons, laid invisibly over ours: picking up, " ..
  "equipping, swapping weapons, dragging to an action bar, right-click use and kits work in combat too; the game " ..
  "itself refuses armor changes in combat.")

p = newPage("Character", "Stats & sets", "The side panel next to the character window.")
p:header("Side panel")
p:check("side.stats", "Stats panel (Stats button)")
p:check("side.sets", "Equipment sets panel (Sets button)")
p:header("Stats")
for _, s in ipairs({ { "base", "Base stats" }, { "melee", "Melee" }, { "ranged", "Ranged" }, { "spell", "Spell" },
  { "defenses", "Defenses" }, { "resist", "Resistances" } }) do
  p:check("stats." .. s[1], s[2], nil, { dep = "side.stats" })
end
p:check("stats.colors", "Buffed values green, lowered red", nil, { dep = "side.stats" })
p:check("stats.tips", "Tooltips explaining each stat", nil, { dep = "side.stats" })
p:check("statSources", "Tooltips list what adds each stat (Advanced)", "Every equipped item, enchant and buff " ..
  "that adds the stat, then 'Other' for talents, racials and set bonuses. Enchants and buffs are read from " ..
  "their tooltip text (English and Spanish clients).", { dep = function() return ns.opt("side.stats") and ns.opt("stats.tips") end,
  sub = true })
p:header("Equipment sets")
p:check("sets.doubleClick", "Double-click a set to equip it", nil, { dep = "side.sets" })
p:check("sets.confirm", "Ask before equipping, saving or deleting a set", nil, { dep = "side.sets" })

p = newPage("Character", "Other tabs", "Pets, reputation, skills, currency, PvP and statistics tabs.")
p:header("Pets")
p:slider("pets.cols", "Icons per row", 4, 8, 1, plain)
p:slider("pets.rows", "Rows per page", 1, 3, 1, plain)
p:check("pets.doubleClick", "Double-click summons")
p:check("pets.model", "3D model")
p:header("Reputation")
p:choice("rep.numbers", "Points on the bars (1234 / 6000)", { { "hover", "On hover" }, { "always", "Always" } })
p:slider("rep.barWidth", "Bar width", 80, 200, 5, px)
p:slider("rep.row", "Row height", 16, 30, 1, px)
p:check("rep.watchClick", "Click a faction to watch it on the reputation bar")
p:header("Skills")
p:slider("skills.row", "Row height", 16, 30, 1, px)
p:color("color.skill", "Rank bar color")
p:header("Currency")
p:check("currency.hideZero", "Hide currencies you have none of")
p:check("currency.gold", "Your gold at the bottom")
p:slider("currency.row", "Row height", 16, 30, 1, px)
p:header("PvP")
p:check("pvp.logo", "Faction logo")
p:check("pvp.weekly", "Weekly cap lines")
p:header("Statistics")
p:slider("statistics.row", "Row height", 14, 30, 1, px)
p:check("optionsButton", "Settings button (opens this window)")

p = newPage("Windows", "Inspect", "Other players' gear when you inspect them. Slot options are on the Gear " ..
  "slots page.")
p:header("Module")
p:check("replaceInspect", "Enabled", "TUF when inspecting. Off: Blizzard's inspect window, at once.")
p:header("Contents")
p:check("inspect.guild", "Guild name", nil, { dep = "replaceInspect" })
p:check("inspect.model", "3D model", nil, { dep = "replaceInspect" })
p:check("inspect.ilvl", "Average item level", nil, { dep = "replaceInspect" })
p:window("inspect")

p = newPage("Windows", "Guild", "Roster, message of the day and guild info. Blizzard's guild window stays " ..
  "for news, perks, ranks and guild info editing.")
p:header("Module")
p:check("replaceGuild", "Enabled", "TUF for the guild window. Only while you are in a guild: otherwise the " ..
  "guild finder opens as usual.")
p:check("guild.bindKey", "Guild key (J)", nil, { dep = "replaceGuild" })
p:check("guild.menuCover", "Guild button on the menu bar", nil, { dep = "replaceGuild" })
p:header("Top")
p:check("guild.motd", "Message of the day")
p:check("guild.info", "Guild info")
p:slider("guild.infoLines", "Guild info lines", 1, 8, 1, plain, "The rest shows on hover.", { dep = "guild.info" })
p:header("Roster")
p:check("guild.colLevel", "Level column")
p:check("guild.colZone", "Zone column")
p:check("guild.colRank", "Rank column")
p:check("guild.colNote", "Note column")
p:check("guild.officerNote", "Officer note in the tooltip", "Only if your rank can see it.")
p:slider("guild.row", "Row height", 14, 28, 1, px)
p:header("Size")
p:slider("guild.width", "Width", 620, 1100, 10, px)
p:slider("guild.height", "Height", 400, 900, 10, px)
p:window("guild")

p = newPage("Windows", "Mail", "Inbox, send and your alts' mailboxes, with storage mail and expiry reminders. " ..
  "Blizzard's mail window stays one click away.")
p:header("Module")
p:check("replaceMail", "Enabled", "TUF for the mailbox. Off: Blizzard's window, at once.")
p:header("Storage mail")
p:note("Right-click a mail to keep it, every mail from its sender, or every mail with one of its items as " ..
  "storage. Storage mail is skipped by Open all and can be re-sent to reset its 30 days.")
p:check("mail.altStorage", "Mail from your characters is storage")
p:check("mail.hideStorage", "Hide storage mail from the Inbox view", "The Storage and All views still show it.")
p:check("mail.hideIcon", "No new-mail icon for storage senders",
  "Hides the minimap mail icon while every sender the game names for your unread mail is a storage sender.")
p:header("Expiry reminder")
p:check("mail.remind", "Remind at login", "Chat lines for mail on any character that expires soon, as saved " ..
  "at that character's last mailbox visit.")
p:slider("mail.remindDays", "Days before it expires", 1, 15, 1, plain, nil, { dep = "mail.remind" })
p:check("mail.remindScreen", "Also a line on screen", nil, { dep = "mail.remind" })
p:header("Inbox")
p:check("mail.groupAH", "Group auction house mail")
p:check("mail.prices", "AH value of attachments", "From the price source on the Professions page.")
p:slider("mail.row", "Row height", 24, 48, 1, px)
p:header("Size")
p:slider("mail.width", "Width", 580, 1200, 10, px)
p:slider("mail.height", "Height", 480, 900, 10, px)
p:window("mail")

p = newPage("Windows", "Friends", "Friends (with Battle.net), Who and Ignore, with notes shared by your characters, " ..
  "alerts and alt sync. Blizzard's window (Raid tab) stays one click away.")
p:header("Module")
p:check("replaceFriends", "Enabled", "TUF for the friends window (O, the Social button). Off: Blizzard's, at once.")
p:check("friends.bnet", "Battle.net friends in the list", nil, { dep = "replaceFriends" })
p:check("friends.who", "Who tab", "Who results open it.", { dep = "replaceFriends" })
p:header("Your other characters")
p:check("friends.sync", "Ask at login", "Offers the friends your other characters on this realm have and this " ..
  "one lacks, and removing the ones you removed elsewhere. The From alts button asks any time.")
p:check("friends.syncIgnore", "Ignore list too", nil, { dep = "friends.sync" })
p:header("Watched friends")
p:note("Right-click a friend and pick Watch.")
p:check("friends.alertScreen", "Login text on screen")
p:check("friends.alertSound", "Login sound")
p:check("friends.alertLogout", "Logout too")
p:check("friends.alertLevel", "Level-ups in chat")
p:check("friends.alertZone", "Zone changes in chat", "Checked once a minute while anyone is watched.")
p:header("Size")
p:slider("friends.row", "Row height", 14, 28, 1, px)
p:slider("friends.width", "Width", 440, 1100, 10, px)
p:slider("friends.height", "Height", 400, 900, 10, px)
p:window("friends")

p = newPage("Windows", "Spellbook", "Every spell in rows: click to cast, drag to a bar, next ranks and when to " ..
  "train them. Blizzard's spellbook stays one click away.")
p:header("Module")
p:check("replaceSpells", "Enabled", "TUF for the spellbook. In combat it opens and closes only with its key, " ..
  "the menu button and its close button, and the list stays as it was until combat ends.")
p:check("spells.bindKey", "Spellbook key (P)", nil, { dep = "replaceSpells" })
p:check("spells.menuCover", "Spellbook button on the menu bar", nil, { dep = "replaceSpells" })
p:header("List")
p:check("spells.allRanks", "All ranks by default", "The All ranks box at the bottom changes it for this window.")
p:check("spells.cost", "Cost, cast time and range")
p:check("spells.pet", "Pet spells")
p:check("spells.professions", "Profession spells")
p:check("spells.notOnBar", "Mark spells on no action bar")
p:header("Ranks")
p:check("spells.nextRank", "Next rank and when you can train it", "Levels from the game data; costs from " ..
  "your visits to a class trainer.")
p:check("spells.trainerList", "Spells you haven't learned yet", "From your last class trainer visit.")
p:check("spells.levelUp", "Chat line at level-up", "The ranks and spells you can now train, with the cost.")
p:header("Size")
p:slider("spells.row", "Row height", 24, 48, 1, px)
p:slider("spells.width", "Width", 440, 900, 10, px)
p:slider("spells.height", "Height", 400, 1000, 10, px)
p:window("spells")

p = newPage("Windows", "Talents", "The three trees side by side, a plan up to the max level, saved builds, " ..
  "WowSims and Blizzard strings. Blizzard's talent window stays one click away.")
p:header("Module")
p:check("replaceTalents", "Enabled", "TUF for the talent window.")
p:check("talents.bindKey", "Talents key (N)", nil, { dep = "replaceTalents" })
p:check("talents.menuCover", "Talents button on the menu bar", nil, { dep = "replaceTalents" })
p:header("Plan")
p:check("talents.confirm", "Ask before Learn")
p:check("talents.remind", "Chat reminder with a free point", "At login and level-up: the plan's next picks.")
p:header("Look")
p:check("talents.arrows", "Arrows")
p:slider("talents.icon", "Icon size", 28, 48, 1, px)
p:window("talents")

p = newPage("Windows", "Professions", "The professions book and the crafting page, with prices.")
p:header("Module")
p:check("replaceProfessions", "Enabled", "TUF for professions and crafting. Off: Blizzard's window, at once.")
p:header("Book page")
p:check("prof.spells", "Extra spell icons (Smelting, Find Minerals...)")
p:header("Crafting page")
p:slider("craft.listWidth", "Recipe list width", 240, 500, 10, px)
p:slider("craft.row", "Recipe row height", 14, 28, 1, px)
p:check("craft.count", "How many you can make [n]")
p:colors({ { "color.diff0", "Orange (sure skill-up)" }, { "color.diff1", "Yellow" }, { "color.diff2", "Green" },
  { "color.diff3", "Grey (no skill-up)" } })
p:header("Materials you have")
p:check("craft.bank", "Count the bank and reagent bank")
p:check("craft.warband", "Count the warband bank")
p:header("Prices")
p:check("craft.reagentPrices", "Price of each reagent")
p:check("craft.prices", "Price block (cost, sale value, profit)")
p:check("craft.buyVsCraft", "Buy or craft: which saves", nil, { dep = "craft.prices" })
p:check("craft.source", "Price source and age", nil, { dep = "craft.prices" })
p:header("Size")
p:slider("prof.width", "Width", 760, 1300, 10, px)
p:slider("prof.height", "Height", 480, 1000, 10, px)
p:window("professions")

p = newPage("Windows", "Prices", "Auction prices for the crafting page and the trainer's profit line.")
p:header("Source")
-- AHFlip is a private addon: its options show only where it is installed (OptionalDeps: it loads before us)
local hasAHFlip = (C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded)("AHFlip")
if hasAHFlip then
  p:choice("priceSource", "Prices from", { { "both", "AHFlip, then Auctionator" }, { "ahflip", "AHFlip only" },
    { "auctionator", "Auctionator only" } }, "AHFlip: the newer of its last scan and its API snapshot.")
end
p:slider("price.cut", "Auction house cut", 0, 0.15, 0.005, function(v) return ("%.1f%%"):format(v * 100) end,
  "Taken from sales: profit is counted after it.")
if hasAHFlip then
  p:slider("price.maxAge", "Ignore AHFlip data older than", 0, 30, 1, function(v) return v == 0 and "Never" or v .. " d" end,
    "Too old: AHFlip isn't used (Auctionator is, if the source allows it).")
end

p = newPage("Windows", "Flight master", "A list of flight points instead of the map.")
p:header("Module")
p:check("taxi.on", "Enabled", "TUF for the flight master. Off: Blizzard's map, from the next flight master.")
p:header("List")
p:choice("taxi.sort", "Sort by", { { "time", "Flight time (shortest first)" }, { "cost", "Cost" },
  { "zone", "Zone, then name" }, { "name", "Name" } })
p:check("taxi.times", "Flight times (needs Polestar)")
p:check("taxi.estimates", "Estimated times (≈)", nil, { dep = "taxi.times" })
p:check("taxi.cost", "Cost")
p:check("taxi.stops", "Stops on the way")
p:slider("taxi.row", "Row height", 24, 44, 1, px)
p:choice("taxi.map", "Map beside the list", { { "remember", "As you left it" }, { "open", "Always open" },
  { "closed", "Closed" } })
p:header("Size")
p:slider("taxi.width", "Width", 300, 600, 10, px)
p:slider("taxi.height", "Height", 360, 900, 10, px)
p:window("taxi")

local function npcDep(key) return function() return ns.opt("npc.on") and ns.opt(key) end end
p = newPage("NPCs", "NPC windows", "Gossip, quest, merchant and trainer windows. One switch turns all of it off.")
p:header("Module")
p:check("npc.on", "Enabled", "Every TUF change to the gossip, quest, merchant and trainer windows: the " ..
  "dark look, light text, the merchant list, the gossip rows, the trainer window, the saved spot. Off: Blizzard's " ..
  "windows as they come, at once.")
p:header("Look")
p:check("npc.skin", "Dark flat look", "Blizzard's art is hidden and a flat box goes behind.", { dep = "npc.on" })
p:check("npc.buttons", "Flat buttons and option rows", nil, { dep = npcDep("npc.skin"), sub = true })
p:check("npc.contrast", "Light text on dark (quest text contrast setting)", "Sets the game's questTextContrast " ..
  "to 4. Off: back to the value it had before.", { dep = "npc.on" })
p:check("npc.move", "Draggable, one saved spot for all three", "Going from gossip to a vendor or quest doesn't " ..
  "jump.", { dep = "npc.on" })
p:header("Merchant")
p:check("merchant.on", "Scrolling list", "One list of everything a vendor sells, with search and hidden items, " ..
  "over Blizzard's merchant window. Off: Blizzard's pages of 10.", { dep = "npc.on" })
local merchantOn = { dep = npcDep("merchant.on"), sub = true }
p:check("merchant.group", "Group by item type", nil, merchantOn)
p:check("merchant.level", "Required level", nil, merchantOn)
p:check("merchant.stock", "Limited stock (n)", nil, merchantOn)
p:check("merchant.strip", "Hide Blizzard's buyback strip", "The last sold item at the bottom; the Buyback tab " ..
  "lists the same.", merchantOn)
p:check("merchant.confirm", "Ask before buying with items or currency", nil, merchantOn)
p:slider("merchant.row", "Row height", 20, 40, 1, px, nil, merchantOn)
p:slider("merchant.top", "Top", -80, 0, 1, px, "Position over Blizzard's window: move it if the list covers the " ..
  "tabs or leaves a gap.", merchantOn)
p:slider("merchant.bottom", "Bottom", 0, 140, 1, px, nil, merchantOn)
p:slider("merchant.side", "Sides", 0, 30, 1, px, nil, merchantOn)
p:header("Gossip")
p:check("gossip.on", "Gossip rows", "The NPC's text and one row per quest and option, over Blizzard's gossip " ..
  "and quest greeting windows. Edit hides quests per NPC. Off: Blizzard's text and options.", { dep = "npc.on" })
local gossipOn = { dep = npcDep("gossip.on"), sub = true }
p:check("gossip.label", "OPTIONS label", nil, gossipOn)
p:slider("gossip.textSize", "NPC text size", 0, 18, 1, orDefault, nil, gossipOn)
p:slider("gossip.row", "Row height", 20, 44, 1, px, nil, gossipOn)
p:slider("gossip.gap", "Gap between rows", 0, 12, 1, px, nil, gossipOn)
p:slider("gossip.top", "Top", -80, 0, 1, px, "Position over Blizzard's window.", gossipOn)
p:slider("gossip.bottom", "Bottom", 0, 80, 1, px, nil, gossipOn)
p:slider("gossip.side", "Sides", 0, 30, 1, px, nil, gossipOn)
p:window("npc")

p = newPage("NPCs", "Trainer", "Class and profession trainers. Turned off with the rest on the NPC windows page.")
p:header("Module")
p:check("replaceTrainer", "Enabled", "TUF for class and profession trainers. Off: Blizzard's window, at " ..
  "once. Greyed while NPC windows is off.", { dep = "npc.on" })
p:header("Rows")
p:check("trainer.reqs", "Requirements (level, skill, abilities)")
p:check("trainer.profit", "Profit of each recipe (profession trainers)")
p:check("trainer.payback", "Crafts to pay back the cost", nil, { dep = "trainer.profit" })
p:slider("trainer.row", "Row height", 26, 44, 1, px)
p:header("Train all")
p:check("trainer.confirmAll", "Ask before Train all (count and total cost)")
p:header("Size")
p:slider("trainer.width", "Width", 560, 1000, 10, px)
p:slider("trainer.height", "Height", 420, 900, 10, px)
p:window("trainer")

p = newPage("Extras", "Bank sets", "Take an equipment set out of the bank or put it in.")
p:header("Module")
p:check("bank.on", "Enabled", "Take equipment sets out of the bank or put them in.")
p:check("bank.window", "Small window (Blizzard's bank)", nil, { dep = "bank.on" })
p:check("bank.bagnon", "Button in Bagnon's bank", nil, { dep = "bank.on" })
p:check("bank.warband", "Take from the warband bank too", nil, { dep = "bank.on" })
p:check("bank.confirm", "Ask before moving", nil, { dep = "bank.on" })
p:window("bank")

p = newPage("Extras", "Bagnon", "The Taeko skin for Bagnon: pick it in Bagnon's frame options, under Skin.")
p:header("Module")
p:check("bagnon.skin", "Enabled", "Offer the Taeko skin to Bagnon.", { reload = true })
p:window("bagnon", true)

p = newPage("Extras", "Game menu", "The Esc menu in the TUF look. Edit at its top right hides buttons you don't use.")
p:header("Module")
p:check("menu.on", "Enabled", "Flat look and hidden buttons. Off: Blizzard's menu, every button shown.")
p:buttons({
  { "Show all hidden menu buttons", function() ns.showAllMenuButtons() end, "For all characters." },
})

p = newPage("Extras", "Options window", "Blizzard's Options window (Esc > Options) in the TUF look, with extras.")
p:header("Module")
p:check("options.on", "Enabled", "Flat look for the window, the page list and every row's control. The menus " ..
  "that dropdowns open stay Blizzard's.", { reload = true })
p:header("Extras")
p:check("options.lastPage", "Reopen on the last page", "An addon that opens its own page still goes there.",
  { dep = "options.on" })
p:check("options.move", "Move and resize", "Drag the title bar; drag the bottom right corner to resize. Spot and " ..
  "size are saved.", { dep = "options.on" })
p:check("options.changed", "Mark settings changed from their default", "A bar left of their name, and a Changed " ..
  "button next to the search box that lists every one of them.", { dep = "options.on" })
p:check("options.cvar", "CVar name in tooltips", "For /console and macros. Only settings stored in a CVar have one.",
  { dep = "options.on" })
p:check("options.pages", "Search finds pages by name", "Also addon pages that have no searchable rows.",
  { dep = "options.on" })
p:check("options.esc", "Esc clears the search box", "Blizzard only takes the focus away; a second Esc closes the " ..
  "window.", { dep = "options.on" })
p:window("options", true)
p:buttons({ { "Reset position", function() ns.resetPosition("options") end, "Back to the middle, at its normal size." } })

p = newPage("Extras", "AddOn list", "Blizzard's AddOn list (Esc > AddOns) in the TUF look, with extras.")
p:header("Module")
p:check("addons.on", "Enabled", "Flat look for the window, its rows and buttons.", { reload = true })
p:header("Extras")
p:check("addons.profiles", "Profiles", "A Profiles button: save the enabled addons as a named set, load it back. " ..
  "Loading changes the list like your own clicks: Okay saves it, Cancel throws it away.", { dep = "addons.on" })
p:check("addons.count", "Count of changes", "How many addons you turned on or off since the window opened.",
  { dep = "addons.on" })
p:check("addons.metrics", "CPU and memory on each row", "For loaded addons. CPU is the session average, as in " ..
  "Blizzard's tooltip.", { dep = "addons.on" })
p:check("addons.tools", "Sort, filter and collapse bar", "Sort by CPU or memory, show enabled addons only, " ..
  "collapse or expand every category.", { dep = "addons.on" })
p:check("addons.only", "Right-click: Enable only this", "Every other addon off, except what this one needs.",
  { dep = "addons.on" })
p:check("addons.shift", "Shift-click: every character", "While the list shows this character, a shift-click on a " ..
  "checkbox turns that addon on or off for all your characters.", { dep = "addons.on" })
p:window("addons", true)

p = newPage("Extras", "Macros", "Blizzard's Macros window (/macro) and its icon picker in the TUF look, with extras.")
p:header("Module")
p:check("macros.on", "Enabled", "Flat look for the window, its slots, tabs and buttons.", { reload = true })
p:header("Size")
p:slider("macros.width", "Extra width", 0, 400, 10, px, "The extra goes to the edit box.", { dep = "macros.on" })
p:slider("macros.height", "Extra height", 0, 400, 10, px, "The extra goes to the edit box. The game caps a macro " ..
  "at 255 letters.", { dep = "macros.on" })
p:header("Extras")
p:check("macros.search", "Search box", "Macros whose name or text don't match fade out. Enter selects the first match.",
  { dep = "macros.on" })
p:check("macros.highlight", "Colors in the macro text", "Commands, [conditions] and #lines. Spell and item names: " ..
  "green when in your spellbook or bags, orange when they exist but you don't have them, red when no such spell " ..
  "or item exists.", { dep = "macros.on" })
p:check("macros.tools", "Duplicate, copy and move", "A More... button and a right-click menu on each macro: " ..
  "duplicate it, copy or move it to the other tab.", { dep = "macros.on" })
p:check("macros.counts", "Macro count on the tabs", nil, { dep = "macros.on" })
p:check("macros.unsaved", "\"unsaved\" while the text differs", "Cancel puts the saved text back. Closing the " ..
  "window or picking another macro saves it, as Blizzard does.", { dep = "macros.on" })
p:check("macros.iconSearch", "Icon search", "A box under the icon picker: icons of your spells and items by name.",
  { dep = "macros.on" })
p:window("macros", true)

p = newPage("Extras", "Quest tracker", "Blizzard's quest tracker in the TUF look, with extras. Drag its header to move " ..
  "it. Its text size and height are in Blizzard's Edit Mode.")
p:header("Module")
p:check("quests.on", "Enabled", "Flat look, hide button and extras. Off: Blizzard's tracker.", { reload = true })
p:slider("quests.alpha", "Background opacity", 0, 1, 0.01, pct, "0%: no background or border.", { dep = "quests.on" })
p:buttons({ { "Reset position", function() ns.resetPosition("quests") end, "Back to its default spot on the screen." } })
p:header("Hide and show")
p:buttons({
  { "Hide / show the tracker", function() ns.toggleQuests() end, "Also: the x on its header, /tuf quests, a key " ..
    "(Options > Keybindings > TUF), or right-click the TUF minimap button." },
})
p:check("quests.handle", "Leave a button while hidden", "A small Quests button in its place; click shows the tracker.",
  { dep = "quests.on" })
p:check("quests.hideCombat", "Hide in combat", "Showing it by hand lasts until combat ends.", { dep = "quests.on" })
p:check("quests.hideInstance", "Hide in dungeons and raids", "Showing it by hand lasts until you leave.",
  { dep = "quests.on" })
p:check("quests.hidePvP", "Hide in battlegrounds and arenas", "Showing it by hand lasts until you leave.",
  { dep = "quests.on" })
p:header("Extras")
p:check("quests.count", "Quest count", "Quests in your log and the most you can have. Red when the log is full.",
  { dep = "quests.on" })
p:check("quests.progress", "Color objectives by progress", "Objectives under way go from orange to green.",
  { dep = "quests.on" })
p:check("quests.tooltip", "Quest summary on hover", "Hover a quest's title: what it asks for and what each click does.",
  { dep = "quests.on" })
p:check("quests.menu", "Track menu", "The ... on the header: track all quests, only this zone's, or none.",
  { dep = "quests.on" })
p:check("quests.done", "Alert when a quest is ready to turn in", "A sound and a line of text on the screen.",
  { dep = "quests.on" })

p = newPage("Extras", "Cooldown alarm", "Flashing text and a sound while a long profession cooldown is ready on any " ..
  "of your characters.")
p:header("Module")
p:check("cdAlarm", "Enabled", "Profession cooldown alarm.")
p:header("Cooldowns")
for _, t in ipairs(ns.COOLDOWNS) do p:check("cd." .. t.key, t.label, nil, { dep = "cdAlarm" }) end
p:header("Sound")
p:check("cd.sound", "Play a sound", nil, { dep = "cdAlarm" })
local soundOn = function() return ns.opt("cdAlarm") and ns.opt("cd.sound") end
p:choice("cd.soundKit", "Sound", { { "RAID_WARNING", "Raid warning" }, { "READY_CHECK", "Ready check" },
  { "ALARM_CLOCK_WARNING_3", "Alarm clock" }, { "TELL_MESSAGE", "Whisper" } }, nil, { dep = soundOn, sub = true })
p:choice("cd.channel", "Sound channel", { { "Master", "Master (heard with effects off)" }, { "SFX", "Effects" },
  { "Dialog", "Dialog" }, { "Ambience", "Ambience" }, { "Music", "Music" } }, nil, { dep = soundOn, sub = true })
p:slider("cdInterval", "Seconds between sounds", 2, 60, 1, secs, nil, { dep = soundOn, sub = true })
p:header("Text")
p:slider("cd.size", "Text size", 16, 72, 1, plain, nil, { dep = "cdAlarm" })
p:slider("cd.x", "Left / right", -800, 800, 10, px, nil, { dep = "cdAlarm" })
p:slider("cd.y", "Down from the top", -900, 0, 10, px, nil, { dep = "cdAlarm" })
p:color("color.cd1", "Flash color 1", nil, { dep = "cdAlarm" })
p:color("color.cd2", "Flash color 2", nil, { dep = "cdAlarm" })
p:slider("cd.flash", "Flash every", 0.2, 3, 0.1, function(v) return ("%.1f s"):format(v) end, nil, { dep = "cdAlarm" })
p:header("Behavior")
p:slider("cd.snooze", "Snooze length", 5, 480, 5, mins, "Also /tuf cd snooze [minutes].", { dep = "cdAlarm" })
p:check("cd.snoozeButton", "Snooze button under the text", nil, { dep = "cdAlarm" })
p:check("cd.combat", "Ring in combat", nil, { dep = "cdAlarm" })
p:slider("cd.delay", "Start after login", 0, 60, 1, secs, "Bags and recipes load after login.", { dep = "cdAlarm" })
p:buttons({
  { "Test (15 s)", function() ns.testCooldownAlarm() end, "Rings for 15 seconds even when off; again stops it." },
  { "Clear snoozes", function() ns.clearCooldownSnoozes() end },
})

p = newPage("Extras", "Debug", "Tests, saved data and resets.")
p:header("Messages")
p:check("debug", "Debug messages in chat", "For example why a kit didn't go on a slot.")
p:header("Saved data")
p:buttons({
  { "Reload UI", function() ReloadUI() end },
  { "Test the cooldown alarm", function() ns.testCooldownAlarm() end },
  { "Clear cooldown snoozes", function() ns.clearCooldownSnoozes() end },
  { "Show all hidden merchant items", function()
    if TUFCharDB then TUFCharDB.hiddenMerchant = nil end
    ns.msg("hidden merchant items cleared for this character.")
  end, "Items you unticked at vendors, for this character." },
  { "Show all hidden quests", function()
    if TUFCharDB then TUFCharDB.hiddenQuests = nil end
    ns.msg("hidden quests cleared for this character.")
  end, "Quests you unticked in gossip and quest greeting windows, for this character." },
})
p:header("Characters in the cooldown alarm")
p:custom(function(parent, y)
  local rows = {}
  local none = ns.text(parent, "GameFontDisableSmall")
  none:SetPoint("TOPLEFT", LABEL_X, y - 6)
  none:SetText(L["No saved characters."])
  local refresh
  for i = 1, 12 do
    local r = CreateFrame("Frame", nil, parent)
    r:SetSize(CONTENT_W - LABEL_X, 24)
    r:SetPoint("TOPLEFT", LABEL_X, y - (i - 1) * 26)
    r.name = ns.text(r, "GameFontHighlight")
    r.name:SetPoint("LEFT")
    r.forget = ns.button(r, "Forget", 70, 20, function()
      ns.forgetCooldownCharacter(r.char)
      refresh()
    end)
    r.forget:SetPoint("LEFT", CONTROL_X - LABEL_X, 0)
    rows[i] = r
  end
  function refresh()
    local list = ns.cooldownCharacters()
    for i, r in ipairs(rows) do
      r.char = list[i]
      r.name:SetText(list[i] or "")
      r:SetShown(list[i] ~= nil)
    end
    none:SetShown(#list == 0)
  end
  return 12 * 26 + 4, refresh
end)
p:header("Reset a window's position")
p:custom(function(parent, y)
  local n, colW = 0, (CONTENT_W - LABEL_X) / 3
  for _, key in ipairs(ns.windowOrder) do
    local w = ns.windows[key]
    if w.place then
      local b = ns.button(parent, w.label, colW - 8, 22, function() ns.resetPosition(key) end)
      b:SetPoint("TOPLEFT", LABEL_X + (n % 3) * colW, y - 4 - math.floor(n / 3) * 28)
      n = n + 1
    end
  end
  return math.ceil(n / 3) * 28 + 8
end)

local version = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)("TUF", "Version")
p = newPage("About", "Credits", " ")
p:header("Author")
p:note("Taeko - github.com/TaekoAr")
p:header("Testers")
p:note("Porrito")
p:note("Frodito")

-- Layout ---------------------------------------------------------------------------------------------------------

-- Left: the modules, in groups
local nav = CreateFrame("Frame", nil, f, "BackdropTemplate")
ns.flat(nav, "card")
nav:SetPoint("TOPLEFT", 12, -40)
nav:SetPoint("BOTTOMLEFT", 12, 44)
nav:SetWidth(NAV_W)

-- Mouse wheel and a drag thumb (x: its offset from the scroll frame's right edge) for a scroll frame and its
-- child; returns the function that redraws the thumb.
local function scrollBar(scroll, child, x)
  local function maxScroll() return math.max(0, child:GetHeight() - scroll:GetHeight()) end
  local thumb, update
  thumb = ns.thumb(scroll:GetParent(), 12, function() return scroll:GetHeight() - thumb:GetHeight() end,
    function() local max = maxScroll(); return max > 0 and scroll:GetVerticalScroll() / max or 0 end,
    function(frac)
      scroll:SetVerticalScroll(frac * maxScroll())
      update()
    end)
  function update()
    local max = maxScroll()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), max))
    thumb:SetShown(max > 0)
    if max <= 0 then return end
    local h = scroll:GetHeight()
    local th = math.max(24, h * h / child:GetHeight())
    thumb:SetHeight(th)
    thumb.paint()
    thumb:ClearAllPoints()
    thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", x, -(h - th) * scroll:GetVerticalScroll() / max)
  end
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    self:SetVerticalScroll(math.max(0, math.min(maxScroll(), self:GetVerticalScroll() - delta * 60)))
    update()
  end)
  return update
end

-- The module list scrolls when it is taller than the window
local navScroll = CreateFrame("ScrollFrame", nil, nav)
navScroll:SetPoint("TOPLEFT", 0, -2)
navScroll:SetPoint("BOTTOMRIGHT", -10, 2)
local navList = CreateFrame("Frame", nil, navScroll)
navList:SetSize(NAV_W - 10, 10)
navScroll:SetScrollChild(navList)
local updateNavThumb = scrollBar(navScroll, navList, 8)

-- Right: the open page's title, Defaults button and description, then its options in a scroll frame
local area = CreateFrame("Frame", nil, f)
area:SetPoint("TOPLEFT", nav, "TOPRIGHT", 14, 0)
area:SetPoint("BOTTOMRIGHT", -14, 44)

local pageTitle = ns.title(ns.text(area, "GameFontNormalHuge"))
pageTitle:SetPoint("TOPLEFT", 4, -4)
local line = area:CreateTexture(nil, "ARTWORK")
line:SetHeight(1)
line:SetPoint("TOPLEFT", 0, -34)
line:SetPoint("TOPRIGHT", 0, -34)
local pageDesc = ns.text(area, "GameFontDisableSmall")
pageDesc:SetPoint("TOPLEFT", 4, -42)
pageDesc:SetWidth(CONTENT_W)
pageDesc:SetJustifyH("LEFT")

local defaults = ns.button(area, "Defaults", 90, 22, function()
  if not current then return end
  local page = current
  ns.confirm(L["Set every option on the %s page back to its default?"]:format(L[page.name]), function()
    if not ns.db.opt then return end
    for _, key in ipairs(page.keys) do ns.db.opt[key] = nil end
    ns.apply()
  end, { accept = "Defaults" })
end)
defaults:SetPoint("TOPRIGHT", -22, -4) -- right edge under the search box
tooltip(defaults, "Defaults", "This page's options back to their defaults.")
defaults:HookScript("OnEnter", function(self) ns.border(self, "hover") end)
defaults:HookScript("OnLeave", function(self) ns.border(self, "normal") end)

local scroll = CreateFrame("ScrollFrame", nil, area)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(CONTENT_W, 10)
scroll:SetScrollChild(content)
local updateThumb = scrollBar(scroll, content, 14)

local function refreshPage()
  if not current then return end
  line:SetColorTexture(ns.color("border"))
  for _, fn in ipairs(current.refreshers) do fn() end
  updateThumb()
end

local function buildPage(page)
  local box = CreateFrame("Frame", nil, content)
  box:SetPoint("TOPLEFT")
  box:SetWidth(CONTENT_W)
  page.y = 0
  for _, fn in ipairs(page.build) do fn(box) end
  box:SetHeight(-page.y + 16)
  page.box = box
end

local navEntries = {} -- { frame, group = name } or { frame, page = page }
local search = ""

local function matches(page) return search == "" or page.search:find(search, 1, true) end

-- Places the shown entries top to bottom: a group heading only when one of its pages matches the search.
local function layoutNav()
  local y, first = -6, true
  for i, e in ipairs(navEntries) do
    local shown
    if e.group then
      for j = i + 1, #navEntries do
        local n = navEntries[j]
        if n.group then break end
        if matches(n.page) then shown = true end
      end
    else
      shown = matches(e.page)
    end
    e.frame:SetShown(shown and true or false)
    if shown then
      if e.group and not first then y = y - 10 end
      first = false
      e.frame:ClearAllPoints()
      e.frame:SetPoint("TOPLEFT", 4, y)
      e.frame:SetPoint("TOPRIGHT", -4, y)
      y = y - e.frame:GetHeight()
    end
  end
  navList:SetHeight(-y + 6)
  updateNavThumb()
end

local function paintNav()
  for _, e in ipairs(navEntries) do
    if e.page then
      local on = e.page == current
      e.frame.text:SetTextColor(ns.color(on and "title" or "accent"))
      e.frame.sel:SetColorTexture(ns.color("accent"))
      e.frame.sel:SetAlpha(on and 0.14 or 0)
      e.frame.bar:SetColorTexture(ns.color("accent"))
      e.frame.bar:SetShown(on)
    else
      e.frame.text:SetTextColor(ns.color("title"))
    end
  end
end

local function showPage(page)
  current = page
  for _, other in ipairs(pages) do
    if other.box then other.box:SetShown(other == page) end
  end
  pageTitle:SetText(L[page.name])
  pageDesc:SetText(L[page.desc or ""])
  scroll:ClearAllPoints()
  scroll:SetPoint("TOPLEFT", 0, -42 - pageDesc:GetStringHeight() - 12)
  scroll:SetPoint("BOTTOMRIGHT", -14, 0)
  if not page.box then buildPage(page) end
  page.box:Show()
  content:SetHeight(page.box:GetHeight())
  scroll:SetVerticalScroll(0)
  refreshPage()
  paintNav()
end

local lastGroup
for _, page in ipairs(pages) do
  if page.group ~= lastGroup then
    lastGroup = page.group
    local h = CreateFrame("Frame", nil, navList, "BackdropTemplate")
    ns.flat(h, "button")
    ns.border(h, "none")
    h:SetHeight(24)
    h.text = ns.text(h, "GameFontNormal")
    h.text:SetPoint("LEFT", 10, 0)
    h.text:SetText(L[page.group])
    navEntries[#navEntries + 1] = { frame = h, group = page.group }
  end
  local b = CreateFrame("Button", nil, navList)
  b:SetHeight(20)
  b.sel = b:CreateTexture(nil, "BACKGROUND")
  b.sel:SetAllPoints()
  b.bar = b:CreateTexture(nil, "ARTWORK")
  b.bar:SetWidth(2)
  b.bar:SetPoint("TOPLEFT")
  b.bar:SetPoint("BOTTOMLEFT")
  b:SetHighlightTexture("Interface\\Buttons\\WHITE8x8")
  b:GetHighlightTexture():SetVertexColor(1, 1, 1, 0.05)
  b.text = ns.text(b, "GameFontHighlight")
  b.text:SetPoint("LEFT", 22, 0)
  b.text:SetPoint("RIGHT", -4, 0)
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  b.text:SetText(L[page.name])
  b:SetScript("OnClick", function() showPage(page) end)
  navEntries[#navEntries + 1] = { frame = b, page = page }
end
layoutNav()

local searchBox = ns.editBox(f, 200, "Search", function(text)
  search = text
  layoutNav()
  if current and matches(current) then return end
  for _, page in ipairs(pages) do -- the open page doesn't match: open the first that does
    if matches(page) then
      showPage(page)
      return
    end
  end
end)
searchBox:SetPoint("RIGHT", closeX, "LEFT", -12, 0)

-- Footer: reset everything on the left; reload (only when needed) and close on the right
local resetAll = ns.button(f, "Reset all settings", 130, 22, function()
  ns.confirm("Reset every TUF setting to its default? (Window spots, sets and saved data stay.)", function()
    wipe(ns.db.opt)
    ns.apply()
  end, { accept = "Reset all" })
end)
resetAll:SetPoint("BOTTOMLEFT", 12, 12)

local close = ns.button(f, "Close", 90, 22, function() f:Hide() end)
close:SetPoint("BOTTOMRIGHT", -14, 12)
local reload = ns.button(f, "Reload UI", 100, 22, function() ReloadUI() end)
reload:SetPoint("RIGHT", close, "LEFT", -8, 0)
ns.select(reload, true)
local notice = ns.text(f, "GameFontNormal")
notice:SetPoint("RIGHT", reload, "LEFT", -10, 0)
notice:SetText(L["Some changes need a reload"])
footer = { update = function()
  notice:SetShown(needsReload)
  reload:SetShown(needsReload)
end }
footer.update()

-- Redraw the open page after any change (also from slash commands, presets, resets).
table.insert(ns.applyFns, function()
  if f:IsShown() then
    refreshPage()
    paintNav()
  end
end)

-- name (optional): open on that page
function ns.openSettings(name)
  f:Show()
  ns.placeSaved(f, "settings")
  local page = current or pages[1]
  for _, pg in ipairs(pages) do if pg.name == name then page = pg end end
  showPage(page)
  updateNavThumb() -- the list's height is known only once shown
end

-- Settings button on the Statistics tab, bottom right
local open = ns.button(ns.tabs[ns.tabIndex("Statistics")].panel, "Settings", 64, 20, function()
  if f:IsShown() then f:Hide() else ns.openSettings() end
end)
open:SetPoint("BOTTOMRIGHT", -10, 8)
table.insert(ns.applyFns, function() open:SetShown(ns.opt("optionsButton")) end)

-- Minimap button (option "minimap"): click opens or closes this window, right-click the quest tracker; drag moves it around the minimap edge
-- (angle in degrees saved in ns.db.minimapAngle).
local mini = CreateFrame("Button", "TUFMinimapButton", Minimap)
mini:SetSize(31, 31)
mini:SetFrameStrata("MEDIUM")
mini:SetFrameLevel(8)
mini:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
local miniIcon = mini:CreateTexture(nil, "BACKGROUND")
miniIcon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
miniIcon:SetSize(20, 20)
miniIcon:SetPoint("TOPLEFT", 7, -5)
local miniBorder = mini:CreateTexture(nil, "OVERLAY")
miniBorder:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
miniBorder:SetSize(53, 53)
miniBorder:SetPoint("TOPLEFT")

local function placeMini()
  local a = math.rad(ns.db.minimapAngle or 225)
  local r = Minimap:GetWidth() / 2 + 10
  mini:ClearAllPoints()
  mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
mini:SetScript("OnClick", function(_, button)
  if button == "RightButton" and ns.opt("quests.on") then
    ns.toggleQuests()
  elseif f:IsShown() then
    f:Hide()
  else
    ns.openSettings()
  end
end)
mini:RegisterForDrag("LeftButton")
mini:SetScript("OnDragStart", function(self)
  self:SetScript("OnUpdate", function()
    local mx, my = Minimap:GetCenter()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    ns.db.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    placeMini()
  end)
end)
mini:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
mini:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_LEFT")
  GameTooltip:SetText(L["TUF"], 1, 1, 1)
  GameTooltip:AddLine(L["Click: settings"], ns.color("accent"))
  if ns.opt("quests.on") then
    GameTooltip:AddLine(L["Right-click: hide or show the quest tracker"], ns.color("accent"))
  end
  GameTooltip:AddLine(L["Drag: move"], ns.color("accent"))
  GameTooltip:Show()
end)
mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
table.insert(ns.applyFns, function()
  mini:SetShown(ns.opt("minimap"))
  placeMini()
end)
