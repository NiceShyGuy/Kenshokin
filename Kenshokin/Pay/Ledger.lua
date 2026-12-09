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
  if ns.Util.SameCharacter(sender, report.poster) then return false end
  if report.state == "open" then ns.Bounties.Settle(report.targetKey, sender, true) end
  if ns.Beri and report.targetKey then
    local db = ns.DB.Get()
    local key = ns.Util.NameKey(sender)
    local id = "remote-claim:" .. key .. ":" .. fields[1]
    if key and not db.beri.ledger[id] then
      local amount = ns.Beri.ForReport(report)
      if amount > 0 then
        db.beri.ledger[id] = {
          t = claimedAt, hunterKey = key, name = sender, targetKey = report.targetKey,
          target = report.target or report.targetKey, posters = { report.poster or "Unknown" },
          amount = amount, kind = "claim",
        }
      end
    end
  end
  return true
end

local function finishPaid(report, confidence, quiet)
  report.paidAt = report.paidAt or ns.Util.Now()
  report.payConfidence = confidence
  if ns.Beri and ns.Beri.RecordRewardClaim then ns.Beri.RecordRewardClaim(report, quiet) end
  if not quiet and ns.Transport then ns.Transport.Send("PAID", { report.id, report.paidAt }) end
  if ns.Dunning then ns.Dunning.Clear(report) end
  if ns.Mail and ns.Mail.RemoveReport then ns.Mail.RemoveReport(report.id) end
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
  if not report then return false end
  if ns.Util.SameCharacter(report.poster, ns.Util.PlayerName()) then return false end
  local hasKill = P.HasConfirmedKill(report.targetKey, report)
  if report.state ~= "claimed" and report.state ~= "dispute" and not (report.state == "open" and hasKill) then
    return false
  end
  local isHunter = ns.Util.SameCharacter(ns.Util.PlayerName(), report.hunter) or hasKill
  if not isHunter then return false end
  report.state = "paid"
  local finished = finishPaid(report, report.verified and "hunter-confirmed" or "manual")
  if ns.Bounties.RemoveSettledKill then ns.Bounties.RemoveSettledKill(report.targetKey, false) end
  return finished
end

local function canAutoSettleMail(rep, sender, daysLeft, exactSubject)
  if type(rep) ~= "table" then return false end
  local me = ns.Util.PlayerName()
  if ns.Util.SameCharacter(rep.poster, me) then return false end
  if not ns.Util.SameCharacter(sender, rep.poster) then return false end
  local hasKill = P.HasConfirmedKill(rep.targetKey, rep)
  if rep.state ~= "claimed" and rep.state ~= "dispute" and not (rep.state == "open" and hasKill) then
    return false
  end
  if not (ns.Util.SameCharacter(me, rep.hunter) or hasKill) then return false end
  if not exactSubject and type(daysLeft) == "number" and daysLeft > 0 and daysLeft < 29 and rep.created then
    local approxSentAt = ns.Util.Now() - (30 - daysLeft) * 86400
    if approxSentAt < (tonumber(rep.created) or 0) - 3600 then return false end
  end
  return true
end

local function mailRewardSatisfied(rep, subject, money, hasItem, exactSubject)
  local reward = rep and rep.reward or {}
  if reward.kind == "gold" then
    local owed = tonumber(reward.amount) or 0
    if owed <= 0 then return exactSubject end
    if money < owed then return false end
    if exactSubject or money == owed then return true end
    local subjLower = type(subject) == "string" and subject:lower() or ""
    local targetLower = type(rep.target) == "string" and rep.target:lower() or ""
    return (targetLower ~= "" and subjLower:find(targetLower, 1, true) ~= nil)
      or subjLower:find("bounty", 1, true) ~= nil
      or subjLower:find("kenshokin", 1, true) ~= nil
  elseif reward.kind == "item" then
    if (hasItem or 0) <= 0 then return false end
    if exactSubject then return true end
    local subjLower = type(subject) == "string" and subject:lower() or ""
    local targetLower = type(rep.target) == "string" and rep.target:lower() or ""
    return (targetLower ~= "" and subjLower:find(targetLower, 1, true) ~= nil)
      or subjLower:find("bounty", 1, true) ~= nil
      or subjLower:find("kenshokin", 1, true) ~= nil
  end
  return exactSubject
