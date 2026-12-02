local _, ns = ...

ns.Payments = {}
local P = ns.Payments

local function witnessed(report)
  local target = ns.DB.Get().targets[report.targetKey]
  local now = ns.Util.Now()
  for _, sighting in ipairs(target and target.sightings or {}) do
    if math.abs(now - (sighting.t or 0)) <= 2 * 3600 then
      if ns.Util.SameCharacter(sighting.by, ns.Util.PlayerName()) then return true end
      if ns.Presence and ns.Presence.Trusted(sighting.by) then return true end
    end
  end
  return false
end

function P.Claim(reportID)
  local report = ns.DB.Get().reports[reportID]
  local hunter = ns.Util.PlayerName()
  if not report or report.state ~= "open" then return nil, "Bounty unavailable" end
  if report.posterKey == ns.Util.PlayerKey() then return nil, "You cannot claim your own bounty" end
  local stats = ns.DB.Get().stats[ns.Util.PlayerKey()]
  if stats and (tonumber(stats.bogus) or 0) >= 3 then return nil, "Claims from this character are paused" end
  if not witnessed(report) then return nil, "No recent sighting of that target" end
  if not ns.Bounties.SetState(reportID, "claimed", hunter) then return nil, "Claim rejected" end
  local kept = ns.DB.Get().reports[reportID]
  if kept then kept.witnessed = true end
  return kept or true
end

function P.ImportClaim(fields, sender)
  if type(fields) ~= "table" or #fields ~= 3 then return false end
  local report = ns.DB.Get().reports[fields[1]]
  local claimedAt = tonumber(fields[3])
  if not report or not ns.Util.SameCharacter(fields[2], sender) or not claimedAt then return false end
  if math.abs(ns.Util.Now() - claimedAt) > 300 then return false end
  if report.state == "open" then ns.Bounties.Settle(report.targetKey, sender, true) end
  if ns.Beri and report.targetKey then
    local db = ns.DB.Get()
    local key = ns.Util.NameKey(sender)
    local id = "remote-claim:" .. key .. ":" .. fields[1]
    if key and not db.beri.ledger[id] then
      local amount = ns.Beri.ForReport(report)
      if amount > 0 then db.beri.ledger[id] = { t=claimedAt, hunterKey=key, name=sender, targetKey=report.targetKey, amount=amount, kind="claim" } end
    end
  end
  return true
end

local function finishPaid(report, confidence, quiet)
  report.paidAt = report.paidAt or ns.Util.Now()
  report.payConfidence = confidence
  if not quiet and ns.Transport then ns.Transport.Send("PAID", { report.id, report.paidAt }) end
  if ns.Dunning then ns.Dunning.Clear(report) end
  ns.Bounties.Delete(report.id)
  return true
end

function P.MarkPaid(reportID)
  local report = ns.DB.Get().reports[reportID]
  if not report or not ns.Bounties.SetState(reportID, "paid", ns.Util.PlayerName()) then return false end
  return finishPaid(report, "poster")
end

function P.ConfirmReceived(reportID)
  local report = ns.DB.Get().reports[reportID]
  if not report or (report.state ~= "claimed" and report.state ~= "dispute") then return false end
  if not ns.Util.SameCharacter(ns.Util.PlayerName(), report.hunter) then return false end
  report.state = "paid"
  return finishPaid(report, report.verified and "hunter-confirmed" or "manual")
end

function P.NoteInbox(sender, subject, money)
  if type(subject) ~= "string" then return false end
  local id = subject:match("Kenshokin bounty%s+(.+)")
  local report = id and ns.DB.Get().reports[id]
  if not report then return false end
  report.inboxMatch = { sender = sender, money = money, at = ns.Util.Now() }
  ns.Events.Emit("PAYMENT_MATCH", report)
  return true
end

