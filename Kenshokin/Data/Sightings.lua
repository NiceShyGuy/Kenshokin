local _, ns = ...

ns.Sightings = {}
local S = ns.Sightings
local MAX_SIGHTINGS, MAX_AGE, STALE, THROTTLE, RESCAN = 500, 30 * 86400, 120, 5, 2
local lastSpot = {}

local function pruneInPlace(list, now)
  if type(list) ~= "table" then return {} end
  local oldest = list[1]
  if type(oldest) == "table" and type(oldest.t) == "number" and now - oldest.t <= MAX_AGE and #list <= MAX_SIGHTINGS then
    return list
  end
  local writeIdx = 0
  for i = 1, #list do
    local record = list[i]
    if type(record) == "table" and type(record.t) == "number" and now - record.t <= MAX_AGE then
      writeIdx = writeIdx + 1
      list[writeIdx] = record
    end
  end
  for i = writeIdx + 1, #list do list[i] = nil end
  while #list > MAX_SIGHTINGS do table.remove(list, 1) end
  return list
end

local function remember(target, record)
  local now = ns.Util.Now()
  local list = target.sightings
  if type(list) ~= "table" then
    list = {}
    target.sightings = list
  elseif not target._prunedAt or now - target._prunedAt >= 60 or #list >= MAX_SIGHTINGS then
    target._prunedAt = now
    list = pruneInPlace(list, now)
  end
  local prev = target.lastSighting
  if prev and prev.t == record.t and prev.by == record.by then return false end
  for i = #list, 1, -1 do
    local old = list[i]
    if old.t == record.t and old.by == record.by then return false end
    if (tonumber(old.t) or 0) < (tonumber(record.t) or 0) then break end
  end
  list[#list + 1] = record
  if #list > MAX_SIGHTINGS then table.remove(list, 1) end
  ns.DB.Get().sightings[target.key] = list
  if not prev or (tonumber(record.t) or 0) >= (tonumber(prev.t) or 0) then
    target.lastSighting = record
    if record.mapID then ns.Targets.AddHeat(target.key, record.mapID, ns.Util.SameCharacter(record.by, ns.Util.PlayerName())) end
  end
  return true
end

local function playerPosition()
  if not C_Map or type(C_Map.GetBestMapForUnit) ~= "function" or type(C_Map.GetPlayerMapPosition) ~= "function" then return nil end
  local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
  mapID = ok and ns.Util.Unsecret(mapID, "number") or nil
  if not mapID then return nil end
  local posOK, position = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
  if not posOK or ns.Util.IsSecret(position) or not position or type(position.GetXY) ~= "function" then return mapID end
  local xyOK, x, y = pcall(position.GetXY, position)
  if not xyOK then return mapID end
  x, y = ns.Util.Unsecret(x, "number"), ns.Util.Unsecret(y, "number")
  return mapID, x, y
end

local function spot(unit)
  if ns.Util.InPvPInstance() then return end
  if not unit or not ns.Util.IsPlayerUnit(unit) then return end
  local isSelf = UnitIsUnit and ns.Util.Bool(UnitIsUnit(unit, "player"))
  if isSelf == true then return end
  if UnitCanAttack and ns.Util.Bool(UnitCanAttack("player", unit)) == false then return end
  local name = ns.Util.FullUnitName(unit)
  if not name then return end
  local className, classFile = UnitClass(unit)
  className = ns.Util.Unsecret(className, "string")
  classFile = ns.Util.Unsecret(classFile, "string")
  local race = UnitRace and ns.Util.Unsecret(UnitRace(unit), "string") or nil
  local rawLevel = UnitLevel and ns.Util.Unsecret(UnitLevel(unit), "number") or 0
  local level = rawLevel > 0 and rawLevel or nil
  local _, guild = nil, GetGuildInfo and ns.Util.Unsecret(GetGuildInfo(unit), "string") or nil
  local zone = GetZoneText and ns.Util.Unsecret(GetZoneText(), "string") or nil
  local faction = UnitFactionGroup and ns.Util.Unsecret(select(1, UnitFactionGroup(unit)), "string") or nil
  local guid = UnitGUID and ns.Util.Unsecret(UnitGUID(unit), "string") or nil
  local target = ns.Targets.Touch(name, { class = classFile or className, level = level, race = race, guild = guild, zone = zone, faction = faction, guid = guid })
  if not target then return end
  local now = ns.Util.Now()
  local key = UnitGUID and UnitGUID(unit) or unit
  if lastSpot[key] and now - lastSpot[key] < RESCAN then return end
  lastSpot[key] = now
  local mapID, x, y = playerPosition()
  local layer, layerSource
  if ns.Layer and ns.Layer.Observe then layer, layerSource = ns.Layer.Observe(unit) end
  if not layer and ns.Layer and ns.Layer.CurrentID then layer, _, layerSource = ns.Layer.CurrentID() end
  local db = ns.DB.Get()
  local bounty = ns.Bounties.ForTarget(target.key)
  if not bounty and db and type(db.kos) == "table" and db.kos[target.key] and ns.Bounties.PostKOS then
    bounty = ns.Bounties.PostKOS(target.name, true)
  end
  local record = { t = now, targetKey = target.key, by = ns.Util.PlayerName(), mapID = mapID, x = x, y = y, zoneName = zone, layer = bounty and layer or nil, layerSource = bounty and layerSource or nil }
  if layer and ns.Layer and ns.Layer.NoteLayer then ns.Layer.NoteLayer(layer, record.zoneName, layerSource or "local") end
  remember(target, record)
  if not bounty or (ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target)) or now - (target.lastBroadcast or 0) < THROTTLE then return end
  target.lastBroadcast = now
  ns.Events.Emit("BOUNTY_SPOTTED", target, record)
  if ns.HeadHunterAdapter and ns.HeadHunterAdapter.SendSighting then ns.HeadHunterAdapter.SendSighting(target.name, mapID, now, x, y) end
  if ns.WantedAdapter and ns.WantedAdapter.SendSighting then
    if ns.WantedAdapter.TrackTarget then ns.WantedAdapter.TrackTarget(target.name, target.guid, target) end
    ns.WantedAdapter.SendSighting(target, record)
  end
  if ns.BankaiHubAdapter and ns.BankaiHubAdapter.SendSighting then ns.BankaiHubAdapter.SendSighting(target.name, record.zoneName, now, x, y) end
  local settings = ns.DB.Get().settings
  if settings.shareSightings ~= false and ns.Transport then
    local sx, sy = x, y
    if settings.privacyCoords and sx and sy then sx, sy = math.floor(sx * 100) / 100, math.floor(sy * 100) / 100 end
    ns.Transport.Send("SIGHTING", { target.key, now, record.zoneName or "-", mapID or 0, sx and string.format("%.4f", sx) or "0", sy and string.format("%.4f", sy) or "0", layer or "-", ns.Util.PlayerName(), classFile or className or "-", level or 0, race or "-", guild or "-", target.guid or "-" })
  end
