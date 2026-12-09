local _, ns = ...

ns.Beri = {}
local B = ns.Beri

local function activeState(report)
  return report.state == "open" or report.state == "claimed" or report.state == "dispute"
end

local function eventID(report)
  return report and (report.beriEventID or report.id) or nil
end

function B.PosterKey(report)
  if type(report) ~= "table" then return nil end
  if type(report.posterKey) == "string" and report.posterKey ~= "" then return report.posterKey end
  local key = report.poster and ns.Util.NameKey(report.poster)
  if key then return key end
  local id = eventID(report)
  if id then return "\0" .. id end
  return nil
end

local function live(report, now)
  return activeState(report) and (tonumber(report.expires) or 0) > (now or ns.Util.Now())
end

function B.Counts(report)
  if type(report) ~= "table" or not live(report) then return false end
  local id = eventID(report)
  local event = id and ns.DB.Get().beri.events[id]
  return not (event and event.claimed)
end

-- The bounty score is 100 Beri for each poster who still has a live unclaimed bounty.
-- Another bounty from that same poster adds nothing.
-- Bulk imports (companion addon saved variables) can add hundreds of bounties in one
-- frame. Recomputing a target's Beri per import rescans every report, so the same
-- target set is marked dirty and rebuilt in a single pass from B.EndBulk().
local bulkDepth, bulkKeys = 0, nil

local function syncTarget(key)
  if not key then return 0 end
  local db, now = ns.DB.Get(), ns.Util.Now()
  local target, posters, posts = db.targets[key], {}, 0
  for _, report in pairs(db.reports) do
    if report.targetKey == key and B.Counts(report) then
      local poster = B.PosterKey(report)
      if poster and not posters[poster] then posters[poster] = true end
      posts = posts + 1
    end
  end
  local count = 0
  for _ in pairs(posters) do count = count + 1 end
  local amount = count * 100
  if target then
    target.reportCount, target.bountyCount, target.beri = count, posts, amount
  end
  return amount
end

-- One pass over db.reports for every key touched during a bulk import.
function B.SyncKeys(keys)
  if not keys or not next(keys) then return end
  local db = ns.DB.Get()
  local posters, posts = {}, {}
  for _, report in pairs(db.reports) do
    local key = report.targetKey
    if key and keys[key] and B.Counts(report) then
      local poster = B.PosterKey(report)
      if poster then
        local set = posters[key]
        if not set then
          set = {}
          posters[key] = set
        end
        set[poster] = true
      end
      posts[key] = (posts[key] or 0) + 1
    end
  end
  for key in pairs(keys) do
    local target = db.targets[key]
    if target then
      local set, count = posters[key], 0
      if set then for _ in pairs(set) do count = count + 1 end end
      target.reportCount, target.bountyCount, target.beri = count, posts[key] or 0, count * 100
    end
  end
end

local function syncOrDefer(key)
  if not key then return end
  if bulkDepth > 0 then
    bulkKeys = bulkKeys or {}
    bulkKeys[key] = true
  else
    syncTarget(key)
  end
end

function B.BeginBulk()
  bulkDepth = bulkDepth + 1
end

function B.EndBulk()
  if bulkDepth == 0 then return end
  bulkDepth = bulkDepth - 1
  if bulkDepth > 0 or not bulkKeys then return end
  local keys = bulkKeys
  bulkKeys = nil
  B.SyncKeys(keys)
end

function B.ForReport(report)
  if not B.Counts(report) then return 0 end
  local poster, id = B.PosterKey(report), eventID(report)
  if not poster then return 0 end
  local bestID, bestCreated = id, tonumber(report.created) or 0
  for _, other in pairs(ns.DB.Get().reports) do
    if other.targetKey == report.targetKey and B.Counts(other) and B.PosterKey(other) == poster then
      local created, otherID = tonumber(other.created) or 0, eventID(other)
      if created < bestCreated or (created == bestCreated and tostring(otherID) < tostring(bestID)) then
        bestID, bestCreated = otherID, created
      end
    end
  end
  if bestID ~= id then return 0 end
  return 100
end

-- repeatPoster lookups used to rescan every Beri event per imported report. Keep a
-- reporter/target index alongside db.beri.events; it is rebuilt if that table is replaced.
local pairIndex, pairIndexFor = nil, nil

local function pairIndexForEvents(events)
  if pairIndexFor == events then return pairIndex end
  pairIndex, pairIndexFor = {}, events
  for _, event in pairs(events) do
    if type(event) == "table" and event.reporterKey and event.targetKey then
      pairIndex[event.reporterKey .. "\0" .. event.targetKey] = true
    end
  end
  return pairIndex
end

function B.Credit(report)
  local db = ns.DB.Get()
  local id = report.beriEventID or report.id
  if not id then return false end
  local reporterKey = report.reporterKey or report.posterKey
  local existing = db.beri.events[id]
  if existing then
    if existing.targetKey ~= report.targetKey then pairIndexFor = nil end
    existing.verified = existing.verified or report.verified == true
    existing.bountyID, existing.targetKey, existing.origin = report.id, report.targetKey, report.origin or existing.origin
    syncOrDefer(report.targetKey)
    return false
  end
  local repeatPoster = false
  if reporterKey then
    local index = pairIndexForEvents(db.beri.events)
    repeatPoster = index[reporterKey .. "\0" .. report.targetKey] == true
    index[reporterKey .. "\0" .. report.targetKey] = true
  end
  db.beri.events[id] = {
    t = report.created, origin = report.origin, reporterKey = reporterKey, targetKey = report.targetKey,
    bountyID = report.id, amount = repeatPoster and 0 or 100, verified = report.verified == true, claimed = false,
  }
  -- Only bounty hunters earn Beri when a kill is confirmed in the combat log (never posters on post).
  syncOrDefer(report.targetKey)
  return true