function P.ImportPaid(fields, sender)
  if type(fields) ~= "table" or #fields ~= 2 then return false end
  local report, paidAt = ns.DB.Get().reports[fields[1]], tonumber(fields[2])
  if not report or not ns.Util.SameCharacter(sender, report.poster) or not paidAt then return false end
  if math.abs(ns.Util.Now() - paidAt) > 300 then return false end
  if report.state == "claimed" or report.state == "dispute" then
    report.state, report.paidAt = "paid", paidAt
    return finishPaid(report, "poster", true)
  end
  return true
end

local function hunterFromAttacker(guid)
  if ns.Util.IsSecret(guid) or type(guid) ~= "string" then return nil end
  local me = UnitGUID and UnitGUID("player")
  local pet = UnitGUID and UnitGUID("pet")
  if guid == me or (pet and guid == pet) then return ns.Util.PlayerName() end
  local count = GetNumGroupMembers and GetNumGroupMembers() or 0
  local prefix = IsInRaid and IsInRaid() and "raid" or "party"
  for index = 1, count do
    local unit = prefix .. index
    if UnitGUID and UnitGUID(unit) == guid then return ns.Util.SafeName(UnitName(unit)) end
  end
  return nil
end

function P.OnPartyKill(attackerGUID, victimGUID)
  if ns.Util.IsSecret(attackerGUID) or ns.Util.IsSecret(victimGUID) then return false end
  local hunter = hunterFromAttacker(attackerGUID)
  local key = select(1, ns.Util.KeyFromGUID(victimGUID))
  if not key and UnitGUID and UnitGUID("target") == victimGUID then
    key = ns.Util.NameKey(UnitName("target"))
  end
  if not hunter or not key then return false end
  local now = ns.Util.Now()
  P.recentKills = P.recentKills or {}
  if P.recentKills[key] and now - P.recentKills[key] < 10 then return false end
  if not ns.Bounties.ForTarget(key) then return false end
  P.recentKills[key] = now
  return ns.Bounties.Settle(key, hunter, false)
end

function P.Withdraw(reportID)
  local report = ns.DB.Get().reports[reportID]
  if not report or not ns.Bounties.SetState(reportID, "void", ns.Util.PlayerName()) then return false end
  if ns.Transport then ns.Transport.Send("REMOVE", { report.id, "withdrawn" }) end
  return true
end

function P.Dispute(reportID)
  return ns.Bounties.SetState(reportID, "dispute", ns.Util.PlayerName())
end

function P.Decline(reportID)
  return ns.Bounties.SetState(reportID, "declined", ns.Util.PlayerName())
end

function P.ImportRemove(fields, sender)
  if type(fields) ~= "table" or #fields ~= 2 then return false end
  local report = ns.DB.Get().reports[fields[1]]
  if not report or not ns.Util.SameCharacter(sender, report.poster) or fields[2] ~= "withdrawn" then return false end
  return ns.Bounties.SetState(report.id, "void", sender)
end

function P.Instructions(report)
  if type(report) ~= "table" then return "" end
  local reward = "no gold reward"
  if report.reward and report.reward.kind == "gold" then reward = ns.Util.CopperToGold(report.reward.amount)
  elseif report.reward and report.reward.kind == "item" then reward = "item " .. tostring(report.reward.itemID) .. " x" .. tostring(report.reward.count or 1) end
  local confidence = report.verified and "Reward is from a verified source." or "Reward is unverified. Kenshokin does not collect it."
  return table.concat({
    "How to claim payment",
    "Claim ID: " .. tostring(report.id),
    "Poster: " .. tostring(report.poster),
    "Target: " .. tostring(report.target),
    "Reward: " .. reward,
    confidence,
    "1. Contact the poster in game and include the claim ID.",
    "2. Ask them to mail the reward. Suggested subject: " .. ns.Mail.Subject(report.id),
    "3. Mark Payment received only after the mail arrives.",
    "Discord (optional): https://discord.gg/aP9CjWE",
    "Proof channel: https://discord.com/channels/384123053593853954/1577351135000400083",
    "Kenshokin cannot upload a screenshot or force payment.",
  }, "\n")
end
