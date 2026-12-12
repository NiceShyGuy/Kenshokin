local _, ns = ...

ns.WantedAdapter = { buffers = {} }
local A = ns.WantedAdapter
local TAG = "Z"

local function normCoord(v)
  local n = tonumber(v)
  if not n or n < 0 then return nil end
  if n > 1 then n = n / 100 end
  if n < 0 or n > 1 then return nil end
  return n
end

local function describePlayer(guid, player)
  local wanted = _G.Wanted
  local d = wanted and wanted.Enemies and type(wanted.Enemies.Describe) == "function"
    and select(2, pcall(wanted.Enemies.Describe, wanted.Enemies, guid)) or nil
  if type(d) == "table" and d.name and d.name ~= "?" then
    return {
      name = d.name,
      class = d.class,
      level = d.level,
      race = d.race,
      guild = (d.guild and d.guild ~= false) and d.guild or nil,
      wins = tonumber(d.wins),
      losses = tonumber(d.losses),
    }
  end
  if type(player) == "table" then
    return {
      name = player.name,
      class = player.class,
      level = (type(player.level) == "number" and player.level > 0) and player.level or nil,
      race = player.race,
      guild = (player.guild and player.guild ~= false) and player.guild or nil,
    }
  end
  return nil
end

function A.TrackTarget(name, guid, target)
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or not wanted.Enemies or type(wanted.Enemies.SetKoS) ~= "function" then return false end
  local safe = ns.Util.SafeName(name)
  if not safe then return false end
  if not guid and wanted.Store and type(wanted.Store.FindPlayerByName) == "function" then
    local ok, found = pcall(wanted.Store.FindPlayerByName, wanted.Store, safe)
    if ok and type(found) == "string" then guid = found end
  end
  if not guid or not tostring(guid):find("^Player%-") then return false end
  if wanted.Store then
    if type(wanted.Store.NoteName) == "function" then
      pcall(wanted.Store.NoteName, wanted.Store, guid, safe, type(target) == "table" and target.class or nil)
    end
    if type(target) == "table" and target.guild and target.guild ~= "" and type(wanted.Store.NoteGuild) == "function" then
      pcall(wanted.Store.NoteGuild, wanted.Store, guid, target.guild)
    end
  end
  if wanted.db and type(wanted.db.ignore) == "table" and wanted.db.ignore[guid] then return false end
  if wanted.db and type(wanted.db.kos) == "table" and wanted.db.kos[guid] then return true end
  pcall(wanted.Enemies.SetKoS, wanted.Enemies, guid, safe, true)
  return true
end

function A.ImportPlayer(name, guid, player)
  if not ns.Sightings or not ns.Sightings.RecordExternal then return false end
  local wanted = _G.Wanted
  if not guid and wanted and wanted.Store and type(wanted.Store.FindPlayerByName) == "function" then
    local ok, found, fp = pcall(wanted.Store.FindPlayerByName, wanted.Store, name)
    if ok and type(found) == "string" then guid, player = found, fp end
  end
  if not guid then return false end
  local d = describePlayer(guid, player)
  if not d or not d.name then return false end
  local p = type(player) == "table" and player or (wanted and wanted.Store and type(wanted.Store.GetPlayer) == "function" and wanted.Store:GetPlayer(guid)) or {}
  if ns.Targets and ns.Targets.Touch then
    ns.Targets.Touch(d.name, {
      class = d.class,
      level = tonumber(d.level),
      race = d.race,
      guild = d.guild,
      kills = tonumber(d.wins),
      deaths = tonumber(d.losses),
      guid = guid,
    })
  end
  local t = tonumber(p.ownSeen or p.lastSeen)
  if not t or t <= 0 then return false end
  local by = p.by or (ns.Util and ns.Util.PlayerName and ns.Util.PlayerName()) or "WantedDeadOrDead"
  return ns.Sightings.RecordExternal(d.name, {
    t = t,
    zoneName = p.zone,
    mapID = p.mapId or p.mapID,
    x = normCoord(p.x),
    y = normCoord(p.y),
    by = by,
    class = d.class,
    level = d.level,
    race = d.race,
    guild = d.guild,
    wins = d.wins,
    losses = d.losses,
    guid = guid,
    source = "WantedDeadOrDead",
  })
