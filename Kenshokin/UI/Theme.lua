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

function T.DifficultyColor(level)
  level = tonumber(level)
  if not level or level <= 0 then return 0.72, 0.74, 0.78 end
  if _G.GetQuestDifficultyColor then
    local ok, c = pcall(_G.GetQuestDifficultyColor, level)
    if ok and type(c) == "table" and c.r and c.g and c.b then
      return c.r, c.g, c.b
    end
  end
  local myLevel = (_G.UnitLevel and tonumber(_G.UnitLevel("player"))) or 60
  local diff = level - myLevel
  if diff >= 5 then return 1.0, 0.1, 0.1 end
  if diff >= 3 then return 1.0, 0.5, 0.25 end
  if diff >= -2 then return 1.0, 1.0, 0.0 end
  local gray = myLevel <= 5 and 0 or (myLevel <= 39 and (myLevel - math.floor(myLevel / 10) - 5) or (myLevel - math.floor(myLevel / 5) - 1))
  if level <= gray then return 0.5, 0.5, 0.5 end
  return 0.25, 0.75, 0.25
end

function T.LevelTag(level)
  level = tonumber(level)
  if not level or level <= 0 then return "" end
  local r, g, b = T.DifficultyColor(level)
  return string.format("|cff%02x%02x%02x[%d]|r ", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), level)
end

function T.Font(region, size, flags)
  if not region or not region.SetFont then return region end
  local path = STANDARD_TEXT_FONT or (GameFontNormal and select(1, GameFontNormal:GetFont())) or "Fonts\\FRIZQT__.TTF"
  region:SetFont(path, size or 12, flags or "")
  return region
end
