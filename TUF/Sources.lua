-- Stat sources that GetItemStats doesn't cover: enchants and buffs, read from their tooltip text.
-- Forever runs many buffs through server scripts (dummy auras), so the spell data has no stat type and the
-- tooltip text is the only place that names the stat. English wordings are matched exactly; other clients
-- (Spanish) match a translated stat name (ns.L) plus the clause's first number. A client without translations
-- recognises nothing and its stats end up in "Other".

local _, ns = ...
local L = ns.L

local ALL_STATS = { "str", "agi", "sta", "int", "spi" }
local ALL_RES = { "res2", "res3", "res4", "res5", "res6" }

-- Stat name in the text -> our stat ids. Checked in order, first match wins (so "ranged attack power" before
-- "attack power"). Ids: what the Stats panel rows ask for (row.src in Stats.lua).
local NAMES = {
  { "all stats", ALL_STATS }, { "all attributes", ALL_STATS }, { "all resistances", ALL_RES },
  { "ranged attack power", { "rap" } }, { "attack power", { "ap" } },
  { "strength", { "str" } }, { "agility", { "agi" } }, { "stamina", { "sta" } },
  { "intellect", { "int" } }, { "spirit", { "spi" } },
  { "damage and healing", { "sp", "heal" } }, { "spell power", { "sp", "heal" } }, { "spell damage", { "sp" } },
  { "healing", { "heal" } },
  { "fire resistance", { "res2" } }, { "nature resistance", { "res3" } }, { "frost resistance", { "res4" } },
  { "shadow resistance", { "res5" } }, { "arcane resistance", { "res6" } },
  { "armor", { "armor" } }, { "defense", { "def" } },
}

local function classify(name)
  for _, e in ipairs(NAMES) do
    if name:find(L[e[1]]:lower(), 1, true) then return e[2] end
  end
end

-- GetManaRegen only counts "mod power regen" auras (85). Buffs that hand out mana in ticks (periodic energize, 24)
-- are missing from it. Any interval other than 5 s is a tick; at 5 s both kinds read the same, so these are the
-- aura 24 ones. Source: wago.tools SpellEffect, build 1.60.1.71139.
local TICKS_5S = {}
for _, id in ipairs({
  19742, 19850, 19852, 19853, 19854, 25290, 25894, 25918, -- Blessing of Wisdom, Greater Blessing of Wisdom
  18194, 25694, 25941, 29040, -- Mana Regeneration and Well Fed (food), Fizzy Energy Drink
  24268, 446088, 1307068, -- Mar'li's Brain Boost, Leyline Attunement, Terenas' Wisdom
}) do TICKS_5S[id] = true end

local function put(out, ids, label, value, pct, tick)
  for _, id in ipairs(ids) do
    out[id] = out[id] or {}
    table.insert(out[id], { label = label, value = value, pct = pct, tick = tick })
  end
end

-- One clause, lowercased: "strength increased by 20", "increases armor by 285", "+3 stamina", "stamina +3",
-- "all stats increased by 8%", "restores 30 mana every 5 seconds", "10 mana regen every 5 seconds",
-- "gain 10 mana every 2 seconds" (converted to mana per 5 seconds).
local MANA = { "(%d+) mana regen every ([%d%.]+) sec", "(%d+) mana every ([%d%.]+) sec", "(%d+) mana per ([%d%.]+) sec",
  "mana regeneration increased by (%d+) every ([%d%.]+) sec" }
