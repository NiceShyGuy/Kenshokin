local _, ns = ...

ns.Sightings = {}
local S = ns.Sightings
local MAX_SIGHTINGS, MAX_AGE, STALE, THROTTLE = 500, 30 * 86400, 120, 5

local function trusted(sender)
  if ns.Presence and ns.Presence.Trusted then return ns.Presence.Trusted(sender) end
  local key = ns.Util.NameKey(sender)
  local peer = key and ns.DB.Get().peers[key]
  return peer and type(peer.presence) == "number" and math.abs(ns.Util.Now() - peer.presence) <= 1800
end

local function prune(list, now)
  local kept = {}
  for _, record in ipairs(list or {}) do
    if type(record) == "table" and type(record.t) == "number" and now - record.t <= MAX_AGE then
      kept[#kept + 1] = record
    end
  end
  while #kept > MAX_SIGHTINGS do table.remove(kept, 1) end
  return kept
end

local function remember(target, record)
  local now = ns.Util.Now()
  target.sightings = prune(target.sightings, now)
  local isGeneric = function(by)
    return not by or by == "" or by == "WantedDeadOrDead" or by == "HeadHunter" or by == "External"
  end
  for idx, existing in ipairs(target.sightings) do
    if existing.t == record.t and existing.by == record.by then return false end
    if isGeneric(existing.by) and not isGeneric(record.by) and math.abs((tonumber(existing.t) or 0) - (tonumber(record.t) or 0)) <= 60 then
      target.sightings[idx] = record
      local db = ns.DB.Get()
      db.sightings[target.key] = target.sightings
      if not target.lastSighting or (tonumber(record.t) or 0) >= (tonumber(target.lastSighting.t) or 0) - 60 then
        target.lastSighting = record
      end
      return true
    end
  end
  local prev = target.lastSighting
  if prev and prev.by == record.by and prev.mapID == record.mapID
      and math.abs((tonumber(record.t) or 0) - (tonumber(prev.t) or 0)) < 30 then
    if (tonumber(record.t) or 0) >= (tonumber(prev.t) or 0) then
      prev.t = record.t
      prev.x = record.x or prev.x
      prev.y = record.y or prev.y
      prev.zoneName = record.zoneName or prev.zoneName
      prev.layer = record.layer or prev.layer
    end
    return false
  end
  target.sightings[#target.sightings + 1] = record
  while #target.sightings > MAX_SIGHTINGS do table.remove(target.sightings, 1) end
  local db = ns.DB.Get()
  db.sightings[target.key] = target.sightings
  local keepPrev = prev and prev.by and prev.by ~= "WantedDeadOrDead" and prev.by ~= "HeadHunter" and prev.by ~= "External"
    and (record.by == "WantedDeadOrDead" or record.by == "HeadHunter" or record.by == "External")
    and math.abs((tonumber(prev.t) or 0) - (tonumber(record.t) or 0)) <= 60
  if not prev or (not keepPrev and (tonumber(record.t) or 0) >= (tonumber(prev.t) or 0)) then
    target.lastSighting = record
  end
  ns.Targets.AddHeat(target.key, record.mapID, ns.Util.SameCharacter(record.by, ns.Util.PlayerName()))
  return true
end

local function scanning()
  return true
end

local function playerPosition()
  if not C_Map or type(C_Map.GetBestMapForUnit) ~= "function" or type(C_Map.GetPlayerMapPosition) ~= "function" then
    return nil
  end
  local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
  if not ok or not mapID then return nil end
  local posOK, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
  if not posOK or not position or type(position.GetXY) ~= "function" then return mapID end
  local xyOK, x, y = pcall(position.GetXY, position)
  if not xyOK then return mapID end
  return mapID, tonumber(x), tonumber(y)
end

local function spot(unit)
  if not scanning() or not unit or not UnitIsPlayer or not UnitIsPlayer(unit) or UnitIsUnit(unit, "player") then return end
  if UnitCanAttack and not UnitCanAttack("player", unit) then return end
  local name = ns.Util.FullUnitName(unit)
  if not name then return end
  local className, classFile = UnitClass(unit)
  local race = UnitRace and UnitRace(unit) or nil
  local rawLevel = UnitLevel and tonumber(UnitLevel(unit)) or 0
  local level = (rawLevel and rawLevel > 0) and rawLevel or nil
  local _, guild = nil, GetGuildInfo and GetGuildInfo(unit) or nil
  local target = ns.Targets.Touch(name, {
    class = classFile or className, level = level, race = race, guild = guild, zone = GetZoneText(),
    faction = UnitFactionGroup and select(1, UnitFactionGroup(unit)) or nil,
    guid = UnitGUID and UnitGUID(unit) or nil,
  })
  if not target then return end
  local now = ns.Util.Now()
  local mapID, x, y = playerPosition()
  local layer, layerSource = ns.Layer and ns.Layer.Observe and ns.Layer.Observe(unit) or nil, nil
  if layerSource ~= "shared" then layer = nil end
  if not layer and ns.Layer and ns.Layer.CurrentID then
    local curID, _, curSrc = ns.Layer.CurrentID()
    if curID then layer, layerSource = curID, curSrc end
  end
  local label, labelSource
  if ns.Layer and ns.Layer.Current then label, labelSource = ns.Layer.Current() end
  local record = {
    t = now, targetKey = target.key, by = ns.Util.PlayerName(), mapID = mapID, x = x, y = y,
    zoneName = GetZoneText(), layer = layer, layerSource = layerSource,
    layerLabel = labelSource == "layerswap" and label or nil,
  }
  if layer and ns.Layer and ns.Layer.NoteLayer then
    ns.Layer.NoteLayer(layer, record.zoneName, layerSource or "local")
  end
  remember(target, record)
  if ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return end
  if now - (target.lastBroadcast or 0) < THROTTLE then return end
  target.lastBroadcast = now
  if ns.Bounties.ForTarget(target.key) then
    ns.Events.Emit("BOUNTY_SPOTTED", target, record)
    if ns.HeadHunterAdapter and ns.HeadHunterAdapter.SendSighting then
      ns.HeadHunterAdapter.SendSighting(target.name, mapID, now, x, y)
    end
    if ns.WantedAdapter and ns.WantedAdapter.SendSighting then
      if ns.WantedAdapter.TrackTarget then ns.WantedAdapter.TrackTarget(target.name, target.guid, target) end
      ns.WantedAdapter.SendSighting(target, record)
    end
    if ns.BankaiHubAdapter and ns.BankaiHubAdapter.SendSighting then
      ns.BankaiHubAdapter.SendSighting(target.name, record.zoneName, now, x, y)
    end
    local settings = ns.DB.Get().settings
    if settings.shareSightings ~= false and ns.Transport then
      local sx, sy = x, y
      if settings.privacyCoords and sx and sy then
        sx, sy = math.floor(sx * 100) / 100, math.floor(sy * 100) / 100
      end
      ns.Transport.Send("SIGHTING", {
        target.key, now, record.zoneName or "-", mapID or 0, sx and string.format("%.4f", sx) or "0",
        sy and string.format("%.4f", sy) or "0", layer or "-",
        ns.Util.PlayerName(), classFile or className or "-", level or 0, race or "-", guild or "-", target.guid or "-",
      })
    end
  end
end

function S.ImportWire(fields, sender)
  if type(fields) ~= "table" or #fields < 6 then return false end
  local key, timestamp = ns.Util.NameKey(fields[1]) or fields[1], tonumber(fields[2])
  local now = ns.Util.Now()
  if not key or not timestamp or math.abs(now - timestamp) > STALE then return false end
  if ns.Util.SameCharacter(sender, key) or ns.Util.SameCharacter(sender, fields[1]) then return false end
  if not ns.Bounties.ForTarget(key) then return false end
  local class = fields[9] and fields[9] ~= "-" and fields[9] ~= "" and fields[9] or nil
  local level = tonumber(fields[10])
  if level and level <= 0 then level = nil end
  local race = fields[11] and fields[11] ~= "-" and fields[11] ~= "" and ns.Util.Sanitize(fields[11], 32) or nil
  local guild = fields[12] and fields[12] ~= "-" and fields[12] ~= "" and ns.Util.Sanitize(fields[12], 48) or nil
  local guid = fields[13] and fields[13] ~= "-" and fields[13] ~= "" and tostring(fields[13]):find("^Player%-") and fields[13] or nil
  local target = ns.DB.Get().targets[key] or ns.Targets.Touch(fields[1])
  if not target then return false end
  if class or level or race or guild or guid then
    ns.Targets.Touch(target.name or fields[1], { class = class, level = level, race = race, guild = guild, guid = guid })
  end
  local x, y = tonumber(fields[5]), tonumber(fields[6])
  if (x and (x < 0 or x > 1)) or (y and (y < 0 or y > 1)) then return false end
  local zoneName = fields[3] ~= "-" and ns.Util.Sanitize(fields[3], 80) or ""
  local layerVal = fields[7] ~= "" and fields[7] ~= "-" and fields[7] or nil
  if layerVal and ns.Layer and ns.Layer.NoteLayer then
    ns.Layer.NoteLayer(layerVal, zoneName, "peer", sender, timestamp)
  end
  local record = {
    targetKey = key, t = timestamp, by = ns.Util.SafeName(sender) or sender,
    zoneName = zoneName, mapID = tonumber(fields[4]), x = x, y = y,
    layer = layerVal, layerSource = layerVal and "shared" or nil,
  }
  if target.lastSighting and (tonumber(target.lastSighting.t) or 0) > timestamp and target.lastSighting.by == record.by then
    return false
  end
  if not remember(target, record) then return false end
  if target.guid and ns.WantedAdapter and ns.WantedAdapter.TrackTarget then
    ns.WantedAdapter.TrackTarget(target.name, target.guid, target)
  end
  ns.Events.Emit("BOUNTY_SPOTTED", target, record)
  if ns.WantedAdapter and ns.WantedAdapter.SendSighting then
    ns.WantedAdapter.SendSighting(target, record)
  end
  return true
end

function S.PushTarget(targetKey)
  local target = targetKey and ns.Targets and ns.Targets.Get and ns.Targets.Get(targetKey)
  local record = target and target.lastSighting
  if not target or type(record) ~= "table" then return false end
  if ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return false end
  if ns.HeadHunterAdapter and ns.HeadHunterAdapter.SendSighting and record.mapID then
    ns.HeadHunterAdapter.SendSighting(target.name, record.mapID, record.t or ns.Util.Now(), record.x, record.y)
  end
  if ns.WantedAdapter and ns.WantedAdapter.SendSighting then
    if ns.WantedAdapter.TrackTarget then ns.WantedAdapter.TrackTarget(target.name, target.guid, target) end
    ns.WantedAdapter.SendSighting(target, record)
  end
  if ns.BankaiHubAdapter and ns.BankaiHubAdapter.SendSighting then
    ns.BankaiHubAdapter.SendSighting(target.name, record.zoneName, record.t or ns.Util.Now(), record.x, record.y)
  end
  local settings = ns.DB and ns.DB.Get and ns.DB.Get().settings
  if settings and settings.shareSightings ~= false and ns.Transport then
    local sx, sy = record.x, record.y
    if settings.privacyCoords and sx and sy then
      sx, sy = math.floor(sx * 100) / 100, math.floor(sy * 100) / 100
    end
    ns.Transport.Send("SIGHTING", {
      target.key, tonumber(record.t) or ns.Util.Now(), record.zoneName or "-", tonumber(record.mapID) or 0,
      sx and string.format("%.4f", sx) or "0", sy and string.format("%.4f", sy) or "0", record.layer or "-",
      ns.Util.PlayerName(), target.class or "-", tonumber(target.level) or 0, target.race or "-", target.guild or "-", target.guid or "-",
    })
  end
  return true
end

function S.Init()
  if S.frame then return end
  S.frame = CreateFrame("Frame")
  S.frame:SetScript("OnUpdate", function(_, elapsed)
    S.elapsed = (S.elapsed or 0) + elapsed
    if S.elapsed < 0.5 then return end
    S.elapsed = 0
    if not scanning() or not C_NamePlate or type(C_NamePlate.GetNamePlates) ~= "function" then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, plate in ipairs(plates) do
      local unit = type(plate) == "table" and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
      if unit then spot(unit) end
    end
  end)
end

function S.RecordExternal(name, info)
  if type(info) ~= "table" then return false end
  local safeName = ns.Util.SafeName(name)
  local key = safeName and ns.Util.NameKey(safeName)
  if not key then return false end
  if ns.Bounties and not ns.Bounties.ForTarget(key) then return false end
  local t = tonumber(info.t) or 0
  if t <= 0 or t > ns.Util.Now() + 300 then return false end
  local mapID = tonumber(info.mapID)
  local x, y = tonumber(info.x), tonumber(info.y)
  if x and (x < 0 or x > 1) then x = nil end
  if y and (y < 0 or y > 1) then y = nil end
  local zoneName = ""
  if mapID and mapID > 0 and C_Map and type(C_Map.GetMapInfo) == "function" then
    local ok, mapInfo = pcall(C_Map.GetMapInfo, mapID)
    if ok and type(mapInfo) == "table" and type(mapInfo.name) == "string" and mapInfo.name ~= "" then
      zoneName = ns.Util.Sanitize(mapInfo.name, 80)
    end
  end
  if zoneName == "" then
    zoneName = ns.Util.Sanitize(info.zoneName or "", 80)
  end
  local target = ns.Targets.Touch(safeName, {
    class = info.class,
    level = tonumber(info.level),
    race = info.race,
    guild = info.guild,
    kills = tonumber(info.wins),
    deaths = tonumber(info.losses),
    zone = zoneName ~= "" and zoneName or nil,
    guid = info.guid,
  })
  if not target then return false end
  local record = {
    t = t,
    targetKey = key,
    by = ns.Util.SafeName(info.by) or info.source or "External",
    mapID = mapID,
    x = x,
    y = y,
    zoneName = zoneName ~= "" and zoneName or nil,
    layer = info.layer,
    layerSource = info.layer and "shared" or nil,
  }
  local ok = remember(target, record)
  if target.guid and ns.WantedAdapter and ns.WantedAdapter.TrackTarget and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key) then
    ns.WantedAdapter.TrackTarget(target.name, target.guid, target)
  end
  if ok and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key) then
    ns.Events.Emit("BOUNTY_SPOTTED", target, record)
  end
  return ok
end

ns.Events.On("NAME_PLATE_UNIT_ADDED", function(unit) spot(unit) end)
ns.Events.On("PLAYER_TARGET_CHANGED", function() spot("target") end)
ns.Events.On("UPDATE_MOUSEOVER_UNIT", function() spot("mouseover") end)
