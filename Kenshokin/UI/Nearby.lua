local _, ns = ...

ns.Nearby = {}
local N = ns.Nearby

local LIVE_TTL = 60
local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
}

local live = {}
local frame, titleText, warnBanner, listBtn, clearBtn, closeBtn
local dirArrow, dirText
local statsFrame, statsSearch, statsRows, statsSort, statsAsc = nil, nil, {}, "lastSeen", false
local rows = {}
local lastTargetingName, lastLossAt = nil, 0
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

local function skin(f, bg, border)
  f:SetBackdrop(BACKDROP)
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  f:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
end

local function ago(epoch)
  if type(epoch) ~= "number" or epoch <= 0 then return "-" end
  local d = math.max(0, ns.Util.Now() - epoch)
  if d < 60 then return d .. "s" end
  if d < 3600 then return math.floor(d / 60) .. "m" end
  if d < 86400 then return math.floor(d / 3600) .. "h" end
  return math.floor(d / 86400) .. "d"
end

-- The same fallback chain Spy uses: full name, hyphenated name, first name alone.
local function targetMacro(fullName)
  local name = tostring(fullName or "")
  if name == "" then return "/targetexact nil" end
  local first = name:match("^([^%s]+)%s+.+$")
  if not first then return "/targetexact " .. name end
  return table.concat({
    "/cleartarget",
    "/targetexact " .. name,
    "/targetexact [noexists] " .. (name:gsub("%s+", "-")),
    "/targetexact [noexists] " .. first,
    "/target [noexists] " .. name,
  }, "\n")
end

local function plateUnit(plate)
  local unit = plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
  if type(unit) ~= "string" or ns.Util.IsSecret(unit) then return nil end
  return unit
end

-- Points the arrow at the enemy who is targeting you, following the nameplate on screen.
local function recentTargeter()
  local now = ns.Util.Now()
  for _, entry in pairs(live) do
    if entry.targetingMe and now - (entry.lastSeen or 0) <= LIVE_TTL then return true end
  end
  return false
end

local function platesShown()
  if type(GetCVarBool) ~= "function" then return true end
  local ok, on = pcall(GetCVarBool, "nameplateShowEnemies")
  return not ok or on ~= false
end

local function updateDirection()
  if not dirArrow or not frame or not frame:IsShown() then return end
  local plates = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates()
  if type(plates) ~= "table" then plates = {} end
  local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
  local uiScale = UIParent:GetEffectiveScale() or 1
  local best, bestScore, bestWanted
  for _, plate in ipairs(plates) do
    local unit = plateUnit(plate)
    if unit and plate:IsShown() and UnitExists(unit) and UnitIsPlayer(unit) and UnitIsEnemy("player", unit) then
      local targeting = UnitIsUnit(unit .. "target", "player")
      if not ns.Util.IsSecret(targeting) and targeting == true then
        local cx, cy = plate:GetCenter()
        if not ns.Util.IsSecret(cx) and not ns.Util.IsSecret(cy) and type(cx) == "number" and type(cy) == "number" then
          local factor = (plate:GetEffectiveScale() or 1) / uiScale
          local ux, uy = cx * factor - sw / 2, cy * factor - sh / 2
          local score = ux * ux + uy * uy
          local wanted = lastTargetingName ~= nil and ns.Util.FullUnitName(unit) == lastTargetingName
          if not best or (wanted and not bestWanted) or (wanted == bestWanted and score < bestScore) then
            best, bestScore, bestWanted = { dx = ux, dy = math.max(0, uy) }, score, wanted
          end
        end
      end
    end
  end
  if not best then
    if platesShown() and recentTargeter() then
      dirArrow:SetRotation(math.pi)
      dirText:SetText("Behind")
      dirArrow:Show()
      dirText:Show()
    else
      dirArrow:Hide()
      dirText:Hide()
    end
    return
  end
  local bearing = atan2(best.dx, best.dy)
  dirArrow:SetRotation(-bearing)
  local deg = math.deg(bearing)
  local word = "Ahead"
  if math.abs(deg) >= 157.5 then word = "Behind"
  elseif deg >= 22.5 then word = "Right"
  elseif deg <= -22.5 then word = "Left" end
  dirText:SetText(word)
  dirArrow:Show()
  dirText:Show()
