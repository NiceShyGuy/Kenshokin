local _, ns = ...

ns.SettingsUI = {}
local S = ns.SettingsUI
local BOOLS = {
  popup = true, popupFlash = true, spyBridge = true, guildSync = true, guildDiscovery = true,
  groupSync = true, sound = true, flash = true, heatMap = true, heatMapAllPins = true, bankaiChannel = true,
  bankaiLanes = true, shareSightings = true, privacyCoords = true, nearby = true, proofShots = true, disableWantedNearby = true, disableBankaiEnemyList = true,
  targetArrow = true,
  nameplateMaxDistance = true,
  autoLeaveLayerSwap = true,
}

-- WoW Forever 1.60.1 exposes no catalogued CVar maximum; retain the known 60y cap.
local NAMEPLATE_MAX_DISTANCE = 60

function S.ApplyNameplateDistance()
  if not S.Get or S.Get("nameplateMaxDistance") == false or not SetCVar then return false end
  local ok = pcall(SetCVar, "nameplateMaxDistance", NAMEPLATE_MAX_DISTANCE)
  return ok
end
S.SOUNDS = {
  { id = 8959, name = "Raid Warning" },
  { id = 8960, name = "Ready Check" },
  { id = 5274, name = "Auction Open" },
  { id = 3081, name = "Tell Message" },
  { id = 12867, name = "PvP Flag Taken" },
  { id = 8454, name = "Level Up" },
  { id = 850, name = "Quest Complete" },
}

local SOUND_SET = {}
for _, entry in ipairs(S.SOUNDS) do SOUND_SET[entry.id] = entry.name end

function S.SoundName(id)
  return SOUND_SET[tonumber(id) or 8959] or "Raid Warning"
end

function S.PlayAlertSound(forceID)
  local id = tonumber(forceID) or (S.Get("soundID")) or 8959
  if not SOUND_SET[id] then id = 8959 end
  if PlaySound then pcall(PlaySound, id) end
end

local ENUMS = {
  sort = { beri = true, gold = true, seen = true, nearest = true, difficulty = true, guild = true },
  unverified = { show = true, hide = true, grey = true },
  mapWindow = { all = true, ["30d"] = true, ["7d"] = true, session = true },
  soundID = SOUND_SET,
}

function S.Set(key, value)
  local db = ns.DB.Get()
  if not db then return false end
  if BOOLS[key] then
    if type(value) ~= "boolean" then return false end
  elseif key == "nearbyRemoveDelay" then
    local n = tonumber(value)
    if not n then return false end
    value = math.max(0, math.min(60, math.floor(n * 10 + 0.5) / 10))
  elseif ENUMS[key] then
    if not ENUMS[key][value] then return false end
  else
    return false
  end
  db.settings[key] = value
  if key == "bankaiChannel" or key == "bankaiLanes" then
    if ns.Channel and ns.Channel.SyncBankai then ns.Channel.SyncBankai() end
  end
  if key == "disableWantedNearby" then
    if ns.WantedAdapter and ns.WantedAdapter.SyncNearbyWindow then ns.WantedAdapter.SyncNearbyWindow() end
  elseif key == "nameplateMaxDistance" then
    if value then
      S.ApplyNameplateDistance()
    elseif SetCVar then
      local default = GetCVarDefault and tonumber(GetCVarDefault("nameplateMaxDistance"))
      pcall(SetCVar, "nameplateMaxDistance", default or 45)
    end
  elseif key == "disableBankaiEnemyList" then
    local scout = _G.BankaiHub and _G.BankaiHub.Scout
    if scout and type(scout.Set) == "function" then pcall(scout.Set, value ~= true) end
  end
  if key == "heatMap" or key == "heatMapAllPins" then
    if ns.Heat and ns.Heat.Invalidate then ns.Heat.Invalidate() end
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

local GUILD_ADDONS = { WantedDeadOrDead = true }

