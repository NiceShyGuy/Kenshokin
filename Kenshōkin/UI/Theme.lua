local _, ns = ...

ns.Theme = {}
local T = ns.Theme

function T.Reward(report)
  local reward = report and report.reward or {}
  local text
  if reward.kind == "gold" then text = ns.Util.CopperToGold(reward.amount)
  elseif reward.kind == "item" then text = "item " .. tostring(reward.itemID)
  else text = "no reward" end
  if report and not report.verified and reward.kind == "gold" then text = "~" .. text end
  return text
end

function T.Trust(report)
  if not report then return "unknown" end
  if ns.BlacklistUI and ns.BlacklistUI.Warned and ns.BlacklistUI.Warned(report.poster) then return "untrusted" end
  if ns.BlacklistUI and ns.BlacklistUI.Contains(report.poster) then return "untrusted" end
  if report.verified then return "verified" end
  return "unverified"
end
