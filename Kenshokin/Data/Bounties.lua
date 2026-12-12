local _, ns = ...

ns.Bounties = {}
local B = ns.Bounties
local DAY = 86400
local ACTIVE = { open = true, claimed = true, dispute = true }

-- Bulk imports (companion addon saved variables) add many reports at once. During a
-- bulk run the per-report change events are coalesced into one event at the end.
local bulkDepth, bulkChanged, bulkTargets = 0, false, nil

local function emitChanged(report)
  if bulkDepth > 0 then
    bulkChanged = true
    if type(report) == "table" and type(report.target) == "string" and report.target ~= "" then
      bulkTargets = bulkTargets or {}
      bulkTargets[report.target] = true
    end
    return
  end
  ns.Events.Emit("BOUNTY_CHANGED", report)
end

function B.BeginBulk()
  bulkDepth = bulkDepth + 1
  if ns.Beri and ns.Beri.BeginBulk then ns.Beri.BeginBulk() end
end

function B.EndBulk()
  if bulkDepth == 0 then return end
  bulkDepth = bulkDepth - 1
  if ns.Beri and ns.Beri.EndBulk then ns.Beri.EndBulk() end
  if bulkDepth == 0 and bulkChanged then
    local targets = bulkTargets
    bulkChanged, bulkTargets = false, nil
    ns.Events.Emit("BOUNTY_CHANGED", nil, targets)
  end
end

function B.WithBulk(fn)
  B.BeginBulk()
  local results = { pcall(fn) }
  B.EndBulk()
  if not results[1] then error(results[2], 0) end
  table.remove(results, 1)
  return (table.unpack or unpack)(results)
end

local activeList, activeByTarget, activeBuiltAt, activeNextExp, activeDirty, activeReportsRef = {}, {}, 0, 0, true, nil

local function invalidateActive()
  activeDirty = true
end

function B.InvalidateCache()
  activeDirty = true
end

local function active(report, now)
  return type(report) == "table" and ACTIVE[report.state] == true and (tonumber(report.expires) or 0) > (now or ns.Util.Now())
end