end

local function storeSighting(info, winDelta, lossDelta)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return end
  db.enemySightings = db.enemySightings or {}
  local prev = db.enemySightings[info.key] or {}
  db.enemySightings[info.key] = {
    key = info.key,
    name = info.name or prev.name,
    class = info.class or prev.class,
    level = info.level or prev.level,
    zone = info.zone or prev.zone,
    lastSeen = info.lastSeen or prev.lastSeen or ns.Util.Now(),
    wins = (tonumber(prev.wins) or 0) + (winDelta or 0),
    losses = (tonumber(prev.losses) or 0) + (lossDelta or 0),
  }
end

local bountyTargets, bountyTargetsAt = nil, 0
local function isBountyTarget(key)
  local now = GetTime and GetTime() or 0
  if not bountyTargets or now - bountyTargetsAt > 1 then
    bountyTargets, bountyTargetsAt = {}, now
    if ns.Bounties and ns.Bounties.List then
      for _, report in ipairs(ns.Bounties.List()) do bountyTargets[report.targetKey] = true end
    end
  end
  return bountyTargets[key] == true
end

ns.Events.On("BOUNTY_CHANGED", function() bountyTargets = nil end)

local function markSkullIfBounty(unit, key)
  if not isBountyTarget(key) then return end
  if not SetRaidTarget or not GetRaidTargetIndex then return end
  local okIdx, current = pcall(GetRaidTargetIndex, unit)
  if okIdx and current == 8 then return end
  local inGroup = IsInGroup and IsInGroup()
  if not inGroup or (UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) then
    pcall(SetRaidTarget, unit, 8)
  end
end

