-- Translations. ns.L[english] is the text in the client's language: Spanish on esES / esMX clients (Locale_es.lua),
-- else the English key itself. Format strings are keys too: L["Rank %d"]:format(n). Words the game already
-- translates (stat names, RANK, GUILD...) come from Blizzard's global strings instead, at the call site.
-- TUF_RECORD (offline tools only): a table that collects every key asked for.

local _, ns = ...

ns.locale = GetLocale and GetLocale() or "enUS"
ns.L = setmetatable({}, { __index = function(_, k)
  if TUF_RECORD and k then TUF_RECORD[k] = true end
  return k
end })

-- Locale_es.lua: ns.addLocale("esES", shared Spanish, esES-only), ns.addLocale("esMX", shared, esMX-only).
-- A table applies only on its client; later keys win.
function ns.addLocale(locale, ...)
  if ns.locale ~= locale then return end
  for _, t in ipairs({ ... }) do
    for k, v in pairs(t) do rawset(ns.L, k, v) end
  end
end