end

local function importRecord(record, verified)
  if type(record) ~= "table" then return false end
  local data = record.data or record
  if type(data) ~= "table" or data.sig then data = record.data or data end
  local target = ns.Util.SafeName(data.targetName)
  if not target and type(data.target) == "string" then
    local d = describePlayer(data.target)
    target = d and ns.Util.SafeName(d.name) or nil
  end
  if not target then return false end
  local copper
  if data.amount ~= nil then
    copper = tonumber(data.amount) or 0
  else
    copper = tonumber(data.gold) or 0
    if copper > 0 and copper < 1000 then copper = copper * 10000 end
  end
  if copper < 0 or copper > 2147483647 or copper ~= math.floor(copper) then return false end
  local timestamp = tonumber(record.t or data.t) or ns.Util.Now()
  local ref = tostring(record.id or data.id or ((data.target or target) .. ":" .. timestamp))
  local originPoster = record.origin or (type(record.id) == "string" and record.id:match("^([^:]+):")) or data.owner or data.poster
  local imported = ns.Bounties.Import({
    target = target, poster = ns.Util.SafeName(originPoster) or "WantedDeadOrDead",
    origin = "wanted", originRef = ref, reward = { kind = copper > 0 and "gold" or "none", amount = copper },
    note = tostring(data.reason or "WantedDeadOrDead bounty"):sub(1, 60), created = timestamp,
    sourceExpires = timestamp + 7 * 86400, expires = timestamp + 30 * 86400,
    verified = verified == true, passive = verified ~= true,
  })
  if ns.Targets and ns.Targets.Touch then
    ns.Targets.Touch(target, {
      class = data.class,
      level = tonumber(data.level),
      race = data.race,
      guild = type(data.targetGuild) == "string" and data.targetGuild ~= "" and data.targetGuild or nil,
    })
  end
  if ns.Sightings and ns.Sightings.RecordExternal then
    A.ImportPlayer(target, data.target)
  end
  return imported
end

function A.OnRecord(record, isOwn)
  return importRecord(record, isOwn == true)
end

function A.OnSighting(item)
  local s = type(item) == "table" and (item.sighting or item) or nil
  if type(s) ~= "table" or not s.guid or not ns.Sightings or not ns.Sightings.RecordExternal then return false end
  local wanted = _G.Wanted
  local player = wanted and wanted.Store and type(wanted.Store.GetPlayer) == "function" and wanted.Store:GetPlayer(s.guid) or nil
  local d = describePlayer(s.guid, player)
  if not d or not d.name then return false end
  local key = ns.Util.NameKey(d.name)
  if key and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key) then
    A.TrackTarget(d.name, s.guid)
  end
  return ns.Sightings.RecordExternal(d.name, {
    t = s.t,
    zoneName = s.zone,
    mapID = s.mapId or s.mapID,
    x = normCoord(s.x),
    y = normCoord(s.y),
    by = s.by or (ns.Util and ns.Util.PlayerName and ns.Util.PlayerName()) or "WantedDeadOrDead",
    layer = s.l,
    class = d.class,
    level = d.level,
    race = d.race,
    guild = d.guild,
    wins = d.wins,
    losses = d.losses,
    guid = s.guid,
    source = "WantedDeadOrDead",
  })
end

local lastSent = {}

function A.SendSighting(target, record)
  if type(target) ~= "table" or type(record) ~= "table" then return false end
  if ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return false end
  if not target.guid or not tostring(target.guid):find("^Player%-") then return false end
  if record.by == "WantedDeadOrDead" then return false end
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or type(wanted.Sync) ~= "table" or type(wanted.Sync.QueueSighting) ~= "function" then
    return false
  end
  local now = ns.Util.Now()
  if lastSent[target.key] and now - lastSent[target.key] < 60 then return false end
  lastSent[target.key] = now
  local ok = pcall(wanted.Sync.QueueSighting, wanted.Sync, {
    g = target.guid,
    n = target.name,
    c = target.class,
    l = target.level,
    r = target.race,
    u = target.guild,
    z = record.zoneName,
    m = record.mapID,
    x = type(record.x) == "number" and (record.x * 100) or nil,
    y = type(record.y) == "number" and (record.y * 100) or nil,
  }, true)
  return ok