local function refreshStats()
  if not statsFrame or not statsFrame:IsShown() then return end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local sightings = db and db.enemySightings or {}
  local q = statsSearch and (statsSearch:GetText() or ""):lower() or ""
  local list = {}
  for key, entry in pairs(sightings) do
    if type(entry) == "table" and entry.name then
      local matchQ = q == "" or entry.name:lower():find(q, 1, true) or tostring(entry.zone or ""):lower():find(q, 1, true)
      if matchQ then
        local bounty = ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key) or false
        list[#list + 1] = {
          key = key,
          name = entry.name,
          level = tonumber(entry.level) or 0,
          class = entry.class or "-",
          wins = tonumber(entry.wins) or 0,
          losses = tonumber(entry.losses) or 0,
          zone = entry.zone or "-",
          lastSeen = tonumber(entry.lastSeen) or 0,
          bounty = bounty,
        }
      end
    end
  end
  table.sort(list, function(a, b)
    local va, vb = a[statsSort], b[statsSort]
    if va == vb then return a.name < b.name end
    if statsAsc then return va < vb else return va > vb end
  end)

  local maxRows = math.min(#list, 14)
  for i = 1, maxRows do
    local item = list[i]
    local r = statsRows[i]
    if not r then
      r = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
      r:SetHeight(20)
      r:SetPoint("TOPLEFT", 10, -78 - (i - 1) * 21)
      r:SetPoint("TOPRIGHT", -10, -78 - (i - 1) * 21)
      r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      r.skull = r:CreateTexture(nil, "OVERLAY")
      r.skull:SetSize(12, 12)
      r.skull:SetPoint("LEFT", 4, 0)
      r.skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
      local function col(x, w, align)
        local fs = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        fs:SetPoint("LEFT", x, 0)
        fs:SetWidth(w)
        fs:SetJustifyH(align or "LEFT")
        return fs
      end
      r.name = col(20, 125)
      r.lvl = col(150, 32, "CENTER")
      r.cls = col(186, 68)
      r.wins = col(258, 38, "CENTER")
      r.losses = col(300, 44, "CENTER")
      r.zone = col(348, 128)
      r.seen = col(480, 50, "RIGHT")
      statsRows[i] = r
    end
    local bg = item.bounty and { 0.22, 0.16, 0.05, 0.95 } or ((i % 2 == 1) and { 0.07, 0.08, 0.10, 0.9 } or { 0.09, 0.10, 0.13, 0.9 })
    skin(r, bg, item.bounty and { 0.95, 0.72, 0.22, 1 } or { 0.20, 0.23, 0.30, 0.9 })
    r.skull:SetShown(item.bounty == true)
    r.itemName = item.name
    r.name:SetText(item.name)
    r.lvl:SetText(item.level > 0 and tostring(item.level) or "-")
    r.cls:SetText(item.class)
    r.wins:SetText(tostring(item.wins))
    r.losses:SetText(tostring(item.losses))
    r.zone:SetText(item.zone)
    r.seen:SetText(ago(item.lastSeen))
    r:SetScript("OnClick", function(self, button)
      if button == "RightButton" and ns.MainWindow then
        ns.MainWindow.Prefill(self.itemName)
        ns.MainWindow.ShowTab(4)
      end
    end)

    r:Show()
  end
  for i = maxRows + 1, #statsRows do statsRows[i]:Hide() end
end

local function ensureStatsFrame()
  if statsFrame then return statsFrame end
  statsFrame = CreateFrame("Frame", "KenshokinStatsFrame", UIParent, "BackdropTemplate")
  statsFrame:SetSize(560, 384)
  statsFrame:SetPoint("CENTER")
  statsFrame:SetFrameStrata("DIALOG")
  statsFrame:SetClampedToScreen(true)
  statsFrame:SetMovable(true)
  statsFrame:EnableMouse(true)
  statsFrame:RegisterForDrag("LeftButton")
  statsFrame:SetScript("OnDragStart", statsFrame.StartMoving)
  statsFrame:SetScript("OnDragStop", statsFrame.StopMovingOrSizing)
  skin(statsFrame, { 0.045, 0.052, 0.070, 0.97 }, { 0.62, 0.46, 0.16, 0.95 })
  statsFrame:Hide()
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "KenshokinStatsFrame") end

  local title = statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetTextColor(0.95, 0.72, 0.22)
  title:SetText("Enemy Statistics (Right-click to post bounty)")

  local xBtn = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
  xBtn:SetSize(20, 20)
  xBtn:SetPoint("TOPRIGHT", -8, -8)
  skin(xBtn, { 0.12, 0.14, 0.18, 1 }, { 0.30, 0.34, 0.42, 1 })
  xBtn.t = xBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  xBtn.t:SetPoint("CENTER")
  xBtn.t:SetText("X")
  xBtn:SetScript("OnClick", function() statsFrame:Hide() end)

  local clr = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
  clr:SetSize(50, 20)
  clr:SetPoint("RIGHT", xBtn, "LEFT", -6, 0)
  skin(clr, { 0.12, 0.14, 0.18, 1 }, { 0.30, 0.34, 0.42, 1 })
  clr.t = clr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  clr.t:SetPoint("CENTER")
  clr.t:SetText("Clear")
  clr:SetScript("OnClick", function()
    if ns.DB and ns.DB.Get() then ns.DB.Get().enemySightings = {} end
    refreshStats()
  end)

  local searchBox = CreateFrame("Frame", nil, statsFrame, "BackdropTemplate")
  searchBox:SetSize(220, 22)
  searchBox:SetPoint("TOPLEFT", 12, -32)
  skin(searchBox, { 0.03, 0.036, 0.05, 1 }, { 0.22, 0.25, 0.32, 0.9 })
  statsSearch = CreateFrame("EditBox", nil, searchBox)
  statsSearch:SetPoint("TOPLEFT", 6, -3)
  statsSearch:SetPoint("BOTTOMRIGHT", -6, 3)
  statsSearch:SetFontObject(GameFontHighlightSmall)
  statsSearch:SetAutoFocus(false)
  statsSearch:SetScript("OnEscapePressed", statsSearch.ClearFocus)
  statsSearch:SetScript("OnTextChanged", refreshStats)

  local cols = {
    { key = "name", label = "Name", x = 30, w = 125 },
    { key = "level", label = "Lvl", x = 160, w = 32 },
    { key = "class", label = "Class", x = 196, w = 68 },
    { key = "wins", label = "Win", x = 268, w = 38 },
    { key = "losses", label = "Loss", x = 310, w = 44 },
    { key = "zone", label = "Zone", x = 358, w = 128 },
    { key = "lastSeen", label = "Seen", x = 490, w = 50 },
  }
  for _, c in ipairs(cols) do
    local hb = CreateFrame("Button", nil, statsFrame)
    hb:SetSize(c.w, 16)
    hb:SetPoint("TOPLEFT", c.x, -58)
    hb.t = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hb.t:SetPoint("LEFT")
    hb.t:SetText(c.label)
    hb.t:SetTextColor(0.95, 0.72, 0.22)
    hb:SetScript("OnClick", function()
      if statsSort == c.key then statsAsc = not statsAsc else statsSort, statsAsc = c.key, false end
      refreshStats()
    end)
  end
  return statsFrame