end

S.Spot = spot

function S.ImportWire(fields, sender)
  if type(fields) ~= "table" or #fields < 6 then return false end
  local key, timestamp = ns.Util.NameKey(fields[1]) or fields[1], tonumber(fields[2])
  if not key or not timestamp or math.abs(ns.Util.Now() - timestamp) > STALE or ns.Util.SameCharacter(sender, key) or ns.Util.SameCharacter(sender, fields[1]) or not ns.Bounties.ForTarget(key) then return false end
  local x, y = tonumber(fields[5]), tonumber(fields[6])
  if (x and (x < 0 or x > 1)) or (y and (y < 0 or y > 1)) then return false end
  local target = ns.DB.Get().targets[key] or ns.Targets.Touch(fields[1])
  if not target then return false end
  local zone = fields[3] ~= "-" and ns.Util.Sanitize(fields[3], 80) or ""
  local layer = fields[7] and fields[7] ~= "-" and fields[7] ~= "" and fields[7] or nil
  if layer and ns.Layer then ns.Layer.NoteLayer(layer, zone, "peer", sender, timestamp) end
  local record = { targetKey = key, t = timestamp, by = ns.Util.SafeName(sender) or sender, zoneName = zone, mapID = tonumber(fields[4]), x = x, y = y, layer = layer, layerSource = layer and "shared" or nil }
  if not remember(target, record) then return false end
  ns.Events.Emit("BOUNTY_SPOTTED", target, record)
  return true
