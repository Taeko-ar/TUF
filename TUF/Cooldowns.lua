-- Profession cooldown alarm for all your characters: while a long profession cooldown is ready on any of them, big
-- flashing text says which and where, and the raid warning sound repeats until it is used. Off: settings window or /tuf cd off. Status: /tuf cd.
-- "Snooze" under the text (or /tuf cd snooze [minutes]) silences the cooldowns ready right now for an hour; one that
-- becomes ready later still sounds. Saved in ns.db.cdSnooze ["label|name"] = server time, so it survives a reload.
-- The text is our own frame, not RaidWarningFrame: adding messages there taints it, and boss warnings use secret text.
-- Options: which cooldowns ring ("cd.<key>"), sound (on/off, which, channel, seconds between), text size, spot,
-- flash colors and speed, snooze length and button, start delay after login, ringing in combat.

local _, ns = ...
local L = ns.L

-- The profession cooldowns over 20 h on Forever (wago.tools, build 1.60.1.71139).
-- lines: profession skill lines (base, Forever's child). Transmutes share one cooldown (spell category 310).
-- Left out: Iron to Gold and Mithril to Truesilver (1 h each), Snowmaster 9000 (snowballs).
ns.COOLDOWNS = {
  { key = "salt", label = "Salt Shaker", lines = { [165] = true, [2945] = true }, rank = 250, item = 15846 },
  { key = "mooncloth", label = "Mooncloth", lines = { [197] = true, [2948] = true }, spells = { 18560 } },
  { key = "transmute", label = "Transmute", lines = { [171] = true, [2937] = true },
    spells = { 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 1317279 } },
}
local TRACKED = ns.COOLDOWNS
local MIN_CD = 60 -- anything shorter is the global cooldown or the like

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Seconds left, or nil when there is no long cooldown or it can't be read (secret in combat, not loaded yet).
local function remaining(start, duration)
  if secret(start) or secret(duration) or not start or not duration or duration <= MIN_CD then return end
  local now = GetTime()
  if start > now + 1 then start = start - 2 ^ 32 / 1000 end -- started before the PC booted: the clock wraps
  local left = start + duration - now
  return left > 0 and left or nil
end

local function itemLeft(id)
  local start, duration = C_Container.GetItemCooldown(id)
  return remaining(start, duration)
end

local function spellLeft(id)
  local cd = C_Spell.GetSpellCooldown(id)
  return cd and remaining(cd.startTime, cd.duration)
end

-- IsSpellKnown can say no for recipes, and recipe data may need the profession window opened once.
local function knows(id)
  if C_SpellBook.IsSpellKnown(id) then return true end
  local info = C_TradeSkillUI.GetRecipeInfo(id)
  return info and info.learned
end

local function hasProfession(t)
  local p1, p2 = GetProfessions()
  for _, index in pairs({ p1 or false, p2 or false }) do
    if index then
      local _, _, rank, _, _, _, line = GetProfessionInfo(index)
      if t.lines[line] and (rank or 0) >= (t.rank or 0) then return true end
    end
  end
end

-- "Name Surname": on Forever UnitName gives the surname second, or the name already includes it.
local function playerName()
  local name, surname = UnitName("player")
  if secret(name) or secret(surname) or not name or name == UNKNOWNOBJECT then return end
  if surname and surname ~= "" and not name:find(" ", 1, true) then name = name .. " " .. surname end
  return name
end

-- Save this character's cooldowns in ns.db.cds[guid]: {name, have = {[key]}, readyAt = {[key] = server time}, known}.
-- The end time is kept, so a cooldown that can't be read right now still counts as running.
-- ponytail: a cooldown the game resets early stays quiet until its saved end time; clear readyAt if that ever happens.
local function saveMine()
  local guid, name = UnitGUID("player"), playerName()
  if secret(guid) or not guid or not name then return end
  ns.db.cds[guid] = ns.db.cds[guid] or { known = {}, readyAt = {} }
  local saved, now = ns.db.cds[guid], GetServerTime()
  saved.name, saved.have = name, {}
  for _, t in ipairs(TRACKED) do
    if hasProfession(t) then
      local left, have
      if t.item then
        have = (C_Item.GetItemCount(t.item, true, false, true, true) or 0) > 0 -- bags, bank and warband bank
        left = have and itemLeft(t.item)
      else
        for _, id in ipairs(t.spells) do
          if not saved.known[id] and knows(id) then saved.known[id] = true end
          if saved.known[id] then
            have = true
            left = math.max(left or 0, spellLeft(id) or 0)
          end
        end
      end
      if have then
        saved.have[t.key] = true
        if left and left > 0 then saved.readyAt[t.key] = now + left end
      end
    end
  end
end

-- Every character's cooldowns, as each one last saved them: { {label, name, left} }, by name; left is 0 when ready.
function ns.professionCooldowns()
  ns.db.cds = ns.db.cds or {}
  saveMine()
  local now, out = GetServerTime(), {}
  for _, saved in pairs(ns.db.cds) do
    for _, t in ipairs(TRACKED) do
      if saved.name and saved.have and saved.have[t.key] then -- the first version saved neither
        out[#out + 1] = { label = t.label, name = saved.name, left = math.max(0, (saved.readyAt[t.key] or 0) - now) }
      end
    end
  end
  table.sort(out, function(x, y)
    if x.name ~= y.name then return x.name < y.name end
    return x.label < y.label
  end)
  return out
end

-- Alarm ----------------------------------------------------------------------------------------------------------

local alarm = CreateFrame("Frame", nil, UIParent)
alarm:SetSize(900, 160)
alarm:SetFrameStrata("HIGH")
alarm:Hide()
local text = ns.text(alarm, "GameFontNormalHuge", 36)
local textFont = { text:GetFont() }
text:SetPoint("TOP")
text:SetWidth(900)
alarm:SetScript("OnUpdate", function()
  local period = ns.opt("cd.flash")
  text:SetTextColor(ns.color(GetTime() % period < period / 2 and "cd1" or "cd2"))
end)

local function snoozeSeconds() return ns.opt("cd.snooze") * 60 end
local started, lastSound, testUntil = false, nil, 0
local ringing = {} -- snooze keys of the lines shown now

local function snooze(seconds)
  ns.db.cdSnooze = ns.db.cdSnooze or {}
  local untilTime = GetServerTime() + (seconds or snoozeSeconds())
  for _, key in ipairs(ringing) do ns.db.cdSnooze[key] = untilTime end
  testUntil = 0
  return #ringing
end

local check
local snoozeButton = ns.button(alarm, "Snooze", 110, 22, function()
  snooze()
  check()
end)
snoozeButton:SetPoint("TOP", text, "BOTTOM", 0, -8)

-- "1 h", "90 min"
local function duration(minutes)
  if minutes % 60 == 0 then return L["%d h"]:format(minutes / 60) end
  return L["%d min"]:format(minutes)
end

local function layout()
  alarm:ClearAllPoints()
  alarm:SetPoint("TOP", UIParent, "TOP", ns.opt("cd.x"), ns.opt("cd.y"))
  text:SetFont(textFont[1], ns.opt("cd.size"), textFont[3])
  snoozeButton.text:SetText(L["Snooze "] .. duration(ns.opt("cd.snooze")))
  snoozeButton:SetShown(ns.opt("cd.snoozeButton"))
end

local function tracked(label)
  for _, t in ipairs(TRACKED) do
    if t.label == label then return ns.opt("cd." .. t.key) ~= false end
  end
  return true
end

function check()
  if not started then return end
  local lines, now = {}, GetServerTime()
  ringing = {}
  if GetTime() < testUntil then lines[1] = L["%s IS READY ON %s!"]:format(L["TEST"], playerName() or L["YOU"]) end
  local quiet = not ns.opt("cd.combat") and InCombatLockdown() and GetTime() >= testUntil
  if ns.opt("cdAlarm") and not quiet then
    local snoozed = ns.db.cdSnooze or {}
    for _, cd in ipairs(ns.professionCooldowns()) do
      local key = cd.label .. "|" .. cd.name
      if cd.left > 0 then snoozed[key] = nil end -- used: the next time it is ready rings again
      if cd.left <= 0 and (snoozed[key] or 0) <= now and tracked(cd.label) then
        lines[#lines + 1] = L["%s IS READY ON %s!"]:format(L[cd.label]:upper(), cd.name)
        ringing[#ringing + 1] = key
      end
    end
  end
  alarm:SetShown(#lines > 0)
  if #lines == 0 then
    lastSound = nil -- the next alarm sounds at once
    return
  end
  text:SetText(table.concat(lines, "\n"))
  if not lastSound or GetTime() - lastSound >= ns.opt("cdInterval") then
    lastSound = GetTime()
    -- Master (default): heard even with sound effects off
    if ns.opt("cd.sound") then PlaySound(SOUNDKIT[ns.opt("cd.soundKit")] or SOUNDKIT.RAID_WARNING, ns.opt("cd.channel")) end
  end
end
table.insert(ns.applyFns, function() -- turning it off stops it at once
  layout()
  check()
end)

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
  C_Timer.After(ns.opt("cd.delay"), function() -- bags, recipes and cooldowns load after login
    started = true
    C_Timer.NewTicker(1, check)
  end)
end)

-- /tuf test: the alarm for 15 seconds, even when it is off or nothing is ready; again stops it
function ns.testCooldownAlarm()
  if GetTime() < testUntil then
    testUntil = 0
    ns.msg("Alarm test stopped.")
  else
    testUntil, lastSound = GetTime() + 15, nil
    ns.msg("Alarm test for 15 seconds. /tuf test again to stop it.")
  end
  check()
end

-- /tuf cd, /tuf cd on, /tuf cd off, /tuf cd snooze [minutes], /tuf cd forget <full name> (deleted characters)
function ns.cooldownCommand(arg)
  local forget = arg:match("^forget%s+(.+)$")
  if forget then
    local found = ns.forgetCooldownCharacter(forget)
    ns.msg(found and L["Forgot %s. Logging in on that character adds it again."]:format(found)
      or L["No saved character named %s."]:format(forget))
    return
  end
  local minutes = arg:match("^snooze%s*(%d*)$")
  if minutes then
    local n = snooze(tonumber(minutes) and tonumber(minutes) * 60)
    check()
    ns.msg(n > 0 and L["Snoozed for %d minutes."]:format(tonumber(minutes) or ns.opt("cd.snooze")) or "Nothing is ringing.")
    return
  end
  if arg == "on" or arg == "off" then ns.setOpt("cdAlarm", arg == "on") end
  ns.msg(L[ns.opt("cdAlarm") and "Profession cooldown alarm is ON (/tuf cd off)" or "Profession cooldown alarm is OFF (/tuf cd on)"])
  local list = ns.professionCooldowns()
  for _, cd in ipairs(list) do
    ns.msg(cd.name .. " - " .. L[cd.label] .. ": " .. (cd.left > 0 and SecondsToTime(cd.left) or "|cff20ff20" .. L["ready"] .. "|r"))
  end
  if #list == 0 then ns.msg("No profession cooldowns found. If you have one, open its profession window once.") end
end

-- Saved characters (settings window, Debug page): names, sorted.
function ns.cooldownCharacters()
  local out = {}
  for _, saved in pairs(ns.db.cds or {}) do
    if saved.name then out[#out + 1] = saved.name end
  end
  table.sort(out)
  return out
end

-- Removes a character (by full name, any case) from the alarm; returns its name, or nil if none matched.
function ns.forgetCooldownCharacter(name)
  local found
  name = name:lower()
  for guid, saved in pairs(ns.db.cds or {}) do
    if saved.name and saved.name:lower() == name then
      ns.db.cds[guid] = nil
      found = saved.name
    end
  end
  if found then check() end
  return found
end

function ns.clearCooldownSnoozes()
  ns.db.cdSnooze = nil
  check()
end
