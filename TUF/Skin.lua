-- Skin helpers: Blizzard's own frames in the TUF look (Options, AddOn list, Macros). Blizzard's art is hidden
-- with alpha 0, so its code that swaps atlases on hover, press or select keeps working unseen, and a flat box goes
-- behind. Clicks still reach Blizzard's own widgets: nothing of ours runs in their place (no taint).

local _, ns = ...

local painters = {} -- recolor functions of skinned parts, run when the theme changes
table.insert(ns.applyFns, function() for _, paint in ipairs(painters) do paint() end end)
local function painter(fn)
  painters[#painters + 1] = fn
  fn()
end

local function isTexture(r) return r and r.IsObjectType and r:IsObjectType("Texture") end

-- Hides every texture drawn on f itself (not on its children), except those in keep ({[texture] = true}).
function ns.strip(f, keep)
  if not f then return end
  for _, r in ipairs({ f:GetRegions() }) do
    if isTexture(r) and not (keep and keep[r]) then r:SetAlpha(0) end
  end
end

-- Hides f's textures with these keys (f.Left, f.Middle...).
function ns.stripKeys(f, ...)
  for _, k in ipairs({ ... }) do
    if f and f[k] and f[k].SetAlpha then f[k]:SetAlpha(0) end
  end
end

-- Flat box behind f: a child one level under it, so f's own text and icons stay on top. Offsets l, t, r, b grow
-- it past f's edges (default 0). Made once; returns it.
function ns.backdrop(f, role, l, t, r, b)
  if f.tufBox then return f.tufBox end
  local box = CreateFrame("Frame", nil, f, "BackdropTemplate")
  box:SetPoint("TOPLEFT", -(l or 0), t or 0)
  box:SetPoint("BOTTOMRIGHT", r or 0, -(b or 0))
  box:SetFrameLevel(math.max(0, f:GetFrameLevel() - 1))
  ns.flat(box, role or "button")
  f.tufBox = box
  return box
end

-- Hover lights box's border (accent again on leave while f.tufSelected).
function ns.hoverBorder(f, box)
  f:HookScript("OnEnter", function() ns.border(box, "hover") end)
  f:HookScript("OnLeave", function() ns.border(box, f.tufSelected and "accent" or "normal") end)
end

-- A window: Blizzard's frame art (ButtonFrameTemplate, SettingsFrameTemplate) hidden, the TUF window box behind
-- (its opacity: window key's background option), the title in the theme's title color, a flat close button.
function ns.skinWindow(f, key)
  if not f or f.tufWindow then return f and f.tufWindow end
  for _, k in ipairs({ "NineSlice", "Bg", "TopTileStreaks", "PortraitContainer", "Inset", "Background" }) do
    if f[k] and f[k].SetAlpha then f[k]:SetAlpha(0) end
  end
  ns.strip(f)
  local bg = CreateFrame("Frame", nil, f, "BackdropTemplate")
  bg:SetAllPoints()
  bg:SetFrameLevel(f:GetFrameLevel())
  ns.windowBg(bg, key)
  f.tufWindow = bg
  local title = f.TitleContainer and f.TitleContainer.TitleText
  if title then ns.title(title) end
  ns.skinClose(f.CloseButton or f.ClosePanelButton)
  return bg
end

-- Blizzard's close button, restyled where it is: our box and X on it, its own click.
function ns.skinClose(b)
  if not b or b.tufSkinned then return end
  b.tufSkinned = true
  ns.strip(b)
  b:SetSize(20, 20)
  local box = ns.backdrop(b, "button")
  for _, angle in ipairs({ 45, -45 }) do
    local line = box:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.85, 0.85, 0.85, 1)
    line:SetSize(12, 2)
    line:SetPoint("CENTER")
    line:SetRotation(math.rad(angle))
  end
  ns.hoverBorder(b, box)
end

-- A text button (UIPanelButtonTemplate, SharedButtonSmallTemplate, the keybinding buttons...).
function ns.skinButton(b)
  if not b or b.tufSkinned then return end
  b.tufSkinned = true
  ns.strip(b)
  ns.hoverBorder(b, ns.backdrop(b, "button"))
end

local CHECK = "Interface\\Buttons\\UI-CheckBox-Check"

-- A checkbox: a size px box (default 16) in its middle, the check in the accent color. Blizzard's tri-state
-- boxes (AddOn list) tint and desaturate the check themselves: call ns.tintCheck(cb) after they draw.
function ns.skinCheck(cb, size)
  if not cb or cb.tufSkinned then return end
  cb.tufSkinned = true
  size = size or 16
  ns.strip(cb)
  local box = CreateFrame("Frame", nil, cb, "BackdropTemplate")
  box:SetSize(size, size)
  box:SetPoint("CENTER")
  box:SetFrameLevel(math.max(0, cb:GetFrameLevel() - 1))
  ns.flat(box, "button")
  cb.tufBox = box
  for _, kind in ipairs({ "Checked", "DisabledChecked" }) do
    cb["Set" .. kind .. "Texture"](cb, CHECK)
    local t = cb["Get" .. kind .. "Texture"](cb)
    if t then
      t:SetAlpha(kind == "Checked" and 1 or 0.5)
      t:ClearAllPoints()
      t:SetPoint("CENTER", 1, 0)
      t:SetSize(size + 8, size + 8)
      t:SetDesaturated(true)
    end
  end
  ns.hoverBorder(cb, box)
  painter(function() ns.tintCheck(cb) end)
end

-- The check in the accent color; grey while Blizzard desaturated it (an addon on for some characters only).
function ns.tintCheck(cb)
  local t = cb:GetCheckedTexture()
  if not t then return end
  if cb.state and Enum.AddOnEnableState and cb.state == Enum.AddOnEnableState.Some then
    t:SetVertexColor(0.6, 0.6, 0.6)
  else
    t:SetDesaturated(true)
    t:SetVertexColor(ns.color("accent"))
  end
end

-- MinimalScrollBar (and the ScrollBar of ScrollFrameTemplate): no track or arrows, a thin bar for the thumb.
function ns.skinScrollBar(sb)
  if not sb or sb.tufSkinned then return end
  sb.tufSkinned = true
  ns.strip(sb)
  for _, k in ipairs({ "Back", "Forward" }) do
    if sb[k] then sb[k]:SetAlpha(0) end
  end
  local thumb = sb.Track and sb.Track.Thumb
  if not thumb then return end
  ns.strip(sb.Track)
  ns.strip(thumb)
  local bar = thumb:CreateTexture(nil, "OVERLAY")
  bar:SetPoint("TOP")
  bar:SetPoint("BOTTOM")
  bar:SetWidth(4)
  local over = false
  local function paint()
    bar:SetColorTexture(ns.color(over and "accent" or "hover"))
    bar:SetAlpha(over and 1 or 0.7)
  end
  thumb:HookScript("OnEnter", function() over = true; paint() end)
  thumb:HookScript("OnLeave", function() over = false; paint() end)
  painter(paint)
end

-- An edit box (SearchBoxTemplate, InputBoxTemplate): its frame art hidden, our box (the search icon stays).
function ns.skinEditBox(e)
  if not e or e.tufSkinned then return end
  e.tufSkinned = true
  ns.stripKeys(e, "Left", "Right", "Middle", "Mid")
  ns.backdrop(e, "button", 4, 2, 0, 2)
end

-- A "v" at the right end of a box (a font "v" sits low and differs per font).
function ns.chevron(f, x)
  for i, angle in ipairs({ -45, 45 }) do
    local line = f:CreateTexture(nil, "OVERLAY")
    line:SetColorTexture(0.8, 0.8, 0.8, 1)
    line:SetSize(7, 2)
    line:SetPoint("CENTER", f, "RIGHT", (x or -12) + (i == 1 and -2 or 2), 0)
    line:SetRotation(math.rad(angle))
  end
end

-- A small arrow button (slider and dropdown steppers): its art hidden, "<" or ">" on our box.
local function stepper(b, glyph)
  if not b or b.tufSkinned then return end
  b.tufSkinned = true
  ns.strip(b)
  local box = ns.backdrop(b, "button", 2, 2, 2, 2)
  local t = ns.text(box, "GameFontHighlightSmall")
  t:SetPoint("CENTER")
  t:SetText(glyph)
  ns.hoverBorder(b, box)
end

-- A dropdown button (WowStyle1/2DropdownTemplate). The menu it opens stays Blizzard's.
function ns.skinDropdown(d)
  if not d or d.tufSkinned then return end
  d.tufSkinned = true
  ns.stripKeys(d, "Background", "Arrow")
  ns.strip(d)
  local box = ns.backdrop(d, "button")
  ns.chevron(box)
  ns.hoverBorder(d, box)
end

-- A dropdown with < > steppers (Settings rows).
function ns.skinDropdownSteppers(c)
  if not c then return end
  ns.skinDropdown(c.Dropdown)
  stepper(c.DecrementButton, "<")
  stepper(c.IncrementButton, ">")
end

-- MinimalSliderWithSteppersTemplate: a thin bar, a knob in the accent color, flat < > buttons.
function ns.skinSlider(sw)
  if not sw or sw.tufSkinned or not sw.Slider then return end
  sw.tufSkinned = true
  local s = sw.Slider
  ns.strip(s)
  local bar = CreateFrame("Frame", nil, s, "BackdropTemplate")
  bar:SetPoint("LEFT")
  bar:SetPoint("RIGHT")
  bar:SetHeight(6)
  bar:SetFrameLevel(math.max(0, s:GetFrameLevel() - 1))
  ns.flat(bar, "bar")
  local thumb = s:GetThumbTexture()
  if thumb then
    local knob = s:CreateTexture(nil, "OVERLAY")
    knob:SetSize(8, 16)
    knob:SetPoint("CENTER", thumb, "CENTER")
    painter(function() knob:SetColorTexture(ns.color("accent")) end)
  end
  stepper(sw.Back, "<")
  stepper(sw.Forward, ">")
end

-- A tab: flat card, accent border and white label while selected(). Call tab.tufPaint() after it changes.
function ns.skinTab(tab, selected)
  if not tab or tab.tufSkinned then return end
  tab.tufSkinned = true
  ns.strip(tab)
  local box = ns.backdrop(tab, "card", 0, -2, 0, 0)
  function tab.tufPaint()
    ns.strip(tab) -- some tabs show other textures per state
    local on = selected()
    tab.tufSelected = on or nil
    ns.border(box, on and "accent" or "normal")
    local fs = tab.Text or (tab.GetFontString and tab:GetFontString())
    if fs and tab.IsEnabled and not tab:IsEnabled() then
      fs:SetTextColor(0.5, 0.5, 0.5)
    elseif fs then
      fs:SetTextColor(ns.color(on and "title" or "accent"))
    end
  end
  ns.hoverBorder(tab, box)
  painter(tab.tufPaint)
end

-- A list row's highlight as in our lists: a faint white wash.
function ns.flatHighlight(b)
  local h = b and b.GetHighlightTexture and b:GetHighlightTexture()
  if not h then return end
  h:SetTexture("Interface\\Buttons\\WHITE8x8")
  h:SetVertexColor(1, 1, 1, 0.06)
end

-- A divider line (Blizzard's gold divider atlases) as a 1 px line in the border color.
function ns.flatDivider(t)
  if not t then return end
  t:SetAlpha(1)
  t:SetHeight(1)
  painter(function() t:SetColorTexture(ns.color("border")) end)
end

-- Runs fn(frame, elementData) on every frame of a ScrollBox each time Blizzard fills one in, and on those shown now.
function ns.onScrollFrames(scrollBox, fn)
  if not scrollBox then return end
  if ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
    ScrollUtil.AddInitializedFrameCallback(scrollBox, function(_, frame, data) fn(frame, data) end, scrollBox)
  end
  if scrollBox.ForEachFrame then scrollBox:ForEachFrame(fn) end
end

-- Runs fn once Blizzard addon name is loaded (now if it already is).
function ns.whenLoaded(name, fn)
  if C_AddOns.IsAddOnLoaded(name) then fn(); return end
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("ADDON_LOADED")
  ev:SetScript("OnEvent", function(self, _, loaded)
    if loaded ~= name then return end
    self:UnregisterAllEvents()
    fn()
  end)
end

-- Runs fn at login, once our saved options are loaded.
function ns.atLogin(fn)
  local ev = CreateFrame("Frame")
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    fn()
  end)
end
