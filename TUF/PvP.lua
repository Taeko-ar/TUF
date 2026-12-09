-- PvP tab: Forever's PvP rank (stored by the game as "renown" of faction 2800, same as Blizzard's PVPRankFrame):
-- season, rank, rank points, this week's cap and when the season ends.

local _, ns = ...
local L = ns.L

local PVP_RANK_FACTION = 2800 -- PVP_RANK_POINTS_FACTION_ID in Blizzard's PVPRankFrame.lua

-- Copied from PVPRankFrame.lua (local there): rank title by rank number, gender and faction.
local function rankName(rank)
  if not rank or rank <= 0 then return PVP_RANK_0_NAME or "Civilian" end
  local faction01 = UnitFactionGroup("player") == "Alliance" and 1 or 0
  return GetText("PVP_RANK_" .. (Enum.PvPRanks.Rank_1 + rank - 1) .. "_" .. faction01, UnitSex("player"))
end

local ui = {}

local function build(panel)
  local y = -20
  local function line(template)
    local fs = ns.text(panel, template)
    fs:SetPoint("TOP", 0, y)
    y = y - 26
    return fs
  end
  ui.season = line("GameFontNormalLarge")
  ui.rank = line("GameFontHighlightLarge")
  ui.icon = panel:CreateTexture(nil, "ARTWORK")
  ui.icon:SetSize(96, 96)
  ui.icon:SetPoint("TOP", 0, y - 6)
  y = y - 116
  ui.bar = ns.bar(panel)
  ui.bar:SetSize(260, 16)
  ui.bar:SetPoint("TOP", 0, y)
  ui.bar:SetStatusBarColor(0.8, 0.6, 0.1)
  y = y - 30
  ui.points = line("GameFontHighlight")
  ui.cap = line("GameFontNormal")
  ui.weekly = line("GameFontHighlightSmall")
  ui.ends = line("GameFontDisableSmall")
  ui.none = ns.text(panel, "GameFontDisable")
  ui.none:SetPoint("CENTER")
  ui.none:SetText(L["No PvP rank data on this character."])
end

local function refresh()
  ns.setTitle(PLAYER_V_PLAYER or "Player vs. Player")
  local p = C_MajorFactions.GetMajorFactionProgressionInfo(PVP_RANK_FACTION)
  for k, v in pairs(ui) do if k ~= "none" then v:SetShown(p ~= nil) end end
  if p then
    ui.icon:SetShown(ns.opt("pvp.logo"))
    ui.cap:SetShown(ns.opt("pvp.weekly"))
    ui.weekly:SetShown(ns.opt("pvp.weekly"))
  end
  ui.none:SetShown(p == nil)
  if not p then return end

  local season = GetCurrentArenaSeason() or 0
  ui.season:SetText(season > 0 and L["Season %d"]:format(season) or "")
  local rank = p.renownLevel or 0
  ui.rank:SetText(rank > 0 and L["Rank %d: %s"]:format(rank, rankName(rank)) or rankName(rank))
  ui.icon:SetTexture(UnitFactionGroup("player") == "Alliance" and "Interface\\Timer\\Alliance-Logo"
    or "Interface\\Timer\\Horde-Logo")

  local earned, need = p.renownReputationEarned or 0, p.renownLevelThreshold or 0
  ui.bar:SetMinMaxValues(0, math.max(need, 1))
  ui.bar:SetValue(earned)
  ui.bar.text:SetText(("%s / %s"):format(BreakUpLargeNumbers(earned), BreakUpLargeNumbers(need)))
  ui.points:SetText(L["Rank Points: %s / %s"]:format(BreakUpLargeNumbers(earned), BreakUpLargeNumbers(need)))

  -- weekly cap: total rank points allowed up to this week's max rank (as Blizzard's detail pane computes it)
  local total = C_MajorFactions.GetTotalReputationForRenownLevel
  local thisWeek = total(PVP_RANK_FACTION, p.currentWeekProgressiveMaxLevel or 0) or 0
  local lastWeek = total(PVP_RANK_FACTION, p.previousWeekProgressiveMaxLevel or 0) or 0
  local mine = (total(PVP_RANK_FACTION, rank) or 0) + earned
  ui.cap:SetText(L["Cap increase this week: %s"]:format(BreakUpLargeNumbers(thisWeek - lastWeek)))
  ui.weekly:SetText(L["Your total %s of %s allowed this week (max rank %d, season max %d)"]:format(
    BreakUpLargeNumbers(mine), BreakUpLargeNumbers(thisWeek), p.currentWeekProgressiveMaxLevel or 0, p.maxLevel or 0))

  local left = C_SeasonInfo and C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd and C_SeasonInfo.GetTimeUntilCurrentPVPSeasonEnd() or 0
  ui.ends:SetText(left > 0 and L["Season ends in %s"]:format(SecondsToTime(left)) or "")
end

local tab = ns.addTab("PvP", build, refresh)
ns.watch(tab, "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "UPDATE_FACTION", "PVP_RATED_STATS_UPDATE")
