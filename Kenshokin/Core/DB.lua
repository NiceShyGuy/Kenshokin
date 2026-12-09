local _, ns = ...

ns.DB = {}
local D = ns.DB

local SV_ACCOUNT = "KenshokinDB"
local SV_CHAR = "KenshokinCharDB"
local LEGACY_ACCOUNT = "KenshokinDB"
local LEGACY_CHAR = "KenshokinCharDB"
local SCHEMA = 8
local TABLES = {
  "bounties", "targets", "reports", "bans", "peers", "confirmedKills", "enemySightings",
  "sightings", "claims", "mailQueue", "knownGuilds", "stats", "assemblies", "kos", "ignored", "closed",
}

local function tableOrEmpty(parent, key)
  if type(parent[key]) ~= "table" then parent[key] = {} end
  return parent[key]
end

local function bind(primary, legacy)
  local current, old = rawget(_G, primary), rawget(_G, legacy)
  if type(current) == "table" and (current.schema or next(current)) then
    rawset(_G, legacy, current)
    return current
  end
  if type(old) == "table" then
    rawset(_G, primary, old)
    return old
  end
  current = {}
  rawset(_G, primary, current)
  rawset(_G, legacy, current)
  return current
end

local function defaults(settings)
  local values = {
    unverified = "grey", popup = true, spyBridge = true, sync = true, sort = "beri",
    guildSync = false, guildDiscovery = false, groupSync = true, sound = true, soundID = 8959, flash = true,
    heatMap = true, heatMapAllPins = false, mapWindow = "30d", bankaiChannel = true, bankaiLanes = true,
    shareSightings = true, privacyCoords = false, sawIntro = false, nearby = true, nearbyRemoveDelay = 3, proofShots = true, disableWantedNearby = true, disableBankaiEnemyList = true,
    targetArrow = false, nameplateMaxDistance = true, autoLeaveLayerSwap = false, nearbyList = 1, statsList = 1,
  }
  for key, value in pairs(values) do
    if settings[key] == nil then settings[key] = value end
  end
  settings.sync = true
  if settings.unverified ~= "show" and settings.unverified ~= "grey" then
    settings.unverified = "grey"
  end
  if settings.mapWindow ~= "all" and settings.mapWindow ~= "30d" and settings.mapWindow ~= "7d" and settings.mapWindow ~= "session" then
    settings.mapWindow = "30d"
  end
end

local function scrubReports(reports)
  local dropped = 0
  for id, report in pairs(reports) do
    if type(id) ~= "string" or type(report) ~= "table" or type(report.target) ~= "string" then
      reports[id] = nil
      dropped = dropped + 1
    end
  end
  return dropped
end

