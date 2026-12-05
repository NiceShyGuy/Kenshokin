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
local listScroll, listChild, explicitHeight
local arrowFrame, arrowRing, arrowTex, arrowLabel
local testTracker = false
local statsFrame, statsSearch, statsRows, statsSort, statsAsc = nil, nil, {}, "lastSeen", false
local rows = {}
local lastTargetingName, lastLossAt = nil, 0
local atan2 = math.atan2 or function(y, x)
  if x > 0 then return math.atan(y / x) end
  if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
  if y > 0 then return math.pi / 2 end
  if y < 0 then return -math.pi / 2 end
  return 0
end
local mapGeometry, mapGeometryRetryAt = {}, {}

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

-- Finds recent enemies targeting the player from scanned unit tokens.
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

local ROLE_PRIORITY = {
  PRIEST = 1, PALADIN = 1, SHAMAN = 1, DRUID = 1,
  MAGE = 2, WARLOCK = 2, HUNTER = 2, ROGUE = 2,
  WARRIOR = 3,
}

local function targetUnit(unit)
  if not (UnitExists and UnitExists(unit)) then return nil end
  local name = (ns.Util and ns.Util.FullUnitName and ns.Util.FullUnitName(unit)) or (UnitName and UnitName(unit))
  if type(name) ~= "string" or name == "" then return nil end
  local class
  if UnitClass then
    local _, className = UnitClass(unit)
    class = className
  end
  local level = UnitLevel and tonumber(UnitLevel(unit)) or 0
  local isTargetingPlayer = UnitIsUnit and UnitIsUnit(unit .. "target", "player")
  return {
    name = name,
    level = level > 0 and level or nil,
    class = class,
    targetingMe = not ns.Util.IsSecret(isTargetingPlayer) and isTargetingPlayer == true,
    unit = unit,
  }
end

local function pickTargetingEnemy()
  if testTracker then return targetUnit("target") end
  local currentTarget = targetUnit("target")
  if currentTarget then return currentTarget end

  local now = ns.Util.Now()
  local best, bestPrio, bestSeen = nil, 99, -1
  for _, entry in pairs(live) do
    if entry.targetingMe and now - (entry.lastSeen or 0) <= LIVE_TTL then
      local prio = ROLE_PRIORITY[entry.class] or 2
      local seen = entry.lastSeen or 0
      if prio < bestPrio or (prio == bestPrio and seen > bestSeen) then
        best, bestPrio, bestSeen = entry, prio, seen
      end
    end
  end
  return best
end

local function getMapGeometry(mapID)
  if mapGeometry[mapID] then return mapGeometry[mapID] end
  local now = GetTime and GetTime() or 0
  if (mapGeometryRetryAt[mapID] or 0) > now then return nil end
  mapGeometryRetryAt[mapID] = now + 1
  if not (C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D) then return nil end

  local function worldPoint(x, y)
    local point = CreateVector2D(x, y)
    local ok, continent, pos = pcall(C_Map.GetWorldPosFromMapPos, mapID, point)
    if ok and continent and pos and type(pos.x) == "number" and type(pos.y) == "number" then
      return continent, pos.x, pos.y
    end
  end

  local continent, ox, oy = worldPoint(0, 0)
  local _, xx, xy = worldPoint(1, 0)
  local _, yx, yy = worldPoint(0, 1)
  if not (continent and ox and oy and xx and xy and yx and yy) then return nil end

  local geometry = {
    continent = continent,
    ex = xx - ox, ey = xy - oy,
    sx = yx - ox, sy = yy - oy,
  }
  if geometry.ex == 0 and geometry.ey == 0 or geometry.sx == 0 and geometry.sy == 0 then return nil end
  mapGeometry[mapID] = geometry
  mapGeometryRetryAt[mapID] = nil
  return geometry
end

