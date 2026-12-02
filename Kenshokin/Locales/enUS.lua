local _, ns = ...

ns.L = {
  TITLE = "Kenshokin ( Bounty / Wanted )",
  HELP = "post, board, heat, top, ban list, ban clear, spy, dispute, layer, map, popup, sync, adapters, dump, export, import, phase0.",
  Board = "Board",
  Targets = "Targets",
  Heat = "Heat",
  Leaders = "Leaders",
  Bans = "Bans",
  Addons = "Addons",
  Settings = "Settings",
}

function ns.Locale(key)
  local pack = ns.L
  if type(pack) == "table" and type(pack[key]) == "string" then return pack[key] end
  return key
end

local locale = GetLocale and GetLocale() or "enUS"
ns.locale = type(locale) == "string" and locale or "enUS"
