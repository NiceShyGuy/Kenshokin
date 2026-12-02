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
  for _, existing in ipairs(target.sightings) do
    if existing.t == record.t and existing.by == record.by then return false end
  end
  target.sightings[#target.sightings + 1] = record
  while #target.sightings > MAX_SIGHTINGS do table.remove(target.sightings, 1) end
  local db = ns.DB.Get()
  db.sightings[target.key] = target.sightings
  if not target.lastSighting or (tonumber(record.t) or 0) >= (tonumber(target.lastSighting.t) or 0) then
    target.lastSighting = record
  end
  ns.Targets.AddHeat(target.key, record.mapID, ns.Util.SameCharacter(record.by, ns.Util.PlayerName()))
  return true
end

local function scanning()
  local state = ns.Adapter and ns.Adapter.State and ns.Adapter.State("Spy", "Spy") or "absent"
  if state == "loaded" and ns.DB.Get() and ns.DB.Get().settings.spyBridge == false then return false end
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
  local name, realm = UnitName(unit)
  if ns.Util.IsSecret(name) or type(name) ~= "string" then return end
  if type(realm) == "string" and realm ~= "" and not name:find("-", 1, true) then name = name .. "-" .. realm end
  local className, classFile = UnitClass(unit)
  local _, guild = nil, GetGuildInfo and GetGuildInfo(unit) or nil
  local target = ns.Targets.Touch(name, {
    class = classFile or className, level = UnitLevel(unit), guild = guild, zone = GetZoneText(),
    guid = UnitGUID and UnitGUID(unit) or nil,
  })
  if not target then return end
  local now = ns.Util.Now()
  local mapID, x, y = playerPosition()
  local layer, layerSource = ns.Layer and ns.Layer.Observe and ns.Layer.Observe(unit) or nil, nil
  if layerSource ~= "shared" then layer = nil end
  local _, labelSource = ns.Layer and ns.Layer.Current and ns.Layer.Current() or nil, nil
  local label = select(1, ns.Layer and ns.Layer.Current and ns.Layer.Current() or nil)
  local record = {
    t = now, targetKey = target.key, by = ns.Util.PlayerName(), mapID = mapID, x = x, y = y,
    zoneName = GetZoneText(), layer = layer, layerSource = layerSource == "shared" and "shared" or layerSource,
    layerLabel = labelSource == "layerswap" and label or nil,
  }
  remember(target, record)
  if now - (target.lastBroadcast or 0) < THROTTLE then return end
  target.lastBroadcast = now
  if ns.Bounties.ForTarget(target.key) then
    ns.Events.Emit("BOUNTY_SPOTTED", target, record)
    local settings = ns.DB.Get().settings
    if settings.shareSightings ~= false and ns.Transport then
      local sx, sy = x, y
      if settings.privacyCoords and sx and sy then
        sx, sy = math.floor(sx * 100) / 100, math.floor(sy * 100) / 100
      end
      ns.Transport.Send("SIGHTING", {
        target.key, now, record.zoneName or "", mapID or 0, sx and string.format("%.4f", sx) or "0",
        sy and string.format("%.4f", sy) or "0", layerSource == "shared" and (layer or "") or "",
        ns.Util.PlayerName(),
      })
    end
  end
end

function S.ImportWire(fields, sender)
  if type(fields) ~= "table" or #fields < 6 then return false end
  local key, timestamp = ns.Util.NameKey(fields[1]) or fields[1], tonumber(fields[2])
  local now = ns.Util.Now()
  if not key or not timestamp or math.abs(now - timestamp) > STALE then return false end
  if not trusted(sender) or ns.Util.SameCharacter(sender, key) or ns.Util.SameCharacter(sender, fields[1]) then return false end
  if not ns.Bounties.ForTarget(key) then return false end
  local target = ns.DB.Get().targets[key]
  if not target then return false end
  local x, y = tonumber(fields[5]), tonumber(fields[6])
  if (x and (x < 0 or x > 1)) or (y and (y < 0 or y > 1)) then return false end
  local record = {
    targetKey = key, t = timestamp, by = ns.Util.SafeName(sender) or sender,
    zoneName = ns.Util.Sanitize(fields[3], 80), mapID = tonumber(fields[4]), x = x, y = y,
    layer = fields[7] ~= "" and fields[7] or nil, layerSource = fields[7] ~= "" and "shared" or nil,
  }
  if target.lastSighting and (tonumber(target.lastSighting.t) or 0) > timestamp and target.lastSighting.by == record.by then
    return false
  end
  if not remember(target, record) then return false end
  ns.Events.Emit("BOUNTY_SPOTTED", target, record)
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

ns.Events.On("NAME_PLATE_UNIT_ADDED", function(unit) spot(unit) end)
ns.Events.On("PLAYER_TARGET_CHANGED", function() spot("target") end)
ns.Events.On("UPDATE_MOUSEOVER_UNIT", function() spot("mouseover") end)
