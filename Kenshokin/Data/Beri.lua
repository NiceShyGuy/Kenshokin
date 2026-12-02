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

function B.Credit(report)
  local db = ns.DB.Get()
  local id = report.beriEventID or report.id
  if not id then return false end
  local reporterKey = report.reporterKey or report.posterKey
  local existing = db.beri.events[id]
  if existing then
    existing.verified = existing.verified or report.verified == true
    existing.bountyID, existing.targetKey, existing.origin = report.id, report.targetKey, report.origin or existing.origin
    syncTarget(report.targetKey)
    return false
  end
  local repeatPoster = false
  if reporterKey then
    for _, event in pairs(db.beri.events) do
      if event.reporterKey == reporterKey and event.targetKey == report.targetKey then
        repeatPoster = true
        break
      end
    end
  end
  db.beri.events[id] = {
    t = report.created, origin = report.origin, reporterKey = reporterKey, targetKey = report.targetKey,
    bountyID = report.id, amount = repeatPoster and 0 or 100, verified = report.verified == true, claimed = false,
  }
  if reporterKey and not repeatPoster then
    db.beri.ledger[id .. ":report"] = {
      t = report.created, hunterKey = reporterKey, name = report.poster or reporterKey, targetKey = report.targetKey,
      amount = 100, reportID = id, bountyID = report.id, kind = "report", origin = report.origin,
      guild = report.posterGuild,
    }
  end
  syncTarget(report.targetKey)
  return true
end

function B.Recalculate(key) return syncTarget(key) end

function B.CollectTarget(targetKey, hunterName)
  local db, now = ns.DB.Get(), ns.Util.Now()
  local hunterKey = ns.Util.NameKey(hunterName)
  if not db or not targetKey or not hunterKey then return 0 end
  local amount = syncTarget(targetKey)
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
      amount = amount, kind = "claim", deaths = deaths,
    }
  end
  syncTarget(targetKey)
  if ns.Transport and ns.Transport.Send then B.PublishLeaderboard() end
  return amount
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
end

function B.PurgeLeaderboard()
  local db = ns.DB.Get()
  if not db then return false end
  db.beri.ledger, db.beri.remote = {}, {}
  for key in pairs(db.targets or {}) do syncTarget(key) end
  return true
end

function B.ImportScore(fields, sender)
  if type(fields) ~= "table" or #fields ~= 3 then return false end
  local name, amount, at = ns.Util.SafeName(fields[1]), tonumber(fields[2]), tonumber(fields[3])
  if not name or not amount or amount < 0 or amount ~= math.floor(amount) or amount > 2147483647 or not at or at > ns.Util.Now() + 300 or not ns.Util.SameCharacter(name, sender) then return false end
  local key = ns.Util.NameKey(sender)
  if not key then return false end
  local db = ns.DB.Get(); db.beri.remote = db.beri.remote or {}
  db.beri.remote[key] = { name=name, amount=amount, t=at, sender=key }
  return true
end

function B.PublishLeaderboard(target)
  if not ns.Transport then return false end
  local sums, names = {}, {}
  for _, entry in pairs(ns.DB.Get().beri.ledger) do
    if entry.kind == "claim" and entry.hunterKey then
      sums[entry.hunterKey] = (sums[entry.hunterKey] or 0) + (tonumber(entry.amount) or 0)
      names[entry.hunterKey] = entry.name or entry.hunterKey
    end
  end
  local n = 0
  for key, amount in pairs(sums) do if ns.Transport.Send("SCORE", {names[key],amount,ns.Util.Now()},target,true) then n=n+1 end end
  return n
end

function B.Leaderboard(period, guildOnly)
  B.Prune()
  local seconds = period == "all" and math.huge or ({ day = 86400, week = 604800, month = 2592000 })[period] or 604800
  local totals, names, times, deaths, now = {}, {}, {}, {}, ns.Util.Now()
  local myGuild = guildOnly and GetGuildInfo and GetGuildInfo("player") or nil
  for _, entry in pairs(ns.DB.Get().beri.ledger) do
    local fresh = type(entry.t) == "number" and now >= entry.t and now - entry.t < seconds and entry.hunterKey
    local guildOK = not guildOnly or (myGuild and entry.guild == myGuild)
    if fresh and guildOK then
      totals[entry.hunterKey] = (totals[entry.hunterKey] or 0) + (tonumber(entry.amount) or 0)
      names[entry.hunterKey] = entry.name or entry.hunterKey
      times[entry.hunterKey] = math.min(times[entry.hunterKey] or entry.t, entry.t)
      deaths[entry.hunterKey] = math.max(deaths[entry.hunterKey] or 0, tonumber(entry.deaths) or 0)
    end
  end
  local rows = {}
  for key, amount in pairs(totals) do
    rows[#rows + 1] = { key = key, name = names[key], amount = amount, firstAt = times[key], deaths = deaths[key] or 0 }
  end
  table.sort(rows, function(a, b)
    if a.amount ~= b.amount then return a.amount > b.amount end
    if a.deaths ~= b.deaths then return a.deaths < b.deaths end
    if a.firstAt ~= b.firstAt then return a.firstAt < b.firstAt end
    return a.key < b.key
  end)
  return rows
end
