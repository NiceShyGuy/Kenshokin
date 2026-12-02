local _, ns = ...

ns.Tooltip = {}

local function lineFor(unit)
  if not unit or not UnitIsPlayer or not UnitIsPlayer(unit) or not UnitName then return nil end
  local name = ns.Util.SafeName(UnitName(unit))
  local key = name and ns.Util.NameKey(name)
  if not key or not ns.DB.Get() then return nil end
  local target = ns.Targets.Get(key)
  local beri = target and target.beri or 0
  local wanted = ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key)
  if beri <= 0 and not wanted then return nil end
  local gold = 0
  for _, report in ipairs(ns.Bounties.List()) do
    local reward = report.reward or {}
    if report.targetKey == key and reward.kind == "gold" and report.verified and report.payoutObligation then
      gold = gold + (tonumber(reward.amount) or 0)
    end
  end
  local layer = ns.Layer and ns.Layer.Current and select(1, ns.Layer.Current()) or "Layer unknown"
  return string.format("Kenshokin: %s · %d Beri · %s", ns.Util.CopperToGold(gold), beri, layer or "Layer unknown")
end

function ns.Tooltip.Init()
  if ns.Tooltip.hooked or not GameTooltip or not GameTooltip.HookScript then return end
  local ok = pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip)
    local unit = tip.GetUnit and select(2, tip:GetUnit())
    local text = lineFor(unit)
    if not text then return end
    tip:AddLine(text, 1, 0.82, 0)
  end)
  ns.Tooltip.hooked = ok
end