end

function N.ToggleStats()
  local f = ensureStatsFrame()
  if f:IsShown() then f:Hide() else f:Show(); refreshStats() end
end

local refreshPending = false
local function queueRefresh()
  if refreshPending or not C_Timer or not C_Timer.After then return end
  refreshPending = true
  C_Timer.After(0.05, function()
    refreshPending = false
    N.Refresh()
  end)
end

local function scanUnit(unit)
  if not UnitExists or not UnitExists(unit) or not UnitIsPlayer or not UnitIsPlayer(unit) then return end
  if UnitIsEnemy and not UnitIsEnemy("player", unit) then return end
  local name = ns.Util.FullUnitName(unit)
  local key = name and ns.Util.NameKey(name)
  if not key then return end
  local now = ns.Util.Now()
  local _, class = UnitClass and UnitClass(unit) or nil
  local level = UnitLevel and UnitLevel(unit) or 0
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local isTargeting = UnitIsUnit and UnitIsUnit(unit .. "target", "player")
  local targetingMe = not ns.Util.IsSecret(isTargeting) and isTargeting == true

  local prev = live[key]
  local entry = {
    key = key, name = name, class = class, level = level, zone = zone,
    lastSeen = now, targetingMe = targetingMe,
  }
  live[key] = entry
  storeSighting(entry)
  markSkullIfBounty(unit, key)

  if targetingMe and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key) then
    lastTargetingName = name
    if warnBanner then
      warnBanner:SetText("TARGETING YOU: " .. name)
      warnBanner:Show()
    end
    if not prev or not prev.targetingMe or (now - (prev.warnedAt or 0)) >= 10 then
      entry.warnedAt = now
      local s = ns.DB.Get() and ns.DB.Get().settings
      if s and s.sound ~= false then
        if ns.SettingsUI and ns.SettingsUI.PlayAlertSound then
          ns.SettingsUI.PlayAlertSound()
        elseif PlaySound then
          pcall(PlaySound, 8959)
        end
      end
    end
  elseif lastTargetingName == name then
    lastTargetingName = nil
    if warnBanner then warnBanner:Hide() end
  end
  queueRefresh()
end

function N.IsEnabled()
  local s = ns.DB and ns.DB.Get and ns.DB.Get() and ns.DB.Get().settings
  return not s or s.nearby ~= false
end

function N.SetEnabled(enabled)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings then db.settings.nearby = enabled == true end
  if not frame then return end
  if InCombatLockdown and InCombatLockdown() then
    frame.pendingEnabled = enabled == true
    return
  end
  frame.pendingEnabled = nil
  if enabled then frame:Show(); N.Refresh() else frame:Hide() end
end