end

function S.RecordExternal(name, info)
  if type(info) ~= "table" then return false end
  local safeName = ns.Util.SafeName(name)
  local key = safeName and ns.Util.NameKey(safeName)
  if not key or not ns.Bounties.ForTarget(key) then return false end
  local timestamp = tonumber(info.t) or 0
  if timestamp <= 0 or timestamp > ns.Util.Now() + 300 then return false end
  local mapID = tonumber(info.mapID)
  local x, y = tonumber(info.x), tonumber(info.y)
  if info.coordScale == "percent" then
    if x then x = x / 100 end
    if y then y = y / 100 end
  elseif (x and x > 1) or (y and y > 1) then
    if x and x <= 100 then x = x / 100 end
    if y and y <= 100 then y = y / 100 end
  end
  if x and (x < 0 or x > 1) then x = nil end
  if y and (y < 0 or y > 1) then y = nil end
  local zone = ""
  if mapID and mapID > 0 and ns.Util and ns.Util.MapName then
    local nameStr = ns.Util.MapName(mapID)
    if nameStr then zone = ns.Util.Sanitize(nameStr, 80) end
  end
  if zone == "" then zone = ns.Util.Sanitize(info.zoneName or "", 80) end
  local target = ns.Targets.Touch(safeName, { class = info.class, level = tonumber(info.level), race = info.race, guild = info.guild, kills = tonumber(info.wins), deaths = tonumber(info.losses), zone = zone ~= "" and zone or nil, guid = info.guid })
  if not target then return false end
  local record = { t = timestamp, targetKey = key, by = ns.Util.SafeName(info.by) or info.source or "External", mapID = mapID, x = x, y = y, zoneName = zone ~= "" and zone or nil, layer = info.layer, layerSource = info.layer and "shared" or nil }
  local accepted = remember(target, record)
  if accepted then ns.Events.Emit("BOUNTY_SPOTTED", target, record) end
  return accepted
end

local lastSpotPrune = 0
function S.Init()
  if S.frame then return end
  S.frame = CreateFrame("Frame")
  S.frame:SetScript("OnUpdate", function(_, elapsed)
    S.elapsed = (S.elapsed or 0) + elapsed
    if S.elapsed < 0.5 then return end
    S.elapsed = 0
    if ns.Util.InPvPInstance() then return end
    if not C_NamePlate or type(C_NamePlate.GetNamePlates) ~= "function" then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    local now, budget = ns.Util.Now(), 3
    for _, plate in ipairs(plates) do
      local unit = type(plate) == "table" and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
      local isSelf = UnitIsUnit and ns.Util.Bool(UnitIsUnit(unit, "player"))
      local canAttack = not UnitCanAttack or ns.Util.Bool(UnitCanAttack("player", unit)) ~= false
      if unit and budget > 0 and ns.Util.IsPlayerUnit(unit) and isSelf ~= true and canAttack then
        local guid = UnitGUID and ns.Util.Unsecret(UnitGUID(unit), "string")
        local key = guid or unit
          if not lastSpot[key] or now - lastSpot[key] >= RESCAN then
            spot(unit)
            lastSpot[key] = now
            budget = budget - 1
          end
      end
    end
    if now - lastSpotPrune >= 120 then
      lastSpotPrune = now
      for key, timestamp in pairs(lastSpot) do if now - timestamp > 60 then lastSpot[key] = nil end end
    end
  end)
end

if ns.Diagnostics then ns.Diagnostics.Wrap(S, "ImportWire", "sighting.ImportWire") end