function S.AddGuild(name)
  name = ns.Util.SafeName(name)
  local key = name and ns.Util.NameKey(name)
  local db = ns.DB.Get()
  if not key or not db then return false end
  local existing = db.knownGuilds[key]
  local addons = type(existing) == "table" and type(existing.addons) == "table" and existing.addons or {
    WantedDeadOrDead = true,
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

local WANTED_NEARBY_ITEMS = {
  "icon", "className", "level", "guild", "bounty", "kos", "state",
  "record", "health", "tint", "targeting", "pvp", "fade",
}

function S.ApplyRecommendedAddonSettings()
  local applied = {}
  local wanted = _G.Wanted
  if type(wanted) == "table" and type(wanted.db) == "table" and type(wanted.db.settings) == "table" then
    local ws = wanted.db.settings
    ws.detect = type(ws.detect) == "table" and ws.detect or {}
    ws.nearby = type(ws.nearby) == "table" and ws.nearby or {}
    local d, n = ws.detect, ws.nearby
    d.autoShow = false
    d.alerts = "none"
    d.sound = false
    d.stealth = false
    d.deathCard = false
    ws.callingCards = false
    d.targetWarn = false
    d.sounds = type(d.sounds) == "table" and d.sounds or {}
    for _, kind in ipairs({ "enemy", "important", "stealth", "targeted" }) do
      if wanted.Alerts and type(wanted.Alerts.SetSoundChoice) == "function" then
        pcall(wanted.Alerts.SetSoundChoice, wanted.Alerts, kind, "none")
      else
        d.sounds[kind] = "none"
      end
    end
    n.opacity = 0.25
    n.scale = 0.8
    d.autoHide = 600
    n.layout = "compact"
    for _, key in ipairs(WANTED_NEARBY_ITEMS) do n[key] = nil end
    d.sharedAlerts = false
    d.mapPins = false
    d.risingAlerts = false
    ws.showTools = false
    ws.proofShots = false
    ws.statsMap = false
    ws.fightLayer = type(ws.fightLayer) == "table" and ws.fightLayer or {}
    ws.fightLayer.on = false
    if wanted.NearbyWindow then
      if type(wanted.NearbyWindow.SetScale) == "function" then pcall(wanted.NearbyWindow.SetScale, wanted.NearbyWindow, 0.8) end
      if type(wanted.NearbyWindow.ForceLayout) == "function" then pcall(wanted.NearbyWindow.ForceLayout, wanted.NearbyWindow) end
    end
    if wanted.WarMap and type(wanted.WarMap.Refresh) == "function" then pcall(wanted.WarMap.Refresh, wanted.WarMap) end
    if wanted.UI and type(wanted.UI.Refresh) == "function" then pcall(wanted.UI.Refresh, wanted.UI) end
    local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
    if kdb and kdb.settings then kdb.settings.disableWantedNearby = true end
    if ns.WantedAdapter and ns.WantedAdapter.SyncNearbyWindow then ns.WantedAdapter.SyncNearbyWindow() end
    applied[#applied + 1] = "WantedDeadOrDead"
  end

  local hubDB = _G.BankaiHubDB
  if type(hubDB) == "table" then
    hubDB.shoutBanner = nil
    hubDB.scout = false
    hubDB.scoutSound = false
    hubDB.mapShow = false
    applied[#applied + 1] = "BankaiHub"
  end

  local hh = _G.HeadHunter_DB
  if type(hh) == "table" and type(hh.settings) == "table" then
    local hs = hh.settings
    hs.alerts = type(hs.alerts) == "table" and hs.alerts or {}
    hs.minimap = type(hs.minimap) == "table" and hs.minimap or {}
    local ha = hs.alerts
    ha.enabled = false
    ha.sound = false
    ha.popups = false
    ha.shame = false
    ha.duelSpots = false
    hs.screenshots = false
    hs.relay = true
    hs.mapPins = true
    hs.tooltip = false
    hs.organizerMarks = false
    hs.wantedMarks = false
    hs.shameMarks = false
    hs.bountyMarks = false
    hs.minimap.hidden = false
    ha.hotspotContinent = "never"
    hs.hotspotMapContinent = "never"
    ha.nearFights = true
    ha.whisperInvite = true
    ha.glassPopup = false
    ha.glassPopupSound = false
    ha.glassThanks = false
    ha.glassThanksSound = false
    applied[#applied + 1] = "HeadHunter"
  end

  if #applied == 0 then
    return false, "No supported companion settings API is available."
  end
  local msg = "Applied recommended settings for " .. table.concat(applied, ", ") .. "."
  if _G.HeadHunter_DB then msg = msg .. " Run /reload to apply all HeadHunter changes." end
  return true, msg
end