local function levelDifficultyHex(level)
  local lvl = tonumber(level) or 0
  if lvl <= 0 then return "ffff1a1a", "??" end
  local c
  if type(_G.GetQuestDifficultyColor) == "function" then
    local ok, res = pcall(_G.GetQuestDifficultyColor, lvl)
    if ok and type(res) == "table" and res.r then c = res end
  elseif type(_G.GetCreatureDifficultyColor) == "function" then
    local ok, res = pcall(_G.GetCreatureDifficultyColor, lvl)
    if ok and type(res) == "table" and res.r then c = res end
  end
  if not c then
    local me = (_G.UnitLevel and _G.UnitLevel("player")) or 60
    local diff = lvl - me
    local green = (type(_G.GetQuestGreenRange) == "function" and _G.GetQuestGreenRange()) or 7
    if diff >= 5 then c = { r = 1.0, g = 0.1, b = 0.1 }
    elseif diff >= 3 then c = { r = 1.0, g = 0.5, b = 0.25 }
    elseif diff >= -2 then c = { r = 1.0, g = 1.0, b = 0.0 }
    elseif diff >= -green then c = { r = 0.25, g = 0.75, b = 0.25 }
    else c = { r = 0.5, g = 0.5, b = 0.5 } end
  end
  local hex = string.format("ff%02x%02x%02x", math.floor((c.r or 1) * 255), math.floor((c.g or 1) * 255), math.floor((c.b or 1) * 255))
  return hex, tostring(lvl)
end