local function ensureActive(now)
  now = now or ns.Util.Now()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local reports = db and db.reports
  if not reports then
    activeList, activeByTarget, activeDirty = {}, {}, false
    return activeList, activeByTarget
  end
  if not activeDirty and activeReportsRef == reports and now < activeNextExp and now >= activeBuiltAt and now - activeBuiltAt < 5 then
    return activeList, activeByTarget
  end
  local list, byTarget, nextExp = {}, {}, math.huge
  for _, report in pairs(reports) do
    local settledAtSource = type(report) == "table" and (report.sourceState == "paid" or report.sourceState == "void"
      or report.sourceState == "declined" or report.sourceState == "claimed")
    if type(report) == "table" and ACTIVE[report.state] == true and not settledAtSource then
      local exp = tonumber(report.expires) or 0
      if exp > now then
        list[#list + 1] = report
        if report.targetKey and not byTarget[report.targetKey] then
          byTarget[report.targetKey] = report
        end
        if exp < nextExp then nextExp = exp end
      end
    end
  end
  activeList, activeByTarget, activeBuiltAt, activeNextExp, activeDirty, activeReportsRef = list, byTarget, now, nextExp, false, reports
  return activeList, activeByTarget
end

local function recalc(key)
  if ns.Beri then ns.Beri.Recalculate(key) end
end

local function validReward(reward)
  reward = type(reward) == "table" and reward or {}
  local kind, amount = reward.kind or "none", tonumber(reward.amount) or 0
  if (kind ~= "gold" and kind ~= "item" and kind ~= "none") or amount < 0 or amount > 2147483647 or amount ~= math.floor(amount) then
    return nil
  end
  local itemID = tonumber(reward.itemID)
  local count = tonumber(reward.count)
  if kind == "item" then
    if not itemID or itemID < 1 or itemID ~= math.floor(itemID) then return nil end
    count = count or amount
    if not count or count < 1 or count > 10000 or count ~= math.floor(count) then return nil end
    amount = 0
  else
    itemID, count = nil, nil
    if kind == "none" then amount = 0 end
  end
  return { kind = kind, amount = amount, itemID = itemID, count = count }
end

local function obligation(report)
  local reward = report.reward or {}
  if report.verified ~= true then return false end
  if reward.kind == "gold" then return reward.amount > 0 end
  if reward.kind == "item" then return (reward.count or 0) > 0 end
  return false
end

local function upgrade(existing, report)
  if existing.verified and not report.verified then return existing, false end
  if report.verified and not existing.verified then
    existing.verified = true
    existing.passive = false
  end
  local incoming = tonumber(report.updated or report.created) or 0
  local current = tonumber(existing.updated or existing.created) or 0
  if (not existing.poster or existing.poster == "WantedDeadOrDead" or existing.poster == "Unknown") and report.poster and report.poster ~= "WantedDeadOrDead" then
    existing.poster = report.poster
  end
  if incoming >= current then
    existing.note = report.note or existing.note
    existing.sourceExpires = report.sourceExpires or existing.sourceExpires
    if report.origin == "kenshokin" then
      if report.created and report.created > (tonumber(existing.created) or 0) then existing.created = report.created end
      if report.expires and report.expires > (tonumber(existing.expires) or 0) then existing.expires = report.expires end
    end
    if report.reward then existing.reward = report.reward end
    existing.updated = math.max(current, incoming)
  end
  existing.payoutObligation = obligation(existing)
  invalidateActive()
  if ns.Beri then ns.Beri.Credit(existing)
  else recalc(existing.targetKey) end
  emitChanged(existing)
  return existing, false
end

local function save(report)
  local db = ns.DB.Get()
  local existing = db.reports[report.id]
  if existing then return upgrade(existing, report) end
  db.reports[report.id] = report
  db.bounties[report.id] = report
  invalidateActive()
  ns.Targets.Touch(report.target, { class = report.class, level = report.level, guild = report.guild })
  if ns.Beri then ns.Beri.Credit(report)
  else recalc(report.targetKey) end
  emitChanged(report)
  return report, true
end

local function bountyFields(report)
  local reward = report.reward or {}
  local note = (type(report.note) == "string" and report.note:match("%S")) and report.note or "-"
  return {
    report.originRef, report.target, report.poster or "Unknown", reward.kind, reward.amount or 0,
    note, report.created, report.expires, report.verified and "1" or "0",
    reward.itemID or 0, reward.count or 0, report.sourceExpires or 0,
  }
end

function B.Post(target, reward, note, origin, originRef, verified, duration)
  target = ns.Util.SafeName(target)
  local key = target and ns.Util.NameKey(target)
  if not key then return nil, "Invalid target name" end
  if key == ns.Util.PlayerKey() then return nil, "Cannot post a bounty on yourself" end
  local now, db = ns.Util.Now(), ns.DB.Get()
  origin = tostring(origin or "kenshokin"):gsub("[^%w_%-]", ""):sub(1, 32)
  if origin == "" then origin = "kenshokin" end
  local ref = tostring(originRef or ns.Util.NewID("local")):gsub("[%c:;~,|]", ""):sub(1, 80)
  local id = origin .. ":" .. ref
  if db.reports[id] then return db.reports[id], "duplicate" end
  local normalized = validReward(reward)
  if not normalized then return nil, "Invalid reward" end
  duration = tonumber(duration) or 30
  if duration ~= 7 and duration ~= 14 and duration ~= 30 then return nil, "Invalid duration" end
  local poster = ns.Util.PlayerName()
  local report = {
    id = id, origin = origin, originRef = ref, canonical = ns.Util.PlayerKey() .. ":" .. key .. ":" .. now,
    target = target, targetKey = key, poster = poster, posterKey = ns.Util.PlayerKey(),
    reward = normalized, note = ns.Util.Sanitize(note, 60), created = now, expires = now + duration * DAY,
    sourceExpires = now + duration * DAY, state = "open", verified = verified == true, passive = false,
    faction = ns.Util.FactionCode(), beriEventID = origin .. ":" .. ref,
  }
  report.payoutObligation = obligation(report)
  local saved = save(report)
  if ns.Targets and ns.Targets.Touch then
    for _, unit in ipairs({ "target", "mouseover" }) do
      if _G.UnitExists and ns.Util.Bool(_G.UnitExists(unit)) == true and ns.Util.IsPlayerUnit(unit) then
        local uname = ns.Util.FullUnitName and ns.Util.FullUnitName(unit)
        if uname and ns.Util.NameKey(uname) == key then
          local _, classFile = _G.UnitClass and _G.UnitClass(unit)
          classFile = ns.Util.Unsecret(classFile, "string")
          local race = _G.UnitRace and ns.Util.Unsecret(_G.UnitRace(unit), "string") or nil
          local rawLevel = _G.UnitLevel and ns.Util.Unsecret(_G.UnitLevel(unit), "number") or 0
          local level = rawLevel > 0 and rawLevel or nil
          local guild = _G.GetGuildInfo and ns.Util.Unsecret(_G.GetGuildInfo(unit), "string") or nil
          local guid = _G.UnitGUID and ns.Util.Unsecret(_G.UnitGUID(unit), "string") or nil
          ns.Targets.Touch(target, { class = classFile, level = level, race = race, guild = guild, guid = guid })
          break
        end
      end
    end
  end
  if ns.Transport then ns.Transport.Send("BOUNTY", bountyFields(saved), nil, nil, true) end
  if ns.Sightings and ns.Sightings.PushTarget then ns.Sightings.PushTarget(saved.targetKey) end
  if ns.CompanionPosts and ns.CompanionPosts.Post then ns.CompanionPosts.Post(saved) end
  return saved
end

function B.Update(reportID, reward, note, duration)
  local db = ns.DB.Get()
  local report = db and db.reports and db.reports[reportID]
  if not report or report.origin ~= "kenshokin" or report.state ~= "open" then
    return nil, "Bounty cannot be edited"
  end
  local meKey = ns.Util.PlayerKey()
  if report.posterKey ~= meKey and not (ns.Util.SameCharacter and ns.Util.SameCharacter(report.poster, ns.Util.PlayerName())) then
    return nil, "Only the bounty poster can edit this bounty"
  end
  local normalized = validReward(reward)
  if not normalized then return nil, "Invalid reward" end
  duration = tonumber(duration) or 30
  if duration ~= 7 and duration ~= 14 and duration ~= 30 then return nil, "Invalid duration" end
  local now = ns.Util.Now()
  report.reward = normalized
  report.note = ns.Util.Sanitize(note, 60)
  report.created = now
  report.expires = now + duration * DAY
  report.sourceExpires = now + duration * DAY
  report.updated = now
  report.payoutObligation = obligation(report)
  invalidateActive()
  if ns.Beri then ns.Beri.Credit(report) else recalc(report.targetKey) end
  emitChanged(report)
  if ns.Transport then ns.Transport.Send("BOUNTY", bountyFields(report), nil, nil, true) end
  return report
end

function B.PostKOS(target, onlyIfNoActive)
  target = ns.Util.SafeName(target)
  local key = target and ns.Util.NameKey(target)
  if not key or key == ns.Util.PlayerKey() then return nil, "Invalid target" end
  if onlyIfNoActive and B.ForTarget(key) then return nil, "active" end
  local meKey = ns.Util.PlayerKey()
  local active = ensureActive()
  for _, report in ipairs(active) do
    if report.targetKey == key and report.origin == "kenshokin" and report.posterKey == meKey then
      return report, "duplicate"
    end
  end
  return B.Post(target, { kind = "none", amount = 0 }, "", "kenshokin")
end

local recentWire, lastWirePrune = {}, 0
function B.ImportWire(fields, sender)
  if type(fields) ~= "table" or #fields ~= 12 or type(fields[1]) ~= "string" or #fields[1] > 80 then return false end
  local wireKey = tostring(sender or "") .. "\0" .. table.concat(fields, "\0")
  local now = ns.Util.Now()
  if now - lastWirePrune >= 120 then
    lastWirePrune = now
    for key, at in pairs(recentWire) do if now - at >= 120 then recentWire[key] = nil end end
  end
  if recentWire[wireKey] and now - recentWire[wireKey] < 120 then return false end
  local target = ns.Util.SafeName(fields[2])
  local poster = ns.Util.SafeName(fields[3]) or "Unknown"
  local kind, amount = fields[4], tonumber(fields[5])
  local created, expires = tonumber(fields[7]), tonumber(fields[8])
  local now = ns.Util.Now()
  if not target or not amount or amount < 0 or amount > 2147483647 then return false end
  if kind ~= "gold" and kind ~= "item" and kind ~= "none" then return false end
  if not created or created > now + 300 or not expires or expires > created + 30 * DAY or expires <= now then return false end
  if fields[9] ~= "0" and fields[9] ~= "1" then return false end
  local itemID, count = tonumber(fields[10]) or 0, tonumber(fields[11]) or 0
  local reward = { kind = kind, amount = amount, itemID = itemID > 0 and itemID or nil, count = count > 0 and count or nil }
  if kind == "item" and not validReward(reward) then return false end
  local ref = fields[1]
  local db = ns.DB.Get()
  if db and type(db.closed) == "table" and db.closed["kenshokin:" .. ref] then return false end
  local report = {
    id = "kenshokin:" .. ref, origin = "kenshokin", originRef = ref,
    canonical = ns.Util.NameKey(poster) .. ":" .. ns.Util.NameKey(target) .. ":" .. created,
    target = target, targetKey = ns.Util.NameKey(target), poster = poster, posterKey = ns.Util.NameKey(poster),
    reward = validReward(reward), note = fields[6] == "-" and "" or ns.Util.Sanitize(fields[6], 60), created = created, expires = expires,
    sourceExpires = (tonumber(fields[12]) or 0) > 0 and tonumber(fields[12]) or nil,
    state = "open", verified = false, passive = true, sourceSender = sender,
    beriEventID = "kenshokin:" .. ref,
  }
  if not report.reward then return false end
  report.payoutObligation = false
  local _, inserted = save(report)
  recentWire[wireKey] = now
  return inserted
end

if ns.Diagnostics then ns.Diagnostics.Wrap(B, "ImportWire", "bounty.ImportWire") end

function B.Import(report)
  if type(report) ~= "table" then return false end
  local rawTarget = type(report.target) == "string" and report.target:match("^%s*(.-)%s*$") or ""
  report.target = ns.Util.SafeName(report.target) or (rawTarget ~= "" and ns.Util.Sanitize(rawTarget, 40) or nil)
  if not report.target or report.target == "" then return false end
  report.targetKey = ns.Util.NameKey(report.target)
  report.origin = tostring(report.origin or "unknown"):gsub("[^%w_%-]", ""):sub(1, 32)
  report.originRef = tostring(report.originRef or report.id or ns.Util.NewID(report.origin)):gsub("[%c:;~,|]", ""):sub(1, 80)
  if report.origin == "" or report.originRef == "" then return false end
  report.id = report.origin .. ":" .. report.originRef
  report.created = tonumber(report.created) or ns.Util.Now()
  local now = ns.Util.Now()
  if report.created > now + 300 then return false end
  local cap = report.created + 30 * DAY
  local requested = tonumber(report.expires) or cap
  report.sourceExpires = tonumber(report.sourceExpires) or requested
  if requested < report.created then requested = cap end
  report.expires = math.min(cap, requested)
  if report.expires <= now then return false end
  report.poster = ns.Util.SafeName(report.poster) or "Unknown"
  report.posterKey = ns.Util.NameKey(report.poster)
  report.canonical = (report.posterKey or "unknown") .. ":" .. report.targetKey .. ":" .. report.created
  report.reward = validReward(report.reward)
  if not report.reward then return false end
  report.note = ns.Util.Sanitize(report.note, 60)
  report.beriEventID = report.origin .. ":" .. report.originRef
  if report.faction ~= "A" and report.faction ~= "H" then report.faction = nil end
  local existing = ns.DB.Get().reports[report.id]
  local keepState = { open = true, claimed = true, paid = true, expired = true, void = true, declined = true, dispute = true }
  if not existing then
    if not keepState[report.state] then report.state = "open" end
    report.verified = report.verified == true and report.passive ~= true
    report.payoutObligation = obligation(report)
  end
  local _, inserted = save(report)
  return inserted
end

function B.ForTarget(key)
  if not key then return nil end
  local _, byTarget = ensureActive()
  return byTarget[key]
end

function B.List()
  return (ensureActive())
end

function B.HasReward(report)
  local reward = type(report) == "table" and report.reward or {}
  if reward.kind == "gold" and (tonumber(reward.amount) or 0) > 0 then return true end
  if reward.kind == "item" and (tonumber(reward.count) or 0) > 0 then return true end
  return false
end

function B.HasUnclaimedReward(report)
  if not B.HasReward(report) then return false end
  if report.state == "paid" or report.state == "declined" or report.state == "void" or report.state == "expired" then return false end
  if report.sourceState == "paid" or report.sourceState == "declined" or report.sourceState == "void" then return false end
  return report.payoutObligation ~= false
end

function B.RemoveSettledKill(targetKey, quiet)
  local db = ns.DB.Get()
  if not db or not targetKey or not ns.Payments or not ns.Payments.HasConfirmedKill then return false end
  local changed = false
  for id, report in pairs(db.reports or {}) do
    if type(report) == "table" and report.targetKey == targetKey and report.state ~= "paid"
      and report.state ~= "void" and report.state ~= "declined" and report.state ~= "expired"
      and ns.Payments.HasConfirmedKill(targetKey, report) and not B.HasUnclaimedReward(report) then
      if report.origin == "kenshokin" then
        db.closed = db.closed or {}
        db.closed[id] = math.max(tonumber(report.expires) or 0, ns.Util.Now() + 7 * DAY)
        if not quiet and ns.Transport then ns.Transport.Send("REMOVE", { id, "settled" }) end
      end
      db.reports[id], db.bounties[id] = nil, nil
      if ns.Dunning then ns.Dunning.Clear(report) end
      if ns.Mail and ns.Mail.RemoveReport then ns.Mail.RemoveReport(id) end
      changed = true
    end
  end
  if changed then
    invalidateActive()
    recalc(targetKey)
    emitChanged()
  end
  return changed
end

function B.PruneSettledKills()
  local db, keys = ns.DB.Get(), {}
  for _, report in pairs(db and db.reports or {}) do
    if type(report) == "table" and report.targetKey and ns.Payments and ns.Payments.HasConfirmedKill
      and ns.Payments.HasConfirmedKill(report.targetKey, report) and not B.HasUnclaimedReward(report) then
      keys[report.targetKey] = true
    end
  end
  local removed = 0
  for key in pairs(keys) do
    if B.RemoveSettledKill(key, true) then removed = removed + 1 end
  end
  return removed
end

function B.Delete(reportID)
  local db = ns.DB.Get()
  local report = db and db.reports[reportID]
  if not report then return false end
  local key = report.targetKey
  if report.origin == "kenshokin" then
    db.closed = db.closed or {}
    db.closed[reportID] = math.max(tonumber(report.expires) or 0, ns.Util.Now() + 7 * DAY)
  end
  db.reports[reportID] = nil
  invalidateActive()
  if key and type(db.kos) == "table" and not B.ForTarget(key) then db.kos[key] = nil end
  recalc(key)
  emitChanged(report)
  return true
end

function B.PurgeOrigin(origin)
  local db, changed, keys = ns.DB.Get(), 0, {}
  for id, report in pairs(db.reports) do
    if report.origin == origin then db.reports[id], db.bounties[id] = nil, nil; keys[report.targetKey] = true; changed = changed + 1 end
  end
  if changed > 0 then invalidateActive() end
  for key in pairs(keys) do recalc(key) end
  if changed > 0 then emitChanged() end
  return changed
end

function B.Settle(targetKey, hunter, quiet)
  local db, now = ns.DB.Get(), ns.Util.Now()
  local hunterName = ns.Util.SafeName(hunter) or ns.Util.PlayerName()
  local hunterKey = ns.Util.NameKey(hunterName)
  if not db or not targetKey or not hunterKey then return false, 0 end
  local claimable, selfPosted = {}, {}
  for _, report in pairs(db.reports) do
    if report.targetKey == targetKey and report.state == "open" and active(report, now) then
      if (report.posterKey and report.posterKey == hunterKey) or ns.Util.SameCharacter(report.poster, hunterName) then
        selfPosted[#selfPosted + 1] = report
      else
        claimable[#claimable + 1] = report
      end
    end
  end
  if #claimable == 0 and #selfPosted == 0 then return false, 0 end
  if ns.Beri then ns.Beri.CollectTarget(targetKey, hunterName) end
  for _, report in ipairs(selfPosted) do
    if report.origin == "kenshokin" then
      db.closed = db.closed or {}
      db.closed[report.id] = math.max(tonumber(report.expires) or 0, now + 7 * DAY)
      if not quiet and ns.Transport and ns.Util.SameCharacter(hunterName, ns.Util.PlayerName()) then
        ns.Transport.Send("REMOVE", { report.id, "withdrawn" })
      end
    end
    db.reports[report.id] = nil
    emitChanged(report)
  end
  if #claimable > 0 then
    for _, report in ipairs(claimable) do
      report.hunter, report.hunterKey, report.claimedAt, report.updated = hunterName, hunterKey, now, now
      if not quiet and ns.Transport then ns.Transport.Send("CLAIM", { report.id, hunterName, now }) end
      if B.HasReward(report) then
        report.state = "claimed"
        report.expires = math.max(tonumber(report.expires) or 0, now + 7 * DAY)
        if ns.Dunning then ns.Dunning.OnClaim(report) end
        ns.Events.Emit("CLAIM_CHANGED", report)
      else
        if report.origin == "kenshokin" then
          db.closed = db.closed or {}
          db.closed[report.id] = math.max(tonumber(report.expires) or 0, now + 7 * DAY)
        end
        db.reports[report.id] = nil
        emitChanged(report)
      end
    end
  end
  invalidateActive()
  if type(db.kos) == "table" and not B.ForTarget(targetKey) then db.kos[targetKey] = nil end
  recalc(targetKey)
  if ns.Bounties.RemoveSettledKill then B.RemoveSettledKill(targetKey, quiet) end
  return true, #claimable
end

function B.Sweep()
  local now = ns.Util.Now()
  local db = ns.DB.Get()
  local dirtyKeys = nil
  for id, report in pairs(db.reports) do
    local exp = tonumber(report.sourceExpires) or tonumber(report.expires) or 0
    if report.state == "open" and exp <= now then
      report.state, report.updated = "expired", now
      dirtyKeys = dirtyKeys or {}
      if report.targetKey then dirtyKeys[report.targetKey] = true end
    end
    if report.state == "expired" then
      local key = report.targetKey
      db.reports[id] = nil
      db.bounties[id] = nil
      dirtyKeys = dirtyKeys or {}
      if key then dirtyKeys[key] = true end
    end
  end
  if dirtyKeys then
    invalidateActive()
    for key in pairs(dirtyKeys) do recalc(key) end
    emitChanged()
  end
  if type(db.closed) == "table" then
    for id, exp in pairs(db.closed) do
      if (tonumber(exp) or 0) <= now then db.closed[id] = nil end
    end
  end
end

if ns.Diagnostics then ns.Diagnostics.Wrap(B, "Sweep", "bounty.Sweep") end

function B.SetState(reportID, state, actor)
  local db = ns.DB.Get()
  local report = db.reports[reportID]
  local actorKey = ns.Util.NameKey(actor or ns.Util.PlayerName())
  if not report or not actorKey then return false end
  if state == "withdrawn" then state = "void" end
  local poster = actorKey == report.posterKey
  local now = ns.Util.Now()
  if state == "void" then
    if not poster or report.state ~= "open" then return false end
  elseif state == "declined" then
    if not poster or (report.state ~= "claimed" and report.state ~= "dispute") then return false end
    local stats = db.stats[report.hunterKey] or {}
    if report.hunterKey then
      stats.bogus = (tonumber(stats.bogus) or 0) + 1
      db.stats[report.hunterKey] = stats
    end
  elseif state == "dispute" then
    if not poster or report.state ~= "claimed" then return false end
    report.disputeUntil = now + 7 * DAY
  elseif state == "claimed" then
    if report.state ~= "open" or poster then return false end
    local stats = db.stats[actorKey]
    if stats and (tonumber(stats.bogus) or 0) >= 3 then return false end
    return B.Settle(report.targetKey, actor or ns.Util.PlayerName(), false)
  elseif state == "paid" then
    if not poster or (report.state ~= "claimed" and report.state ~= "dispute") then return false end
    report.paidAt = now
  else
    return false
  end
  report.state, report.updated = state, now
  if report.origin == "kenshokin" and (state == "paid" or state == "void" or state == "declined") then
    db.closed = db.closed or {}
    db.closed[reportID] = math.max(tonumber(report.expires) or 0, now + 7 * DAY)
  end
  invalidateActive()
  if report.targetKey and (state == "paid" or state == "void" or state == "declined") and type(db.kos) == "table" and not B.ForTarget(report.targetKey) then
    db.kos[report.targetKey] = nil
  end
  recalc(report.targetKey)
  emitChanged(report)
  return true
end

function B.NoteSource(origin, originRef, sourceState, verified, actor)
  local report = ns.DB.Get().reports[tostring(origin) .. ":" .. tostring(originRef)]
  if not report then return false end
  local prevSource, prevVerified, prevState = report.sourceState, report.verified, report.state
  report.sourceState = sourceState
  if actor and not report.hunter then
    local hunter = ns.Util.SafeName(actor)
    if hunter then report.hunter, report.hunterKey = hunter, ns.Util.NameKey(hunter) end
  end
  if verified then report.verified, report.passive = true, false end
  if report.verified and sourceState == "claimed" and report.state == "open" then
    report.state, report.claimedAt = "claimed", ns.Util.Now()
  end
  if report.verified and (sourceState == "paid" or sourceState == "declined" or sourceState == "void") then
    if sourceState == "paid" and (report.state == "claimed" or report.state == "dispute" or report.state == "open") then
      report.state, report.paidAt, report.payConfidence = "paid", ns.Util.Now(), "source"
    elseif sourceState == "void" and report.state == "open" then
      report.state = "void"
    elseif sourceState == "declined" and (report.state == "claimed" or report.state == "dispute") then
      report.state = "declined"
    end
  end
  if report.sourceState == prevSource and report.verified == prevVerified and report.state == prevState then
    return true
  end
  report.payoutObligation = obligation(report)
  if report.state == "paid" or report.state == "declined" or report.state == "void" then
    B.RemoveSettledKill(report.targetKey, true)
  end
  invalidateActive()
  recalc(report.targetKey)
  emitChanged(report)
  return true
end

local function normExtCoord(v)
  local n = tonumber(v)
  if not n or n < 0 then return nil end
  if n > 1 then n = n / 100 end
  if n < 0 or n > 1 then return nil end
  return n
end

local function cleanOpt(v, maxLen)
  if type(v) ~= "string" or v == "" or v == "-" then return nil end
  return ns.Util.Sanitize(v, maxLen or 64)
end

local broadcastExternalSent = {}

function B.BroadcastExternal(report)
  if type(report) ~= "table" or not report.target or not ns.Transport or not ns.Transport.Send then return false end
  if report.id and broadcastExternalSent[report.id] then return false end
  if report.id then broadcastExternalSent[report.id] = true end
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(report.targetKey)
  if ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target, report) then return false end
  local s = target and target.lastSighting
  local reward = report.reward or {}
  local dur = 30
  if tonumber(report.sourceExpires) and tonumber(report.created) then
    local days = math.floor((report.sourceExpires - report.created) / DAY + 0.5)
    if days == 7 or days == 14 or days == 30 then dur = days end
  end
  local fields = {
    report.target,
    report.poster or "Unknown",
    report.origin or "external",
    reward.kind or "none",
    tonumber(reward.amount) or 0,
    tonumber(reward.itemID) or 0,
    tonumber(reward.count) or 0,
    cleanOpt(report.note, 60) or "-",
    dur,
    (type(s) == "table" and cleanOpt(s.zoneName, 80)) or "-",
    (type(s) == "table" and tonumber(s.mapID)) or 0,
    (type(s) == "table" and s.x ~= nil) and string.format("%.4f", tonumber(s.x) or 0) or "-",
    (type(s) == "table" and s.y ~= nil) and string.format("%.4f", tonumber(s.y) or 0) or "-",
    (type(s) == "table" and cleanOpt(s.layer, 32)) or "-",
    (target and cleanOpt(target.class, 24)) or "-",
    (target and tonumber(target.level)) or 0,
    (target and cleanOpt(target.race, 32)) or "-",
    (target and cleanOpt(target.guild, 48)) or "-",
    (target and type(target.guid) == "string" and target.guid:find("^Player%-")) and target.guid or "-",
    tonumber(report.created) or ns.Util.Now(),
  }
  ns.Transport.Send("EXT_POST", fields)
  return true
end

function B.ImportExternalPost(fields, sender)
  if type(fields) ~= "table" or #fields < 20 then return false end
  local target = ns.Util.SafeName(fields[1])
  if not target then return false end
  local poster = ns.Util.SafeName(fields[2] ~= "-" and fields[2] or nil) or ns.Util.SafeName(sender) or "External"
  local source = cleanOpt(fields[3], 32)
  source = source and source:lower() or "external"
  local kind = (fields[4] == "gold" or fields[4] == "item" or fields[4] == "none") and fields[4] or "none"
  local amount = math.max(0, math.floor(tonumber(fields[5]) or 0))
  local itemID = math.max(0, math.floor(tonumber(fields[6]) or 0))
  local count = math.max(0, math.floor(tonumber(fields[7]) or 0))
  if kind == "gold" and amount == 0 then kind = "none" end
  if kind == "item" and (itemID == 0 or count == 0) then kind = "none" end
  local reward = validReward({ kind = kind, amount = amount, itemID = itemID > 0 and itemID or nil, count = count > 0 and count or nil })
  if not reward then return false end
  local note = cleanOpt(fields[8], 60) or ""
  local dur = tonumber(fields[9])
  dur = (dur == 7 or dur == 14 or dur == 30) and dur or 30
  local zone = cleanOpt(fields[10], 80)
  local mapID = tonumber(fields[11])
  if mapID and mapID <= 0 then mapID = nil end
  local x, y = normExtCoord(fields[12]), normExtCoord(fields[13])
  local layer = cleanOpt(fields[14], 32)
  local class = cleanOpt(fields[15], 24)
  local level = tonumber(fields[16])
  if level and level <= 0 then level = nil end
  local race = cleanOpt(fields[17], 32)
  local guild = cleanOpt(fields[18], 48)
  local guid = (type(fields[19]) == "string" and fields[19]:find("^Player%-")) and fields[19] or nil
  local now = ns.Util.Now()
  local t = tonumber(fields[20])
  if not t or t <= 0 or t > now + 300 then t = now end
  local isSelf = sender and ns.Util.SameCharacter(sender, ns.Util.PlayerName()) or false
  local originRef = poster .. "-" .. target .. "-" .. t
  local ok = B.Import({
    target = target,
    poster = poster,
    origin = source,
    originRef = originRef,
    reward = reward,
    note = note,
    created = t,
    sourceExpires = t + dur * DAY,
    expires = t + 30 * DAY,
    verified = isSelf,
    passive = not isSelf,
    sourceSender = sender,
  })
  if not ok then return false end
  if ns.Targets and ns.Targets.Touch then
    ns.Targets.Touch(target, { class = class, level = level, race = race, guild = guild, zone = zone, guid = guid })
  end
  if (zone or mapID or x or y or layer) and ns.Sightings and ns.Sightings.RecordExternal then
    ns.Sightings.RecordExternal(target, {
      t = t, zoneName = zone, mapID = mapID, x = x, y = y, layer = layer,
      by = poster, class = class, level = level, race = race, guild = guild, guid = guid, source = source,
    })
  end
  return ns.DB.Get().reports[source .. ":" .. originRef] or true
end

_G.KenshokinAPI = _G.KenshokinAPI or {}
function _G.KenshokinAPI.PostBounty(data)
  if type(data) ~= "table" then return nil end
  local target = ns.Util.SafeName(data.target)
  if not target then return nil end
  local poster = ns.Util.SafeName(data.poster) or ns.Util.PlayerName()
  local source = cleanOpt(data.source or data.origin, 32)
  source = source and source:lower() or "external"
  local reward = data.reward
  if type(reward) ~= "table" then
    local copper = tonumber(data.amount) or 0
    if copper == 0 and (data.gold or data.silver or data.copper) then
      copper = math.floor((tonumber(data.gold) or 0) * 10000 + (tonumber(data.silver) or 0) * 100 + (tonumber(data.copper) or 0))
    end
    if data.itemID and (tonumber(data.count) or 1) > 0 then
      reward = { kind = "item", itemID = tonumber(data.itemID), count = tonumber(data.count) or 1, amount = 0 }
    elseif copper > 0 then
      reward = { kind = "gold", amount = math.floor(copper) }
    else
      reward = { kind = "none", amount = 0 }
    end
  end
  local now = ns.Util.Now()
  local t = tonumber(data.t or data.seenAt) or now
  local fields = {
    target,
    poster,
    source,
    reward.kind or "none",
    tonumber(reward.amount) or 0,
    tonumber(reward.itemID) or 0,
    tonumber(reward.count) or 0,
    cleanOpt(data.note, 60) or "-",
    tonumber(data.duration or data.days) or 30,
    cleanOpt(data.zone or data.zoneName, 80) or "-",
    tonumber(data.mapID) or 0,
    data.x ~= nil and tostring(data.x) or "-",
    data.y ~= nil and tostring(data.y) or "-",
    cleanOpt(data.layer, 32) or "-",
    cleanOpt(data.class, 24) or "-",
    tonumber(data.level) or 0,
    cleanOpt(data.race, 32) or "-",
    cleanOpt(data.guild, 48) or "-",
    (type(data.guid) == "string" and data.guid:find("^Player%-")) and data.guid or "-",
    t,
  }
  local report = B.ImportExternalPost(fields, ns.Util.PlayerName())
  if report and ns.Transport and ns.Transport.Send then
    ns.Transport.Send("EXT_POST", fields)
  end
  return report
end

function B.Fields(report) return bountyFields(report) end
function B.RecalculateTarget(key) recalc(key) end
