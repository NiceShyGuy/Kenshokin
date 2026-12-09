local _, ns = ...

ns.Mail = {}
local M = ns.Mail

function M.Subject(reportID)
  return ("Kenshokin bounty %s"):format(tostring(reportID or ""):sub(1, 64))
end

function M.ClaimBody(report)
  if type(report) ~= "table" then return nil end
  return string.format("Kenshokin confirmed kill in combat log for %s (bounty %s) by %s.", tostring(report.target or "?"), tostring(report.id or "?"), ns.Util.PlayerName())
end

function M.Queue(name, subject, copper, reportID, kind, body)
  local db = ns.DB.Get()
  name = ns.Util.SafeName(name)
  if not db or not name or name == "Unknown" then return false end
  if ns.Util.SameCharacter(name, ns.Util.PlayerName()) then return false end
  db.mailQueue = db.mailQueue or {}
  local itemKind = kind or "claim"
  local cleanSubj = tostring(subject or M.Subject(reportID)):sub(1, 100)
  local cleanCopper = math.max(0, math.floor(tonumber(copper) or 0))
  for _, existing in ipairs(db.mailQueue) do
    if type(existing) == "table" and reportID and existing.reportID == reportID and existing.kind == itemKind then
      existing.name = name
      existing.subject = cleanSubj
      existing.copper = cleanCopper
      existing.body = body or existing.body
      return true
    end
  end
  db.mailQueue[#db.mailQueue + 1] = {
    name = name, subject = cleanSubj,
    copper = cleanCopper, reportID = reportID, kind = itemKind,
    body = body,
    queuedAt = ns.Util.Now(),
  }
  return true
end

function M.RemoveReport(reportID)
  local db = ns.DB.Get()
  if not db or type(db.mailQueue) ~= "table" or not reportID then return 0 end
  local removed = 0
  for i = #db.mailQueue, 1, -1 do
    local entry = db.mailQueue[i]
    if type(entry) == "table" and entry.reportID == reportID then
      table.remove(db.mailQueue, i)
      removed = removed + 1
    end
  end
  return removed
end

function M.PruneQueue()
  local db = ns.DB.Get()
  if not db or type(db.mailQueue) ~= "table" then return 0 end
  local me = ns.Util.PlayerName()
  local removed = 0
  for i = #db.mailQueue, 1, -1 do
    local entry = db.mailQueue[i]
    local drop = type(entry) ~= "table" or not entry.name or entry.name == "Unknown" or ns.Util.SameCharacter(entry.name, me)
    if not drop and entry.reportID then
      local rep = db.reports and db.reports[entry.reportID]
      if type(rep) ~= "table" then
        drop = true
      elseif rep.state == "paid" or rep.state == "void" or rep.state == "declined" or rep.state == "expired" then
        drop = true
      elseif ns.Util.SameCharacter(rep.poster, me) then
        drop = true
      elseif rep.claimMailSent == true or rep.inboxMatch ~= nil then
        drop = true
      end
    end
    if drop then
      table.remove(db.mailQueue, i)
      removed = removed + 1
    end
  end
  return removed
end

function M.QueuePendingClaims()
  local db = ns.DB.Get()
  if not db or type(db.reports) ~= "table" then return 0 end
  local me = ns.Util.PlayerName()
  local queued = 0
  for _, report in pairs(db.reports) do
    if type(report) == "table" and ns.Bounties and ns.Bounties.HasReward(report)
      and not report.claimMailSent and not report.mailPrepared and not report.inboxMatch then
      local hasKill = ns.Payments and ns.Payments.HasConfirmedKill and ns.Payments.HasConfirmedKill(report.targetKey, report)
      local isHunter = ns.Util.SameCharacter(me, report.hunter) or hasKill
      local activeState = report.state == "claimed" or report.state == "dispute" or (report.state == "open" and hasKill)
      local poster = ns.Util.SafeName(report.poster)
      if activeState and isHunter and poster and poster ~= "Unknown" and not ns.Util.SameCharacter(poster, me) then
        if M.Queue(poster, M.Subject(report.id), 0, report.id, "claim", M.ClaimBody(report)) then
          queued = queued + 1
        end
      end
    end
  end
  return queued
end

function M.SwitchToSendTab()
  if not MailFrame or not MailFrame.IsShown or not MailFrame:IsShown() then return false end
  if SendMailFrame and SendMailFrame.IsShown and SendMailFrame:IsShown() then return true end
  if MailFrameTab2 and type(MailFrameTab2.Click) == "function" then
    pcall(MailFrameTab2.Click, MailFrameTab2)
    return true
  elseif type(MailFrameTab_OnClick) == "function" and MailFrameTab2 then
    pcall(MailFrameTab_OnClick, MailFrameTab2, 2)
    return true
  end
  return false