end

function A.OnGuild(message, sender)
  local tag, payload = ns.Passive.Reassemble("WNTD", sender, message, "^(%u+):(%w+):(%d+)/(%d+):(.*)$")
  if not tag then return false end
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or not wanted.Sync or type(wanted.Sync.Decode) ~= "function" then
    ns.Events.Emit("WANTED_OPAQUE", tag, sender)
    return false
  end
  local ok, decoded = pcall(wanted.Sync.Decode, wanted.Sync, payload)
  if not ok or type(decoded) ~= "table" or decoded.sig or (decoded.data and decoded.data.sig) then return false end
  local count = 0
  local function walk(node)
    if type(node) ~= "table" or node.sig then return end
    if type(node.data) == "table" and node.data.targetName and not node.data.sig then
      if importRecord(node, false) then count = count + 1 end
    end
    for _, value in pairs(node) do
      if type(value) == "table" then walk(value) end
    end
  end
  walk(decoded)
  return count > 0
end

function A.SyncNearbyWindow()
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or type(wanted.NearbyWindow) ~= "table" then return false end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local hide = db and db.settings and db.settings.disableWantedNearby == true
  if not A._hookedNearby and _G.hooksecurefunc and type(wanted.NearbyWindow.SetShown) == "function" then
    A._hookedNearby = true
    _G.hooksecurefunc(wanted.NearbyWindow, "SetShown", function(self, shown)
      local d = ns.DB and ns.DB.Get and ns.DB.Get()
      if shown and d and d.settings and d.settings.disableWantedNearby == true and not A._suppressNearbyHook then
        A._suppressNearbyHook = true
        pcall(self.SetShown, self, false)
        A._suppressNearbyHook = false
      end
    end)
  end
  if hide then
    if wanted.db and type(wanted.db.settings) == "table" and type(wanted.db.settings.detect) == "table" then
      wanted.db.settings.detect.autoShow = false
    end
    A._suppressNearbyHook = true
    pcall(wanted.NearbyWindow.SetShown, wanted.NearbyWindow, false)
    A._suppressNearbyHook = false
  end
  return true
end

function A.Init()
  if ns.Bounties and ns.Bounties.WithBulk then
    return ns.Bounties.WithBulk(A.InitNow)
  end
  return A.InitNow()
end