end

function P.HasInboxCandidates()
  local list = ns.Bounties and ns.Bounties.Active and ns.Bounties.Active()
  if not list then return true end
  local me = ns.Util.PlayerName()
  for _, rep in ipairs(list) do
    if type(rep) == "table" and not ns.Util.SameCharacter(rep.poster, me)
      and (ns.Util.SameCharacter(me, rep.hunter) or P.HasConfirmedKill(rep.targetKey, rep)) then
      return true
    end
  end
  return false
end

function P.NoteInbox(sender, subject, money, hasItem, daysLeft)
  sender = ns.Util.Unsecret(sender, "string")
  subject = ns.Util.Unsecret(subject, "string") or ""
  money = tonumber(ns.Util.Unsecret(money, "number")) or 0
  hasItem = tonumber(ns.Util.Unsecret(hasItem, "number")) or 0
  daysLeft = tonumber(ns.Util.Unsecret(daysLeft, "number"))
  if not sender or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) then return false end

  local db = ns.DB.Get()
  local reports = db and db.reports or {}
  local id = subject:match("Kenshokin bounty%s+(%S+)")
  local report = id and reports[id]
  if report then
    report.inboxMatch = { sender = sender, money = money, at = ns.Util.Now() }
    ns.Events.Emit("PAYMENT_MATCH", report)
    if canAutoSettleMail(report, sender, daysLeft, true) and mailRewardSatisfied(report, subject, money, hasItem, true) then
      report.state = "paid"
      finishPaid(report, "poster-mail", false)
      if ns.Bounties.RemoveSettledKill then ns.Bounties.RemoveSettledKill(report.targetKey, false) end
      ns.Util.Print(string.format("Auto-processed bounty reward from %s for %s; bounty closed.", tostring(sender), tostring(report.target or report.id)))
    end
    return true
  end

  if money <= 0 and hasItem <= 0 then return false end
  local candidates = ns.Bounties and ns.Bounties.Active and ns.Bounties.Active()
  local iter, state = ipairs(candidates or {})
  if not candidates then iter, state = pairs(reports) end
  for _, rep in iter, state do
    if canAutoSettleMail(rep, sender, daysLeft, false) and mailRewardSatisfied(rep, subject, money, hasItem, false) then
      rep.inboxMatch = { sender = sender, money = money, at = ns.Util.Now() }
      ns.Events.Emit("PAYMENT_MATCH", rep)
      rep.state = "paid"
      finishPaid(rep, "poster-mail", false)
      if ns.Bounties.RemoveSettledKill then ns.Bounties.RemoveSettledKill(rep.targetKey, false) end
      ns.Util.Print(string.format("Auto-processed bounty reward from %s for %s; bounty closed.", tostring(sender), tostring(rep.target or rep.id)))
      return true
    end
  end
  return false
end

ns.Events.On("MAIL_MATCH", function(sender, subject, money, _, hasItem, daysLeft)
  P.NoteInbox(sender, subject, money, hasItem, daysLeft)
end)

function P.ImportPaid(fields, sender)
  if type(fields) ~= "table" or #fields ~= 2 then return false end
  local report, paidAt = ns.DB.Get().reports[fields[1]], tonumber(fields[2])
  if not report or not paidAt then return false end
  if not (ns.Util.SameCharacter(sender, report.poster) or ns.Util.SameCharacter(sender, report.hunter)) then return false end
  if math.abs(ns.Util.Now() - paidAt) > 300 then return false end
  if report.state == "claimed" or report.state == "dispute" then
    report.state, report.paidAt = "paid", paidAt
    return finishPaid(report, ns.Util.SameCharacter(sender, report.poster) and "poster" or "hunter", true)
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
    if UnitGUID and UnitGUID(unit) == guid then return ns.Util.FullUnitName(unit) end
  end
  return nil