end

function M.Prefill(entry)
  if not entry then M.PruneQueue() end
  entry = entry or (ns.DB.Get() and ns.DB.Get().mailQueue[1])
  if type(entry) ~= "table" then return false, "Nothing is queued." end
  if ns.Util.SameCharacter(entry.name, ns.Util.PlayerName()) then
    M.PruneQueue()
    return false, "Cannot send mail to yourself."
  end
  if InCombatLockdown and InCombatLockdown() then return false, "Leave combat first." end
  if not MailFrame or not MailFrame.IsShown or not MailFrame:IsShown() then
    return false, "Mail queued. It will be ready next time you visit a mailbox."
  end
  M.SwitchToSendTab()
  if not SendMailNameEditBox or not SendMailSubjectEditBox then return false, "Mailbox fields unavailable." end
  SendMailNameEditBox:SetText(entry.name)
  SendMailSubjectEditBox:SetText(entry.subject)
  if SendMailBodyEditBox and entry.body then SendMailBodyEditBox:SetText(entry.body) end
  if MoneyInputFrame_SetCopper and SendMailMoney then MoneyInputFrame_SetCopper(SendMailMoney, entry.copper or 0) end
  entry.prefilledAt = ns.Util.Now()
  return true
end

function M.OnShow()
  local function run()
    M.ScanInbox()
    M.PruneQueue()
    M.QueuePendingClaims()
    local db = ns.DB.Get()
    local entry = db and db.mailQueue and db.mailQueue[1]
    if type(entry) ~= "table" then return end
    local ok, err = M.Prefill(entry)
    if ok then
      ns.Util.Print(string.format("Prepared claim mail for %s in Send Mail.", tostring(entry.name)))
    elseif err then
      ns.Util.Print(err)
    end
  end
  if C_Timer and type(C_Timer.After) == "function" then
    C_Timer.After(0, run)
  else
    run()
  end
end

function M.OnSendSuccess()
  local db = ns.DB.Get()
  local queue = db and db.mailQueue
  local entry = queue and queue[1]
  if type(entry) ~= "table" then return end
  table.remove(queue, 1)
  local report = entry.reportID and db.reports and db.reports[entry.reportID]
  if type(report) == "table" then
    report.mailPrepared = true
    report.claimMailSent = true
    ns.Events.Emit("BOUNTY_CHANGED", report)
  end
  M.PruneQueue()
  local nextEntry = queue[1]
  if type(nextEntry) == "table" and MailFrame and MailFrame.IsShown and MailFrame:IsShown() then
    local function fillNext()
      if MailFrame and MailFrame.IsShown and MailFrame:IsShown() and M.Prefill(nextEntry) then
        ns.Util.Print(string.format("Prepared next claim mail for %s.", tostring(nextEntry.name)))
      end
    end
    if C_Timer and type(C_Timer.After) == "function" then
      C_Timer.After(0.1, fillNext)
    else
      fillNext()
    end
  end
end

local scanQueued = false
function M.QueueScan()
  if scanQueued then return end
  if not (C_Timer and type(C_Timer.After) == "function") then return M.ScanInbox() end
  scanQueued = true
  C_Timer.After(0.15, function()
    scanQueued = false
    M.ScanInbox()
  end)
end

function M.ScanInbox()
  if not GetInboxNumItems or not GetInboxHeaderInfo then return 0 end
  if ns.Payments and ns.Payments.HasInboxCandidates and not ns.Payments.HasInboxCandidates() then return 0 end
  local count = ns.Util.Unsecret(GetInboxNumItems(), "number") or 0
  local matched = 0
  for index = 1, count do
    local _, _, sender, subject, money, cod, daysLeft, hasItem = GetInboxHeaderInfo(index)
    sender = ns.Util.Unsecret(sender, "string")
    subject = ns.Util.Unsecret(subject, "string")
    money = tonumber(ns.Util.Unsecret(money, "number")) or 0
    cod = tonumber(ns.Util.Unsecret(cod, "number")) or 0
    daysLeft = tonumber(ns.Util.Unsecret(daysLeft, "number"))
    hasItem = tonumber(ns.Util.Unsecret(hasItem, "number")) or 0
    if sender and cod <= 0 then
      local isBountySubject = type(subject) == "string" and subject:find("Kenshokin bounty", 1, true) ~= nil
      if isBountySubject or money > 0 or hasItem > 0 then
        ns.Events.Emit("MAIL_MATCH", sender, subject or "", money, index, hasItem, daysLeft)
        matched = matched + 1
      end
    end
  end
  return matched
end