end

function B.Recalculate(key) return syncOrDefer(key) end

function B.ForTarget(key)
	if not key then return 0 end
	return syncTarget(key)
end

local function collectTargetDetails(db, targetKey)
  local targetName = db.targets and db.targets[targetKey] and db.targets[targetKey].name or nil
  local posters, seen = {}, {}
  for _, report in pairs(db.reports or {}) do
    if type(report) == "table" and report.targetKey == targetKey and B.Counts(report) then
      if not targetName and type(report.target) == "string" and report.target ~= "" then
        targetName = report.target
      end
      local pKey = B.PosterKey(report)
      if pKey and not seen[pKey] then
        seen[pKey] = true
        posters[#posters + 1] = ns.Util.SafeName(report.poster) or report.poster or "Unknown"
      end
    end
  end
  return targetName or targetKey, posters
end

local function mergeItems(dst, src)
  dst = type(dst) == "table" and dst or {}
  if type(src) ~= "table" then return dst end
  for k, v in pairs(src) do
    local id = tostring(tonumber(k) or "")
    local c = tonumber(v) or 0
    if id ~= "" and c > 0 then
      dst[id] = (dst[id] or 0) + c
    end
  end
  return dst
end

local function hasAnyItems(items)
  return type(items) == "table" and next(items) ~= nil
end

local entryPosters

local function formatItemsStr(items)
  if type(items) ~= "table" then return "-" end
  local ids = {}
  for k, v in pairs(items) do
    local id, c = tonumber(k), tonumber(v) or 0
    if id and id > 0 and c > 0 then ids[#ids + 1] = id end
  end
  if #ids == 0 then return "-" end
  table.sort(ids)
  local parts = {}
  for _, id in ipairs(ids) do
    parts[#parts + 1] = tostring(id) .. "x" .. tostring(math.floor(items[tostring(id)]))
  end
  return table.concat(parts, "/")
end

local function parseItemsStr(raw)
  local out = {}
  if type(raw) ~= "string" or raw == "" or raw == "-" then return out end
  for part in (raw .. "/"):gmatch("(.-)/") do
    local id, c = part:match("^(%d+)x(%d+)$")
    if id and c then
      local count = tonumber(c) or 0
      if count > 0 then out[id] = (out[id] or 0) + count end
    end
  end
  return out
end

local function profileInfo(key)
  local db = ns.DB.Get()
  local profile = key and db and db.targets and db.targets[key]
  if type(profile) ~= "table" then return nil, nil end
  return profile.class, tonumber(profile.level)
end

local function hunterInfo(key)
  local db = ns.DB.Get()
  if key and key == ns.Util.PlayerKey() then
    local classFile, level
    if _G.UnitClass then
      local ok, _, class = pcall(_G.UnitClass, "player")
      if ok and not ns.Util.IsSecret(class) then classFile = class end
    end
    if _G.UnitLevel then
      local ok, lvl = pcall(_G.UnitLevel, "player")
      if ok and not ns.Util.IsSecret(lvl) then level = tonumber(lvl) end
    end
    if classFile or level then
      if db and db.beri then
        db.beri.profiles = db.beri.profiles or {}
        local p = db.beri.profiles[key] or {}
        p.class = classFile or p.class
        p.level = level or p.level
        db.beri.profiles[key] = p
      end
      return classFile, level
    end
  end
  local saved = key and db and db.beri and db.beri.profiles and db.beri.profiles[key]
  local classFile, level
  if type(saved) == "table" then
    classFile, level = saved.class, tonumber(saved.level)
  end
  local remote = key and db and db.beri and db.beri.remote and db.beri.remote[key]
  if type(remote) == "table" then
    classFile = classFile or remote.class
    level = level or tonumber(remote.level)
  end
  if not classFile or not level then
    local pClass, pLevel = profileInfo(key)
    classFile, level = classFile or pClass, level or pLevel
  end
  return classFile, level
end

function B.RecordSelf()
  return hunterInfo(ns.Util.PlayerKey())
end

function B.CollectTarget(targetKey, hunterName)
  local db, now = ns.DB.Get(), ns.Util.Now()
  local hunterKey = ns.Util.NameKey(hunterName)
  if not db or not targetKey or not hunterKey then return 0 end
  local targetName, posterList = collectTargetDetails(db, targetKey)
  local amount = syncTarget(targetKey)
  local targetClass, targetLevel = profileInfo(targetKey)
  local hunterClass, hunterLevel = hunterInfo(hunterKey)
  for _, event in pairs(db.beri.events) do
    if type(event) == "table" and event.targetKey == targetKey and not event.claimed then
      event.claimed, event.claimedAt, event.claimedBy = true, now, hunterKey
    end
  end
  local entryID = "claim:" .. targetKey .. ":" .. tostring(now)
  if amount > 0 and not db.beri.ledger[entryID] then
    local deaths = db.stats[hunterKey] and tonumber(db.stats[hunterKey].deaths) or 0
    db.beri.ledger[entryID] = {
      t = now, hunterKey = hunterKey, name = hunterName or hunterKey, targetKey = targetKey,
      target = targetName, posters = posterList,
      amount = amount, gold = 0, items = {}, kind = "claim", deaths = deaths,
      targetClass = targetClass, targetLevel = targetLevel,
      hunterClass = hunterClass, hunterLevel = hunterLevel,
    }
  end
  syncTarget(targetKey)
  if ns.Transport and ns.Transport.Send then B.PublishLeaderboard() end
  return amount
end

function B.RecordRewardClaim(report, quiet)
  if type(report) ~= "table" or not report.targetKey then return false end
  local db = ns.DB.Get()
  if not db or type(db.beri) ~= "table" then return false end
  db.beri.ledger = db.beri.ledger or {}
  local hunterName = ns.Util.SafeName(report.hunter) or report.hunterKey or ns.Util.PlayerName()
  local hunterKey = report.hunterKey or ns.Util.NameKey(hunterName)
  if not hunterKey then return false end
  local best = nil
  for _, entry in pairs(db.beri.ledger) do
    if type(entry) == "table" and entry.kind == "claim" and entry.targetKey == report.targetKey and entry.hunterKey == hunterKey then
      if not best or (entry.t or 0) > (best.t or 0) then best = entry end
    end
  end
  if not best then
    local now = tonumber(report.claimedAt) or ns.Util.Now()
    local entryID = "claim:" .. report.targetKey .. ":" .. tostring(now)
    local deaths = db.stats and db.stats[hunterKey] and tonumber(db.stats[hunterKey].deaths) or 0
    best = db.beri.ledger[entryID] or {
      t = now, hunterKey = hunterKey, name = hunterName or hunterKey, targetKey = report.targetKey,
      target = report.target or report.targetKey, posters = {},
      amount = 0, gold = 0, items = {}, kind = "claim", deaths = deaths,
    }
    db.beri.ledger[entryID] = best
  end
  best.paidReports = best.paidReports or {}
  if report.id and best.paidReports[report.id] then return false end
  if report.id then best.paidReports[report.id] = true end
  local targetClass, targetLevel = profileInfo(report.targetKey)
  local hunterClass, hunterLevel = hunterInfo(hunterKey)
  best.targetClass = best.targetClass or targetClass
  best.targetLevel = best.targetLevel or targetLevel
  best.hunterClass = best.hunterClass or hunterClass
  best.hunterLevel = best.hunterLevel or hunterLevel
  best.target = best.target or report.target or report.targetKey
  best.posters = type(best.posters) == "table" and best.posters or {}
  local posterName = ns.Util.SafeName(report.poster) or report.poster
  if posterName and posterName ~= "" and posterName ~= "Unknown" then
    local hasPoster = false
    for _, p in ipairs(best.posters) do
      if ns.Util.SameCharacter(p, posterName) then hasPoster = true; break end
    end
    if not hasPoster then best.posters[#best.posters + 1] = posterName end
  end
  local reward = type(report.reward) == "table" and report.reward or {}
  if reward.kind == "gold" then
    best.gold = (tonumber(best.gold) or 0) + (tonumber(reward.amount) or 0)
  elseif reward.kind == "item" and tonumber(reward.itemID) then
    best.items = type(best.items) == "table" and best.items or {}
    local itemKey = tostring(tonumber(reward.itemID))
    best.items[itemKey] = (tonumber(best.items[itemKey]) or 0) + (tonumber(reward.count) or 1)
  end
  if not quiet and ns.Transport and ns.Transport.Send and ns.Util.SameCharacter(hunterName, ns.Util.PlayerName()) then
    B.PublishLeaderboard()
  end
  return true
end

function B.BankClaim(report)
  if type(report) ~= "table" then return false end
  return B.CollectTarget(report.targetKey, report.hunter or report.hunterKey)
end

function B.Prune()
  local db, now = ns.DB.Get(), ns.Util.Now()
  for id, entry in pairs(db.beri.ledger) do
    if type(entry) ~= "table" or type(entry.t) ~= "number" then
      db.beri.ledger[id] = nil
    end
  end
  if db.beri.repairSchema ~= 1 then B.Repair() end
end

local function addPosterUnique(list, name)
  if type(name) ~= "string" then return end
  local clean = name:match("^%s*(.-)%s*$")
  if clean == "" then return end
  for _, existing in ipairs(list) do
    if existing == clean or ns.Util.SameCharacter(existing, clean) then return end
  end
  list[#list + 1] = clean
end

-- Repairs ledger mistakes left by older versions:
--  * duplicate claim records for the same hunter+target from the same kill
--  * Beri totals that are not whole 100-point poster scores
--  * stale remote aggregates that contradict the actual kill records
function B.Repair()
  local db = ns.DB.Get()
  if not db or type(db.beri) ~= "table" then return 0 end
  local ledger = db.beri.ledger
  if type(ledger) ~= "table" then return 0 end
  local fixed = 0
  for id, entry in pairs(ledger) do
    if type(entry) ~= "table" or type(entry.t) ~= "number" or not entry.hunterKey then
      ledger[id] = nil
      fixed = fixed + 1
    end
  end
  local groups = {}
  for id, entry in pairs(ledger) do
    local groupKey = tostring(entry.hunterKey) .. "\0" .. tostring(entry.targetKey or "")
    local list = groups[groupKey]
    if not list then list = {}; groups[groupKey] = list end
    list[#list + 1] = { id = id, entry = entry }
  end
  for _, list in pairs(groups) do
    if #list > 1 then
      table.sort(list, function(a, b)
        local at, bt = tonumber(a.entry.t) or 0, tonumber(b.entry.t) or 0
        if at ~= bt then return at < bt end
        return tostring(a.id) < tostring(b.id)
      end)
      local kept = {}
      for _, item in ipairs(list) do
        local target = nil
        for _, k in ipairs(kept) do
          if math.abs((tonumber(k.entry.t) or 0) - (tonumber(item.entry.t) or 0)) <= 180 then
            target = k
            break
          end
        end
        if target then
          local a, b = target.entry, item.entry
          a.amount = math.max(tonumber(a.amount) or 0, tonumber(b.amount) or 0)
          a.gold = math.max(tonumber(a.gold) or 0, tonumber(b.gold) or 0)
          a.deaths = math.max(tonumber(a.deaths) or 0, tonumber(b.deaths) or 0)
          a.posters = type(a.posters) == "table" and a.posters or {}
          for _, p in ipairs(type(b.posters) == "table" and b.posters or {}) do addPosterUnique(a.posters, p) end
          a.items = type(a.items) == "table" and a.items or {}
          for itemID, count in pairs(type(b.items) == "table" and b.items or {}) do
            local key = tostring(tonumber(itemID) or "")
            if key ~= "" then a.items[key] = math.max(tonumber(a.items[key]) or 0, tonumber(count) or 0) end
          end
          a.paidReports = type(a.paidReports) == "table" and a.paidReports or {}
          for reportID, value in pairs(type(b.paidReports) == "table" and b.paidReports or {}) do a.paidReports[reportID] = value end
          a.target = a.target or b.target
          ledger[item.id] = nil
          fixed = fixed + 1
        else
          kept[#kept + 1] = item
        end
      end
    end
  end
  for _, entry in pairs(ledger) do
    local amount = tonumber(entry.amount)
    if amount and amount > 0 and amount % 100 ~= 0 then
      entry.amount = math.floor(amount / 100) * 100
      fixed = fixed + 1
    end
  end
  local hasDetail = {}
  for _, entry in pairs(ledger) do if entry.hunterKey then hasDetail[entry.hunterKey] = true end end
  for _, record in pairs(type(db.beri.remoteKills) == "table" and db.beri.remoteKills or {}) do
    if type(record) == "table" and record.hunterKey then hasDetail[record.hunterKey] = true end
  end
  for key in pairs(type(db.beri.remote) == "table" and db.beri.remote or {}) do
    if hasDetail[key] then
      db.beri.remote[key] = nil
      fixed = fixed + 1
    end
  end
  db.beri.repairSchema = 1
  return fixed
end

function B.PurgeLeaderboard()
  local db = ns.DB.Get()
  if not db then return false end
  db.beri.ledger, db.beri.remote, db.beri.remoteKills = {}, {}, {}
  for key in pairs(db.targets or {}) do syncTarget(key) end
  return true
end

local function splitPosters(raw)
  local out, seen = {}, {}
  if type(raw) == "table" then
    for _, p in ipairs(raw) do
      local s = type(p) == "string" and p:match("^%s*(.-)%s*$") or ""
      if s ~= "" and not seen[s] then seen[s] = true; out[#out + 1] = s end
    end
    return out
  end
  if type(raw) == "string" and raw ~= "" then
    for part in (raw .. "/"):gmatch("(.-)/") do
      local s = part:match("^%s*(.-)%s*$")
      if s ~= "" and not seen[s] then seen[s] = true; out[#out + 1] = s end
    end
  end
  return out
end

local function importClass(value)
  if type(value) ~= "string" or value == "" or value == "-" then return nil end
  local classFile = ns.Util.SafeName(value)
  if not classFile or #classFile > 24 then return nil end
  if _G.RAID_CLASS_COLORS and next(_G.RAID_CLASS_COLORS) and not _G.RAID_CLASS_COLORS[classFile] then return nil end
  return classFile
end

local function importLevel(value)
  local level = tonumber(value)
  if not level or level < 1 or level > 255 then return nil end
  return math.floor(level)
end

function B.ImportKill(fields, sender)
  if type(fields) ~= "table" then return false end
  local count = #fields
  if count ~= 6 and count ~= 8 and count ~= 10 and count ~= 12 then return false end
  local name = ns.Util.SafeName(fields[1])
  local target = ns.Util.Sanitize(fields[2], 40)
  local postersRaw = ns.Util.Sanitize(fields[3], 120)
  local amount = tonumber(fields[4])
  local at = tonumber(fields[5])
  local deaths = tonumber(fields[6]) or 0
  local gold = tonumber(fields[7]) or 0
  local items = parseItemsStr(fields[8])
  local targetClass = (count >= 10) and importClass(fields[9]) or nil
  local targetLevel = (count >= 10) and importLevel(fields[10]) or nil
  local hunterClass = (count >= 12) and importClass(fields[11]) or nil
  local hunterLevel = (count >= 12) and importLevel(fields[12]) or nil
  local now = ns.Util.Now()
  if not name or not target or target == "" or not amount or amount < 0 or amount ~= math.floor(amount) or amount > 2147483647 then
    return false
  end
  if gold < 0 or gold ~= math.floor(gold) or gold > 2147483647 then return false end
  if amount == 0 and gold == 0 and not hasAnyItems(items) then return false end
  if not at or at <= 0 or at > now + 300 then
    return false
  end
  local hunterKey = ns.Util.NameKey(name)
  local targetKey = ns.Util.NameKey(target)
  if not hunterKey or not targetKey then return false end
  local db = ns.DB.Get()
  db.beri.remoteKills = db.beri.remoteKills or {}
  local id = hunterKey .. ":" .. targetKey .. ":" .. tostring(at)
  local posters = splitPosters(postersRaw)
  if #posters == 0 then posters = { "Unknown" } end
  db.beri.remoteKills[id] = {
    t = at, hunterKey = hunterKey, name = name, targetKey = targetKey,
    target = target, posters = posters, amount = amount, gold = gold, items = items,
    deaths = math.max(0, math.floor(deaths)),
    targetClass = targetClass, targetLevel = targetLevel,
    hunterClass = hunterClass, hunterLevel = hunterLevel,
  }
  if hunterClass or hunterLevel then
    db.beri.profiles = db.beri.profiles or {}
    local p = db.beri.profiles[hunterKey] or {}
    p.class = hunterClass or p.class
    p.level = hunterLevel or p.level
    db.beri.profiles[hunterKey] = p
  end
  if ns.Events and ns.Events.Emit then ns.Events.Emit("SCORE_CHANGED") end
  return true
end

function B.ImportScore(fields, sender)
  if type(fields) ~= "table" or (#fields ~= 6 and #fields ~= 3 and #fields ~= 8) then return false end
  local name = ns.Util.SafeName(fields[1])
  local now = ns.Util.Now()
  local day, week, month, all, at
  if #fields >= 6 then
    day, week, month, all, at = tonumber(fields[2]), tonumber(fields[3]), tonumber(fields[4]), tonumber(fields[5]), tonumber(fields[6])
  else
    all, at = tonumber(fields[2]), tonumber(fields[3])
    day, week, month = all, all, all
  end
  local classFile = (#fields == 8) and importClass(fields[7]) or nil
  local level = (#fields == 8) and importLevel(fields[8]) or nil
  local function validAmt(v) return v and v >= 0 and v == math.floor(v) and v <= 2147483647 end
  if not name or not validAmt(day) or not validAmt(week) or not validAmt(month) or not validAmt(all) or not at or at > now + 300 then return false end
  local key = ns.Util.NameKey(name)
  if not key then return false end
  local db = ns.DB.Get(); db.beri.remote = db.beri.remote or {}
  local previous = db.beri.remote[key]
  local direct = ns.Util.SameCharacter(name, sender)
  if not direct and type(previous) == "table" and (previous.t or 0) > at and (previous.all or 0) >= all then
    previous.class = previous.class or classFile
    previous.level = previous.level or level
  else
    db.beri.remote[key] = {
      name = name, day = day, week = week, month = month, all = all, amount = all, t = at, sender = key,
      class = classFile or (type(previous) == "table" and previous.class or nil),
      level = level or (type(previous) == "table" and previous.level or nil),
    }
  end
  if classFile or level then
    db.beri.profiles = db.beri.profiles or {}
    local p = db.beri.profiles[key] or {}
    p.class = classFile or p.class
    p.level = level or p.level
    db.beri.profiles[key] = p
  end
  if ns.Events and ns.Events.Emit then ns.Events.Emit("SCORE_CHANGED") end
  return true
end

function B.PublishLeaderboard(target)
  if not ns.Transport then return false end
  B.RecordSelf()
  local now = ns.Util.Now()
  local periods = { day = {}, week = {}, month = {}, all = {} }
  local names = {}
  for _, entry in pairs(ns.DB.Get().beri.ledger) do
    if type(entry) == "table" and entry.kind == "claim" and entry.hunterKey and type(entry.t) == "number" then
      local amt = tonumber(entry.amount) or 0
      local age = now - entry.t
      names[entry.hunterKey] = entry.name or entry.hunterKey
      periods.all[entry.hunterKey] = (periods.all[entry.hunterKey] or 0) + amt
      if age >= 0 and age <= 86400 then periods.day[entry.hunterKey] = (periods.day[entry.hunterKey] or 0) + amt end
      if age >= 0 and age <= 604800 then periods.week[entry.hunterKey] = (periods.week[entry.hunterKey] or 0) + amt end
      if age >= 0 and age <= 2592000 then periods.month[entry.hunterKey] = (periods.month[entry.hunterKey] or 0) + amt end
    end
  end
  local n, sentScores = 0, {}
  for key, allAmt in pairs(periods.all) do
    local classFile, level = hunterInfo(key)
    local payload = {
      names[key],
      periods.day[key] or 0,
      periods.week[key] or 0,
      periods.month[key] or 0,
      allAmt,
      now,
      classFile or "-",
      math.max(0, math.floor(tonumber(level) or 0)),
    }
    sentScores[key] = true
    if ns.Transport.Send("SCORE", payload, target, true) then n = n + 1 end
  end
  local db = ns.DB.Get()
  if target and type(db.beri.remote) == "table" then
    for key, remote in pairs(db.beri.remote) do
      if type(remote) == "table" and not sentScores[key] and not ns.Util.SameCharacter(remote.name or key, target) then
        local classFile, level = hunterInfo(key)
        local payload = {
          remote.name or key,
          math.floor(tonumber(remote.day or remote.amount) or 0),
          math.floor(tonumber(remote.week or remote.amount) or 0),
          math.floor(tonumber(remote.month or remote.amount) or 0),
          math.floor(tonumber(remote.all or remote.amount) or 0),
          math.floor(tonumber(remote.t) or now),
          classFile or "-",
          math.max(0, math.floor(tonumber(level) or 0)),
        }
        if ns.Transport.Send("SCORE", payload, target, true) then n = n + 1 end
      end
    end
  end
  local me = ns.Util.PlayerName()
  local killEntries = {}
  for _, entry in pairs(db.beri.ledger) do
    if type(entry) == "table" and entry.kind == "claim" and entry.hunterKey and type(entry.t) == "number"
      and ((tonumber(entry.amount) or 0) > 0 or (tonumber(entry.gold) or 0) > 0 or hasAnyItems(entry.items))
      and (target or ns.Util.SameCharacter(entry.name or entry.hunterKey, me)) then
      killEntries[#killEntries + 1] = entry
    end
  end
  if target and type(db.beri.remoteKills) == "table" then
    for _, rk in pairs(db.beri.remoteKills) do
      if type(rk) == "table" and rk.hunterKey and type(rk.t) == "number"
        and not ns.Util.SameCharacter(rk.name or rk.hunterKey, target) then
        killEntries[#killEntries + 1] = rk
      end
    end
  end
  table.sort(killEntries, function(a, b) return (a.t or 0) > (b.t or 0) end)
  local maxKills = target and 25 or 5
  local killRecords = {}
  for i = 1, math.min(#killEntries, maxKills) do
    local entry = killEntries[i]
    local targetName = entry.target or (db.targets and db.targets[entry.targetKey] and db.targets[entry.targetKey].name) or entry.targetKey or "?"
    local posters = entryPosters(db, entry, entry.hunterKey)
    local postersStr = (#posters > 0) and table.concat(posters, "/") or "Unknown"
    local targetClass, targetLevel = entry.targetClass, tonumber(entry.targetLevel)
    if not targetClass or not targetLevel then
      local pClass, pLevel = profileInfo(entry.targetKey)
      targetClass, targetLevel = targetClass or pClass, targetLevel or pLevel
    end
    local hunterClass, hunterLevel = hunterInfo(entry.hunterKey)
    hunterClass = hunterClass or entry.hunterClass
    hunterLevel = hunterLevel or tonumber(entry.hunterLevel)
    killRecords[#killRecords + 1] = {
      entry.name or me,
      targetName,
      postersStr,
      math.floor(tonumber(entry.amount) or 0),
      math.floor(entry.t),
      math.max(0, math.floor(tonumber(entry.deaths) or 0)),
      math.max(0, math.floor(tonumber(entry.gold) or 0)),
      formatItemsStr(entry.items),
      targetClass or "-",
      math.max(0, math.floor(tonumber(targetLevel) or 0)),
      hunterClass or "-",
      math.max(0, math.floor(tonumber(hunterLevel) or 0)),
    }
  end
  if #killRecords > 0 then
    if ns.Transport.SendPacked then
      ns.Transport.SendPacked("KILL", killRecords, target, false)
    else
      ns.Transport.Send("KILL", killRecords[1], target, true)
    end
  end
  return n
end

entryPosters = function(db, entry, hunterKey)
  local raw = splitPosters(entry.posters or entry.poster)
  local list, seen = {}, {}
  for _, p in ipairs(raw) do
    if p ~= "" and p ~= "Unknown" then
      local k = ns.Util.NameKey(p) or p
      if not seen[k] then
        seen[k] = true
        list[#list + 1] = p
      end
    end
  end
  if #list > 0 then return list end
  for _, ev in pairs((db.beri and db.beri.events) or {}) do
    if type(ev) == "table" and ev.targetKey == entry.targetKey and ev.reporterKey and ev.reporterKey ~= "unknown" then
      local matchHunter = ev.claimedBy == hunterKey
      local matchTime = type(ev.claimedAt) == "number" and type(entry.t) == "number" and math.abs(ev.claimedAt - entry.t) <= 300
      if (matchHunter or matchTime) and not seen[ev.reporterKey] then
        seen[ev.reporterKey] = true
        list[#list + 1] = ev.reporterKey
      end
    end
  end
  if #list > 0 then return list end
  for _, rep in pairs(db.reports or {}) do
    if type(rep) == "table" and rep.targetKey == entry.targetKey and type(rep.poster) == "string" and rep.poster ~= "" and rep.poster ~= "Unknown" then
      local matchHunter = rep.hunterKey == hunterKey or ns.Util.SameCharacter(rep.hunter, hunterKey)
      local matchTime = type(rep.claimedAt) == "number" and type(entry.t) == "number" and math.abs(rep.claimedAt - entry.t) <= 300
      if matchHunter or matchTime then
        local k = ns.Util.NameKey(rep.poster) or rep.poster
        if not seen[k] then
          seen[k] = true
          list[#list + 1] = rep.poster
        end
      end
    end
  end
  if #list == 0 then list[1] = "Unknown" end
  return list
end

local function killMatchesQuery(kill, q)
  if type(kill) ~= "table" then return false end
  if tostring(kill.target or ""):lower():find(q, 1, true) then return true end
  if tostring(kill.targetKey or ""):lower():find(q, 1, true) then return true end
  for _, p in ipairs(kill.posters or {}) do
    if tostring(p):lower():find(q, 1, true) then return true end
  end
  return false
end

local function appendPosters(dst, src)
  local seen = {}
  for _, p in ipairs(dst) do
    if p ~= "Unknown" then seen[ns.Util.NameKey(p) or p] = true end
  end
  for _, p in ipairs(src or {}) do
    local s = type(p) == "string" and p:match("^%s*(.-)%s*$") or ""
    if s ~= "" and s ~= "Unknown" then
      local k = ns.Util.NameKey(s) or s
      if not seen[k] then
        seen[k] = true
        dst[#dst + 1] = s
      end
    end
  end
  if #dst > 1 then
    for i = #dst, 1, -1 do
      if dst[i] == "Unknown" then table.remove(dst, i) end
    end
  elseif #dst == 0 then
    dst[1] = "Unknown"
  end
end

function B.Leaderboard(period, guildOnly, query)
  B.Prune()
  period = (period == "day" or period == "week" or period == "month" or period == "all") and period or "all"
  local seconds = period == "all" and math.huge or ({ day = 86400, week = 604800, month = 2592000 })[period] or math.huge
  local totals, names, times, deaths, rawKillsByHunter, now = {}, {}, {}, {}, {}, ns.Util.Now()
  local hunterClasses, hunterLevels = {}, {}
  local myGuild = guildOnly and GetGuildInfo and GetGuildInfo("player") or nil
  local db = ns.DB.Get()
  for _, entry in pairs(db.beri.ledger) do
    if entry.kind == "claim" then
      local fresh = type(entry.t) == "number" and now >= entry.t and now - entry.t <= seconds and entry.hunterKey
      local guildOK = not guildOnly or (myGuild and entry.guild == myGuild)
      if fresh and guildOK then
        totals[entry.hunterKey] = (totals[entry.hunterKey] or 0) + (tonumber(entry.amount) or 0)
        names[entry.hunterKey] = entry.name or entry.hunterKey
        times[entry.hunterKey] = math.min(times[entry.hunterKey] or entry.t, entry.t)
        deaths[entry.hunterKey] = math.max(deaths[entry.hunterKey] or 0, tonumber(entry.deaths) or 0)
        if entry.hunterClass and not hunterClasses[entry.hunterKey] then hunterClasses[entry.hunterKey] = entry.hunterClass end
        if entry.hunterLevel and not hunterLevels[entry.hunterKey] then hunterLevels[entry.hunterKey] = tonumber(entry.hunterLevel) end
        local list = rawKillsByHunter[entry.hunterKey]
        if not list then list = {}; rawKillsByHunter[entry.hunterKey] = list end
        local targetName = entry.target or (db.targets and db.targets[entry.targetKey] and db.targets[entry.targetKey].name) or entry.targetKey or "Unknown"
        local tClass, tLevel = profileInfo(entry.targetKey)
        list[#list + 1] = {
          target = targetName,
          targetKey = entry.targetKey or ns.Util.NameKey(targetName),
          posters = entryPosters(db, entry, entry.hunterKey),
          amount = tonumber(entry.amount) or 0,
          gold = tonumber(entry.gold) or 0,
          items = mergeItems({}, entry.items),
          t = entry.t,
          class = entry.targetClass or tClass,
          level = tonumber(entry.targetLevel) or tLevel,
        }
      end
    end
  end
  if not guildOnly and type(db.beri.remote) == "table" then
    for key, remote in pairs(db.beri.remote) do
      if type(remote) == "table" then
        local amt = tonumber(remote[period] or remote.amount) or 0
        if amt > (totals[key] or 0) then
          totals[key] = amt
          names[key] = remote.name or names[key] or key
          times[key] = times[key] or remote.t or now
        end
      end
    end
  end
  local hasBaseScore = {}
  for key, amt in pairs(totals) do
    if amt > 0 then hasBaseScore[key] = true end
  end
  if not guildOnly and type(db.beri.remoteKills) == "table" then
    for _, rk in pairs(db.beri.remoteKills) do
      if type(rk) == "table" and rk.hunterKey and type(rk.t) == "number" and now >= rk.t and now - rk.t <= seconds then
        if rk.hunterClass and not hunterClasses[rk.hunterKey] then hunterClasses[rk.hunterKey] = rk.hunterClass end
        if rk.hunterLevel and not hunterLevels[rk.hunterKey] then hunterLevels[rk.hunterKey] = tonumber(rk.hunterLevel) end
        local list = rawKillsByHunter[rk.hunterKey]
        if not list then list = {}; rawKillsByHunter[rk.hunterKey] = list end
        local dup = false
        for _, existing in ipairs(list) do
          if existing.targetKey == rk.targetKey and math.abs((existing.t or 0) - rk.t) <= 60 then
            dup = true
            appendPosters(existing.posters, entryPosters(db, rk, rk.hunterKey))
            if (tonumber(rk.gold) or 0) > (existing.gold or 0) then existing.gold = tonumber(rk.gold) or 0 end
            existing.class = existing.class or rk.targetClass
            existing.level = existing.level or tonumber(rk.targetLevel)
            if hasAnyItems(rk.items) then
              for id, c in pairs(rk.items) do
                existing.items[id] = math.max(tonumber(existing.items[id]) or 0, tonumber(c) or 0)
              end
            end
            break
          end
        end
        if not dup then
          local tClass, tLevel = profileInfo(rk.targetKey)
          tClass, tLevel = rk.targetClass or tClass, tonumber(rk.targetLevel) or tLevel
          list[#list + 1] = {
            target = rk.target or rk.targetKey or "Unknown",
            targetKey = rk.targetKey,
            posters = entryPosters(db, rk, rk.hunterKey),
            amount = tonumber(rk.amount) or 0,
            gold = tonumber(rk.gold) or 0,
            items = mergeItems({}, rk.items),
            t = rk.t,
            class = tClass,
            level = tLevel,
          }
          if not hasBaseScore[rk.hunterKey] then
            totals[rk.hunterKey] = (totals[rk.hunterKey] or 0) + (tonumber(rk.amount) or 0)
            names[rk.hunterKey] = names[rk.hunterKey] or rk.name or rk.hunterKey
            times[rk.hunterKey] = math.min(times[rk.hunterKey] or rk.t, rk.t)
            deaths[rk.hunterKey] = math.max(deaths[rk.hunterKey] or 0, tonumber(rk.deaths) or 0)
          end
        end
      end
    end
  end
  local hunterKeys = {}
  for key in pairs(totals) do hunterKeys[key] = true end
  for key in pairs(rawKillsByHunter) do hunterKeys[key] = true end
  local rows = {}
  for key in pairs(hunterKeys) do
    local byTarget, kills = {}, {}
    local totalGold, totalItems, totalKills = 0, {}, 0
    for _, raw in ipairs(rawKillsByHunter[key] or {}) do
      local tkey = raw.targetKey or ns.Util.NameKey(raw.target) or tostring(raw.target or "unknown")
      local agg = byTarget[tkey]
      if not agg then
        agg = {
          target = raw.target or tkey,
          targetKey = tkey,
          posters = {},
          amount = 0,
          gold = 0,
          items = {},
          count = 0,
          t = raw.t or 0,
          _times = {},
        }
        byTarget[tkey] = agg
        kills[#kills + 1] = agg
      end
      if (not agg.target or agg.target == tkey) and raw.target and raw.target ~= "" then
        agg.target = raw.target
      end
      if raw.class and not agg.class then agg.class = raw.class end
      if raw.level and (not agg.level or (raw.t or 0) >= (agg.levelAt or 0)) then
        agg.level, agg.levelAt = raw.level, raw.t or 0
      end
      appendPosters(agg.posters, raw.posters)
      agg.amount = agg.amount + (tonumber(raw.amount) or 0)
      agg.gold = agg.gold + (tonumber(raw.gold) or 0)
      mergeItems(agg.items, raw.items)
      agg.t = math.max(agg.t or 0, raw.t or 0)
      local distinctKill = true
      for _, prevT in ipairs(agg._times) do
        if math.abs(prevT - (raw.t or 0)) <= 60 then distinctKill = false; break end
      end
      if distinctKill then
        agg._times[#agg._times + 1] = raw.t or 0
        agg.count = agg.count + 1
      end
      totalGold = totalGold + (tonumber(raw.gold) or 0)
      mergeItems(totalItems, raw.items)
    end
    for _, agg in ipairs(kills) do
      agg._times = nil
      agg.levelAt = nil
      totalKills = totalKills + (agg.count or 1)
    end
    local amount = 0
    local hasDetail = #(rawKillsByHunter[key] or {}) > 0
    if hasDetail then
      for _, raw in ipairs(rawKillsByHunter[key]) do
        amount = amount + (tonumber(raw.amount) or 0)
      end
    else
      amount = totals[key] or 0
    end
    if amount > 0 or totalGold > 0 or hasAnyItems(totalItems) then
      table.sort(kills, function(a, b)
        if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
        return tostring(a.target or "") < tostring(b.target or "")
      end)
      local hClass, hLevel = hunterInfo(key)
      hClass = hClass or hunterClasses[key]
      hLevel = hLevel or hunterLevels[key]
      rows[#rows + 1] = {
        key = key, name = names[key] or key, amount = amount, gold = totalGold, items = totalItems,
        totalKills = totalKills, firstAt = times[key] or now, deaths = deaths[key] or 0, kills = kills,
        class = hClass, level = hLevel,
      }
    end
  end
  table.sort(rows, function(a, b)
    if a.amount ~= b.amount then return a.amount > b.amount end
    if (a.gold or 0) ~= (b.gold or 0) then return (a.gold or 0) > (b.gold or 0) end
    if a.deaths ~= b.deaths then return a.deaths < b.deaths end
    if a.firstAt ~= b.firstAt then return a.firstAt < b.firstAt end
    return a.key < b.key
  end)
  for i, row in ipairs(rows) do row.rank = i end
  local q = tostring(query or ""):match("^%s*(.-)%s*$"):lower()
  if q == "" then return rows end
  local filtered = {}
  for _, row in ipairs(rows) do
    local hunterMatch = tostring(row.name or ""):lower():find(q, 1, true) ~= nil
      or tostring(row.key or ""):lower():find(q, 1, true) ~= nil
    if hunterMatch then
      row.matchedKills = row.kills
      row.autoExpand = false
      filtered[#filtered + 1] = row
    else
      local matched = {}
      for _, kill in ipairs(row.kills or {}) do
        if killMatchesQuery(kill, q) then matched[#matched + 1] = kill end
      end
      if #matched > 0 then
        row.matchedKills = matched
        row.autoExpand = true
        filtered[#filtered + 1] = row
      end
    end
  end
  return filtered
end