local function targetBearing(target)
  if not (target and target.unit and UnitPosition and GetPlayerFacing) then return nil end
  if UnitExists and not UnitExists(target.unit) then return nil end

  local playerOK, px, py, _, playerMapID = pcall(UnitPosition, "player")
  local targetOK, tx, ty, _, targetMapID = pcall(UnitPosition, target.unit)
  if not (playerOK and targetOK and type(px) == "number" and type(py) == "number"
      and type(tx) == "number" and type(ty) == "number" and type(playerMapID) == "number"
      and playerMapID == targetMapID) then
    return nil
  end

  local unitName = (ns.Util and ns.Util.FullUnitName and ns.Util.FullUnitName(target.unit)) or (UnitName and UnitName(target.unit))
  if unitName ~= target.name then return nil end

  local geometry = getMapGeometry(playerMapID)
  local facingOK, facing = pcall(GetPlayerFacing)
  if not (geometry and facingOK and type(facing) == "number") then return nil end

  local dx, dy = tx - px, ty - py
  local east = (dx * geometry.ex + dy * geometry.ey) / math.sqrt(geometry.ex ^ 2 + geometry.ey ^ 2)
  local south = (dx * geometry.sx + dy * geometry.sy) / math.sqrt(geometry.sx ^ 2 + geometry.sy ^ 2)
  if east == 0 and south == 0 then return nil end

  local angle = atan2(-east, -south) - facing
  return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function getClassColor(cls)
  if not cls then return nil end
  local cc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[cls]
  if cc then return cc end
  if C_ClassColor and C_ClassColor.GetClassColor then
    return C_ClassColor.GetClassColor(cls)
  end
  return nil
end

local function updateTargetArrow()
  if not arrowFrame then return end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not testTracker and db and db.settings and db.settings.targetArrow == false then
    if arrowFrame:IsShown() then arrowFrame:Hide() end
    return
  end
  local target = pickTargetingEnemy()
  local bearing = target and targetBearing(target)
  if not target and testTracker then
    target = { name = "Test preview - select a unit", preview = true }
  end
  local hasBearing = bearing ~= nil
  if not target or (bearing == nil and not testTracker) then
    if arrowFrame:IsShown() then arrowFrame:Hide() end
    return
  end
  if not arrowFrame:IsShown() then arrowFrame:Show() end
  if bearing == nil then bearing = 0 end
  local lvlHex, lvlText = levelDifficultyHex(target.level)
  local cc = getClassColor(target.class)
  local nameHex = (cc and cc.colorStr) or (cc and string.format("ff%02x%02x%02x", math.floor((cc.r or 1) * 255 + 0.5), math.floor((cc.g or 1) * 255 + 0.5), math.floor((cc.b or 1) * 255 + 0.5))) or "ffffffff"
  local label = target.name
  if testTracker and not target.preview and not hasBearing then label = label .. " (TEST)" end
  arrowLabel:SetText(string.format("|c%s(%s)|r |c%s%s|r", lvlHex, lvlText, nameHex, label))

  arrowTex:SetRotation(bearing)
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

local RAID_ICON_ORDER = { 8, 7, 6, 4, 3, 2, 1, 5 }

