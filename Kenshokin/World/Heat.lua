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

local function openBoardTargets()
  local activeTargets = {}
  local db = ns.DB.Get()
  local mode = (db and db.settings and db.settings.unverified) or "grey"
  if ns.Bounties and ns.Bounties.List then
    for _, report in ipairs(ns.Bounties.List()) do
      if report.state == "open" and (mode ~= "hide" or report.verified == true) and report.targetKey then
        activeTargets[report.targetKey] = true
      end
    end
  end
  return activeTargets
end

local function resolveSightingMap(sighting)
  if type(sighting) ~= "table" then return nil end
  local smap = tonumber(sighting.mapID)
  if not smap and ns.Util and ns.Util.ZoneNameToMapID then
    smap = ns.Util.ZoneNameToMapID(sighting.zoneName or sighting.zone)
    if smap then sighting.mapID = smap end
  end
  if smap and type(sighting.x) == "number" and type(sighting.y) == "number" then
    return smap
  end
  return nil
end

local function latestPinSighting(target)
  if type(target) ~= "table" then return nil, nil end
  local last = target.lastSighting
  local lastMap = resolveSightingMap(last)
  if lastMap then return last, lastMap end
  local list = target.sightings
  if type(list) ~= "table" or #list == 0 then return nil, nil end
  local best, bestMap, bestT = nil, nil, -math.huge
  for i = #list, 1, -1 do
    local s = list[i]
    local smap = resolveSightingMap(s)
    if smap then
      local t = tonumber(s.t) or 0
      if not best or t > bestT then
        best, bestMap, bestT = s, smap, t
      end
    end
  end
  return best, bestMap
end

local function showAllPins(db)
  return db and db.settings and db.settings.heatMapAllPins == true
end

