-- Side panel to the right of the Character tab. Mode "stats" (this file): base stats, melee, ranged, spell,
-- defenses and resistances, each with a tooltip. Mode "sets": equipment sets (Sets.lua).

local _, ns = ...
local L = ns.L

local ROW = 12
local sourceLines -- defined below the rows

local side = CreateFrame("Frame", nil, ns.frame, "BackdropTemplate")
ns.side = side
side:SetPoint("TOPLEFT", ns.frame, "TOPRIGHT", 2, 0)
side:SetPoint("BOTTOMLEFT", ns.frame, "BOTTOMRIGHT", 2, 0)
side:SetWidth(170)
side:Hide()
ns.windowBg(side, "character")
table.insert(ns.applyFns, function() side:SetWidth(ns.opt("char.sideWidth")) end)

local statsBox = CreateFrame("Frame", nil, side)
statsBox:SetAllPoints()
ns.sideModes = { stats = statsBox } -- Sets.lua adds "sets"

function ns.sideMode() return ns.db.side or nil end -- "stats", "sets" or nil (closed; saved as false)

-- A mode turned off in the settings ("side.stats", "side.sets") stays closed, but is still remembered.
function ns.setSide(mode)
  ns.db.side = mode or false
  if mode and not ns.opt("side." .. mode) then mode = nil end
  side:SetShown(mode ~= nil)
  for m, box in pairs(ns.sideModes) do box:SetShown(m == mode) end
  ns.updateSide()
end

function ns.hideSide() side:Hide() end

function ns.updateSide()
  if not side:IsShown() then return end
  if ns.db.side and not ns.opt("side." .. ns.db.side) then ns.setSide(nil) return end
  local box = ns.sideModes[ns.db.side]
  if box and box.update then box.update() end
end

-- Rows --------------------------------------------------------------------------------------------------------

local lines = {}

local function line(i)
  local l = lines[i]
  if not l then
    l = CreateFrame("Frame", nil, statsBox)
    l:SetHeight(ROW)
    l:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW)
    l:SetPoint("TOPRIGHT", -6, -6 - (i - 1) * ROW)
    l.label = ns.text(l, "GameFontNormalSmall")
    l.value = ns.text(l, "GameFontHighlightSmall")
    l.value:SetPoint("RIGHT", -2, 0)
    l:SetScript("OnEnter", function(self)
      if not self.tip or not ns.opt("stats.tips") then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.tipTitle, 1, 1, 1)
      local r, g, b = ns.color("accent")
      GameTooltip:AddLine(self.tip, r, g, b, true)
      if (self.keys or self.src) and ns.opt("statSources") then sourceLines(self) end
      GameTooltip:Show()
    end)
    l:SetScript("OnLeave", function() GameTooltip:Hide() end)
    lines[i] = l
  end
  return l
end

local function round(v) return math.floor(v + 0.5) end

local function signed(label, v, pctOf)
  local c = v >= 0 and { 0.2, 1, 0.2 } or { 1, 0.25, 0.25 }
  GameTooltip:AddDoubleLine(label, pctOf and ("%+d (%d%%)"):format(round(v), pctOf) or ("%+d"):format(round(v)),
    1, 1, 1, c[1], c[2], c[3])
end

