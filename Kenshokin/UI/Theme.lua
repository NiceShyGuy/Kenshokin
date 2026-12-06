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

-- Client text size / UI scale ------------------------------------------------
-- The client exposes the Accessibility "Font Size" setting as the userFontScale
-- CVar (0.8571 = small .. 2.0 = gigantic); TextSizeManager expands the same
-- value into font heights. Top-level addon windows scale by that factor so the
-- layout keeps the same proportions as the text, and are clamped so they still
-- fit on screen when the client UI scale is also large.

local function clientFontScale()
  local scale
  if _G.TextSizeManager and type(_G.TextSizeManager.GetScale) == "function" then
    local ok, value = pcall(_G.TextSizeManager.GetScale, _G.TextSizeManager)
    if ok and type(value) == "number" and value > 0 then scale = value end
  end
  if not scale and _G.C_CVar and type(_G.C_CVar.GetCVar) == "function" then
    scale = tonumber(_G.C_CVar.GetCVar("userFontScale"))
  end
  if not scale and type(_G.GetCVar) == "function" then
    scale = tonumber(_G.GetCVar("userFontScale"))
  end
  if type(scale) ~= "number" or scale <= 0 then scale = 1 end
  return math.max(0.8, math.min(scale, 2))
end

local scaledFrames = {}

function T.ScaleFor(baseWidth, baseHeight)
  local width = (_G.UIParent and _G.UIParent.GetWidth and _G.UIParent:GetWidth()) or 1920
  local height = (_G.UIParent and _G.UIParent.GetHeight and _G.UIParent:GetHeight()) or 1080
  if type(width) ~= "number" or width <= 0 then width = 1920 end
  if type(height) ~= "number" or height <= 0 then height = 1080 end
  local fit = math.min((width * 0.94) / math.max(1, baseWidth), (height * 0.94) / math.max(1, baseHeight))
  return math.max(0.6, math.min(clientFontScale(), fit))
end

function T.RefreshFrame(frame)
  local info = scaledFrames[frame]
  if not info or not frame.SetScale then return end
  local scale = T.ScaleFor(info.w, info.h)
  if math.abs((frame:GetScale() or 1) - scale) > 0.001 then frame:SetScale(scale) end
end

function T.ScaleFrame(frame, baseWidth, baseHeight)
  if not frame or not frame.SetScale then return frame end
  scaledFrames[frame] = { w = baseWidth or 1, h = baseHeight or 1 }
  T.RefreshFrame(frame)
  return frame
end

function T.RefreshScale()
  for frame in pairs(scaledFrames) do T.RefreshFrame(frame) end
end

local scaleWatcher = CreateFrame("Frame")
scaleWatcher:RegisterEvent("UI_SCALE_CHANGED")
scaleWatcher:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaleWatcher:RegisterEvent("PLAYER_LOGIN")
scaleWatcher:SetScript("OnEvent", function() T.RefreshScale() end)

if _G.CVarCallbackRegistry and type(_G.CVarCallbackRegistry.RegisterCallback) == "function" then
  pcall(function()
    _G.CVarCallbackRegistry:RegisterCallback("userFontScale", function() T.RefreshScale() end)
  end)
end
if _G.EventRegistry and type(_G.EventRegistry.RegisterCallback) == "function" then
  pcall(function()
    _G.EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated", function() T.RefreshScale() end)
  end)
end
