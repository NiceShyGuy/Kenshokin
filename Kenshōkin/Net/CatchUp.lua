local _, ns = ...

ns.CatchUp = {}
local C = ns.CatchUp
local MAX_RECORDS = 50

local function bounds(since)
  local newest, oldest, count = 0, 0, 0
  for _, report in ipairs(ns.Bounties.List()) do
    if (report.created or 0) >= since then
      count = count + 1
      newest = math.max(newest, report.created or 0)
      oldest = oldest == 0 and report.created or math.min(oldest, report.created or oldest)
    end
  end
  return math.min(count, MAX_RECORDS), newest, oldest
end

function C.Offer(target, since)
  since = tonumber(since) or 0
  local count, newest, oldest = bounds(since)
  return ns.Transport.Send("OFFER", { count, newest, oldest }, target, true)
end

function C.Send(target, since)
  if not target then return 0 end
  since = tonumber(since) or 0
  C.Offer(target, since)
  local sent = 0
  for _, report in ipairs(ns.Bounties.List()) do
    if (report.created or 0) >= since and sent < MAX_RECORDS then
      local fields = ns.Bounties.Fields(report)
      if fields and ns.Transport.Send("BOUNTY", fields, target, true) then sent = sent + 1 end
    end
  end
  return sent
end
