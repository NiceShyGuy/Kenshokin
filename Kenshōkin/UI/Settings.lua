local _, ns = ...

ns.SettingsUI = {}
local S = ns.SettingsUI
local BOOLS = {
  popup = true, spyBridge = true, guildSync = true, guildDiscovery = true,
  groupSync = true, sound = true, flash = true, heatMap = true, bankaiChannel = true,
  bankaiLanes = true, shareSightings = true, privacyCoords = true,
}
local ENUMS = { sort = { beri = true, gold = true }, unverified = { show = true, hide = true, grey = true }, mapWindow = { all = true, ["30d"] = true, ["7d"] = true, session = true } }

function S.Set(key, value)
  local db = ns.DB.Get()
  if not db then return false end
  if BOOLS[key] then
    if type(value) ~= "boolean" then return false end
  elseif ENUMS[key] then
    if not ENUMS[key][value] then return false end
  else
    return false
  end
  db.settings[key] = value
  if key == "bankaiChannel" or key == "bankaiLanes" then
    if ns.Channel and ns.Channel.SyncBankai then ns.Channel.SyncBankai() end
  end
  if key == "heatMap" then
    if ns.MapBlizzard then
      ns.MapBlizzard.last = nil
      if ns.MapBlizzard.Refresh then ns.MapBlizzard.Refresh() end
    end
    if ns.MapOpen and ns.MapOpen.Redraw then ns.MapOpen.Redraw() end
  end
  if ns.MainWindow and ns.MainWindow.frame and ns.MainWindow.frame:IsShown() and ns.MainWindow.Refresh then
    ns.MainWindow.Refresh()
  end
  return true
end

function S.Get(key)
  local db = ns.DB.Get()
  if not db or not db.settings then return nil end
  return db.settings[key]
end

local GUILD_ADDONS = { WantedDeadOrDead = true, DeathNote = true, Hitlist = true, GankYouVeryMuch = true }

function S.AddGuild(name)
  name = ns.Util.SafeName(name)
  local key = name and ns.Util.NameKey(name)
  local db = ns.DB.Get()
  if not key or not db then return false end
  local existing = db.knownGuilds[key]
  local addons = type(existing) == "table" and type(existing.addons) == "table" and existing.addons or {
    WantedDeadOrDead = true, DeathNote = true, Hitlist = true, GankYouVeryMuch = true,
  }
  db.knownGuilds[key] = {
    name = name,
    at = type(existing) == "table" and existing.at or ns.Util.Now(),
    source = type(existing) == "table" and existing.source or "manual",
    confirmed = type(existing) == "table" and existing.confirmed or nil,
    addons = addons,
  }
  return true
end

function S.ToggleGuildAddon(name, addon)
  if not GUILD_ADDONS[addon] then return false end
  local key = ns.Util.NameKey(name)
  local db = ns.DB.Get()
  local row = key and db and db.knownGuilds[key]
  if type(row) ~= "table" then return false end
  if type(row.addons) ~= "table" then row.addons = {} end
  row.addons[addon] = not row.addons[addon] and true or false
  return true
end

function S.RemoveGuild(name)
  local key = ns.Util.NameKey(name)
  local db = ns.DB.Get()
  if not key or not db then return false end
  db.knownGuilds[key] = nil
  return true
end
