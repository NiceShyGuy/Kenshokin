local _, ns = ...

ns.CatchUp = {}
local C = ns.CatchUp
local MAX_RECORDS = 50
local SOURCES = 2
local MAX_PUSH_OFFERS = 5
local OFFER_COOLDOWN = 30
local ANSWER_COOLDOWN = 60
local PULL_COOLDOWN = 120
local PULL_COLLECT_WAIT = 1.0
local PUSH_DELAY = 2.5

local offeredAt = {}
local answeredAt = {}
local pulledAt = {}
local pendingOffers = {}
local pushCandidates = {}
local pushedTo = {}
local pushCount = 0
local pullScheduled = false
local pushScheduled = false
local greetedRoster = {}
local lastWorldHello = 0
C.stats = { received = 0, sent = 0, pulls = 0 }

local function digestRefs(refs)
  local h = 5381
  for _, ref in ipairs(refs) do
    for i = 1, #ref do
      h = (h * 33 + ref:byte(i)) % 2147483647
    end
    h = (h * 33 + 124) % 2147483647
  end
  return h
end

local function activeOpenKenshokin(since)
  since = tonumber(since) or 0
  local list = {}
  if not (ns.Bounties and ns.Bounties.List) then return list end
  for _, report in ipairs(ns.Bounties.List()) do
    if type(report) == "table"
      and (report.origin == "kenshokin" or report.origin == nil)
      and report.state == "open"
      and (tonumber(report.created) or 0) >= since
    then
      list[#list + 1] = report
    end
  end
  table.sort(list, function(a, b)
    local ac, bc = tonumber(a.created) or 0, tonumber(b.created) or 0
    if ac ~= bc then return ac > bc end
    return tostring(a.originRef or a.id or "") < tostring(b.originRef or b.id or "")
  end)
  if #list > MAX_RECORDS then
    for i = #list, MAX_RECORDS + 1, -1 do list[i] = nil end
  end
  return list
end

function C.Summary(since)
  local list = activeOpenKenshokin(since or 0)
  local newest, refs = 0, {}
  for _, report in ipairs(list) do
    newest = math.max(newest, tonumber(report.created) or 0)
    local keyRef = (type(report.originRef) == "string" and report.originRef ~= "" and report.originRef)
      or (type(report.id) == "string" and report.id ~= "" and report.id)
    if keyRef then
      local ver = tonumber(report.updated or report.created) or 0
      local amt = tonumber(report.reward and report.reward.amount) or 0
      refs[#refs + 1] = keyRef .. ":" .. ver .. ":" .. amt
    end
  end
  table.sort(refs)
  local digest = (#refs > 0) and digestRefs(refs) or 0
  return #list, newest, digest, list
end

function C.Offer(target, since)
  since = tonumber(since) or 0
  local count, newest, digest = C.Summary(since)
  return ns.Transport.Send("OFFER", { count, newest, digest }, target, true)
end

function C.Send(target, since, force)
  if not target or ns.Util.SameCharacter(target, ns.Util.PlayerName()) then return 0 end
  local key = ns.Util.NameKey(target)
  local now = ns.Util.Now()
  if not force and key and answeredAt[key] and now - answeredAt[key] < ANSWER_COOLDOWN then
    return 0
  end
  if key then answeredAt[key] = now end
  since = tonumber(since) or 0
  local _, _, _, list = C.Summary(since)
  local records = {}
  for _, report in ipairs(list) do
    local fields = ns.Bounties.Fields(report)
    if fields then records[#records + 1] = fields end
  end
  if #records == 0 then return 0 end
  if ns.Transport.SendPacked then
    ns.Transport.SendPacked("BOUNTY", records, target)
  else
    for _, fields in ipairs(records) do
      ns.Transport.Send("BOUNTY", fields, target, true)
    end
  end
  C.stats.sent = C.stats.sent + #records
  return #records
end

local function flushPull()
  pullScheduled = false
  local now = ns.Util.Now()
  local _, _, localDigest = C.Summary(0)
  local choices = {}
  for key, offer in pairs(pendingOffers) do
    if offer.count > 0 and offer.digest ~= localDigest then
      local prev = pulledAt[key]
      if not prev or prev.digest ~= offer.digest or now - prev.at >= PULL_COOLDOWN then
        choices[#choices + 1] = { key = key, sender = offer.sender, count = offer.count, newest = offer.newest, digest = offer.digest }
      end
    end
  end
  pendingOffers = {}
  if #choices == 0 then return 0 end
  table.sort(choices, function(a, b)
    if a.count ~= b.count then return a.count > b.count end
    return a.newest > b.newest
  end)
  local pulled = 0
  for i = 1, math.min(SOURCES, #choices) do
    local c = choices[i]
    pulledAt[c.key] = { at = now, digest = c.digest }
    if ns.Transport.Send("QUERY", { 0, MAX_RECORDS }, c.sender, true) then
      pulled = pulled + 1
      C.stats.pulls = C.stats.pulls + 1
    end
  end
  return pulled
end

local function flushPushBack()
  pushScheduled = false
  local localCount, localNewest, localDigest = C.Summary(0)
  if localCount == 0 then
    pushCandidates = {}
    return 0
  end
  local sent = 0
  for key, cand in pairs(pushCandidates) do
    if pushCount >= MAX_PUSH_OFFERS then break end
    if not pushedTo[key] and cand.digest ~= localDigest then
      pushedTo[key] = true
      pushCount = pushCount + 1
      if ns.Transport.Send("OFFER", { localCount, localNewest, localDigest }, cand.sender, true) then
        sent = sent + 1
      end
    end
  end
  pushCandidates = {}
  return sent
end

function C.OnHello(sender)
  if not sender or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) then return false end
  local key = ns.Util.NameKey(sender)
  local now = ns.Util.Now()
  if key and offeredAt[key] and now - offeredAt[key] < OFFER_COOLDOWN then return false end
  if key then offeredAt[key] = now end
  return C.Offer(sender, 0)
end

function C.OnOffer(sender, count, newest, digest)
  if not sender or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) then return false end
  local key = ns.Util.NameKey(sender)
  if not key then return false end
  count = tonumber(count) or 0
  newest = tonumber(newest) or 0
  digest = tonumber(digest) or 0
  local localCount, _, localDigest = C.Summary(0)
  if count > 0 and digest ~= localDigest then
    pendingOffers[key] = { sender = sender, count = count, newest = newest, digest = digest }
    if C_Timer and C_Timer.After then
      if not pullScheduled then
        pullScheduled = true
        C_Timer.After(PULL_COLLECT_WAIT, flushPull)
      end
    else
      flushPull()
    end
  end
  if localCount > 0 and digest ~= localDigest and not pushedTo[key] and pushCount < MAX_PUSH_OFFERS then
    pushCandidates[key] = { sender = sender, digest = digest }
    if C_Timer and C_Timer.After then
      if not pushScheduled then
        pushScheduled = true
        C_Timer.After(PUSH_DELAY, flushPushBack)
      end
    else
      flushPushBack()
    end
  end
  return true
end

function C.OnReceive()
  C.stats.received = C.stats.received + 1
end

local function announceToRoster(roster)
  if type(roster) ~= "table" then return 0 end
  local me = ns.Util.PlayerName()
  local now = ns.Util.Now()
  local count = 0
  for key, name in pairs(roster) do
    if not greetedRoster[key] and count < 20 then
      greetedRoster[key] = true
      if ns.Transport.Send("HELLO", { me, now }, name, true) then
        count = count + 1
      end
    end
  end
  return count
end

function C.OnEnteringWorld()
  local now = GetTime and GetTime() or 0
  if lastWorldHello > 0 and now - lastWorldHello < 15 then return end
  lastWorldHello = now
  pendingOffers = {}
  pushCandidates = {}
  pushedTo = {}
  pushCount = 0
  greetedRoster = {}
  ns.Transport.Send("HELLO", { ns.Util.PlayerName(), ns.Util.Now() })
  if C_Timer and C_Timer.After and ns.Transport.ReadRoster then
    C_Timer.After(2.5, function()
      ns.Transport.ReadRoster(function(roster)
        announceToRoster(roster)
      end)
    end)
    C_Timer.After(6, function()
      if not next(ns.Transport.roster or {}) then
        ns.Transport.ReadRoster(function(roster)
          announceToRoster(roster)
        end, true)
      end
    end)
  end
end

function C.Reset()
  offeredAt, answeredAt, pulledAt = {}, {}, {}
  pendingOffers, pushCandidates, pushedTo, greetedRoster = {}, {}, {}, {}
  pushCount, pullScheduled, pushScheduled, lastWorldHello = 0, false, false, 0
end