local function clause(c, label, out, spellID)
  for _, pattern in ipairs(MANA) do
    local mana, every = c:match(pattern)
    mana, every = tonumber(mana or ""), tonumber(every or "")
    if mana and every and every > 0 then
      return put(out, { "mp5" }, label, mana * 5 / every, false, every ~= 5 or TICKS_5S[spellID or 0] or false)
    end
  end
  local name, num, pct = c:match("^(.-) increased by ([%d%.]+)(%%?)")
  if not name then name, num, pct = c:match("^(.-) by ([%d%.]+)(%%?)") end
  if not name then num, pct, name = c:match("^%+([%d%.]+)(%%?) (.+)$") end
  if not name then name, num, pct = c:match("^(.-) %+([%d%.]+)(%%?)$") end
  if not name and ns.locale ~= "enUS" then
    -- other clients: "restaura 30 p. de maná cada 5 s", "fuerza aumentada en 20", "+3 a aguante"
    if c:find(L["mana"]:lower(), 1, true) then
      local mana, every = c:match("(%d+)%D+(%d+%.?%d*)")
      mana, every = tonumber(mana or ""), tonumber(every or "")
      if mana and every and every > 0 then
        return put(out, { "mp5" }, label, mana * 5 / every, false, every ~= 5 or TICKS_5S[spellID or 0] or false)
      end
      return
    end
    name, num, pct = c, c:match("(%d+%.?%d*)(%%?)")
  end
  local ids = name and classify(name)
  if ids and tonumber(num) then put(out, ids, label, tonumber(num), pct == "%") end
end

-- Parse tooltip text into out[id] = { {label, value, pct}, ... }. A line "Name: text" (the sub-benefits of
-- Camp Benefits) is labelled "<label>: Name". spellID (buffs only): tells mana ticks from mana regen, e.tick.
function ns.parseStatText(text, label, out, spellID)
  for line in text:gmatch("[^\n]+") do
    local l = label
    local sub, body = line:match("^%s*([^:]+):%s*(.+)$")
    if sub and not sub:find("%d") then l, line = label .. ": " .. sub, body end
    -- sentences end at ". "; other clients keep one-letter abbreviations ("30 p. de maná", "5 s.") in the sentence
    line = line:lower()
    if ns.locale == "enUS" then line = line:gsub("%.%s+", "\t") else line = line:gsub("([^%s%.][^%s%.])%.%s+", "%1\t") end
    line = line:gsub("%.%s*$", "")
    for sentence in line:gmatch("[^\t]+") do
      for piece in sentence:gsub("by up to ", "by "):gmatch("[^,]+") do
        -- "stamina +3 and armor +24": split on "and" only between two numbered parts, so "damage and
        -- healing ... by 23" and "haste to all spells and attacks" stay whole
        local a, b = piece:match("^(.-%d[^%d]-) and (.*%d.*)$")
        for _, c in ipairs(a and { a, b } or { piece }) do clause(c:match("^%s*(.-)%s*$"), l, out, spellID) end
      end
    end
  end
  return out
end

local function secret(v) return issecretvalue and issecretvalue(v) end

-- Adds the player's buffs to out; returns true when some buff text was hidden (combat).
local function buffSources(out)
  local hidden = false
  for i = 1, 40 do
    -- (throws "Auras cannot be accessed when secret while tainted" in restricted moments)
    local ok, a = pcall(C_UnitAuras.GetBuffDataByIndex, "player", i)
    if not ok then hidden = true; break end
    if not a then break end
    if secret(a.name) or secret(a.auraInstanceID) then
      hidden = true
    else
      local spellID = not secret(a.spellId) and a.spellId or nil
      local data = C_TooltipInfo.GetUnitBuffByAuraInstanceID("player", a.auraInstanceID)
      for j, line in ipairs(data and data.lines or {}) do
        local text = line.leftText
        if j > 1 and text then
          if secret(text) then hidden = true else ns.parseStatText(text, a.name, out, spellID) end
        end
      end
    end
  end
  return hidden
end

-- Everything the player has now: out[id] = list, plus true when some buff text was hidden (combat).
function ns.statSources()
  local out = {}
  for slot = INVSLOT_FIRST_EQUIPPED or 1, INVSLOT_LAST_EQUIPPED or 19 do
    local text = ns.enchant("player", slot) -- nil when hidden or no enchant
    if text then ns.parseStatText(text, L["Enchant: "] .. (GetInventoryItemLink("player", slot) or slot), out) end
  end
  return out, buffSources(out)
end

-- Mana per 5 seconds from buffs that GetManaRegen leaves out, plus true when some buff text was hidden.
function ns.manaTicks()
  local out, sum = {}, 0
  local hidden = buffSources(out)
  for _, e in ipairs(out.mp5 or {}) do
    if e.tick then sum = sum + e.value end
  end
  return sum, hidden
end
