local _, ns = ...

ns.Targets = {}
local X = ns.Targets
local MAX_PROFILES, STALE = 2000, 90 * 86400

function X.Get(key) return ns.DB.Get().targets[key] end

function X.Touch(name, info)
  if type(info) == "table" and info.guid and not ns.Util.IsPlayerGUID(info.guid) then return nil end
  name = ns.Util.SafeName(name)
  local key = name and ns.Util.NameKey(name)
  if not key then return nil end
  local db = ns.DB.Get()
  local target = db.targets[key] or {
    key = key, name = name, firstSeen = ns.Util.Now(), sightings = {}, heat = {}, kills = 0, deaths = 0, beri = 0,
  }
  target.name = name
  target.lastSeen = ns.Util.Now()
  target.heat = type(target.heat) == "table" and target.heat or {}
  target.sightings = type(target.sightings) == "table" and target.sightings or {}
  for field, value in pairs(info or {}) do
    if value ~= nil and not ns.Util.IsSecret(value) and field ~= "sightings" and field ~= "beri" then target[field] = value end
  end
  db.targets[key] = target
  return target
end

function X.AddHeat(key, mapID, byMe)
  local target = key and ns.DB.Get().targets[key]
  mapID = tonumber(mapID)
  if not target or not mapID then return end
  target.heat = target.heat or {}
  local bucket = target.heat[mapID] or { n = 0, last = 0, byMe = 0, kills = 0, deaths = 0 }
  bucket.n = bucket.n + 1
  bucket.last = ns.Util.Now()
  if byMe then bucket.byMe = bucket.byMe + 1 end
  target.heat[mapID] = bucket
end

function X.List()
  local out = {}
  for _, target in pairs(ns.DB.Get().targets) do out[#out + 1] = target end
  table.sort(out, function(a, b) return (a.lastSeen or 0) > (b.lastSeen or 0) end)
  return out
end

function X.Prune()
  local db, now = ns.DB.Get(), ns.Util.Now()
  local list = X.List()
  for index, target in ipairs(list) do
    local wanted = ns.Bounties and ns.Bounties.ForTarget(target.key)
    local stale = now - (tonumber(target.lastSeen) or now) > STALE
    if not wanted and (stale or index > MAX_PROFILES) then db.targets[target.key] = nil end
  end
end