function N.Refresh()
  if not frame or not frame:IsShown() then return end
  local now = ns.Util.Now()
  local list, targetingCount, bounties = {}, 0, {}
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local sightings = db and db.enemySightings or {}
  if ns.Bounties and ns.Bounties.List then
    for _, report in ipairs(ns.Bounties.List()) do bounties[report.targetKey] = true end
  end
  for key, entry in pairs(live) do
    if now - (entry.lastSeen or 0) <= LIVE_TTL then
      local bounty = bounties[key] == true
      if entry.targetingMe then targetingCount = targetingCount + 1 end
      local rec = sightings[key]
      list[#list + 1] = {
        key = key, name = entry.name, class = entry.class, level = entry.level,
        zone = entry.zone, lastSeen = entry.lastSeen, bounty = bounty,
        targetingMe = entry.targetingMe,
        wins = rec and tonumber(rec.wins) or 0,
        losses = rec and tonumber(rec.losses) or 0,
      }
    else
      live[key] = nil
    end
  end

  table.sort(list, function(a, b)
    local ab, bb = a.bounty == true, b.bounty == true
    if ab ~= bb then return ab end
    if a.targetingMe ~= b.targetingMe then return a.targetingMe end
    if (a.lastSeen or 0) ~= (b.lastSeen or 0) then return (a.lastSeen or 0) > (b.lastSeen or 0) end
    return a.name < b.name
  end)

  if targetingCount == 0 then warnBanner:Hide() end
  titleText:SetText(string.format("Nearby (%d)", #list))

  -- Secure rows: their macro can only be rewritten out of combat, so the list keeps the
  -- names it had when combat started (as Spy does) rather than show a row that targets
  -- someone else.
  if not (InCombatLockdown and InCombatLockdown()) then
    local maxRows = math.min(#list, 12)
    for i = 1, maxRows do
      local item = list[i]
      local r = rows[i]
      if not r then
        r = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate,BackdropTemplate")
        r:SetHeight(16)
        r:SetPoint("TOPLEFT", 4, -22 - (i - 1) * 18)
        r:SetPoint("TOPRIGHT", -4, -22 - (i - 1) * 18)
        r:RegisterForClicks("AnyDown", "AnyUp")
        r:SetAttribute("type1", "macro")
        r:SetAttribute("macrotext", "/targetexact nil")
        r:SetScript("PreClick", function(self, mouse, down)
          if mouse == "LeftButton" then
            if not (InCombatLockdown and InCombatLockdown()) and self.targetName then
              local macro = targetMacro(self.targetName)
              if self:GetAttribute("macrotext") ~= macro then self:SetAttribute("macrotext", macro) end
            end
          elseif mouse == "RightButton" and down and self.targetName and ns.MainWindow then
            ns.MainWindow.Prefill(self.targetName)
            ns.MainWindow.ShowTab(4)
          end
        end)
        r:SetScript("OnEnter", function(self)
          if not self.targetName then return end
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(self.targetName, 1, 1, 1)
          GameTooltip:AddLine("Left-click: target", 0.7, 0.7, 0.7)
          GameTooltip:AddLine("Right-click: post bounty", 0.7, 0.7, 0.7)
          GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.skull = r:CreateTexture(nil, "OVERLAY")
        r.skull:SetSize(12, 12)
        r.skull:SetPoint("LEFT", 2, 0)
        r.skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
        r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", 16, 0)
        r.text:SetPoint("RIGHT", -4, 0)
        r.text:SetJustifyH("LEFT")
        rows[i] = r
      end
      local cc = item.class and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[item.class]
      local bg = cc and { (cc.r or 0.5) * 0.28, (cc.g or 0.5) * 0.28, (cc.b or 0.5) * 0.28, 0.92 }
        or (item.targetingMe and { 0.36, 0.08, 0.08, 0.95 } or item.bounty and { 0.22, 0.16, 0.05, 0.95 } or { 0.08, 0.09, 0.12, 0.90 })
      local br = item.targetingMe and { 0.92, 0.22, 0.22, 1 } or item.bounty and { 0.95, 0.72, 0.22, 1 } or (cc and { (cc.r or 0.5) * 0.6, (cc.g or 0.5) * 0.6, (cc.b or 0.5) * 0.6, 0.9 } or { 0.20, 0.23, 0.30, 0.90 })
      skin(r, bg, br)
      r.skull:SetShown(item.bounty == true)
      r.text:SetPoint("LEFT", item.bounty and 16 or 4, 0)
      local hex, lvlText = levelDifficultyHex(item.level)
      r.text:SetText(string.format("|c%s(%s)|r %s", hex, lvlText, item.name))
      r.targetName = item.name
      local macro = targetMacro(item.name)
      if r:GetAttribute("macrotext") ~= macro then r:SetAttribute("macrotext", macro) end
      r:Show()
    end
    for i = maxRows + 1, #rows do rows[i]:Hide() end
    frame:SetHeight(math.max(34, 24 + maxRows * 18 + (warnBanner:IsShown() and 14 or 0)))
  end
  refreshStats()
end

local function makeHeaderBtn(label, xOffset, fn)
  local b = CreateFrame("Button", nil, frame, "BackdropTemplate")
  b:SetSize(16, 14)
  b:SetPoint("TOPRIGHT", xOffset, -4)
  skin(b, { 0.10, 0.12, 0.16, 0.95 }, { 0.30, 0.34, 0.42, 1 })
  b.t = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.t:SetPoint("CENTER")
  b.t:SetText(label)
  b:SetScript("OnClick", fn)
  return b
end

local function savePos()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db or not frame then return end
  local left, top = frame:GetLeft(), frame:GetTop()
  if left and top then
    db.settings = db.settings or {}
    db.settings.nearbyPos = { left = left, top = top }
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
end

local function restorePos()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local pos = db and db.settings and db.settings.nearbyPos
  frame:ClearAllPoints()
  if type(pos) == "table" and type(pos.left) == "number" and type(pos.top) == "number" then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
  else
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -220)
  end
end

function N.Init()
  if frame then
    N.SetEnabled(N.IsEnabled())
    return true
  end
  frame = CreateFrame("Frame", "KenshokinNearbyFrame", UIParent, "BackdropTemplate")
  frame:SetSize(188, 34)
  restorePos()
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:EnableMouse(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", function(self)
    if not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
  end)
  frame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    savePos()
  end)
  skin(frame, { 0.045, 0.052, 0.070, 0.92 }, { 0.62, 0.46, 0.16, 0.90 })

  titleText = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  titleText:SetPoint("TOPLEFT", 6, -5)
  titleText:SetTextColor(0.95, 0.72, 0.22)
  titleText:SetText("Nearby (0)")

  closeBtn = makeHeaderBtn("X", -4, function()
    N.SetEnabled(false)
    if ns.MainWindow and ns.MainWindow.Refresh then ns.MainWindow.Refresh() end
  end)
  clearBtn = makeHeaderBtn("C", -22, function()
    live = {}
    N.Refresh()
  end)
  listBtn = makeHeaderBtn("L", -40, N.ToggleStats)

  warnBanner = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  warnBanner:SetPoint("BOTTOMLEFT", 6, 3)
  warnBanner:SetPoint("BOTTOMRIGHT", -6, 3)
  warnBanner:SetTextColor(1, 0.25, 0.25)
  warnBanner:Hide()

  dirArrow = frame:CreateTexture(nil, "OVERLAY")
  dirArrow:SetSize(14, 12)
  dirArrow:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -60, -4)
  local okAtlas = false
  if dirArrow.SetAtlas then okAtlas = pcall(dirArrow.SetAtlas, dirArrow, "Navigation-Tracked-Arrow") end
  if not okAtlas then dirArrow:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up") end
  dirArrow:Hide()
  dirText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  dirText:SetPoint("RIGHT", dirArrow, "LEFT", -4, 0)
  dirText:SetTextColor(1, 0.35, 0.35)
  dirText:Hide()

  local watcher = CreateFrame("Frame")
  for _, ev in ipairs({ "NAME_PLATE_UNIT_ADDED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_TARGET", "PLAYER_DEAD", "PLAYER_REGEN_ENABLED" }) do
    watcher:RegisterEvent(ev)
  end
  pcall(watcher.RegisterEvent, watcher, "PARTY_KILL")
  watcher:SetScript("OnEvent", function(_, event, a, b)
    if event == "PLAYER_TARGET_CHANGED" then scanUnit("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then scanUnit("mouseover")
    elseif event == "PARTY_KILL" then
      if ns.Util.IsSecret(a) or ns.Util.IsSecret(b) then return end
      local me = UnitGUID and UnitGUID("player")
      local pet = UnitGUID and UnitGUID("pet")
      if me and (a == me or (pet and a == pet)) and b then
        local key, fullName = ns.Util.KeyFromGUID(b)
        if key then storeSighting({ key = key, name = fullName or key, lastSeen = ns.Util.Now() }, 1, 0); N.Refresh() end
      elseif me and b == me and a then
        local key, fullName = ns.Util.KeyFromGUID(a)
        if key then lastLossAt = ns.Util.Now(); storeSighting({ key = key, name = fullName or key, lastSeen = lastLossAt }, 0, 1); N.Refresh() end
      end
    elseif event == "PLAYER_DEAD" then
      local now = ns.Util.Now()
      if now - lastLossAt >= 3 then
        for _, entry in pairs(live) do
          if entry.targetingMe and now - (entry.lastSeen or 0) <= 15 then
            storeSighting(entry, 0, 1)
          end
        end
        lastLossAt = now
        N.Refresh()
      end
    elseif event == "PLAYER_REGEN_ENABLED" then
      if frame.pendingEnabled ~= nil then
        local on = frame.pendingEnabled
        frame.pendingEnabled = nil
        if on then frame:Show() else frame:Hide() end
      end
      N.Refresh()
    elseif a then scanUnit(a) end
  end)
  watcher:SetScript("OnUpdate", function(self, elapsed)
    elapsed = elapsed or 0
    self.dirT = (self.dirT or 0) + elapsed
    if self.dirT >= 0.1 then
      self.dirT = 0
      if dirArrow then pcall(updateDirection) end
    end
    self.t = (self.t or 0) + elapsed
    if self.t >= 5 then
      self.t = 0
      N.Refresh()
    end
  end)

  N.SetEnabled(N.IsEnabled())
  return true
end
