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
  if not report then return false end
  local hasKill = P.HasConfirmedKill(report.targetKey)
  if report.state ~= "claimed" and report.state ~= "dispute" and not (report.state == "open" and hasKill) then
    return false
  end
  local isHunter = ns.Util.SameCharacter(ns.Util.PlayerName(), report.hunter) or hasKill
  if not isHunter then return false end
  report.state = "paid"
  return finishPaid(report, report.verified and "hunter-confirmed" or "manual")
end

function P.NoteInbox(sender, subject, money)
  if type(subject) ~= "string" then return false end
  local id = subject:match("Kenshokin bounty%s+(%S+)")
  local report = id and ns.DB.Get().reports[id]
  if not report then return false end
  report.inboxMatch = { sender = sender, money = money, at = ns.Util.Now() }
  ns.Events.Emit("PAYMENT_MATCH", report)
  if (report.state == "claimed" or report.state == "dispute") and ns.Util.SameCharacter(sender, report.poster) then
    local owed = (report.reward and report.reward.kind == "gold") and (tonumber(report.reward.amount) or 0) or 0
    if owed == 0 or (tonumber(money) or 0) >= owed then
      report.state = "paid"
      return finishPaid(report, "poster-mail", false)
    end
  end
  return true
end

ns.Events.On("MAIL_MATCH", function(sender, subject, money)
  P.NoteInbox(sender, subject, money)
end)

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
  if db then
    db.confirmedKills = db.confirmedKills or {}
    db.confirmedKills[key] = { at = now, hunter = hunter }
  end
  local targetReports = {}
  if ns.Bounties and ns.Bounties.List then
    for _, r in ipairs(ns.Bounties.List()) do
      if r.targetKey == key then targetReports[#targetReports + 1] = r end
    end
  end
  if #targetReports == 0 then targetReports[1] = report end
  local settled = ns.Bounties.Settle(key, hunter, false)
  local victimName = report.target or key
  queueProofShot(hunter, victimName, targetReports)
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
  return settled
end

function P.OnPartyKill(attackerGUID, victimGUID)
  if ns.Util.IsSecret(attackerGUID) or not ns.Util.IsPlayerGUID(victimGUID) then return false end
  local hunter = hunterFromAttacker(attackerGUID)
  local key = select(1, ns.Util.KeyFromGUID(victimGUID))
  if not key and UnitGUID and UnitGUID("target") == victimGUID and ns.Util.IsPlayerUnit("target") then
    key = ns.Util.NameKey(ns.Util.FullUnitName("target"))
  end
  if not hunter or not key then return false end
  return P.RecordKill(key, hunter)
end

function P.HasConfirmedKill(targetKey)
  local db = ns.DB.Get()
  if not db or type(db.confirmedKills) ~= "table" then return false end
  local entry = db.confirmedKills[targetKey]
  if type(entry) ~= "table" then return false end
  if entry.hunter and not ns.Util.SameCharacter(entry.hunter, ns.Util.PlayerName()) then return false end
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
  if not P.HasConfirmedKill(report.targetKey) then
    return false, "No confirmed kill recorded in combat log for " .. tostring(report.target) .. "."
  end
  local list = (type(reports) == "table" and #reports > 0) and reports or { report }
  local nativeSent = false
  local candidates = {}
  for _, rep in ipairs(list) do
    if type(rep) == "table" then
      if submitNativeClaim(rep) then nativeSent = true end
      local p = ns.Util.SafeName(rep.poster)
      if p and p ~= "Unknown" then
        candidates[#candidates + 1] = { report = rep, poster = p }
      end
    end
  end
  if not MailFrame or not MailFrame.IsShown or not MailFrame:IsShown() then
    if nativeSent then
      return true, "Native BankaiHub claim sent. Open a mailbox to also prepare the claim mail for " .. tostring(report.poster or "the bounty poster") .. "."
    end
    return false, "Open a mailbox first to prepare the claim mail for " .. tostring(report.poster or "the bounty poster") .. "."
  end
  if #candidates == 0 then
    return false, "Bounty poster unknown; cannot prepare mail."
  end
  local chosen = candidates[1]
  for _, c in ipairs(candidates) do
    if not c.report.mailPrepared then
      chosen = c
      break
    end
  end
  local rep, poster = chosen.report, chosen.poster
  local body = string.format("Kenshokin confirmed kill in combat log for %s (bounty %s) by %s.", tostring(rep.target), tostring(rep.id), ns.Util.PlayerName())
  if SendMailNameEditBox and SendMailSubjectEditBox then
    SendMailNameEditBox:SetText(poster)
    SendMailSubjectEditBox:SetText(ns.Mail.Subject(rep.id))
    if SendMailBodyEditBox then SendMailBodyEditBox:SetText(body) end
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