function A.InitNow()
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or not wanted.Sync or type(wanted.Sync.RegisterPlugin) ~= "function" then return false end
  if not A.registered then
    A.registered = true
    pcall(wanted.Sync.RegisterPlugin, wanted.Sync, TAG, function(data, sender)
      if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("WantedDeadOrDead") end
      if type(data) ~= "table" or data.v or data.fw or data.sig then return end
      ns.Events.Emit("WANTED_PLUGIN", data, sender)
    end, { priority = 3 })
  end
  local openRefs = {}
  if wanted.Bounties and type(wanted.Bounties.OpenIterator) == "function" then
    local ok, iterator = pcall(wanted.Bounties.OpenIterator, wanted.Bounties)
    if ok and type(iterator) == "function" then
      for record in iterator do
        local data = type(record) == "table" and (record.data or record) or nil
        local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
        local known = false
        if type(data) == "table" then
          local target = ns.Util.SafeName(data.targetName) or data.targetName or data.target
          local ts = tonumber(record.t or data.t) or 0
          local ref = target and tostring(record.id or data.id or ((data.target or target) .. ":" .. ts)):gsub("[%c:;~,|]", ""):sub(1, 80) or nil
          if ref then
            openRefs[ref] = true
            local existing = kdb and kdb.reports and kdb.reports["wanted:" .. ref]
            if existing then
              known = true
              if existing.state == "void" then
                existing.state = "open"
                if ns.Beri then ns.Beri.Credit(existing) end
                if ns.Events then ns.Events.Emit("BOUNTY_CHANGED", existing) end
              end
            end
          end
        end
        if not known then A.OnRecord(record, true) end
      end
    end
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    if next(openRefs) ~= nil and db and type(db.reports) == "table" and ns.Bounties and ns.Bounties.NoteSource then
      local toClose = {}
      for _, report in pairs(db.reports) do
        if type(report) == "table" and report.origin == "wanted" and report.state == "open"
            and report.originRef and not openRefs[tostring(report.originRef)] then
          toClose[#toClose + 1] = report.originRef
        end
      end
      for _, ref in ipairs(toClose) do
        ns.Bounties.NoteSource("wanted", ref, "void", true)
      end
    end
  elseif wanted.Store and type(wanted.Store.Iterator) == "function" then
    local ok, iterator = pcall(wanted.Store.Iterator, wanted.Store, "bounty")
    if ok and type(iterator) == "function" then
      for record in iterator do A.OnRecord(record, true) end
    end
  end
  if not A.listening and wanted.Store and type(wanted.Store.OnRecord) == "function" then
    A.listening = true
    pcall(wanted.Store.OnRecord, wanted.Store, "bounty", A.OnRecord)
    pcall(wanted.Store.OnRecord, wanted.Store, "sighting", A.OnSighting)
    local function onClose()
      if wanted.Bounties and type(wanted.Bounties.OpenIterator) == "function" then
        A.Init()
      end
    end
    pcall(wanted.Store.OnRecord, wanted.Store, "claim", onClose)
    pcall(wanted.Store.OnRecord, wanted.Store, "withdraw", onClose)
    pcall(wanted.Store.OnRecord, wanted.Store, "payment", onClose)
  end
  if not A.bulkImported then
    A.bulkImported = true
    if wanted.db and type(wanted.db.players) == "table" then
      for guid, player in pairs(wanted.db.players) do
        if type(player) == "table" and player.name then
          A.ImportPlayer(player.name, guid, player)
        end
      end
    end
    if wanted.Store and type(wanted.Store.SightingIterator) == "function" then
      local ok, iterator = pcall(wanted.Store.SightingIterator, wanted.Store)
      if ok and type(iterator) == "function" then
        for sighting in iterator do A.OnSighting(sighting) end
      end
    end
    if wanted.Hotspots and type(wanted.Hotspots.EnemiesInFights) == "function" then
      local ok, fights = pcall(wanted.Hotspots.EnemiesInFights, wanted.Hotspots, ns.Util.Now(), 1800)
      if ok and type(fights) == "table" then
        for _, fight in ipairs(fights) do
          if type(fight) == "table" and fight.guid then
            A.OnSighting({
              guid = fight.guid,
              mapId = fight.mapId,
              x = fight.x,
              y = fight.y,
              t = fight.t,
              by = "WantedDeadOrDead",
            })
          end
        end
      end
    end
  end
  if ns.Bounties and type(ns.Bounties.Board) == "function" then
    for _, post in ipairs(ns.Bounties.Board()) do
      if post.targetName then
        A.ImportPlayer(post.targetName)
        A.TrackTarget(post.targetName)
      end
    end
  end
  if not A.listeningBounty and ns.Events and ns.Events.On then
    A.listeningBounty = true
    ns.Events.On("BOUNTY_CHANGED", function(report, batch)
      if type(batch) == "table" then
        for name in pairs(batch) do
          pcall(A.ImportPlayer, name)
          pcall(A.TrackTarget, name)
          local target = ns.Targets and ns.Targets.Get and ns.Util.NameKey and ns.Targets.Get(ns.Util.NameKey(name))
          if target and target.guid and type(target.lastSighting) == "table" then
            pcall(A.SendSighting, target, target.lastSighting)
          end
        end
        return
      end
      local targetName = type(report) == "table" and (report.target or report.targetName)
      if A._importing or not targetName then return end
      A._importing = true
      pcall(A.ImportPlayer, targetName)
      local target = report.targetKey and ns.Targets and ns.Targets.Get and ns.Targets.Get(report.targetKey)
      pcall(A.TrackTarget, targetName, target and target.guid, target)
      if target and target.guid and type(target.lastSighting) == "table" then
        pcall(A.SendSighting, target, target.lastSighting)
      end
      A._importing = false
    end)
  end
  A.SyncNearbyWindow()
  A.active = true
  return true
end