-- Advanced option: every equipped item, enchant and buff that adds this stat, then "Other" for the rest
-- (talents, racials, set bonuses, anything the text parser doesn't know).
sourceLines = function(row)
  GameTooltip:AddLine(" ")
  local sum, shown = 0, 0
  if row.keys then
    local list, total = ns.gearStat(row.keys)
    for _, e in ipairs(list) do signed(e[1], e[2]) end
    sum, shown = total, #list
  end
  local hidden
  if row.src then
    local all
    all, hidden = ns.statSources()
    for _, e in ipairs(all[row.src] or {}) do
      if e.pct and row.total then
        -- shortcut: assumes the % applies last, to everything else; off by a point or two when % buffs stack
        local v = row.total - row.total / (1 + e.value / 100)
        signed(e.label, v, e.value)
        sum = sum + v
      elseif e.pct then
        GameTooltip:AddDoubleLine(e.label, ("%+d%%"):format(e.value), 1, 1, 1, 0.2, 1, 0.2)
      else
        signed(e.label, e.value)
        sum = sum + e.value
      end
      shown = shown + 1
    end
  end
  if shown == 0 then GameTooltip:AddLine(L["No gear, enchant or buff adds this."], 0.6, 0.6, 0.6) end
  if hidden then GameTooltip:AddLine(L["Some buffs are hidden in combat."], 0.6, 0.6, 0.6) end
  local rest = row.bonus and round(row.bonus - sum) or 0
  if rest ~= 0 then signed(L["Other (talents, racials, set bonuses)"], rest) end
end

local function n(fn, ...) -- a stat function's value, 0 when this client hasn't got it
  if not fn then return 0 end
  return fn(...) or 0
end

local function pct(v) return ("%.2f%%"):format(v) end

-- value colored green when buffed above base, red when below (option "stats.colors")
local function buffed(value, pos, neg)
  if not ns.opt("stats.colors") then return tostring(value) end
  local c = (neg or 0) < 0 and ns.hex("bad") or (pos or 0) > 0 and ns.hex("good") or "|cffffffff"
  return c .. value .. "|r"
end

local STAT_TIPS = {
  "Increases melee attack power and the block value of shields.",
  "Increases attack power, critical strike chance, armor and dodge chance.",
  "Increases health.",
  "Increases mana and spell critical strike chance.",
  "Increases health and mana regeneration while not casting.",
}
local SCHOOLS = { "Holy", "Fire", "Nature", "Frost", "Shadow", "Arcane" } -- spell schools 2..7
local STAT_KEYS = { "STRENGTH", "AGILITY", "STAMINA", "INTELLECT", "SPIRIT" }
local STAT_IDS = { "str", "agi", "sta", "int", "spi" }
local function mod(...) -- { "ITEM_MOD_X_SHORT", ... }
  local t = {}
  for i, k in ipairs({ ... }) do t[i] = "ITEM_MOD_" .. k .. "_SHORT" end
  return t
end

local function rows()
  local out = {}
  local on = true -- the current section is shown (options "stats.<section>")
  local function head(text, key)
    on = ns.opt("stats." .. key)
    if on then out[#out + 1] = { head = L[text] } end
  end
  -- keys: GetItemStats keys behind this stat (gear breakdown); bonus: total above base, for the remainder line;
  -- src: stat id for enchants and buffs (Sources.lua); total: current value, to turn % buffs into points
  local function add(label, value, tip, keys, bonus, src, total)
    if not on then return end
    out[#out + 1] = { label = L[label], value = value, tip = L[tip], keys = keys, bonus = bonus, src = src, total = total }
  end

  head("Base Stats", "base")
  for i = 1, 5 do
    local _, effective, pos, neg = UnitStat("player", i) -- 1st value is not the base on this client
    local bonus = (pos or 0) + (neg or 0)
    add(_G["SPELL_STAT" .. i .. "_NAME"], buffed(effective, pos, neg),
      L["%s\n\nBase %d, from gear and buffs %+d."]:format(L[STAT_TIPS[i]], (effective or 0) - bonus, bonus),
      mod(STAT_KEYS[i]), bonus, STAT_IDS[i], effective)
  end

  head(MELEE or "Melee", "melee")
  local minD, maxD, minOff, maxOff = UnitDamage("player")
  local speed, offSpeed = UnitAttackSpeed("player")
  local dmgTip = L["Main hand: %d-%d every %.2f s (%.1f damage per second)."]:format(minD or 0, maxD or 0, speed or 0,
    speed and speed > 0 and ((minD + maxD) / 2) / speed or 0)
  if offSpeed and minOff then
    dmgTip = dmgTip .. "\n" .. L["Off hand: %d-%d every %.2f s."]:format(minOff, maxOff, offSpeed)
  end
  add(DAMAGE or "Damage", ("%d-%d"):format(math.floor(minD or 0), math.ceil(maxD or 0)), dmgTip)
  add("Speed", ("%.2f"):format(speed or 0), "Seconds between melee swings, after haste.")
  local base, pos, neg = UnitAttackPower("player")
  local ap = base + pos + neg
  add("Power", buffed(ap, pos, neg), L["Increases melee damage by %.1f damage per second.\nBase %d, bonus %+d."]
    :format(ap / 14, base, pos + neg), mod("ATTACK_POWER"), nil, "ap", ap)
  local meleeRating, meleeMod = n(GetCombatRatingBonus, CR_HIT_MELEE), n(GetHitModifier)
  add("Hit Chance", pct(meleeRating + meleeMod), L["Reduces the chance your melee attacks miss.\nFrom hit rating %.2f%%, from talents and buffs %.2f%%."]:format(meleeRating, meleeMod), mod("HIT_RATING", "HIT_MELEE_RATING"))
  add("Crit Chance", pct(n(GetCritChance)), "Chance for melee attacks to deal extra damage.", mod("CRIT_RATING"))
  local expertise = n(GetExpertise)
  if expertise > 0 then
    add("Expertise", ("%.2f%%"):format(expertise), "Reduces the chance your attacks are dodged or parried.")
  end

  local rSpeed, rMin, rMax = UnitRangedDamage("player")
  if rSpeed and rSpeed > 0 then
    head(RANGED or "Ranged", "ranged")
    add(DAMAGE or "Damage", ("%d-%d"):format(math.floor(rMin), math.ceil(rMax)),
      L["%d-%d every %.2f s (%.1f damage per second)."]:format(rMin, rMax, rSpeed, ((rMin + rMax) / 2) / rSpeed))
    add("Speed", ("%.2f"):format(rSpeed), "Seconds between ranged attacks, after haste.")
    local rBase, rPos, rNeg = UnitRangedAttackPower("player")
    local rap = rBase + rPos + rNeg
    add("Power", buffed(rap, rPos, rNeg), L["Increases ranged damage by %.1f damage per second."]:format(rap / 14),
      mod("RANGED_ATTACK_POWER", "ATTACK_POWER"), nil, "rap", rap)
    local rRating, rMod = n(GetCombatRatingBonus, CR_HIT_RANGED), n(GetRangedHitModifier)
    add("Hit Chance", pct(rRating + rMod), L["Reduces the chance your ranged attacks miss.\nFrom hit rating %.2f%%, from talents and buffs %.2f%%."]:format(rRating, rMod))
    add("Crit Chance", pct(n(GetRangedCritChance)), "Chance for ranged attacks to deal extra damage.")
  end

  head("Spell", "spell")
  local dmg, crit, dmgTip2, critTip = 0, 0, {}, {}
  for school = 2, 7 do -- holy .. arcane
    local d, c = n(GetSpellBonusDamage, school), n(GetSpellCritChance, school)
    dmg, crit = math.max(dmg, d), math.max(crit, c)
    dmgTip2[#dmgTip2 + 1] = ("%s: %d"):format(L[SCHOOLS[school - 1]], d)
    critTip[#critTip + 1] = ("%s: %.2f%%"):format(L[SCHOOLS[school - 1]], c)
  end
  add("Bonus Damage", dmg, L["Increases damage done by spells."] .. "\n" .. table.concat(dmgTip2, "\n"),
    mod("SPELL_POWER", "SPELL_DAMAGE_DONE"), nil, "sp")
  add("Heal Power", n(GetSpellBonusHealing), "Increases healing done by spells.",
    mod("SPELL_POWER", "SPELL_HEALING_DONE"), nil, "heal")
  local sRating, sMod = n(GetCombatRatingBonus, CR_HIT_SPELL), n(GetSpellHitModifier)
  add("Hit Chance", pct(sRating + sMod), L["Reduces the chance your spells are resisted.\nFrom hit rating %.2f%%, from talents and buffs %.2f%%."]:format(sRating, sMod), mod("HIT_RATING", "HIT_SPELL_RATING"))
  add("Crit Chance", pct(crit), L["Chance for spells to deal extra damage or healing."] .. "\n" .. table.concat(critTip, "\n"))
  add("Haste", pct(n(UnitSpellHaste, "player")), "Increases casting speed.")
  local regen, casting = GetManaRegen()
  local okTicks, ticks, hidden = pcall(ns.manaTicks) -- mana ticks (Mana Spring...) are not in GetManaRegen
  if not okTicks then ticks, hidden = 0, true end
  local regenTip = L["Mana regained every 5 seconds: while not casting / while casting."]
  if ticks > 0 then regenTip = regenTip .. "\n" .. L["Includes %d from buffs that give mana over time."]:format(round(ticks)) end
  if hidden then regenTip = regenTip .. "\n" .. L["Buffs like Mana Spring may be missing: some are hidden in combat."] end
  add("Mana Regen", ("%d / %d"):format(math.floor((regen or 0) * 5 + ticks), math.floor((casting or 0) * 5 + ticks)),
    regenTip, mod("MANA_REGENERATION"), nil, "mp5")

  head("Defenses", "defenses")
  local _, armor, _, bonusArmor = UnitArmor("player")
  local reduction = PaperDollFrame_GetArmorReduction and PaperDollFrame_GetArmorReduction(armor, UnitEffectiveLevel("player"))
  add(ARMOR or "Armor", buffed(armor, bonusArmor), reduction and L["Reduces physical damage taken by %.2f%% (attacker of your level)."]
    :format(reduction) or "Reduces physical damage taken.", { "RESISTANCE0_NAME" }, nil, "armor", armor)
  local defBase, defMod = UnitDefenseSkill("player")
  local maxDef = UnitLevel("player") * 5
  add(DEFENSE or "Defense", buffed((defBase or 0) + (defMod or 0), defMod, defMod), L["Reduces the chance to be hit and critically hit.\nSkill %d of %d for your level, bonus %+d."]:format(defBase or 0, maxDef, defMod or 0),
    mod("DEFENSE_SKILL_RATING"), nil, "def")
  add(DODGE or "Dodge", pct(n(GetDodgeChance)), "Chance to dodge melee attacks.", mod("DODGE_RATING"))
  add(PARRY or "Parry", pct(n(GetParryChance)), "Chance to parry melee attacks.", mod("PARRY_RATING"))
  add(BLOCK or "Block", pct(n(GetBlockChance)), L["Chance to block attacks with a shield. Blocks %d damage."]:format(n(GetShieldBlock)),
    mod("BLOCK_RATING", "BLOCK_VALUE"))

  head("Resistances", "resist")
  for school = 2, 6 do -- fire, nature, frost, shadow, arcane
    local _, total, _, bonus = UnitResistance("player", school)
    local name = _G["RESISTANCE" .. school .. "_NAME"] or L["School %d"]:format(school)
    add(name, buffed(total, bonus), L["Reduces %s damage taken."]:format(L[SCHOOLS[school]]:lower()),
      { "RESISTANCE" .. school .. "_NAME" }, bonus, "res" .. school, total)
  end
  return out
end

-- Midnight: player stats can come back secret in combat (math on them errors). The last readable rows are kept,
-- and also taken while the panel is closed, so opening it in combat shows them; it redraws when combat ends.
local last
local snap = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "PLAYER_EQUIPMENT_CHANGED" }) do
  snap:RegisterEvent(e)
end
snap:RegisterUnitEvent("UNIT_STATS", "player")
snap:SetScript("OnEvent", function(_, event)
  local ok, list = pcall(rows)
  if ok then last = list end
  if event == "PLAYER_REGEN_ENABLED" then ns.updateSide() end
end)

function statsBox.update()
  local ok, list = pcall(rows)
  if ok then last = list else list = last end
  if not list then return end
  for i, r in ipairs(list) do
    local l = line(i)
    l.label:ClearAllPoints()
    if r.head then
      l.label:SetPoint("CENTER")
      l.label:SetText(L["|cffffffff"] .. r.head .. "|r")
      l.value:SetText("")
      l.tip, l.keys, l.bonus, l.src, l.total = nil, nil, nil, nil, nil
    else
      l.label:SetPoint("LEFT", 2, 0)
      l.label:SetText(ns.hex("accent") .. r.label .. ":|r")
      l.value:SetText(r.value)
      l.tip, l.tipTitle, l.keys, l.bonus, l.src, l.total = r.tip, r.label, r.keys, r.bonus, r.src, r.total
    end
    l:Show()
  end
  for i = #list + 1, #lines do lines[i]:Hide() end
end