local function markSkullIfBounty(unit, key)
  if not isBountyTarget(key) then return nil end
  if not SetRaidTarget or not GetRaidTargetIndex then return nil end
  local okIdx, current = pcall(GetRaidTargetIndex, unit)
  if okIdx and current and current > 0 then return current end
  local inGroup = IsInGroup and IsInGroup()
  if inGroup and not ((UnitIsGroupLeader and UnitIsGroupLeader("player")) or (UnitIsGroupAssistant and UnitIsGroupAssistant("player"))) then
    return nil
  end
  local now = ns.Util.Now()
  local used = {}
  for k, e in pairs(live) do
    if k ~= key and e.raidIcon and now - (e.lastSeen or 0) <= LIVE_TTL then
      used[e.raidIcon] = true
    end
  end
  local chosen = 8
  for _, idx in ipairs(RAID_ICON_ORDER) do
    if not used[idx] then
      chosen = idx
      break
    end
  end
  pcall(SetRaidTarget, unit, chosen)
  return chosen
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
        local fs = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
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

  local title = ns.Theme.Font(statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 12)
  title:SetPoint("TOPLEFT", 12, -10)
  title:SetTextColor(0.95, 0.72, 0.22)
  title:SetText("Enemy Statistics (Right-click to post bounty)")

  local xBtn = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
  xBtn:SetSize(20, 20)
  xBtn:SetPoint("TOPRIGHT", -8, -8)
  skin(xBtn, { 0.12, 0.14, 0.18, 1 }, { 0.30, 0.34, 0.42, 1 })
  xBtn.t = ns.Theme.Font(xBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
  xBtn.t:SetPoint("CENTER")
  xBtn.t:SetText("X")
  xBtn:SetScript("OnClick", function() statsFrame:Hide() end)

  local clr = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
  clr:SetSize(50, 20)
  clr:SetPoint("RIGHT", xBtn, "LEFT", -6, 0)
  skin(clr, { 0.12, 0.14, 0.18, 1 }, { 0.30, 0.34, 0.42, 1 })
  clr.t = ns.Theme.Font(clr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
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
  ns.Theme.Font(statsSearch, 10)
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
    hb.t = ns.Theme.Font(hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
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
  local class
  if UnitClass then _, class = UnitClass(unit) end
  local level = UnitLevel and UnitLevel(unit) or 0
  local zone = GetRealZoneText and GetRealZoneText() or ""
  local isTargeting = UnitIsUnit and UnitIsUnit(unit .. "target", "player")
  local targetingMe = not ns.Util.IsSecret(isTargeting) and isTargeting == true

  local prev = live[key]
  local entry = {
    key = key, name = name, class = class, level = level, zone = zone,
    lastSeen = now, targetingMe = targetingMe, unit = unit,
    warnedAt = (targetingMe and prev and prev.warnedAt) or nil,
  }
  live[key] = entry
  storeSighting(entry)
  entry.raidIcon = markSkullIfBounty(unit, key)

  local isBounty = ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(key)
  local playedSound = false
  local s = ns.DB.Get() and ns.DB.Get().settings
  local soundEnabled = not s or s.sound ~= false

  if not prev and isBounty and soundEnabled and PlaySound then
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
    playedSound = true
  end

  if targetingMe then
    if not prev or not prev.targetingMe then
      entry.warnedAt = now
      if not playedSound and soundEnabled and PlaySound then
        pcall(PlaySound, SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959)
      end
    end
    if isBounty then
      lastTargetingName = name
      if warnBanner then
        warnBanner:SetText("TARGETING YOU: " .. name)
        warnBanner:Show()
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
        r = CreateFrame("Button", nil, listChild or frame, "SecureActionButtonTemplate,BackdropTemplate")
        r:SetHeight(16)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * 18)
        r:SetPoint("TOPRIGHT", 0, -(i - 1) * 18)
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
        r.text = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
        r.text:SetPoint("LEFT", 16, 0)
        r.text:SetPoint("RIGHT", -4, 0)
        r.text:SetJustifyH("LEFT")
        rows[i] = r
      end
      local cc = getClassColor(item.class)
      local bg
      if item.targetingMe then
        bg = { 0.36, 0.08, 0.08, 0.95 }
      elseif cc then
        bg = { (cc.r or 0.5) * 0.45, (cc.g or 0.5) * 0.45, (cc.b or 0.5) * 0.45, 0.92 }
      elseif item.bounty then
        bg = { 0.22, 0.16, 0.05, 0.95 }
      else
        bg = { 0.08, 0.09, 0.12, 0.90 }
      end
      local br = item.targetingMe and { 0.92, 0.22, 0.22, 1 } or item.bounty and { 0.95, 0.72, 0.22, 1 } or (cc and { (cc.r or 0.5) * 0.7, (cc.g or 0.5) * 0.7, (cc.b or 0.5) * 0.7, 0.9 } or { 0.20, 0.23, 0.30, 0.90 })
      skin(r, bg, br)
      r.skull:SetShown(item.bounty == true)
      r.text:SetPoint("LEFT", item.bounty and 16 or 4, 0)
      local hex, lvlText = levelDifficultyHex(item.level)
      local nameHex = (item.targetingMe and cc) and string.format("ff%02x%02x%02x", math.floor((cc.r or 1) * 255 + 0.5), math.floor((cc.g or 1) * 255 + 0.5), math.floor((cc.b or 1) * 255 + 0.5)) or "ffffffff"
      r.text:SetText(string.format("|c%s(%s)|r |c%s%s|r", hex, lvlText, nameHex, item.name))
      r.targetName = item.name
      local macro = targetMacro(item.name)
      if r:GetAttribute("macrotext") ~= macro then r:SetAttribute("macrotext", macro) end
      r:Show()
    end
    for i = maxRows + 1, #rows do rows[i]:Hide() end
    if listChild then listChild:SetHeight(math.max(1, maxRows * 18)) end
    if listScroll then
      local bottomPad = warnBanner:IsShown() and 16 or 4
      listScroll:SetPoint("BOTTOMRIGHT", -4, bottomPad)
    end
    if not explicitHeight or explicitHeight <= 24 then
      local left, top = frame:GetLeft(), frame:GetTop()
      if left and top then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
      end
      local visibleRows = math.min(maxRows, 9)
      local contentH = 22 + visibleRows * 18 + (warnBanner:IsShown() and 14 or 0)
      frame:SetHeight(math.max(22, contentH))
    end
  end
  refreshStats()
end

local function makeHeaderBtn(label, xOffset, fn)
  local b = CreateFrame("Button", nil, frame, "BackdropTemplate")
  b:SetSize(16, 14)
  b:SetPoint("TOPRIGHT", xOffset, -4)
  skin(b, { 0.10, 0.12, 0.16, 0.95 }, { 0.30, 0.34, 0.42, 1 })
  b.t = ns.Theme.Font(b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
  b.t:SetPoint("CENTER")
  b.t:SetText(label)
  b:SetScript("OnClick", fn)
  return b
end

local function savePos(saveHeight)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db or not frame then return end
  local left, top = frame:GetLeft(), frame:GetTop()
  if left and top then
    db.settings = db.settings or {}
    local prevH = db.settings.nearbyPos and db.settings.nearbyPos.height
    if saveHeight then
      local h = math.max(22, frame:GetHeight() or 22)
      if h <= 24 then
        explicitHeight = nil
        prevH = nil
      else
        explicitHeight = h
        prevH = h
      end
    end
    db.settings.nearbyPos = { left = left, top = top, width = math.max(188, frame:GetWidth() or 188), height = prevH }
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
end

local function restorePos()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local pos = db and db.settings and db.settings.nearbyPos
  frame:ClearAllPoints()
  local w = (type(pos) == "table" and type(pos.width) == "number") and math.max(188, pos.width) or 188
  explicitHeight = (type(pos) == "table" and type(pos.height) == "number") and math.max(22, pos.height) or nil
  frame:SetSize(w, explicitHeight or 22)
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
  frame:SetSize(188, 22)
  restorePos()
  frame:SetFrameStrata("MEDIUM")
  frame:SetClampedToScreen(true)
  frame:SetMovable(true)
  frame:SetResizable(true)
  if frame.SetResizeBounds then
    frame:SetResizeBounds(188, 22, 600, 600)
  elseif frame.SetMinResize then
    frame:SetMinResize(188, 22)
    frame:SetMaxResize(600, 600)
  end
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

  titleText = ns.Theme.Font(frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
  titleText:SetPoint("TOPLEFT", 6, -5)
  titleText:SetTextColor(0.95, 0.72, 0.22)
  titleText:SetText("Nearby (0)")

  closeBtn = makeHeaderBtn("X", -16, function()
    N.SetEnabled(false)
    if ns.MainWindow and ns.MainWindow.Refresh then ns.MainWindow.Refresh() end
  end)
  clearBtn = makeHeaderBtn("C", -34, function()
    live = {}
    N.Refresh()
  end)
  listBtn = makeHeaderBtn("L", -52, N.ToggleStats)

  warnBanner = ns.Theme.Font(frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
  warnBanner:SetPoint("BOTTOMLEFT", 6, 3)
  warnBanner:SetPoint("BOTTOMRIGHT", -6, 3)
  warnBanner:SetTextColor(1, 0.25, 0.25)
  warnBanner:Hide()

  listScroll = CreateFrame("ScrollFrame", nil, frame)
  listScroll:SetPoint("TOPLEFT", 4, -22)
  listScroll:SetPoint("BOTTOMRIGHT", -4, 4)
  listScroll:SetClipsChildren(true)
  listScroll:EnableMouseWheel(true)
  listChild = CreateFrame("Frame", nil, listScroll)
  listChild:SetSize(180, 1)
  listScroll:SetScrollChild(listChild)
  listScroll:SetScript("OnSizeChanged", function(self, w)
    if w and w > 0 then listChild:SetWidth(w) end
  end)
  listScroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self:GetVerticalScroll() or 0
    local maxScroll = math.max(0, (listChild:GetHeight() or 0) - (self:GetHeight() or 0))
    local nextScroll = math.max(0, math.min(maxScroll, cur - delta * 18))
    self:SetVerticalScroll(nextScroll)
  end)

  arrowFrame = CreateFrame("Frame", "KenshokinTargetArrowFrame", UIParent, "BackdropTemplate")
  arrowFrame:SetSize(180, 82)
  arrowFrame:SetFrameStrata("HIGH")
  arrowFrame:SetClampedToScreen(true)
  arrowFrame:SetMovable(true)
  arrowFrame:EnableMouse(true)
  arrowFrame:RegisterForDrag("LeftButton")
  arrowFrame:SetScript("OnDragStart", function(self)
    if not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end
  end)
  arrowFrame:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    local left, top = self:GetLeft(), self:GetTop()
    if db and left and top then
      db.settings = db.settings or {}
      db.settings.targetArrowPos = { left = left, top = top }
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
  end)
  do
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    local pos = db and db.settings and db.settings.targetArrowPos
    if type(pos) == "table" and type(pos.left) == "number" and type(pos.top) == "number" then
      arrowFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
    else
      arrowFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 140)
    end
  end
  arrowFrame:Hide()

  arrowRing = CreateFrame("Frame", nil, arrowFrame)
  arrowRing:SetSize(44, 44)
  arrowRing:SetPoint("TOP", 0, -6)

  arrowTex = arrowFrame:CreateTexture(nil, "OVERLAY")
  arrowTex:SetSize(26, 26)
  arrowTex:SetPoint("CENTER", arrowRing, "CENTER", 0, 0)
  local okAtlas = false
  if arrowTex.SetAtlas then okAtlas = pcall(arrowTex.SetAtlas, arrowTex, "Navigation-Tracked-Arrow") end
  if not okAtlas then arrowTex:SetTexture("Interface\\Buttons\\UI-ScrollBar-ScrollUpButton-Up") end
  arrowTex:SetVertexColor(1, 0.2, 0.2, 1)

  local labelBox = CreateFrame("Frame", nil, arrowFrame, "BackdropTemplate")
  labelBox:SetSize(180, 20)
  labelBox:SetPoint("BOTTOM", 0, 2)
  skin(labelBox, { 0.45, 0.06, 0.06, 0.92 }, { 0.95, 0.22, 0.22, 1 })
  arrowLabel = ns.Theme.Font(labelBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 11)
  arrowLabel:SetPoint("CENTER", labelBox, "CENTER", 0, 0)
  arrowLabel:SetSize(168, 16)
  arrowLabel:SetJustifyH("CENTER")
  arrowLabel:SetTextColor(1, 1, 1, 1)

  local resizeBtn = CreateFrame("Button", nil, frame)
  resizeBtn:SetSize(12, 12)
  resizeBtn:SetPoint("BOTTOMRIGHT", -1, 1)
  resizeBtn:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  resizeBtn:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  resizeBtn:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  resizeBtn:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" and not (InCombatLockdown and InCombatLockdown()) then
      frame:StartSizing("BOTTOMRIGHT")
    end
  end)
  resizeBtn:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    savePos(true)
  end)

  function N.SetTestTracker(enabled)
    testTracker = enabled == true
    if ns.Util and ns.Util.Print then
      ns.Util.Print("Target tracker test: " .. (testTracker and "ON (forced display)" or "OFF (normal)"))
    end
    updateTargetArrow()
  end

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
    if self.dirT >= 0.03 then
      self.dirT = 0
      if arrowFrame then updateTargetArrow() end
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
