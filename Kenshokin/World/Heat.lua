local _, ns = ...

ns.Heat = {}
local WINDOWS = { all = math.huge, ["30d"] = 30 * 86400, ["7d"] = 7 * 86400 }

local function windowSeconds(name)
  if name == "session" then
    local started = ns.DB.Get() and ns.DB.Get().sessionStart or ns.Util.Now()
    return math.max(0, ns.Util.Now() - started)
  end
  return WINDOWS[name] or WINDOWS["30d"]
end

function ns.Heat.ForMap(mapID, window)
  local points, now, limit = {}, ns.Util.Now(), windowSeconds(window or (ns.DB.Get() and ns.DB.Get().settings.mapWindow) or "30d")
  for _, target in pairs(ns.DB.Get().targets) do
    for _, sighting in ipairs(target.sightings or {}) do
      local age = now - (tonumber(sighting.t) or 0)
      if sighting.mapID == mapID and type(sighting.x) == "number" and type(sighting.y) == "number" and age >= 0 and age <= limit then
        points[#points + 1] = sighting
      end
    end
  end
  return points
end

function ns.Heat.Aggregates(mapID, window)
  local limit = windowSeconds(window or "30d")
  local cells, now, size = {}, ns.Util.Now(), 0.04
  for _, sighting in ipairs(ns.Heat.ForMap(mapID, window)) do
    local age = now - (tonumber(sighting.t) or 0)
    if age <= limit then
      local key = math.floor(sighting.x / size) .. ":" .. math.floor(sighting.y / size)
      local cell = cells[key] or { x = sighting.x, y = sighting.y, count = 0, latest = 0, reporters = {} }
      cell.count = cell.count + 1
      cell.latest = math.max(cell.latest, sighting.t or 0)
      cell.reporters[sighting.by or "unknown"] = true
      cells[key] = cell
    end
  end
  local out, maxWeight = {}, 0
  for _, cell in pairs(cells) do
    local age = math.max(0, now - cell.latest)
    cell.weight = math.log(1 + cell.count) * (limit == math.huge and 1 or math.max(0, 1 - age / limit))
    if cell.weight > maxWeight then maxWeight = cell.weight end
    out[#out + 1] = cell
  end
  for _, cell in ipairs(out) do cell.intensity = maxWeight > 0 and cell.weight / maxWeight or 0 end
  table.sort(out, function(a, b) return a.weight > b.weight end)
  return out
end

function ns.Heat.Stitched(window)
  local db = ns.DB.Get()
  if not db then return {} end
  local maps = {}
  for _, target in pairs(db.targets) do
    for _, sighting in ipairs(target.sightings or {}) do
      local mapID = tonumber(sighting.mapID)
      if mapID and type(sighting.x) == "number" and type(sighting.y) == "number" then maps[mapID] = true end
    end
  end
  local merged, maxWeight = {}, 0
  for mapID in pairs(maps) do
    for _, cell in ipairs(ns.Heat.Aggregates(mapID, window)) do
      cell.mapID = mapID
      if (cell.weight or 0) > maxWeight then maxWeight = cell.weight end
      merged[#merged + 1] = cell
    end
  end
  for _, cell in ipairs(merged) do cell.intensity = maxWeight > 0 and cell.weight / maxWeight or 0 end
  table.sort(merged, function(a, b) return a.weight > b.weight end)
  return merged
end

function ns.Heat.Zones(window)
  local totals, now = {}, ns.Util.Now()
  local limit = windowSeconds(window or (ns.DB.Get() and ns.DB.Get().settings.mapWindow) or "30d")
  for _, target in pairs(ns.DB.Get().targets) do
    for mapID, bucket in pairs(target.heat or {}) do
      local age = now - (tonumber(bucket.last) or 0)
      if age >= 0 and age <= limit then
        local row = totals[mapID] or { mapID = mapID, n = 0, last = 0 }
        row.n = row.n + (bucket.n or 0)
        row.last = math.max(row.last, bucket.last or 0)
        totals[mapID] = row
      end
    end
  end
  local out = {}
  for _, row in pairs(totals) do out[#out + 1] = row end
  table.sort(out, function(a, b) return a.n > b.n end)
  return out
end