function ns.Heat.TargetPins(targetKey, window)
  local db = ns.DB.Get()
  local target = db and db.targets and db.targets[targetKey]
  if not target then return {} end
  local now = ns.Util.Now()
  local limit = windowSeconds(window or (db.settings and db.settings.mapWindow) or "30d")
  local allPins = showAllPins(db)
  if not allPins then
    local s, smap = latestPinSighting(target)
    if s and smap then
      return { { mapID = smap, x = s.x, y = s.y, t = tonumber(s.t) or 0 } }
    end
    return {}
  end
  local byCell, list = {}, target.sightings
  if (not list or #list == 0) and type(target.lastSighting) == "table" then
    list = { target.lastSighting }
  end
  for _, sighting in ipairs(list or {}) do
    local smap = resolveSightingMap(sighting)
    if smap then
      local t = tonumber(sighting.t) or 0
      local age = now - t
      if age >= -300 and age <= limit then
        local cellKey = string.format("%d:%d:%d", smap, math.floor(sighting.x * 25), math.floor(sighting.y * 25))
        local prev = byCell[cellKey]
        if not prev or t >= prev.t then
          byCell[cellKey] = { mapID = smap, x = sighting.x, y = sighting.y, t = t }
        end
      end
    end
  end
  local out = {}
  for _, pin in pairs(byCell) do out[#out + 1] = pin end
  if #out == 0 then
    local s, smap = latestPinSighting(target)
    if s and smap then
      out[1] = { mapID = smap, x = s.x, y = s.y, t = tonumber(s.t) or 0 }
    end
  else
    table.sort(out, function(a, b) return (a.t or 0) > (b.t or 0) end)
  end
  return out
end

function ns.Heat.ForMap(mapID, window)
  local db = ns.DB.Get()
  local points, now, limit = {}, ns.Util.Now(), windowSeconds(window or (db and db.settings.mapWindow) or "30d")
  local activeTargets = openBoardTargets()
  local selKey = ns.Pins and ns.Pins.selectedTargetKey
  local allPins = showAllPins(db)
  for tkey, target in pairs(db.targets) do
    if activeTargets[tkey] then
      if allPins then
        local list = target.sightings
        if (not list or #list == 0) and type(target.lastSighting) == "table" then
          list = { target.lastSighting }
        end
        for _, sighting in ipairs(list or {}) do
          local smap = resolveSightingMap(sighting)
          if smap == mapID then
            local age = now - (tonumber(sighting.t) or 0)
            if age >= -300 and (age <= limit or tkey == selKey) then
              if not sighting.targetKey then sighting.targetKey = tkey end
              points[#points + 1] = sighting
            end
          end
        end
      else
        local sighting, smap = latestPinSighting(target)
        if sighting and smap == mapID then
          local age = now - (tonumber(sighting.t) or 0)
          if age >= -300 and (age <= limit or tkey == selKey) then
            if not sighting.targetKey then sighting.targetKey = tkey end
            points[#points + 1] = sighting
          end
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
  local allPins = showAllPins(db)
  for _, sighting in ipairs(ns.Heat.ForMap(mapID, window)) do
    local age = now - (tonumber(sighting.t) or 0)
    if age <= limit then
      local tkey = sighting.targetKey or (sighting.target and ns.Util.NameKey(sighting.target))
      local gridKey = math.floor(sighting.x / size) * 100 + math.floor(sighting.y / size)
      local key = allPins and gridKey or (tkey or gridKey)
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
function ns.Heat.Invalidate()
  stitchedCache = {}
  ns.Heat.epoch = (ns.Heat.epoch or 0) + 1
end
if ns.Events and ns.Events.On then
  ns.Events.On("BOUNTY_SPOTTED", ns.Heat.Invalidate)
  ns.Events.On("BOUNTY_CHANGED", ns.Heat.Invalidate)
end

function ns.Heat.Stitched(window)
  local db = ns.DB.Get()
  if not db then return {} end
  local allPins = showAllPins(db)
  local cacheKey = tostring(window or "") .. ":" .. (allPins and "1" or "0")
  local cached = stitchedCache[cacheKey]
  local nowTick = GetTime and GetTime() or 0
  if cached and nowTick - cached.at < 300 then return cached.cells end
  local now = ns.Util.Now()
  local limit = windowSeconds(window or (db.settings and db.settings.mapWindow) or "30d")
  local activeTargets = openBoardTargets()
  local cellsByMap = {}
  local selKey = ns.Pins and ns.Pins.selectedTargetKey
  for tkey, target in pairs(db.targets) do
    if activeTargets[tkey] then
      local totalSeen = (type(target.sightings) == "table" and #target.sightings > 0) and #target.sightings or 1
      local list
      if allPins then
        list = target.sightings
        if (not list or #list == 0) and type(target.lastSighting) == "table" then
          list = { target.lastSighting }
        end
      else
        local s = latestPinSighting(target)
        if s then list = { s } end
      end
      for _, sighting in ipairs(list or {}) do
        local mapID = resolveSightingMap(sighting)
        if mapID then
          local age = now - (tonumber(sighting.t) or now)
          if age >= -300 and (age <= limit or tkey == selKey) then
            local cells = cellsByMap[mapID]
            if not cells then cells = {}; cellsByMap[mapID] = cells end
            local key = math.floor(sighting.x * 25) * 100 + math.floor(sighting.y * 25)
            local cell = cells[key]
            if not cell then
              cell = { mapID = mapID, x = sighting.x, y = sighting.y, count = 0, latest = 0, byTarget = {} }
              cells[key] = cell
            end
            local t = tonumber(sighting.t) or now
            cell.count = cell.count + (allPins and 1 or totalSeen)
            if t >= cell.latest then
              cell.latest = t
              cell.x, cell.y = sighting.x, sighting.y
            end
            local tKey = target.key or tkey
            local prev = cell.byTarget[tKey]
            if not prev or t >= prev.t then
              cell.byTarget[tKey] = {
                key = tKey,
                name = target.name,
                class = target.class,
                level = target.level,
                race = target.race,
                guild = target.guild,
                wins = target.kills or 0,
                losses = target.deaths or 0,
                sightingsCount = totalSeen,
                t = t,
                sighting = sighting,
              }
            end
          end
        end
      end
    end
  end
  local merged, maxWeight = {}, 0
  for _, cells in pairs(cellsByMap) do
    for _, cell in pairs(cells) do
      local age = math.max(0, now - cell.latest)
      cell.weight = math.log(1 + cell.count) * (limit == math.huge and 1 or math.max(0, 1 - age / limit))
      if cell.weight > maxWeight then maxWeight = cell.weight end
      local list = {}
      for _, info in pairs(cell.byTarget) do list[#list + 1] = info end
      table.sort(list, function(a, b) return (a.t or 0) > (b.t or 0) end)
      if selKey and cell.byTarget[selKey] then
        for idx, info in ipairs(list) do
          if info.key == selKey then
            if idx > 1 then
              table.remove(list, idx)
              table.insert(list, 1, info)
            end
            if type(info.sighting) == "table" and type(info.sighting.x) == "number" and type(info.sighting.y) == "number" then
              cell.x, cell.y = info.sighting.x, info.sighting.y
            end
            break
          end
        end
      end
      cell.targets = list
      cell.lead = list[1]
      cell.class = cell.lead and cell.lead.class or nil
      cell.byTarget = nil
      merged[#merged + 1] = cell
    end
  end
  for _, cell in ipairs(merged) do cell.intensity = maxWeight > 0 and cell.weight / maxWeight or 0 end
  table.sort(merged, function(a, b) return a.weight > b.weight end)
  stitchedCache[cacheKey] = { at = nowTick, cells = merged }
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