local function scrubEnemySightings(db)
  if type(db.enemySightings) ~= "table" then return 0 end
  local bountyKeys = {}
  for _, report in pairs(type(db.reports) == "table" and db.reports or {}) do
    if type(report) == "table" and report.targetKey then bountyKeys[report.targetKey] = true end
  end
  local dropped = 0
  for key, target in pairs(type(db.targets) == "table" and db.targets or {}) do
    if type(target) == "table" and target.guid and not ns.Util.IsPlayerGUID(target.guid) then
      db.targets[key] = nil
      dropped = dropped + 1
    end
  end
  for key, rec in pairs(db.enemySightings) do
    if type(rec) ~= "table" or (rec.guid and not ns.Util.IsPlayerGUID(rec.guid))
      or (not rec.guid and not rec.class and not rec.level and (not rec.zone or rec.zone == "")
        and not db.targets[key] and not db.kos[key] and not bountyKeys[key]) then
      db.enemySightings[key] = nil
      dropped = dropped + 1
    end
  end
  local ordinary, protectedCount = {}, 0
  for key, rec in pairs(db.enemySightings) do
    if db.kos[key] then
      protectedCount = protectedCount + 1
    else
      ordinary[#ordinary + 1] = { key = key, at = tonumber(rec.lastSeen) or 0 }
    end
  end
  table.sort(ordinary, function(a, b) return a.at > b.at end)
  local limit = math.max(0, 1000 - protectedCount)
  for i = limit + 1, #ordinary do
    db.enemySightings[ordinary[i].key] = nil
    dropped = dropped + 1
  end
  return dropped
end

function D.Account()
  return bind(SV_ACCOUNT, LEGACY_ACCOUNT)
end

function D.Character()
  return bind(SV_CHAR, LEGACY_CHAR)
end

function D.Init()
  local db = D.Account()
  local charDB = D.Character()
  local recovered = false
  if type(db.schema) ~= "number" and db.schema ~= nil then
    db.schema = nil
    recovered = true
  end
  local hadData = db.schema ~= nil or next(db.reports or {}) ~= nil or next(db.bounties or {}) ~= nil
  for _, key in ipairs(TABLES) do tableOrEmpty(db, key) end
  local prevSchema = tonumber(db.schema) or 0
  local beri = tableOrEmpty(db, "beri")
  tableOrEmpty(beri, "events")
  tableOrEmpty(beri, "ledger")
  tableOrEmpty(beri, "remote")
  tableOrEmpty(beri, "remoteKills")
  if prevSchema < 4 then
    beri.ledger = {}
    beri.remote = {}
  end
  if prevSchema < 6 then
    for id, report in pairs(db.reports) do
      if type(report) == "table" and report.state == "claimed" then
        local hasKill = type(db.confirmedKills) == "table" and type(db.confirmedKills[report.targetKey]) == "table"
        if not hasKill then
          report.state = "open"
          report.hunter = nil
          report.hunterKey = nil
          report.claimedAt = nil
          report.claimedBy = nil
          report.mailPrepared = nil
        end
      end
    end
    for _, ev in pairs(beri.events) do
      if type(ev) == "table" and ev.claimed == true then
        local hasKill = type(db.confirmedKills) == "table" and type(db.confirmedKills[ev.targetKey]) == "table"
        if not hasKill then
          ev.claimed = false
          ev.claimedAt = nil
          ev.claimedBy = nil
        end
      end
    end
  end
  if prevSchema < 7 then
    for tkey, target in pairs(db.targets) do
      if type(target) == "table" and type(target.sightings) == "table" then
        local cleaned = {}
        for _, s in ipairs(target.sightings) do
          if type(s) == "table" and tonumber(s.t) then
            local prev = cleaned[#cleaned]
            local sameSpot = prev and prev.mapID == s.mapID and prev.by == s.by
              and math.abs((tonumber(prev.x) or -1) - (tonumber(s.x) or -1)) < 0.001
              and math.abs((tonumber(prev.y) or -1) - (tonumber(s.y) or -1)) < 0.001
            local closeTime = prev and prev.mapID == s.mapID and prev.by == s.by
              and math.abs((tonumber(s.t) or 0) - (tonumber(prev.t) or 0)) < 30
            if not (sameSpot and s.by == "WantedDeadOrDead") and not closeTime then
              cleaned[#cleaned + 1] = s
            end
          end
        end
        target.sightings = cleaned
        db.sightings[tkey] = cleaned
        target.lastSighting = cleaned[#cleaned]
      end
    end
  end
    local settings = tableOrEmpty(db, "settings")
  defaults(settings)
  if scrubReports(db.reports) > 0 then recovered = true end
  local me = ns.Util and ns.Util.PlayerName and ns.Util.PlayerName()
  local meKey = ns.Util and ns.Util.PlayerKey and ns.Util.PlayerKey()
  local now = ns.Util and ns.Util.Now and ns.Util.Now() or 0
  if type(db.reports) == "table" then
    for id, report in pairs(db.reports) do
      if type(report) == "table" and report.state == "claimed" then
        local sameHunter = (report.posterKey and report.hunterKey and report.posterKey == report.hunterKey)
          or (report.poster and report.hunter and ns.Util.SameCharacter(report.poster, report.hunter))
        if sameHunter then
          if report.origin == "kenshokin" then
            db.closed = db.closed or {}
            db.closed[id] = math.max(tonumber(report.expires) or 0, now + 7 * 86400)
          end
          db.reports[id] = nil
        end
      end
    end
  end
  if type(db.mailQueue) == "table" then
    for i = #db.mailQueue, 1, -1 do
      local entry = db.mailQueue[i]
      local drop = type(entry) ~= "table" or (me and entry.name and ns.Util.SameCharacter(entry.name, me))
      if not drop and entry.reportID then
        local rep = db.reports and db.reports[entry.reportID]
        if type(rep) ~= "table" or (meKey and rep.posterKey == meKey) or (me and ns.Util.SameCharacter(rep.poster, me)) then
          drop = true
        end
      end
      if drop then
        table.remove(db.mailQueue, i)
      elseif entry.kind == "dunning" or entry.kind == "claim" then
        entry.copper = 0
      end
    end
  end
  scrubEnemySightings(db)
  db.bounties = db.reports
  db.schema = SCHEMA
  db.sessionStart = db.sessionStart or ns.Util.Now()
  db.boot = (tonumber(db.boot) or 0) + 1
  D.data = db
  D.char = charDB
  D.persisted = hadData
  D.recovered = recovered
  return db
end

function D.Get() return D.data end
function D.Char() return D.char end
function D.Persisted() return D.persisted == true end

local function encodeString(value)
  return '"' .. value:gsub('[\\"\r\n]', function(char)
    if char == "\\" then return "\\\\" end
    if char == '"' then return '\\"' end
    return string.format("\\%03d", char:byte())
  end) .. '"'
end

local function encode(value, depth, seen)
  if depth > 8 then return nil end
  local kind = type(value)
  if kind == "string" then
    if #value > 4000 then return nil end
    return encodeString(value)
  elseif kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return nil end
    return tostring(value)
  elseif kind == "boolean" then
    return value and "true" or "false"
  elseif kind ~= "table" then
    return nil
  end
  if seen[value] then return nil end
  seen[value] = true
  local keys = {}
  for key in pairs(value) do
    if type(key) ~= "string" then return nil end
    keys[#keys + 1] = key
  end
  table.sort(keys)
  local parts = {}
  for _, key in ipairs(keys) do
    local encodedKey, encodedValue = encode(key, depth + 1, seen), encode(value[key], depth + 1, seen)
    if not encodedKey or not encodedValue then return nil end
    parts[#parts + 1] = encodedKey .. ":" .. encodedValue
  end
  return "{" .. table.concat(parts, ",") .. "}"
end

local function parse(text, index)
  local char = text:sub(index, index)
  if char == '"' then
    local out, i = "", index + 1
    while i <= #text do
      local bite = text:sub(i, i)
      if bite == '"' then return out, i + 1 end
      if bite == "\\" then
        local nextChar = text:sub(i + 1, i + 1)
        if nextChar == "\\" or nextChar == '"' then
          out = out .. nextChar
          i = i + 2
        else
          local digits = text:sub(i + 1, i + 3)
          if not digits:match("^%d%d%d$") then return nil end
          out = out .. string.char(tonumber(digits))
          i = i + 4
        end
      else
        out = out .. bite
        i = i + 1
      end
    end
    return nil
  elseif text:sub(index, index + 3) == "true" then
    return true, index + 4
  elseif text:sub(index, index + 4) == "false" then
    return false, index + 5
  elseif char == "{" then
    local object, i = {}, index + 1
    if text:sub(i, i) == "}" then return object, i + 1 end
    while i <= #text do
      local key, value
      key, i = parse(text, i)
      if type(key) ~= "string" or text:sub(i, i) ~= ":" then return nil end
      value, i = parse(text, i + 1)
      if value == nil and text:sub(i or 1, i or 1) == "" then return nil end
      object[key] = value
      local mark = text:sub(i, i)
      if mark == "}" then return object, i + 1 end
      if mark ~= "," then return nil end
      i = i + 1
    end
    return nil
  end
  local number = text:match("^-?%d+%.?%d*", index)
  if not number then return nil end
  return tonumber(number), index + #number
end

function D.Export()
  if not D.data then return nil end
  local snapshot = {}
  for key, value in pairs(D.data) do
    if key ~= "bounties" then snapshot[key] = value end
  end
  local payload = encode(snapshot, 0, {})
  if not payload or #payload > 100000 then return nil end
  return "K2:" .. payload
end

function D.Import(serialized)
  if type(serialized) ~= "string" or #serialized > 100000 then return false end
  local data
  if serialized:sub(1, 3) == "K2:" then
    local parsed, index = parse(serialized, 4)
    if type(parsed) ~= "table" or index ~= #serialized + 1 then return false end
    data = parsed
  elseif serialized:sub(1, 3) == "K1:" and C_EncodingUtil and type(C_EncodingUtil.DeserializeCBOR) == "function" then
    local ok, decoded = pcall(C_EncodingUtil.DeserializeCBOR, serialized:sub(4))
    if not ok or type(decoded) ~= "table" then return false end
    data = decoded
  else
    return false
  end
  if type(data.reports) ~= "table" and type(data.bounties) ~= "table" and type(data.settings) ~= "table" then
    return false
  end
  rawset(_G, SV_ACCOUNT, data)
  rawset(_G, LEGACY_ACCOUNT, data)
  D.Init()
  local incoming = {}
  for id, report in pairs(D.data.reports) do incoming[id] = report end
  D.data.reports = {}
  D.data.bounties = D.data.reports
  for _, report in pairs(incoming) do
    if ns.Bounties and ns.Bounties.Import then ns.Bounties.Import(report) end
  end
  return true
end
