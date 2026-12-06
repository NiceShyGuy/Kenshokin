local _, ns = ...

ns.Popup = { recent = {}, queue = {} }
local P = ns.Popup
local frame = CreateFrame("Frame", "KenshokinBountyPopup", UIParent, "BackdropTemplate")
frame:SetSize(420, 180)
ns.Theme.ScaleFrame(frame, 420, 180)
frame:SetPoint("TOP", UIParent, "TOP", 0, -80)
frame:SetFrameStrata("DIALOG")
frame:Hide()
frame:SetBackdrop({ bgFile = "Interface/Tooltips/UI-Tooltip-Background", edgeFile = "Interface/Tooltips/UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
frame:SetBackdropColor(0.05, 0.04, 0.03, 0.94)
frame:SetMovable(true)
frame:EnableMouse(true)
frame:RegisterForDrag("LeftButton")
frame.title = ns.Theme.Font(frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), 16)
frame.title:SetPoint("TOPLEFT", 16, -12)
frame.title:SetText("BOUNTY SPOTTED")
frame.body = ns.Theme.Font(frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 12)
frame.body:SetPoint("TOPLEFT", 16, -40)
frame.body:SetWidth(388)
frame.body:SetJustifyH("LEFT")
local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)
local function button(text, x, onClick)
  local widget = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
  widget:SetSize(120, 22)
  widget:SetPoint("BOTTOMLEFT", x, 12)
  widget:SetText(text)
  local fontString = widget.GetFontString and widget:GetFontString()
  if fontString then ns.Theme.Font(fontString, 12) end
  widget:SetScript("OnClick", onClick)
  return widget
end
button("Track", 16, function() if P.track then P.track() end end)
button("Copy", 146, function() if P.copy then P.copy() end end)
button("Open board", 276, function()
  if ns.MainWindow and ns.MainWindow.ShowTab then ns.MainWindow.ShowTab(1) end
  frame:Hide()
end)
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, relative, x, y = self:GetPoint(1)
  local db = ns.DB.Get()
  if db and point then db.settings.popupPos = { point = point, relative = relative, x = x, y = y } end
end)
frame:SetScript("OnEnter", function() frame.paused = true end)
frame:SetScript("OnLeave", function() frame.paused = false end)

local function restore()
  local pos = ns.DB.Get() and ns.DB.Get().settings.popupPos
  if type(pos) ~= "table" or not pos.point then return end
  frame:ClearAllPoints()
  frame:SetPoint(pos.point, UIParent, pos.relative or "CENTER", pos.x or 0, pos.y or 0)
end

local function playCue()
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  if settings.sound then
    if ns.SettingsUI and ns.SettingsUI.PlayAlertSound then
      ns.SettingsUI.PlayAlertSound()
    elseif PlaySound then
      pcall(PlaySound, 8959)
    end
  end
  if settings.flash and UIFrameFlash then pcall(UIFrameFlash, frame, 0.2, 0.2, 0.6, false, 0, 0) end
end

function P.Show()
  return
end

-- Legacy popup implementation retained but intentionally disconnected from bounty spotting.
local function showLegacy(target, sighting)
  return
end

local function unusedLegacyPopup(target, sighting)
  local settings = ns.DB.Get() and ns.DB.Get().settings
  if not target or not sighting or not settings or settings.popup == false then return end
  if InCombatLockdown and InCombatLockdown() then
    P.queue[#P.queue + 1] = { target, sighting }
    return
  end
  local now = ns.Util.Now()
  local recent = P.recent[target.key]
  if recent and now - recent.at < 60 then
    recent.count = recent.count + 1
    if frame.targetKey == target.key and frame:IsShown() then
      frame.body:SetText(frame.body:GetText() .. "\nSeen by " .. recent.count .. " hunters")
    end
    return
  end
  P.recent[target.key] = { at = now, count = 1 }
  restore()
  local reports = 0
  for _, report in ipairs(ns.Bounties.List()) do if report.targetKey == target.key then reports = reports + 1 end end
  local layer = (ns.Layer and ns.Layer.Current()) or "Layer unknown"
  local where = tostring(sighting.zoneName or target.zone or "Zone unknown") .. " · " .. tostring(layer)
  local coords = ""
  if sighting.x and sighting.y then coords = string.format("  %.1f, %.1f", sighting.x * 100, sighting.y * 100) end
  frame.targetKey = target.key
  frame.title:SetText("BOUNTY SPOTTED")
  frame.body:SetText(string.format("%s\n%d Beri · %d open\n%s%s\nSeen by %s", target.name or "Unknown", target.beri or 0, reports, where, coords, sighting.by or "you"))
  P.track = function()
    if C_Map and C_Map.SetUserWaypoint and sighting.mapID and sighting.x and sighting.y and CreateVector2D then
      pcall(C_Map.SetUserWaypoint, { uiMapID = sighting.mapID, position = CreateVector2D(sighting.x, sighting.y) })
    end
  end
  P.copy = function()
    local report = ns.Bounties.List()[1]
    for _, candidate in ipairs(ns.Bounties.List()) do
      if candidate.targetKey == target.key then report = candidate break end
    end
    if report then ns.Discord.Copy(ns.Discord.ClaimText(report)) end
  end
  frame.elapsed = 0
  frame.paused = false
  frame:Show()
  playCue()
end

frame:SetScript("OnUpdate", function(self, elapsed)
  if not self:IsShown() or self.paused then return end
  self.elapsed = (self.elapsed or 0) + elapsed
  if self.elapsed >= 12 then self:Hide() end
end)
ns.Events.On("BOUNTY_SPOTTED", P.Show)
ns.Events.On("PLAYER_REGEN_ENABLED", function()
  local nextPopup = table.remove(P.queue, 1)
  if nextPopup then P.Show(nextPopup[1], nextPopup[2]) end
end)
