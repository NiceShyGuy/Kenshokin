local _, ns = ...

ns.Theme = {}
local T = ns.Theme

function T.Reward(report)
  local reward = report and report.reward or {}
  local text
  if reward.kind == "gold" then
    local formatted = ns.Util.CopperToGold(reward.amount)
    text = (formatted ~= "" and formatted) or "no reward"
  elseif reward.kind == "item" then text = "item " .. tostring(reward.itemID)
  else text = "no reward" end
  return text
end

function T.Trust(report)
  if not report then return "unknown" end
  if ns.BlacklistUI and ns.BlacklistUI.Warned and ns.BlacklistUI.Warned(report.poster) then return "untrusted" end
  if ns.BlacklistUI and ns.BlacklistUI.Contains(report.poster) then return "untrusted" end
  if report.verified then return "verified" end
  return "unverified"
end
