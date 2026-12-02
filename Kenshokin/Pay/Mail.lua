local _, ns = ...

ns.Mail = {}
local M = ns.Mail

function M.Subject(reportID)
  return ("Kenshokin bounty %s"):format(tostring(reportID or ""):sub(1, 64))
end

function M.Queue(name, subject, copper, reportID, kind, body)
  local db = ns.DB.Get()
  name = ns.Util.SafeName(name)
  if not db or not name then return false end
  db.mailQueue[#db.mailQueue + 1] = {
    name = name, subject = tostring(subject or M.Subject(reportID)):sub(1, 100),
    copper = math.max(0, math.floor(tonumber(copper) or 0)), reportID = reportID, kind = kind or "pay",
    body = body,
    queuedAt = ns.Util.Now(),
  }
  return true
end

function M.Prefill(entry)
  entry = entry or (ns.DB.Get() and ns.DB.Get().mailQueue[1])
  if type(entry) ~= "table" then return false, "Nothing is queued." end
  if InCombatLockdown and InCombatLockdown() then return false, "Leave combat first." end
  if not MailFrame or not MailFrame.IsShown or not MailFrame:IsShown() then
    return false, "Mail queued. It will be ready next time you visit a mailbox."
  end
  if not SendMailNameEditBox or not SendMailSubjectEditBox then return false, "Mailbox fields are unavailable." end
  SendMailNameEditBox:SetText(entry.name)
  SendMailSubjectEditBox:SetText(entry.subject)
  if SendMailBodyEditBox and entry.body then SendMailBodyEditBox:SetText(entry.body) end
  if MoneyInputFrame_SetCopper and SendMailMoney then MoneyInputFrame_SetCopper(SendMailMoney, entry.copper or 0) end
  entry.prefilledAt = ns.Util.Now()
  return true
end

function M.OnShow()
  local ok, err = M.Prefill()
  if not ok and err then print("Kenshokin: " .. err) end
end

function M.OnSendSuccess()
  local entry = ns.DB.Get() and ns.DB.Get().mailQueue[1]
  if entry then entry.sendAttemptedAt = ns.Util.Now() end
end

function M.ScanInbox()
  if not GetInboxNumItems or not GetInboxHeaderInfo then return end
  local count = GetInboxNumItems()
  for index = 1, count or 0 do
    local _, _, sender, subject, money = GetInboxHeaderInfo(index)
    if type(subject) == "string" and subject:find("Kenshokin bounty", 1, true) then
      ns.Events.Emit("MAIL_MATCH", sender, subject, money, index)
    end
  end
end
