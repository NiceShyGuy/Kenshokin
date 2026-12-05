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
  local activeTargets = {}
  if ns.Bounties and ns.Bounties.List then
    for _, report in ipairs(ns.Bounties.List()) do activeTargets[report.targetKey] = true end
  end
  for tkey, target in pairs(ns.DB.Get().targets) do
    local isEnemy = not (ns.Util and ns.Util.IsEnemyTarget) or ns.Util.IsEnemyTarget(target)
    if isEnemy and activeTargets[tkey] then
      for _, sighting in ipairs(target.sightings or {}) do
        local age = now - (tonumber(sighting.t) or 0)
        if sighting.mapID == mapID and type(sighting.x) == "number" and type(sighting.y) == "number" and age >= 0 and age <= limit then
          if not sighting.targetKey then sighting.targetKey = tkey end
          points[#points + 1] = sighting
        end
      end
    end
  end
  return points
end

function ns.Heat.Aggregates(mapID, window)
  local limit = windowSeconds(window or "30d")
  local cells, now, size = {}, ns.Util.Now(), 0.04
  local db = ns.DB.Get()
  for _, sighting in ipairs(ns.Heat.ForMap(mapID, window)) do
    local age = now - (tonumber(sighting.t) or 0)
    if age <= limit then
      local tkey = sighting.targetKey or (sighting.target and ns.Util.NameKey(sighting.target))
      local key = tkey or (math.floor(sighting.x / size) .. ":" .. math.floor(sighting.y / size))
      local cell = cells[key] or { x = sighting.x, y = sighting.y, count = 0, latest = 0, reporters = {}, byTarget = {} }
      cell.count = cell.count + 1
      local t = tonumber(sighting.t) or 0
      if t >= cell.latest then
        cell.latest = t
        cell.x = sighting.x
        cell.y = sighting.y
      end
      cell.reporters[sighting.by or "unknown"] = true
      if tkey then
        local target = db and db.targets and db.targets[tkey]
        local prev = cell.byTarget[tkey]
        if not prev or t >= (tonumber(prev.t) or 0) then
          cell.byTarget[tkey] = {
            key = tkey,
            name = (target and target.name) or sighting.target or tkey,
            class = target and target.class or nil,
            level = target and target.level or nil,
            race = target and target.race or nil,
            guild = target and target.guild or nil,
            wins = target and (target.kills or 0) or 0,
            losses = target and (target.deaths or 0) or 0,
            sightingsCount = target and type(target.sightings) == "table" and #target.sightings or 1,
            t = t,
            sighting = sighting,
          }
        end
      end
      cells[key] = cell
    end
  end
  local out, maxWeight = {}, 0
  for _, cell in pairs(cells) do
    local age = math.max(0, now - cell.latest)
    cell.weight = math.log(1 + cell.count) * (limit == math.huge and 1 or math.max(0, 1 - age / limit))
    if cell.weight > maxWeight then maxWeight = cell.weight end
    local list = {}
    for _, info in pairs(cell.byTarget) do list[#list + 1] = info end
    table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
    local selKey = ns.Pins and ns.Pins.selectedTargetKey
    if selKey and cell.byTarget[selKey] then
      for idx, info in ipairs(list) do
        if info.key == selKey then
          if idx > 1 then
            table.remove(list, idx)
            table.insert(list, 1, info)
          end
          if type(info.sighting) == "table" and type(info.sighting.x) == "number" and type(info.sighting.y) == "number" then
            cell.x = info.sighting.x
            cell.y = info.sighting.y
          end
          break
        end
      end
    end
    cell.targets = list
    cell.lead = list[1]
    cell.class = cell.lead and cell.lead.class or nil
    cell.byTarget = nil
    out[#out + 1] = cell
  end
  for _, cell in ipairs(out) do cell.intensity = maxWeight > 0 and cell.weight / maxWeight or 0 end
  table.sort(out, function(a, b) return a.weight > b.weight end)
  return out
end

local stitchedCache = {}
function ns.Heat.Stitched(window)
  local cacheKey = tostring(window or "")
  local cached = stitchedCache[cacheKey]
  local now = GetTime and GetTime() or 0
  if cached and now - cached.at < 300 then return cached.cells end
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
  if #stitchedCache > 8 then stitchedCache = {} end
  stitchedCache[cacheKey] = { at = now, cells = merged }
  return merged
end

if ns.Diagnostics then ns.Diagnostics.Wrap(ns.Heat, "Stitched", "heat.Stitched") end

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
