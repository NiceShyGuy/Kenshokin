local _, ns = ...

ns.Dunning = {}
local D = ns.Dunning
local DAY = 86400

local function obligated(report)
  return report.payoutObligation == true and ns.Bounties and ns.Bounties.HasReward(report)
end

function D.OnClaim(report)
  if type(report) ~= "table" or report.dunningHeld then return end
  if not (ns.Bounties and ns.Bounties.HasReward(report)) then return end
  if not ns.Util.SameCharacter(report.hunter, ns.Util.PlayerName()) then return end
  if report.posterKey and report.hunterKey and report.posterKey == report.hunterKey then return end
  local poster = ns.Util.SafeName(report.poster)
  if not poster or poster == "Unknown" or ns.Util.SameCharacter(poster, ns.Util.PlayerName()) then return end
  if not ns.Mail or not ns.Mail.Queue then return end
  local body = ns.Mail.ClaimBody and ns.Mail.ClaimBody(report) or nil
  if ns.Mail.Queue(poster, ns.Mail.Subject(report.id), 0, report.id, "claim", body) then
    report.notifiedAt = report.notifiedAt or {}
    report.notifiedAt.channel = ns.Util.Now()
    report.notifiedAt.mail = ns.Util.Now()
    report.noticeDelivered = true
  end
end

function D.Clear(report)
  local ban = report and ns.DB.Get().bans[report.posterKey]
  if ban and ban.bountyID == report.id then ns.DB.Get().bans[report.posterKey] = nil end
  if report then report.dunned = nil end
end

function D.Tick()
  local now = ns.Util.Now()
  local due = {}
  for _, report in pairs(ns.DB.Get().reports) do
    if report.state == "dispute" and report.disputeUntil and now >= report.disputeUntil then
      report.state = "claimed"
    end
    if ns.Bounties.HasReward(report) and report.state == "claimed" and report.claimedAt then
      if not (report.disputeUntil and now < report.disputeUntil) and now - report.claimedAt >= 7 * DAY then
        due[#due + 1] = report
      end
    end
    if report.state == "paid" then D.Clear(report) end
  end
  for _, report in ipairs(due) do
    if obligated(report) and report.posterKey then
      local bans = ns.DB.Get().bans
      local ban = bans[report.posterKey] or { strikes = 0 }
      ban.since = ban.since or now
      ban.reason = "unpaid"
      ban.bountyID = report.id
      ban.amount = report.reward and report.reward.amount or 0
      ban.notifiedAt = report.notifiedAt
      ban.strikes = (ban.strikes or 0) + 1
      ban.name = report.poster
      bans[report.posterKey] = ban
      ns.Events.Emit("PAYOUT_OVERDUE", report)
    end
    ns.Bounties.Delete(report.id)
  end
end

function D.Init()
  if D.frame then return end
  D.frame = CreateFrame("Frame")
  D.frame:SetScript("OnUpdate", function(_, elapsed)
    D.elapsed = (D.elapsed or 0) + elapsed
    if D.elapsed >= 60 then D.elapsed = 0; D.Tick() end
  end)
end