end

local proofQueue, proofBusy, proofStamp, proofDriver = {}, false, nil, nil

local function nextProofShot()
  if proofBusy or #proofQueue == 0 or (InCombatLockdown and InCombatLockdown()) then return end
  if type(_G.Screenshot) ~= "function" or not _G.CreateFrame or not _G.UIParent then
    proofQueue = {}
    return
  end
  local item = table.remove(proofQueue, 1)
  proofBusy = true
  if not proofStamp then
    proofStamp = _G.CreateFrame("Frame", nil, _G.UIParent, _G.BackdropTemplateMixin and "BackdropTemplate" or nil)
    proofStamp:SetFrameStrata("FULLSCREEN_DIALOG")
    proofStamp:SetSize(720, 74)
    if ns.Theme and ns.Theme.ScaleFrame then ns.Theme.ScaleFrame(proofStamp, 720, 74) end
    proofStamp:SetPoint("TOP", 0, -120)
    if proofStamp.SetBackdrop then
      proofStamp:SetBackdrop({
        bgFile = "Interface/Buttons/WHITE8X8",
        edgeFile = "Interface/Buttons/WHITE8X8",
        edgeSize = 1,
      })
      proofStamp:SetBackdropColor(0.06, 0.03, 0.03, 0.92)
      proofStamp:SetBackdropBorderColor(0.82, 0.22, 0.18, 0.95)
    end
    proofStamp.title = ns.Theme.Font(proofStamp:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), 16)
    proofStamp.title:SetPoint("TOP", 0, -10)
    proofStamp.title:SetTextColor(0.95, 0.30, 0.24)
    proofStamp.line1 = ns.Theme.Font(proofStamp:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
    proofStamp.line1:SetPoint("TOP", proofStamp.title, "BOTTOM", 0, -6)
    proofStamp.line2 = ns.Theme.Font(proofStamp:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
    proofStamp.line2:SetPoint("TOP", proofStamp.line1, "BOTTOM", 0, -4)
    proofStamp.line2:SetTextColor(0.75, 0.78, 0.82)
  end
  proofStamp.title:SetText("KENSHOKIN: KILL PROOF")
  proofStamp.line1:SetText(string.format("%s killed %s in %s, %s", item.hunter, item.victim, item.zone, item.killedAt))
  proofStamp.line2:SetText(item.reward)
  proofStamp:Show()
  local after = _G.C_Timer and _G.C_Timer.After
  if type(after) == "function" then
    after(0.1, function() pcall(_G.Screenshot) end)
    after(1.5, function()
      if proofStamp then proofStamp:Hide() end
      proofBusy = false
      ns.Util.Print("Kill proof saved in Screenshots folder.")
      nextProofShot()
    end)
  else
    pcall(_G.Screenshot)
    proofStamp:Hide()
    proofBusy = false
  end
end

local function queueProofShot(hunter, victimName, reports)
  local db = ns.DB.Get()
  if not db or db.settings.proofShots == false or type(_G.Screenshot) ~= "function" then return end
  if not ns.Util.SameCharacter(hunter, ns.Util.PlayerName()) then return end
  if not proofDriver and _G.CreateFrame then
    proofDriver = _G.CreateFrame("Frame")
    proofDriver:RegisterEvent("PLAYER_REGEN_ENABLED")
    proofDriver:SetScript("OnEvent", function() nextProofShot() end)
  end
  local parts = {}
  for _, r in ipairs(reports or {}) do
    local rw = ns.Theme and ns.Theme.Reward and ns.Theme.Reward(r) or "bounty"
    parts[#parts + 1] = string.format("%s (%s by %s)", rw, r.origin or "kenshokin", r.poster or "?")
  end
  proofQueue[#proofQueue + 1] = {
    hunter = hunter,
    victim = victimName or "?",
    zone = (_G.GetZoneText and _G.GetZoneText()) or "?",
    killedAt = _G.date and _G.date("%Y-%m-%d %H:%M:%S") or "",
    reward = #parts > 0 and ("Bounties: " .. table.concat(parts, ", ")) or "Bounty kill",
  }
  nextProofShot()
end

function P.RecordKill(key, hunter)
  if not key then return false end
  hunter = ns.Util.SafeName(hunter) or ns.Util.PlayerName()
  local now = ns.Util.Now()
  P.recentKills = P.recentKills or {}
  if P.recentKills[key] and now - P.recentKills[key] < 10 then return false end
  local report = ns.Bounties.ForTarget(key)
  if not report then return false end
  P.recentKills[key] = now
  local db = ns.DB.Get()
  local targetReports = {}
  local hunterKey = ns.Util.NameKey(hunter)
  if ns.Bounties and ns.Bounties.List then
    for _, r in ipairs(ns.Bounties.List()) do
      if r.targetKey == key and not (r.posterKey and r.posterKey == hunterKey) and not ns.Util.SameCharacter(r.poster, hunter) then
        targetReports[#targetReports + 1] = r
      end
    end
  end
  local settled, claimableCount = ns.Bounties.Settle(key, hunter, true)
  if db and (claimableCount == nil or claimableCount > 0) then
    db.confirmedKills = db.confirmedKills or {}
    db.confirmedKills[key] = { at = now, hunter = hunter }
  end
  local victimName = report.target or key
  if #targetReports > 0 and (claimableCount == nil or claimableCount > 0) then
    queueProofShot(hunter, victimName, targetReports)
  end
  local bh = _G.BankaiHub
  if type(bh) == "table" and type(bh.Data) == "table" and type(bh.Data.BountyFor) == "function" and type(bh.Data.Claim) == "function" then
    local ok, bid = pcall(bh.Data.BountyFor, key, ns.Util.PlayerName())
    if ok and bid then
      local okClaim, line = pcall(bh.Data.Claim, bid, ns.Util.PlayerName())
      if okClaim and line and type(bh.Net) == "table" and type(bh.Net.Hold) == "function" then
        pcall(bh.Net.Hold, "B", line)
      end
    end
  end
  if ns.Bounties.RemoveSettledKill then ns.Bounties.RemoveSettledKill(key, false) end
  if ns.Bounties.PruneSettledKills then ns.Bounties.PruneSettledKills() end
  return settled
end

function P.OnPartyKill(attackerGUID, victimGUID)
  if ns.Util.InPvPInstance() then return false end
  if ns.Util.IsSecret(attackerGUID) or not ns.Util.IsPlayerGUID(victimGUID) then return false end
  local hunter = hunterFromAttacker(attackerGUID)
  local key = select(1, ns.Util.KeyFromGUID(victimGUID))
  if not key and UnitGUID and UnitGUID("target") == victimGUID and ns.Util.IsPlayerUnit("target") then
    key = ns.Util.NameKey(ns.Util.FullUnitName("target"))
  end
  if not hunter or not key then return false end
  return P.RecordKill(key, hunter)
end

function P.HasConfirmedKill(targetKey, report)
  local db = ns.DB.Get()
  if not db or type(db.confirmedKills) ~= "table" then return false end
  local entry = db.confirmedKills[targetKey]
  if type(entry) ~= "table" then return false end
  if entry.hunter and not ns.Util.SameCharacter(entry.hunter, ns.Util.PlayerName()) then return false end
  if type(report) == "table" and tonumber(report.created) and tonumber(entry.at) and tonumber(entry.at) < tonumber(report.created) then
    return false
  end
  return true
end

local function submitNativeClaim(report)
  if type(report) ~= "table" then return false end
  if report.origin == "bankaihub" then
    local bh = _G.BankaiHub
    if type(bh) == "table" and type(bh.Data) == "table" and type(bh.Data.BountyFor) == "function" and type(bh.Data.Claim) == "function" then
      local ok, bid = pcall(bh.Data.BountyFor, report.targetKey, ns.Util.PlayerName())
      if ok and bid then
        local okClaim, line = pcall(bh.Data.Claim, bid, ns.Util.PlayerName())
        if okClaim and line and type(bh.Net) == "table" and type(bh.Net.Hold) == "function" then
          pcall(bh.Net.Hold, "B", line)
          return true
        end
      end
    end
  end
  return false
end

function P.RequestClaimMail(report, reports)
  if type(report) ~= "table" then return false, "Select a bounty first." end
  if not P.HasConfirmedKill(report.targetKey, report) then
    return false, "No confirmed kill recorded in combat log for " .. tostring(report.target) .. "."
  end
  local list = (type(reports) == "table" and #reports > 0) and reports or { report }
  local me = ns.Util.PlayerName()
  local nativeSent = false
  local candidates = {}
  local sawSelfOnly = false
  for _, rep in ipairs(list) do
    if type(rep) == "table" then
      local p = ns.Util.SafeName(rep.poster)
      if p and ns.Util.SameCharacter(p, me) then
        sawSelfOnly = true
      else
        if submitNativeClaim(rep) then nativeSent = true end
        if p and p ~= "Unknown" then
          candidates[#candidates + 1] = { report = rep, poster = p }
        end
      end
    end
  end
  if #candidates == 0 then
    if sawSelfOnly then
      return false, "You cannot claim mail for a bounty you posted yourself."
    end
    return false, "Bounty poster unknown; cannot prepare mail."
  end
  if not MailFrame or not MailFrame.IsShown or not MailFrame:IsShown() then
    if ns.Mail and ns.Mail.Queue then
      for _, c in ipairs(candidates) do
        local body = ns.Mail.ClaimBody and ns.Mail.ClaimBody(c.report)
          or string.format("Kenshokin confirmed kill in combat log for %s (bounty %s) by %s.", tostring(c.report.target), tostring(c.report.id), me)
        ns.Mail.Queue(c.poster, ns.Mail.Subject(c.report.id), 0, c.report.id, "claim", body)
      end
    end
    if nativeSent then
      return true, "Native BankaiHub claim sent. Claim mail queued; open a mailbox to prepare the claim mail for " .. tostring(candidates[1].poster) .. "."
    end
    return true, "Claim mail queued for " .. tostring(candidates[1].poster) .. ". Open a mailbox to prefill and send."
  end
  local chosen = candidates[1]
  for _, c in ipairs(candidates) do
    if not c.report.mailPrepared then
      chosen = c
      break
    end
  end
  local rep, poster = chosen.report, chosen.poster
  local body = string.format("Kenshokin confirmed kill in combat log for %s (bounty %s) by %s.", tostring(rep.target), tostring(rep.id), me)
  if ns.Mail and ns.Mail.SwitchToSendTab then ns.Mail.SwitchToSendTab() end
  if SendMailNameEditBox and SendMailSubjectEditBox then
    SendMailNameEditBox:SetText(poster)
    SendMailSubjectEditBox:SetText(ns.Mail.Subject(rep.id))
    if SendMailBodyEditBox then SendMailBodyEditBox:SetText(body) end
    if MoneyInputFrame_SetCopper and SendMailMoney then MoneyInputFrame_SetCopper(SendMailMoney, 0) end
    rep.mailPrepared = true
    if #candidates > 1 then
      local prepared, nextPoster = 0, nil
      for _, c in ipairs(candidates) do
        if c.report.mailPrepared then
          prepared = prepared + 1
        elseif not nextPoster then
          nextPoster = c.poster
        end
      end
      if nextPoster then
        return true, string.format("Claim mail prepared for %s (%d/%d). Send it, then click Claim again for %s.", poster, prepared, #candidates, nextPoster)
      end
      return true, string.format("Claim mail prepared for %s (%d/%d posters prepared).", poster, prepared, #candidates)
    end
    return true, "Claim mail prepared in mailbox for " .. poster .. "."
  end
  return false, "Mailbox fields unavailable."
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
