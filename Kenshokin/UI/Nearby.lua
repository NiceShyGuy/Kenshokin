local _, ns = ...

ns.Nearby = {}
local N = ns.Nearby

local LIVE_TTL = 60
local NEARBY_TTL = 15
local MAX_NEARBY_DIST_SQ = 3600
local PLATE_SCAN_INTERVAL = 0.2
local BACKDROP = {
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
}

local LIST_LABELS = { "Nearby", "Last Hour", "Ignore", "KOS" }
local LIST_KEYS = { "nearby", "hour", "ignore", "kos" }
local STATS_LABELS = { "Statistics", "Nearby", "Last Hour", "Ignore", "KOS" }
local STATS_KEYS = { "stats", "nearby", "hour", "ignore", "kos" }
local listMode = 1
local statsMode = 1

local live = {}
local frame, titleText, statsBtn, clearBtn, closeBtn, prevBtn, nextBtn
local listScroll, listChild
local arrowFrame, arrowRing, arrowTex, arrowLabel
local testTracker = false
local statsFrame, statsScroll, statsChild, statsScrollBar, statsSearch, statsRows, statsSort, statsAsc = nil, nil, nil, nil, nil, {}, "lastSeen", false
local statsTitle, statsPrevBtn, statsNextBtn
local rows = {}
local lastLossAt, lastCombatAt, lastHKs = 0, 0, nil
local recentWins, recentEngaged = {}, {}
local atan2 = math.atan2 or function(y, x)
  if x > 0 then return math.atan(y / x) end
  if x < 0 then return math.atan(y / x) + (y >= 0 and math.pi or -math.pi) end
  if y > 0 then return math.pi / 2 end
  if y < 0 then return -math.pi / 2 end
  return 0
end
local mapGeometry, mapGeometryRetryAt = {}, {}

local function skin(f, bg, border)
  if not f._skinned then
    f:SetBackdrop(BACKDROP)
    f._skinned = true
  end
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  f:SetBackdropBorderColor(border[1], border[2], border[3], border[4])
end

local BG_TARGETING = { 0.55, 0.06, 0.06, 0.96 }
local BG_BOUNTY_KOS = { 0.22, 0.16, 0.05, 0.95 }
local BG_IGNORED = { 0.10, 0.10, 0.11, 0.92 }
local BG_DEFAULT = { 0.08, 0.09, 0.12, 0.90 }
local BR_TARGETING = { 0.92, 0.22, 0.22, 1 }
local BR_BOUNTY = { 0.95, 0.72, 0.22, 1 }
local BR_KOS = { 0.80, 0.58, 0.18, 1 }
local BR_IGNORED = { 0.38, 0.38, 0.42, 0.9 }
local BR_DEFAULT = { 0.20, 0.23, 0.30, 0.90 }

local function iconButton(parent, texture, title, description, onClick, x, rotation, size)
  local s = size or 16
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(s, s)
  b:SetPoint("TOPRIGHT", x or -4, -3)
  b:SetNormalTexture(texture)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetPushedTexture(texture)
  local normal
  if b.GetNormalTexture then normal = b:GetNormalTexture() end
  if normal and normal.SetRotation and rotation then normal:SetRotation(rotation) end
  local pushed
  if b.GetPushedTexture then pushed = b:GetPushedTexture() end
  if pushed and pushed.SetRotation and rotation then pushed:SetRotation(rotation) end
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(title or "", 0.95, 0.72, 0.22)
    if description and description ~= "" then GameTooltip:AddLine(description, 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", onClick)
  return b
end

local function closeButton(parent, point, x, y, description, size)
  local b = CreateFrame("Button", nil, parent, "UIPanelCloseButton")
  if size then b:SetSize(size, size) end
  b:SetPoint(point or "TOPRIGHT", x or 0, y or 0)
  local function tip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Close", 0.95, 0.72, 0.22)
    if description then GameTooltip:AddLine(description, 1, 1, 1, true) end
    GameTooltip:Show()
  end
  b:SetScript("OnEnter", tip)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function scrollBarFor(sf)
  if not sf then return nil end
  local bar = sf.ScrollBar
  if not bar and sf.GetName then
    local name = sf:GetName()
    if name then bar = _G[name .. "ScrollBar"] end
  end
  return bar
end

local function scrollToTop(sf)
  if not sf then return end
  local bar = scrollBarFor(sf)
  if bar and bar.SetValue then bar:SetValue(0) else sf:SetVerticalScroll(0) end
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

local function platesShown()
  if type(GetCVarBool) ~= "function" then return true end
  local ok, on = pcall(GetCVarBool, "nameplateShowEnemies")
  return not ok or on ~= false
end

local function levelDifficultyHex(level)
  local lvl = ns.Util.Unsecret(level, "number") or 0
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
    local me = (_G.UnitLevel and ns.Util.Unsecret(_G.UnitLevel("player"), "number")) or 60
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
  PRIEST = 1, PALADIN = 1, SHAMAN = 1, DRUID = 1, MONK = 1, EVOKER = 1,
  MAGE = 2, WARLOCK = 2, HUNTER = 2, ROGUE = 2, DEMONHUNTER = 2,
  WARRIOR = 3, DEATHKNIGHT = 3,
}

local function roleFor(class, unit)
  if unit and UnitGroupRolesAssigned then
    local ok, role = pcall(UnitGroupRolesAssigned, unit)
    if ok and not ns.Util.IsSecret(role) then
      if role == "HEALER" then return 1 end
      if role == "DAMAGER" then return 2 end
      if role == "TANK" then return 3 end
    end
  end
  class = ns.Util.Unsecret(class, "string")
  return (class and ROLE_PRIORITY[class]) or 2
end

local function unitDistanceSq(unit)
  if not unit or not UnitDistanceSquared then return nil end
  local ok, value = pcall(UnitDistanceSquared, unit)
  if not ok or ns.Util.IsSecret(value) or type(value) ~= "number" then return nil end
  return value
end

local function playRaidWarning()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local settings = db and db.settings
  if settings and settings.sound == false then return end
  if not PlaySound then return end
  pcall(PlaySound, (_G.SOUNDKIT and _G.SOUNDKIT.RAID_WARNING) or 8959)
end

local function keyForName(name)
  return name and ns.Util.NameKey(name) or nil
end

function N.IsIgnored(name)
  local key = keyForName(name)
  local db = key and ns.DB and ns.DB.Get and ns.DB.Get()
  return not not (db and type(db.ignored) == "table" and db.ignored[key])
end

function N.IsKOS(name)
  local key = keyForName(name)
  local db = key and ns.DB and ns.DB.Get and ns.DB.Get()
  return not not (db and type(db.kos) == "table" and db.kos[key])
end

function N.ToggleIgnore(name)
  name = ns.Util.SafeName(name)
  local key = keyForName(name)
  local db = key and ns.DB and ns.DB.Get and ns.DB.Get()
  if not (db and key) then return nil end
  db.ignored = type(db.ignored) == "table" and db.ignored or {}
  if db.ignored[key] then
    db.ignored[key] = nil
    if ns.Util.Print then ns.Util.Print("No longer ignoring " .. name .. ".") end
    if frame and frame.IsShown and frame:IsShown() and N.Refresh then N.Refresh() end
    return false
  end
  db.ignored[key] = { name = name, at = ns.Util.Now() }
  if live[key] then live[key] = nil end
  if ns.Util.Print then ns.Util.Print("Ignoring " .. name .. ".") end
  if frame and frame.IsShown and frame:IsShown() and N.Refresh then N.Refresh() end
  return true
end

function N.AddKOS(name, at)
  name = ns.Util.SafeName(name)
  local key = keyForName(name)
  local db = key and ns.DB and ns.DB.Get and ns.DB.Get()
  if not (db and key) then return false end
  db.kos = type(db.kos) == "table" and db.kos or {}
  if not db.kos[key] then db.kos[key] = { name = name, at = tonumber(at) or ns.Util.Now() } end
  if frame and frame.IsShown and frame:IsShown() and N.Refresh then N.Refresh() end
  return true
end

local function postKosBounty(name, flushNow)
  name = ns.Util.SafeName(name)
  if not name then return false end
  N.AddKOS(name)
  local saved, postErr
  if ns.Bounties and ns.Bounties.PostKOS then
    saved, postErr = ns.Bounties.PostKOS(name, false)
  end
  if saved and postErr ~= "duplicate" then
    bountyTargets = nil
    if flushNow and ns.Transport then
      if ns.Transport.Flush then ns.Transport.Flush() end
      if ns.Transport.FlushDirect then ns.Transport.FlushDirect() end
    end
    if ns.Util and ns.Util.Print then
      ns.Util.Print("Posted Beri bounty and added " .. tostring(saved.target or name) .. " to KOS.")
    end
  elseif not saved and postErr and ns.Util and ns.Util.Print then
    ns.Util.Print(postErr)
  end
  return saved ~= nil
end

function N.RemoveKOS(name)
  local key = keyForName(name)
  local db = key and ns.DB and ns.DB.Get and ns.DB.Get()
  if not (db and type(db.kos) == "table" and db.kos[key]) then return false end
  db.kos[key] = nil
  if frame and frame.IsShown and frame:IsShown() and N.Refresh then N.Refresh() end
  return true
end

function N.ToggleKOS(name)
  if N.IsKOS(name) then
    N.RemoveKOS(name)
    if ns.Util.Print then ns.Util.Print("Removed " .. tostring(name) .. " from KOS.") end
    return false
  end
  N.AddKOS(name)
  if ns.Util.Print then ns.Util.Print("Added " .. tostring(name) .. " to KOS.") end
  return true
end

local function targetUnit(unit)
  if not (UnitExists and ns.Util.Bool(UnitExists(unit)) == true) then return nil end
  local name = ns.Util and ns.Util.FullUnitName and ns.Util.FullUnitName(unit)
  if not name then return nil end
  local class
  if UnitClass then
    local _, className = UnitClass(unit)
    class = ns.Util.Unsecret(className, "string")
  end
  local level = UnitLevel and ns.Util.Unsecret(UnitLevel(unit), "number") or 0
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
    if ok and not ns.Util.IsSecret(continent) and continent and not ns.Util.IsSecret(pos) and pos then
      local px, py = ns.Util.Unsecret(pos.x, "number"), ns.Util.Unsecret(pos.y, "number")
      if px and py then return continent, px, py end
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
  if UnitExists and ns.Util.Bool(UnitExists(target.unit)) ~= true then return nil end

  local playerOK, px, py, _, playerMapID = pcall(UnitPosition, "player")
  local targetOK, tx, ty, _, targetMapID = pcall(UnitPosition, target.unit)
  px, py, playerMapID = playerOK and ns.Util.Unsecret(px, "number"), playerOK and ns.Util.Unsecret(py, "number"), playerOK and ns.Util.Unsecret(playerMapID, "number")
  tx, ty, targetMapID = targetOK and ns.Util.Unsecret(tx, "number"), targetOK and ns.Util.Unsecret(ty, "number"), targetOK and ns.Util.Unsecret(targetMapID, "number")
  if not (px and py and tx and ty and playerMapID and targetMapID and playerMapID == targetMapID) then
    return nil
  end

  local unitName = ns.Util and ns.Util.FullUnitName and ns.Util.FullUnitName(target.unit)
  if not unitName or unitName ~= target.name then return nil end

  local geometry = getMapGeometry(playerMapID)
  local facingOK, facing = pcall(GetPlayerFacing)
  facing = facingOK and ns.Util.Unsecret(facing, "number")
  if not (geometry and facing) then return nil end

  local dx, dy = tx - px, ty - py
  local east = (dx * geometry.ex + dy * geometry.ey) / math.sqrt(geometry.ex ^ 2 + geometry.ey ^ 2)
  local south = (dx * geometry.sx + dy * geometry.sy) / math.sqrt(geometry.sx ^ 2 + geometry.sy ^ 2)
  if east == 0 and south == 0 then return nil end

  local angle = atan2(-east, -south) - facing
  return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function getClassColor(cls)
  cls = ns.Util.Unsecret(cls, "string")
  if not cls then return nil end
  local cc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[cls]
  if cc then return cc end
  local upper = tostring(cls):upper():gsub("%s+", "")
  cc = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[upper]
  if cc then return cc end
  if C_ClassColor and C_ClassColor.GetClassColor then
    return C_ClassColor.GetClassColor(cls) or C_ClassColor.GetClassColor(upper)
  end
  return nil
end

local function updateTargetArrow()
  if not arrowFrame then return end
  if ns.Util.InPvPInstance() then
    if arrowFrame:IsShown() then arrowFrame:Hide() end
    return
  end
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

local guidNames, guidCount = {}, 0

local function rememberGUID(guid, key, name)
  if not ns.Util.IsPlayerGUID(guid) or not key or not name then return end
  if not guidNames[guid] then
    if guidCount >= 500 then guidNames, guidCount = {}, 0 end
    guidCount = guidCount + 1
  end
  guidNames[guid] = { key = key, name = name }
end

function N.NameForGUID(guid)
  if not ns.Util.IsPlayerGUID(guid) then return nil end
  local known = guidNames[guid]
  if known and known.name then return known.name end
  for _, entry in pairs(live) do
    if entry.guid == guid and entry.name then return entry.name end
  end
  return nil
end

local pruneStatistics


local function storeSighting(info, winDelta, lossDelta)
  if info.guid and not ns.Util.IsPlayerGUID(info.guid) then return end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return end
  db.enemySightings = db.enemySightings or {}
  local prev = db.enemySightings[info.key]
  if type(prev) == "table" and prev.guid and not ns.Util.IsPlayerGUID(prev.guid) then
    db.enemySightings[info.key] = nil
    return
  end
  prev = prev or {}
  db.enemySightings[info.key] = {
    key = info.key,
    name = ns.Util.Unsecret(info.name, "string") or ns.Util.Unsecret(prev.name, "string"),
    guid = ns.Util.Unsecret(info.guid, "string") or ns.Util.Unsecret(prev.guid, "string"),
    class = ns.Util.Unsecret(info.class, "string") or ns.Util.Unsecret(prev.class, "string"),
    level = ns.Util.Unsecret(info.level, "number") or ns.Util.Unsecret(prev.level, "number"),
    zone = ns.Util.Unsecret(info.zone, "string") or ns.Util.Unsecret(prev.zone, "string"),
    lastSeen = info.lastSeen or prev.lastSeen or ns.Util.Now(),
    x = ns.Util.Unsecret(info.x, "number") or ns.Util.Unsecret(prev.x, "number"),
    y = ns.Util.Unsecret(info.y, "number") or ns.Util.Unsecret(prev.y, "number"),
    wins = (tonumber(prev.wins) or 0) + (winDelta or 0),
    losses = (tonumber(prev.losses) or 0) + (lossDelta or 0),
  }
  pruneStatistics()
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

local function syncKOS()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return end
  db.kos = type(db.kos) == "table" and db.kos or {}
  if not (ns.Bounties and ns.Bounties.List) then return end
  for _, report in ipairs(ns.Bounties.List()) do
    local key = report.targetKey
    if key and report.target and not db.kos[key] then
      db.kos[key] = { name = report.target, at = tonumber(report.created) or ns.Util.Now() }
    end
    if key and ns.Targets and ns.Targets.Get and not ns.Targets.Get(key) then
      ns.Targets.Touch(report.target)
    end
  end
end

pruneStatistics = function()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local sightings = db and db.enemySightings
  if type(sightings) ~= "table" then return end
  local ordinary, kosCount = {}, 0
  for key, rec in pairs(sightings) do
    if type(rec) ~= "table" then
      sightings[key] = nil
    elseif type(db.kos) == "table" and db.kos[key] then
      kosCount = kosCount + 1
    else
      ordinary[#ordinary + 1] = { key = key, at = tonumber(rec.lastSeen) or 0 }
    end
  end
  table.sort(ordinary, function(a, b) return a.at > b.at end)
  local keepCount = math.max(0, 1000 - kosCount)
  for i = keepCount + 1, #ordinary do sightings[ordinary[i].key] = nil end
end

local function readRaidIcon(unit)
  if not GetRaidTargetIndex then return nil end
  local okIdx, current = pcall(GetRaidTargetIndex, unit)
  if okIdx and not ns.Util.IsSecret(current) and type(current) == "number" and current > 0 then
    return current
  end
  return nil
end

local function targetInfo(key, fallbackName)
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local rec = type(db.enemySightings) == "table" and db.enemySightings[key] or nil
  local target = type(db.targets) == "table" and db.targets[key] or nil
  local name = (type(rec) == "table" and rec.name) or (type(target) == "table" and target.name) or fallbackName or key
  local zone = (type(rec) == "table" and rec.zone) or (type(target) == "table" and target.zone) or ""
  local rx = (type(rec) == "table" and tonumber(rec.x)) or (type(target) == "table" and tonumber(target.x))
  local ry = (type(rec) == "table" and tonumber(rec.y)) or (type(target) == "table" and tonumber(target.y))
  if zone ~= "" and rx and ry then
    zone = string.format("%s (%.0f, %.0f)", zone, rx, ry)
  end
  local class = ns.Util.Unsecret(type(rec) == "table" and rec.class or nil, "string") or ns.Util.Unsecret(type(target) == "table" and target.class or nil, "string")
  local level = ns.Util.Unsecret(type(rec) == "table" and rec.level or nil, "number") or ns.Util.Unsecret(type(target) == "table" and target.level or nil, "number") or 0
  return {
    key = key,
    name = name,
    class = class,
    level = level,
    zone = zone,
    lastSeen = tonumber(type(rec) == "table" and rec.lastSeen) or tonumber(type(target) == "table" and target.lastSeen) or 0,
    wins = tonumber(type(rec) == "table" and rec.wins) or tonumber(type(target) == "table" and target.kills) or 0,
    losses = tonumber(type(rec) == "table" and rec.losses) or tonumber(type(target) == "table" and target.deaths) or 0,
    bounty = isBountyTarget(key) == true,
    ignored = type(db.ignored) == "table" and db.ignored[key] ~= nil or false,
    kos = (type(db.kos) == "table" and db.kos[key] ~= nil) or isBountyTarget(key) == true,
  }
end

local function nearbyOrder(a, b)
  if a.targetingMe ~= b.targetingMe then return a.targetingMe == true end
  if not a.targetingMe and a.bounty ~= b.bounty then return a.bounty == true end
  local aRole, bRole = a.role or 2, b.role or 2
  if aRole ~= bRole then return aRole < bRole end
  local ad, bd = a.distSq or math.huge, b.distSq or math.huge
  if ad ~= bd then return ad < bd end
  if (a.lastSeen or 0) ~= (b.lastSeen or 0) then return (a.lastSeen or 0) > (b.lastSeen or 0) end
  return tostring(a.name) < tostring(b.name)
end

local function nearbyItems()
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local now, list, targeting = ns.Util.Now(), {}, 0
  for key, entry in pairs(live) do
    local age = now - (entry.lastSeen or 0)
    local dist = tonumber(entry.distSq)
    if age <= NEARBY_TTL and (not dist or dist <= MAX_NEARBY_DIST_SQ) then
      local item = targetInfo(key, entry.name)
      item.name, item.class, item.level, item.zone = entry.name or item.name, entry.class or item.class, tonumber(entry.level) or item.level, entry.zone or item.zone
      item.lastSeen, item.targetingMe, item.unit = entry.lastSeen or now, entry.targetingMe == true, entry.unit
      item.bounty, item.kos, item.raidIcon = isBountyTarget(key) == true, (isBountyTarget(key) == true or N.IsKOS(entry.name)), entry.raidIcon
      item.role, item.distSq = roleFor(entry.class, entry.unit), dist
      if item.targetingMe then targeting = targeting + 1 end
      list[#list + 1] = item
    elseif age > NEARBY_TTL and not entry.targetingMe and not entry.plateUnit then
      live[key] = nil
    end
  end
  table.sort(list, nearbyOrder)
  return list, targeting
end

local function hourItems()
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local now, list = ns.Util.Now(), {}
  for key, rec in pairs(type(db.enemySightings) == "table" and db.enemySightings or {}) do
    if type(rec) == "table" and rec.name and now - (tonumber(rec.lastSeen) or 0) <= 3600 then
      local item = targetInfo(key, rec.name)
      item.role = roleFor(item.class)
      list[#list + 1] = item
    end
  end
  table.sort(list, function(a, b) return (a.lastSeen or 0) > (b.lastSeen or 0) end)
  return list
end

local function ignoreItems()
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local list = {}
  for key, entry in pairs(type(db.ignored) == "table" and db.ignored or {}) do
    if type(entry) == "table" then
      local item = targetInfo(key, entry.name)
      item.lastSeen, item.ignored = tonumber(entry.at) or item.lastSeen, true
      item.role = roleFor(item.class)
      list[#list + 1] = item
    end
  end
  table.sort(list, function(a, b) return (a.lastSeen or 0) > (b.lastSeen or 0) end)
  return list
end

local function kosItems()
  syncKOS()
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local list = {}
  for key, entry in pairs(type(db.kos) == "table" and db.kos or {}) do
    if type(entry) == "table" then
      local item = targetInfo(key, entry.name)
      item.lastSeen = math.max(item.lastSeen or 0, tonumber(entry.at) or 0)
      item.kos = true
      item.role = roleFor(item.class)
      list[#list + 1] = item
    end
  end
  table.sort(list, function(a, b) return (a.lastSeen or 0) > (b.lastSeen or 0) end)
  return list
end

local function statisticsItems()
  syncKOS()
  pruneStatistics()
  local db = ns.DB and ns.DB.Get and ns.DB.Get() or {}
  local list = {}
  for key, rec in pairs(type(db.enemySightings) == "table" and db.enemySightings or {}) do
    if type(rec) == "table" and rec.name then
      local item = targetInfo(key, rec.name)
      item.role = roleFor(item.class)
      list[#list + 1] = item
    end
  end
  table.sort(list, function(a, b) return (a.lastSeen or 0) > (b.lastSeen or 0) end)
  return list
end

local function itemsForMode(mode)
  if mode == "nearby" then return (nearbyItems()) end
  if mode == "hour" then return hourItems() end
  if mode == "ignore" then return ignoreItems() end
  if mode == "kos" then return kosItems() end
  return statisticsItems()
end

local function sortValue(value)
  local kind = type(value)
  if kind == "number" then return value end
  if kind == "boolean" then return value and 1 or 0 end
  return tostring(value or ""):lower()
end

local function refreshStats()
  if not statsFrame or not statsFrame:IsShown() then return end
  syncKOS()
  local list = itemsForMode(STATS_KEYS[statsMode] or "stats")
  local q = statsSearch and (statsSearch:GetText() or ""):lower() or ""
  if q ~= "" then
    local filtered = {}
    for _, item in ipairs(list) do
      local name = tostring(item.name or ""):lower()
      local zone = tostring(item.zone or ""):lower()
      local class = tostring(item.class or ""):lower()
      if name:find(q, 1, true) or zone:find(q, 1, true) or class:find(q, 1, true) then filtered[#filtered + 1] = item end
    end
    list = filtered
  end
  local sortKey = statsSort or "lastSeen"
  table.sort(list, function(a, b)
    local va, vb = sortValue(a[sortKey]), sortValue(b[sortKey])
    if va == vb then return tostring(a.name or "") < tostring(b.name or "") end
    if statsAsc then return va < vb else return va > vb end
  end)

  if statsTitle then statsTitle:SetText(string.format("Enemy Statistics - %s (%d)", STATS_LABELS[statsMode] or "Statistics", #list)) end
  local maxRows = math.min(#list, 400)
  for i = 1, maxRows do
    local item = list[i]
    local r = statsRows[i]
    if not r then
      r = CreateFrame("Button", nil, statsChild, "BackdropTemplate")
      r:SetHeight(20)
      r:SetPoint("TOPLEFT", 0, -(i - 1) * 21)
      r:SetPoint("TOPRIGHT", 0, -(i - 1) * 21)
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
      r.name = col(20, 120)
      r.lvl = col(142, 30, "CENTER")
      r.cls = col(174, 64)
      r.wins = col(240, 34, "CENTER")
      r.losses = col(276, 38, "CENTER")
      r.seen = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
      r.seen:SetPoint("RIGHT", -8, 0)
      r.seen:SetWidth(54)
      r.seen:SetJustifyH("RIGHT")
      r.zone = ns.Theme.Font(r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
      r.zone:SetPoint("LEFT", 316, 0)
      r.zone:SetPoint("RIGHT", r.seen, "LEFT", -8, 0)
      r.zone:SetJustifyH("LEFT")
      if r.zone.SetWordWrap then r.zone:SetWordWrap(false) end
      statsRows[i] = r
    end
    local isKos = item.kos == true or item.bounty == true
    local isIgnored = item.ignored == true
    local bg
    if isKos then bg = { 0.22, 0.16, 0.05, 0.95 }
    elseif isIgnored then bg = { 0.10, 0.10, 0.11, 0.92 }
    else bg = (i % 2 == 1) and { 0.07, 0.08, 0.10, 0.9 } or { 0.09, 0.10, 0.13, 0.9 } end
    local border = item.bounty and { 0.95, 0.72, 0.22, 1 } or isKos and { 0.80, 0.58, 0.18, 1 } or isIgnored and { 0.38, 0.38, 0.42, 0.9 } or { 0.20, 0.23, 0.30, 0.9 }
    skin(r, bg, border)
    r.skull:SetShown(isKos)
    r.itemName, r.itemKey, r.itemClass = item.name, item.key, item.class
    r.itemLevel, r.itemZone, r.itemKos, r.itemBounty, r.itemIgnored = item.level, item.zone, isKos, item.bounty == true, isIgnored
    r.name:SetText(tostring(item.name or "?"))
    r.name:SetTextColor(isIgnored and 0.62 or 1, isIgnored and 0.62 or 1, isIgnored and 0.62 or 1)
    r.lvl:SetText((tonumber(item.level) or 0) > 0 and tostring(item.level) or "-")
    r.cls:SetText(tostring(item.class or "-"))
    r.wins:SetText(tostring(item.wins or 0))
    r.losses:SetText(tostring(item.losses or 0))
    r.zone:SetText(tostring(item.zone or "-"))
    r.seen:SetText(ago(item.lastSeen))
    r:SetScript("OnClick", function(self, button)
      local name = self.itemName
      if not name then return end
      if IsAltKeyDown() then
        N.ToggleIgnore(name)
      elseif button == "RightButton" then
        postKosBounty(name, true)
      else
        return
      end
      refreshStats()
      if frame and frame:IsShown() then N.Refresh() end
    end)
    r:SetScript("OnEnter", function(self)
      if not self.itemName then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.itemName, 1, 1, 1)
      GameTooltip:AddLine(string.format("%s %s  %s", tostring(self.itemLevel or "-"), tostring(self.itemClass or "-"), tostring(self.itemZone or "")), 0.75, 0.75, 0.75)
      if self.itemBounty then GameTooltip:AddLine("Active bounty", 0.95, 0.72, 0.22) end
      if self.itemKos and not self.itemBounty then GameTooltip:AddLine("Kill on sight", 0.95, 0.72, 0.22) end
      if self.itemIgnored then GameTooltip:AddLine("Ignored", 0.62, 0.62, 0.62) end
      GameTooltip:AddLine("Right-click: post Beri bounty & add KOS", 0.7, 0.7, 0.7)
      GameTooltip:AddLine("Alt+Right-click: " .. (self.itemIgnored and "unignore" or "ignore"), 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r:Show()
  end
  for i = maxRows + 1, #statsRows do statsRows[i]:Hide() end
  if statsChild then
    statsChild:SetHeight(math.max(1, maxRows * 21))
    local maxScroll = math.max(0, statsChild:GetHeight() - (statsScroll and statsScroll:GetHeight() or 0))
    if statsScrollBar then
      statsScrollBar:SetMinMaxValues(0, maxScroll)
      statsScrollBar:SetValue(math.min(statsScrollBar:GetValue() or 0, maxScroll))
      statsScrollBar:SetShown(maxScroll > 0)
    end
  end
end

local function ensureStatsFrame()
  if statsFrame then return statsFrame end
  statsFrame = CreateFrame("Frame", "KenshokinStatsFrame", UIParent, "BackdropTemplate")
  statsFrame:SetSize(560, 384)
  ns.Theme.ScaleFrame(statsFrame, 560, 384)
  statsFrame:SetPoint("CENTER")
  statsFrame:SetFrameStrata("DIALOG")
  statsFrame:SetClampedToScreen(true)
  statsFrame:SetMovable(true)
  statsFrame:SetResizable(true)
  if statsFrame.SetResizeBounds then
    statsFrame:SetResizeBounds(480, 195, 1100, 800)
  elseif statsFrame.SetMinResize then
    statsFrame:SetMinResize(480, 195)
    statsFrame:SetMaxResize(1100, 800)
  end
  statsFrame:EnableMouse(true)
  statsFrame:RegisterForDrag("LeftButton")
  statsFrame:SetScript("OnDragStart", statsFrame.StartMoving)
  statsFrame:SetScript("OnDragStop", statsFrame.StopMovingOrSizing)
  skin(statsFrame, { 0.045, 0.052, 0.070, 0.97 }, { 0.62, 0.46, 0.16, 0.95 })
  statsFrame:Hide()
  if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "KenshokinStatsFrame") end

  statsTitle = ns.Theme.Font(statsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 12)
  statsTitle:SetPoint("TOPLEFT", 12, -10)
  statsTitle:SetWidth(400)
  statsTitle:SetJustifyH("LEFT")
  statsTitle:SetTextColor(0.95, 0.72, 0.22)
  statsTitle:SetText("Enemy Statistics")

  local close = closeButton(statsFrame, "TOPRIGHT", -4, -4, "Close the statistics window.", 24)
  close:SetScript("OnClick", function() statsFrame:Hide() end)

  statsNextBtn = iconButton(statsFrame, "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", "Next list",
    "Show the next list: Statistics, Nearby, Last Hour, Ignore or KOS.", function() N.NextStatsList() end, -12, nil, 18)
  statsNextBtn:ClearAllPoints()
  statsNextBtn:SetPoint("TOPRIGHT", -12, -34)
  statsPrevBtn = iconButton(statsFrame, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", "Previous list",
    "Show the previous list: Statistics, Nearby, Last Hour, Ignore or KOS.", function() N.PrevStatsList() end, -32, nil, 18)
  statsPrevBtn:ClearAllPoints()
  statsPrevBtn:SetPoint("TOPRIGHT", -32, -34)

  local clr = CreateFrame("Button", nil, statsFrame, "BackdropTemplate")
  clr:SetSize(50, 20)
  clr:SetPoint("TOPRIGHT", -56, -33)
  skin(clr, { 0.12, 0.14, 0.18, 1 }, { 0.30, 0.34, 0.42, 1 })
  clr.t = ns.Theme.Font(clr:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 10)
  clr.t:SetPoint("CENTER")
  clr.t:SetText("Clear")
  clr:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Clear list", 0.95, 0.72, 0.22)
    GameTooltip:AddLine("Removes the entries in the list currently shown.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  clr:SetScript("OnLeave", function() GameTooltip:Hide() end)
  clr:SetScript("OnClick", function() N.ClearList(STATS_KEYS[statsMode] or "stats"); refreshStats() end)

  local searchBox = CreateFrame("Frame", nil, statsFrame, "BackdropTemplate")
  searchBox:SetHeight(22)
  searchBox:SetPoint("TOPLEFT", 12, -32)
  searchBox:SetPoint("RIGHT", clr, "LEFT", -8, 0)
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
    { key = "kos", label = "K", x = 16, w = 16 },
    { key = "name", label = "Name", x = 32, w = 120 },
    { key = "level", label = "Lvl", x = 154, w = 30 },
    { key = "class", label = "Class", x = 186, w = 64 },
    { key = "wins", label = "Win", x = 252, w = 34 },
    { key = "losses", label = "Loss", x = 288, w = 38 },
    { key = "zone", label = "Zone", x = 328, w = 104 },
    { key = "lastSeen", label = "Seen", right = -40, w = 54 },
  }
  for _, c in ipairs(cols) do
    local hb = CreateFrame("Button", nil, statsFrame)
    hb:SetSize(c.w, 16)
    if c.right then
      hb:SetPoint("TOPRIGHT", c.right, -58)
    else
      hb:SetPoint("TOPLEFT", c.x, -58)
    end
    hb.t = ns.Theme.Font(hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
    hb.t:SetPoint(c.right and "RIGHT" or "LEFT")
    hb.t:SetText(c.label)
    hb.t:SetTextColor(0.95, 0.72, 0.22)
    hb:SetScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Sort by " .. c.label, 0.95, 0.72, 0.22)
      GameTooltip:Show()
    end)
    hb:SetScript("OnLeave", function() GameTooltip:Hide() end)
    hb:SetScript("OnClick", function()
      if statsSort == c.key then statsAsc = not statsAsc else statsSort, statsAsc = c.key, false end
      scrollToTop(statsScroll)
      refreshStats()
    end)
  end

  statsScroll = CreateFrame("ScrollFrame", "KenshokinStatsScroll", statsFrame)
  statsScroll:SetPoint("TOPLEFT", 12, -76)
  statsScroll:SetPoint("BOTTOMRIGHT", -30, 16)
  statsScroll:HookScript("OnSizeChanged", function(self)
    statsChild:SetWidth(math.max(1, self:GetWidth()))
  end)
  statsScroll:SetClipsChildren(true)
  statsScroll:EnableMouseWheel(true)
  statsChild = CreateFrame("Frame", nil, statsScroll)
  statsChild:SetSize(1, 1)
  statsScroll:SetScrollChild(statsChild)

  statsScrollBar = CreateFrame("Slider", "KenshokinStatsScrollBar", statsFrame)
  statsScrollBar:SetPoint("TOPRIGHT", statsFrame, "TOPRIGHT", -6, -76)
  statsScrollBar:SetPoint("BOTTOMRIGHT", statsFrame, "BOTTOMRIGHT", -18, 20)
  statsScrollBar:SetWidth(16)
  statsScrollBar:EnableMouse(true)
  statsScrollBar:SetOrientation("VERTICAL")
  statsScrollBar.track = statsScrollBar:CreateTexture(nil, "BACKGROUND")
  statsScrollBar.track:SetAllPoints()
  statsScrollBar.track:SetColorTexture(0.08, 0.09, 0.12, 1)
  statsScrollBar.thumb = statsScrollBar:CreateTexture(nil, "OVERLAY")
  statsScrollBar.thumb:SetSize(12, 24)
  statsScrollBar.thumb:SetColorTexture(0.75, 0.58, 0.2, 1)
  statsScrollBar:SetThumbTexture(statsScrollBar.thumb)
  statsScrollBar:SetMinMaxValues(0, 0)
  statsScrollBar:SetValue(0)
  statsScrollBar:SetValueStep(21)
  statsScrollBar:SetObeyStepOnDrag(true)
  statsScrollBar:SetScript("OnValueChanged", function(_, value)
    if statsScroll then statsScroll:SetVerticalScroll(value) end
  end)
  statsScrollBar:Show()
  statsChild:SetScript("OnSizeChanged", function(_, _, height)
    local maxScroll = math.max(0, height - (statsScroll:GetHeight() or 0))
    statsScrollBar:SetMinMaxValues(0, maxScroll)
    statsScrollBar:SetValue(math.min(statsScrollBar:GetValue() or 0, maxScroll))
    statsScrollBar:SetShown(maxScroll > 0)
  end)
  statsScroll:SetScript("OnSizeChanged", function(_, width)
    if width and width > 0 then statsChild:SetWidth(width) end
  end)
  statsScroll:SetScript("OnMouseWheel", function(_, delta)
    local maxScroll = math.max(0, (statsChild:GetHeight() or 0) - (statsScroll:GetHeight() or 0))
    statsScrollBar:SetValue(math.max(0, math.min(maxScroll, statsScrollBar:GetValue() - delta * 21)))
  end)
  local grip = CreateFrame("Button", nil, statsFrame)
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel(statsScrollBar:GetFrameLevel() + 2)
  grip:SetHitRectInsets(-4, -4, -4, -4)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then statsFrame:StartSizing("BOTTOMRIGHT") end
  end)
  grip:SetScript("OnMouseUp", function() statsFrame:StopMovingOrSizing() end)
  return statsFrame
end

function N.ToggleStats()
  local f = ensureStatsFrame()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  statsMode = ((tonumber(db and db.settings and db.settings.statsList) or statsMode or 1) - 1) % #STATS_LABELS + 1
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

local statsRefreshPending = false
local function queueStatsRefresh()
  if not (C_Timer and C_Timer.After) then refreshStats(); return end
  if statsRefreshPending then return end
  statsRefreshPending = true
  C_Timer.After(0.25, function()
    statsRefreshPending = false
    refreshStats()
  end)
end

local function dropLive(key)
  live[key] = nil
end

local function unitDead(unit)
  if not unit or not UnitExists or not UnitExists(unit) then return false end
  local dead = UnitIsDead and UnitIsDead(unit)
  if ns.Util.IsSecret(dead) or dead ~= true then return false end
  if UnitIsFeignDeath then
    local feigning = UnitIsFeignDeath(unit)
    if not ns.Util.IsSecret(feigning) and feigning == true then return false end
  end
  return true
end

local function isKnownEnemy(key)
  if not key then return false end
  if live[key] or isBountyTarget(key) then return true end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return false end
  if type(db.enemySightings) == "table" and db.enemySightings[key] then return true end
  if type(db.targets) == "table" and db.targets[key] then return true end
  return false
end

local function resolveEnemyName(rawName)
  local safe = ns.Util.SafeName(rawName)
  local key = safe and ns.Util.NameKey(safe)
  if not key then return nil, nil end
  if isKnownEnemy(key) then
    local entry = live[key]
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    local rec = db and type(db.enemySightings) == "table" and db.enemySightings[key]
    local target = db and type(db.targets) == "table" and db.targets[key]
    return key, (entry and entry.name) or (rec and rec.name) or (target and target.name) or safe
  end
  if not key:find(" ", 1, true) then
    local prefix = key .. " "
    local matchKey, matchName, ambiguous = nil, nil, false
    local function scan(tbl, nameField)
      if ambiguous or type(tbl) ~= "table" then return end
      for k, v in pairs(tbl) do
        local tk = (type(v) == "table" and v.targetKey) or k
        if type(tk) == "string" and tk:sub(1, #prefix) == prefix then
          if matchKey and matchKey ~= tk then ambiguous = true; return end
          matchKey = tk
          matchName = (type(v) == "table" and (v[nameField] or v.name or v.target)) or tk
        end
      end
    end
    scan(live, "name")
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    if type(db) == "table" then
      scan(db.enemySightings, "name")
      scan(db.targets, "name")
      scan(db.reports, "target")
    end
    if matchKey and not ambiguous then
      return matchKey, ns.Util.SafeName(matchName) or safe
    end
  end
  return nil, nil
end

function N.RecordWin(key, fullName, info)
  if not key or ns.Util.InPvPInstance() then return false end
  if info and info.guid and not ns.Util.IsPlayerGUID(info.guid) then return false end
  local now = ns.Util.Now()
  if recentWins[key] and now - recentWins[key] < 10 then return false end
  recentWins[key] = now
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local prev = db and type(db.enemySightings) == "table" and db.enemySightings[key]
  if type(prev) == "table" and prev.guid and not ns.Util.IsPlayerGUID(prev.guid) then return false end
  local entry = info or live[key]
  local name = (entry and entry.name) or fullName or (prev and prev.name) or key
  local guid = (entry and entry.guid) or (prev and prev.guid)
  storeSighting({
    key = key,
    name = name,
    guid = guid,
    class = entry and entry.class,
    level = entry and entry.level,
    zone = entry and entry.zone,
    x = entry and entry.x,
    y = entry and entry.y,
    lastSeen = now,
  }, 1, 0)
  if ns.Targets and ns.Targets.Get then
    local target = ns.Targets.Get(key)
    if target then
      target.kills = (tonumber(target.kills) or 0) + 1
      target.lastSeen = now
    end
  end
  if ns.Payments and ns.Payments.RecordKill then
    ns.Payments.RecordKill(key, ns.Util.PlayerName())
  end
  queueRefresh()
  queueStatsRefresh()
  return true
end

local function pickDeadEngagedEnemy()
  if UnitExists and ns.Util.Bool(UnitExists("target")) == true and ns.Util.IsPlayerUnit("target")
      and (not UnitIsEnemy or ns.Util.Bool(UnitIsEnemy("player", "target")) ~= false) and unitDead("target") then
    local name = ns.Util.FullUnitName("target")
    local key = name and ns.Util.NameKey(name)
    if key then return key, name, live[key] end
  end
  local now = ns.Util.Now()
  local matchKey, matchEntry
  for k, entry in pairs(live) do
    local engaged = recentEngaged[k] and now - recentEngaged[k] <= 20
    local dead = (entry.plateUnit and unitDead(entry.plateUnit)) or (entry.unit and unitDead(entry.unit))
    if engaged and dead then
      if matchKey and matchKey ~= k then return nil end
      matchKey, matchEntry = k, entry
    end
  end
  if matchKey then return matchKey, matchEntry.name, matchEntry end
  return nil
end

function N.OnSecretPartyKill()
  if ns.Util.InPvPInstance() then return false end
  local key, name, entry = pickDeadEngagedEnemy()
  if key then return N.RecordWin(key, name, entry) end
  return false
end

function N.OnUnitDied(guid)
  if ns.Util.InPvPInstance() or not ns.Util.IsPlayerGUID(guid) then return false end
  local key, fullName = ns.Util.KeyFromGUID(guid)
  if not key or not isKnownEnemy(key) then return false end
  local now = ns.Util.Now()
  local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
  local recentlyInCombat = (not ns.Util.IsSecret(inCombat) and inCombat == true) or (now - lastCombatAt <= 10)
  local engaged = recentEngaged[key] and now - recentEngaged[key] <= 20
  local targeting = live[key] and live[key].targetingMe
  if recentlyInCombat and (engaged or targeting) then
    return N.RecordWin(key, fullName)
  end
  return false
end

function N.OnCombatMessage(event, msg)
  if ns.Util.InPvPInstance() or ns.Util.IsSecret(msg) or type(msg) ~= "string" then return false end
  if event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
    local victim = msg:match("^(.-)%s+dies,")
    if not victim then return false end
    local key, fullName = resolveEnemyName(victim)
    if key then return N.RecordWin(key, fullName) end
    return false
  elseif event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
    local victim, killer = msg:match("^(.+)%s+is slain by%s+(.+)[!%.]?$")
    if not victim then victim = msg:match("^(.+)%s+dies[!%.]?$") end
    if not victim then return false end
    local key, fullName = resolveEnemyName(victim)
    if not key then return false end
    local meName = ns.Util.PlayerName()
    local mine = killer and meName and ns.Util.SameCharacter(killer, meName)
    local now = ns.Util.Now()
    local engaged = recentEngaged[key] and now - recentEngaged[key] <= 20
    local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
    local recentlyInCombat = (not ns.Util.IsSecret(inCombat) and inCombat == true) or (now - lastCombatAt <= 10)
    if mine or (engaged and recentlyInCombat) then
      return N.RecordWin(key, fullName)
    end
  end
  return false
end

function N.OnPvPKillCredit()
  if ns.Util.InPvPInstance() or not GetPVPLifetimeStats then return false end
  local ok, hk = pcall(GetPVPLifetimeStats)
  if not ok or ns.Util.IsSecret(hk) or type(hk) ~= "number" then return false end
  if lastHKs == nil then
    lastHKs = hk
    return false
  end
  if hk <= lastHKs then
    lastHKs = hk
    return false
  end
  lastHKs = hk
  local key, name, entry = pickDeadEngagedEnemy()
  if key then return N.RecordWin(key, name, entry) end
  return false
end

local function scanUnit(unit, source)
  if ns.Util.InPvPInstance() then return end
  if not unit or not UnitExists or ns.Util.Bool(UnitExists(unit)) ~= true then return end
  if not ns.Util.IsPlayerUnit(unit) then return end
  if UnitIsEnemy and ns.Util.Bool(UnitIsEnemy("player", unit)) == false then return end
  if UnitCanAttack and ns.Util.Bool(UnitCanAttack("player", unit)) == false then return end
  local name = ns.Util.FullUnitName(unit)
  local key = name and ns.Util.NameKey(name)
  if not key then return end
  if N.IsIgnored(name) then
    if live[key] then dropLive(key); queueRefresh() end
    return
  end
  source = source or "target"
  local now = ns.Util.Now()
  local guid = UnitGUID and ns.Util.Unsecret(UnitGUID(unit), "string")
  if guid and not ns.Util.IsPlayerGUID(guid) then return end
  if guid then rememberGUID(guid, key, name) end
  local class
  if UnitClass then _, class = UnitClass(unit) end
  class = ns.Util.Unsecret(class, "string")
  local level = UnitLevel and ns.Util.Unsecret(UnitLevel(unit), "number") or 0
  local zone = GetRealZoneText and ns.Util.Unsecret(GetRealZoneText(), "string") or ""
  local px, py
  if C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition then
    local okMap, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    mapID = okMap and ns.Util.Unsecret(mapID, "number") or nil
    if mapID then
      local okPos, pos = pcall(C_Map.GetPlayerMapPosition, mapID, "player")
      if okPos and not ns.Util.IsSecret(pos) and pos then
        local vx, vy
        if pos.GetXY then
          local okXY
          okXY, vx, vy = pcall(pos.GetXY, pos)
          if not okXY then vx, vy = nil, nil end
        else
          vx, vy = pos.x, pos.y
        end
        vx, vy = ns.Util.Unsecret(vx, "number"), ns.Util.Unsecret(vy, "number")
        if vx and vy then
          px, py = math.floor(vx * 100 + 0.5), math.floor(vy * 100 + 0.5)
        end
      end
    end
  end
  local isTargeting = UnitIsUnit and UnitIsUnit(unit .. "target", "player")
  local targetingMe = not ns.Util.IsSecret(isTargeting) and isTargeting == true
  local inCombat = UnitAffectingCombat and UnitAffectingCombat("player")
  if not ns.Util.IsSecret(inCombat) and inCombat == true then
    lastCombatAt = now
    local unitCombat = UnitAffectingCombat(unit)
    local isTarget = UnitIsUnit and UnitIsUnit("target", unit)
    if targetingMe or (not ns.Util.IsSecret(isTarget) and isTarget == true) or (not ns.Util.IsSecret(unitCombat) and unitCombat == true) then
      recentEngaged[key] = now
    end
  elseif targetingMe then
    recentEngaged[key] = now
  end

  local prev = live[key]
  local entry = prev or { key = key, sources = {}, storedAt = 0, iconAt = 0 }
  local prevClass = prev and ns.Util.Unsecret(prev.class, "string") or nil
  entry.name, entry.class, entry.zone = name, class or prevClass, zone
  entry.guid = guid or entry.guid
  entry.x, entry.y = px or entry.x, py or entry.y
  entry.level = level > 0 and level or nil
  entry.lastSeen, entry.targetingMe, entry.unit = now, targetingMe, unit
  entry.dropAt = nil
  entry.distSq = unitDistanceSq(unit)
  entry.sources = entry.sources or {}
  entry.sources[source] = true
  if source == "plate" then entry.plateUnit = unit end
  live[key] = entry

  local isBounty = isBountyTarget(key) == true
  if not isBounty and N.IsKOS(name) and ns.Bounties and ns.Bounties.PostKOS then
    if ns.Bounties.PostKOS(name, true) then
      bountyTargets = nil
      isBounty = true
    end
  end
  entry.bounty = isBounty
  if not prev or (guid and prev.guid ~= guid) or now - (entry.storedAt or 0) >= 30 then
    storeSighting(entry)
    entry.storedAt = now
  end
  if isBounty then
    if not entry.raidIcon or now - (entry.iconAt or 0) >= 5 then
      entry.raidIcon = readRaidIcon(unit)
      entry.iconAt = now
    end
  else
    entry.raidIcon = nil
  end

  if not prev then queueRefresh() end
  local playedSound = false
  if isBounty and not (prev and prev.bounty) then
    playRaidWarning()
    playedSound = true
  end
  if targetingMe then
    if not (prev and prev.targetingMe) then
      entry.warnedAt = now
      if not playedSound then playRaidWarning() end
      queueRefresh()
    end
  end
  if prev and (prev.targetingMe ~= targetingMe or prevClass ~= entry.class or prev.level ~= entry.level or prev.bounty ~= isBounty) then
    queueRefresh()
  end
  return key
end

local function removeDelaySeconds()
  local v = ns.SettingsUI and ns.SettingsUI.Get and ns.SettingsUI.Get("nearbyRemoveDelay")
  if v == nil then
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    v = db and db.settings and db.settings.nearbyRemoveDelay
  end
  local n = tonumber(v)
  if not n then return 3 end
  return math.max(0, math.min(60, n))
end

local plateSeen = {}
local function scanPlates()
  if ns.Util.InPvPInstance() or not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
  local ok, plates = pcall(C_NamePlate.GetNamePlates)
  if not ok or type(plates) ~= "table" then return end
  for k in pairs(plateSeen) do plateSeen[k] = nil end
  for _, plate in ipairs(plates) do
    local unit = type(plate) == "table" and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
    if unit then
      local key = scanUnit(unit, "plate")
      if key then plateSeen[unit] = key end
    end
  end
  local now = ns.Util.Now()
  local clockNow = GetTime and GetTime() or now
  local delay = removeDelaySeconds()
  local changed = false
  for key, entry in pairs(live) do
    if entry.dropAt and clockNow >= entry.dropAt then
      dropLive(key)
      changed = true
    elseif entry.plateUnit then
      -- A removed plate, or the same plate token reused by a different player, schedules removal.
      if plateSeen[entry.plateUnit] ~= key then
        if delay <= 0 then
          dropLive(key)
          changed = true
        else
          entry.plateUnit = nil
          entry.unit = nil
          entry.dropAt = entry.dropAt or (clockNow + delay)
        end
      elseif now - (entry.lastSeen or 0) > LIVE_TTL then
        dropLive(key)
        changed = true
      end
    elseif not entry.dropAt and now - (entry.lastSeen or 0) > LIVE_TTL then
      dropLive(key)
      changed = true
    end
  end
  if changed then queueRefresh() end
end

local function onPlateRemoved(unit)
  local delay = removeDelaySeconds()
  local clockNow = GetTime and GetTime() or ns.Util.Now()
  local changed = false
  for key, entry in pairs(live) do
    if entry.plateUnit == unit then
      if delay <= 0 then
        dropLive(key)
        changed = true
      else
        entry.plateUnit = nil
        entry.unit = nil
        entry.dropAt = entry.dropAt or (clockNow + delay)
      end
    end
  end
  if changed then queueRefresh() end
end

function N.IsEnabled()
  local s = ns.DB and ns.DB.Get and ns.DB.Get() and ns.DB.Get().settings
  return not s or s.nearby ~= false
end

function N.SetEnabled(enabled)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings then db.settings.nearby = enabled == true end
  if not frame then return end
  local show = enabled == true and not ns.Util.InPvPInstance()
  if InCombatLockdown and InCombatLockdown() then
    frame.pendingEnabled = show
    return
  end
  frame.pendingEnabled = nil
  if show then frame:Show(); N.Refresh() else frame:Hide() end
end

function N.Refresh()
  if not frame or not frame:IsShown() then return end
  local modeKey = LIST_KEYS[listMode] or "nearby"
  if modeKey == "kos" then syncKOS() end
  local list
  if modeKey == "nearby" then
    list = (nearbyItems())
  else
    list = itemsForMode(modeKey)
  end
  titleText:SetText(string.format("%s (%d)", LIST_LABELS[listMode] or "Nearby", #list))

  -- Secure rows: their macro can only be rewritten out of combat, so the list keeps the
  -- names it had when combat started (as Spy does) rather than show a row that targets
  -- someone else.
  if not (InCombatLockdown and InCombatLockdown()) then
    local maxRows = math.min(#list, 50)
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
          elseif mouse == "RightButton" and down and self.targetName then
            if IsAltKeyDown() then
              N.ToggleIgnore(self.targetName)
              queueRefresh()
            else
              postKosBounty(self.targetName, true)
              queueRefresh()
            end
          end
        end)
        r:SetScript("OnEnter", function(self)
          if not self.targetName then return end
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(self.targetName, 1, 1, 1)
          GameTooltip:AddLine(string.format("%s %s  %s", tostring(self.itemLevel or "-"), tostring(self.itemClass or "-"), tostring(self.itemZone or "")), 0.75, 0.75, 0.75)
          if self.itemDistance then GameTooltip:AddLine(string.format("Distance: %d yd", self.itemDistance), 0.75, 0.75, 0.75) end
          if self.itemBounty then GameTooltip:AddLine("Active bounty", 0.95, 0.72, 0.22) end
          if self.itemKos and not self.itemBounty then GameTooltip:AddLine("Kill on sight", 0.95, 0.72, 0.22) end
          if self.itemIgnored then GameTooltip:AddLine("Ignored", 0.62, 0.62, 0.62) end
          GameTooltip:AddLine("Left-click: target", 0.7, 0.7, 0.7)
          GameTooltip:AddLine("Right-click: post Beri bounty & add KOS", 0.7, 0.7, 0.7)
          GameTooltip:AddLine("Alt+Right-click: " .. (self.itemIgnored and "unignore" or "ignore"), 0.7, 0.7, 0.7)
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
      local isBounty = item.bounty == true
      local isKos = isBounty or item.kos == true
      local isIgnored = item.ignored == true
      local bg
      if item.targetingMe then
        bg = BG_TARGETING
      elseif isBounty or isKos then
        bg = BG_BOUNTY_KOS
      elseif isIgnored then
        bg = BG_IGNORED
      elseif cc then
        bg = { (cc.r or 0.5) * 0.45, (cc.g or 0.5) * 0.45, (cc.b or 0.5) * 0.45, 0.92 }
      else
        bg = BG_DEFAULT
      end
      local br = item.targetingMe and BR_TARGETING or (isBounty and BR_BOUNTY) or (isKos and BR_KOS) or (isIgnored and BR_IGNORED) or (cc and { (cc.r or 0.5) * 0.7, (cc.g or 0.5) * 0.7, (cc.b or 0.5) * 0.7, 0.9 }) or BR_DEFAULT
      skin(r, bg, br)
      r.skull:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. tostring(item.raidIcon or 8))
      r.skull:SetShown(isKos)
      r.text:SetPoint("LEFT", isKos and 16 or 4, 0)
      local hex, lvlText = levelDifficultyHex(item.level)
      local nameHex = "ffffffff"
      if isIgnored then
        nameHex = "ff9e9e9e"
      elseif item.targetingMe and cc then
        nameHex = string.format("ff%02x%02x%02x", math.floor((cc.r or 1) * 255 + 0.5), math.floor((cc.g or 1) * 255 + 0.5), math.floor((cc.b or 1) * 255 + 0.5))
      end
      r.text:SetText(string.format("|c%s(%s)|r |c%s%s|r", hex, lvlText, nameHex, item.name))
      r.targetName, r.itemName = item.name, item.name
      r.itemClass, r.itemLevel, r.itemZone = item.class, item.level, item.zone
      r.itemKos, r.itemBounty, r.itemIgnored = isKos, isBounty, isIgnored
      r.itemDistance = item.distSq and math.floor(math.sqrt(item.distSq) + 0.5) or nil
      local macro = targetMacro(item.name)
      if r:GetAttribute("macrotext") ~= macro then r:SetAttribute("macrotext", macro) end
      r:Show()
    end
    for i = maxRows + 1, #rows do rows[i]:Hide() end
    local childH = math.max(1, maxRows > 0 and (maxRows * 18 - 2) or 1)
    if listChild then listChild:SetHeight(childH) end
    if listScroll then
      listScroll:SetPoint("BOTTOMRIGHT", -4, 4)
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if left and top then
      frame:ClearAllPoints()
      frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    local visibleRows = math.min(maxRows, 9)
    local contentH = visibleRows > 0 and (24 + visibleRows * 18) or 22
    frame:SetHeight(math.max(22, contentH))
    if listScroll and listScroll.GetVerticalScroll and listScroll.SetVerticalScroll then
      local scrollH = math.max(0, contentH - 26)
      local maxScroll = math.max(0, childH - scrollH)
      local cur = listScroll:GetVerticalScroll() or 0
      if cur > maxScroll then listScroll:SetVerticalScroll(maxScroll) end
    end
  end
  if statsFrame and statsFrame:IsShown() then queueStatsRefresh() end
end

if ns.Diagnostics then ns.Diagnostics.Wrap(N, "Refresh", "nearby.Refresh") end

function N.SetListMode(mode)
  mode = tonumber(mode) or 1
  listMode = ((mode - 1) % #LIST_LABELS) + 1
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings then db.settings.nearbyList = listMode end
  scrollToTop(listScroll)
  N.Refresh()
end

function N.NextList() N.SetListMode(listMode + 1) end
function N.PrevList() N.SetListMode(listMode - 1) end

function N.SetStatsMode(mode)
  mode = tonumber(mode) or 1
  statsMode = ((mode - 1) % #STATS_LABELS) + 1
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings then db.settings.statsList = statsMode end
  scrollToTop(statsScroll)
  refreshStats()
end

function N.NextStatsList() N.SetStatsMode(statsMode + 1) end
function N.PrevStatsList() N.SetStatsMode(statsMode - 1) end

function N.ClearList(modeKey)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return end
  local key = modeKey or (statsFrame and statsFrame:IsShown() and STATS_KEYS[statsMode]) or LIST_KEYS[listMode] or "nearby"
  if key == "stats" then
    local sightings = type(db.enemySightings) == "table" and db.enemySightings or {}
    local kept = 0
    for k in pairs(sightings) do
      if type(db.kos) == "table" and db.kos[k] then kept = kept + 1 else sightings[k] = nil end
    end
    db.enemySightings = sightings
    if ns.Util and ns.Util.Print then ns.Util.Print("Statistics cleared; " .. kept .. " KOS records kept.") end
  elseif key == "nearby" then
    live = {}
  elseif key == "hour" then
    local now = ns.Util.Now()
    for k, rec in pairs(type(db.enemySightings) == "table" and db.enemySightings or {}) do
      if now - (tonumber(rec and rec.lastSeen) or 0) <= 3600 and not (db.kos and db.kos[k]) then db.enemySightings[k] = nil end
    end
  elseif key == "ignore" then
    db.ignored = {}
  elseif key == "kos" then
    for k in pairs(type(db.kos) == "table" and db.kos or {}) do
      if not isBountyTarget(k) then db.kos[k] = nil end
    end
  end
  if key == "stats" then pruneStatistics() end
  N.Refresh()
  refreshStats()
end

local function savePos()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db or not frame then return end
  if InCombatLockdown and InCombatLockdown() then
    frame.pendingSavePos = true
    return
  end
  local left, top = frame:GetLeft(), frame:GetTop()
  if left and top then
    db.settings = db.settings or {}
    db.settings.nearbyPos = { left = left, top = top, width = math.max(188, frame:GetWidth() or 188) }
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
  end
end

local function restorePos()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local pos = db and db.settings and db.settings.nearbyPos
  frame:ClearAllPoints()
  local w = (type(pos) == "table" and type(pos.width) == "number") and math.max(188, pos.width) or 188
  if type(pos) == "table" and pos.height ~= nil then pos.height = nil end
  frame:SetSize(w, 22)
  if type(pos) == "table" and type(pos.left) == "number" and type(pos.top) == "number" then
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.left, pos.top)
  else
    frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -24, -220)
  end
end

function N.Init()
  if frame then
    syncKOS()
    N.SetEnabled(N.IsEnabled())
    return true
  end
  frame = CreateFrame("Frame", "KenshokinNearbyFrame", UIParent, "BackdropTemplate")
  frame:SetSize(188, 22)
  restorePos()
  ns.Theme.ScaleFrame(frame, 188, 240)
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
    if InCombatLockdown and InCombatLockdown() then
      frame.pendingSavePos = true
      return
    end
    self:StopMovingOrSizing()
    savePos()
  end)
  skin(frame, { 0.045, 0.052, 0.070, 0.92 }, { 0.62, 0.46, 0.16, 0.90 })

  local initDB = ns.DB and ns.DB.Get and ns.DB.Get()
  listMode = ((tonumber(initDB and initDB.settings and initDB.settings.nearbyList) or 1) - 1) % #LIST_LABELS + 1
  titleText = ns.Theme.Font(frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"), 10)
  titleText:SetPoint("TOPLEFT", 6, -5)
  titleText:SetJustifyH("LEFT")
  if titleText.SetWordWrap then titleText:SetWordWrap(false) end
  titleText:SetTextColor(0.95, 0.72, 0.22)
  titleText:SetText(LIST_LABELS[listMode] .. " (0)")

  closeBtn = closeButton(frame, "TOPRIGHT", -14, -1, "Close the Nearby window.", 20)
  closeBtn:SetScript("OnClick", function()
    N.SetEnabled(false)
    if ns.MainWindow and ns.MainWindow.Refresh then ns.MainWindow.Refresh() end
  end)
  statsBtn = iconButton(frame, "Interface\\Icons\\INV_Misc_Note_01", "Enemy statistics",
    "Open the enemy statistics and list history.", N.ToggleStats, -36)
  clearBtn = iconButton(frame, "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Clear list",
    "Clear the list currently shown.", function() N.ClearList() end, -54)
  nextBtn = iconButton(frame, "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", "Next list",
    "Cycle to the next list: Nearby, Last Hour, Ignore or KOS.", function() N.NextList() end, -72, nil, 18)
  prevBtn = iconButton(frame, "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up", "Previous list",
    "Cycle to the previous list: Nearby, Last Hour, Ignore or KOS.", function() N.PrevList() end, -90, nil, 18)
  titleText:SetPoint("RIGHT", prevBtn, "LEFT", -4, 0)

  listScroll = CreateFrame("ScrollFrame", nil, frame)
  listScroll:SetPoint("TOPLEFT", 4, -22)
  listScroll:SetPoint("BOTTOMRIGHT", -4, 4)
  listScroll:SetClipsChildren(true)
  listScroll:EnableMouseWheel(true)
  listChild = CreateFrame("Frame", nil, listScroll)
  listChild:SetSize(180, 1)
  listScroll:SetScrollChild(listChild)
  listScroll:SetScript("OnSizeChanged", function(_, w)
    if not w or w <= 0 then return end
    if InCombatLockdown and InCombatLockdown() then
      frame.pendingListWidth = w
    else
      frame.pendingListWidth = nil
      listChild:SetWidth(w)
    end
  end)
  listScroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self:GetVerticalScroll() or 0
    local maxScroll = math.max(0, (listChild:GetHeight() or 0) - (self:GetHeight() or 0))
    local nextScroll = math.max(0, math.min(maxScroll, cur - delta * 18))
    self:SetVerticalScroll(nextScroll)
  end)

  arrowFrame = CreateFrame("Frame", "KenshokinTargetArrowFrame", UIParent, "BackdropTemplate")
  arrowFrame:SetSize(180, 82)
  ns.Theme.ScaleFrame(arrowFrame, 180, 82)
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
      frame:StartSizing("RIGHT")
    end
  end)
  resizeBtn:SetScript("OnMouseUp", function()
    if InCombatLockdown and InCombatLockdown() then
      frame.pendingSavePos = true
      return
    end
    frame:StopMovingOrSizing()
    savePos()
  end)

  function N.SetTestTracker(enabled)
    testTracker = enabled == true
    if ns.Util and ns.Util.Print then
      ns.Util.Print("Target tracker test: " .. (testTracker and "ON (forced display)" or "OFF (normal)"))
    end
    updateTargetArrow()
  end

  local watcher = CreateFrame("Frame")
  for _, ev in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "UNIT_TARGET", "PLAYER_DEAD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do
    watcher:RegisterEvent(ev)
  end
  pcall(watcher.RegisterEvent, watcher, "PARTY_KILL")
  if GetPVPLifetimeStats then
    local okHK, hk = pcall(GetPVPLifetimeStats)
    if okHK and not ns.Util.IsSecret(hk) and type(hk) == "number" then lastHKs = hk end
  end
  watcher:SetScript("OnEvent", function(_, event, a, b)
    if event == "NAME_PLATE_UNIT_ADDED" then scanUnit(a, "plate")
    elseif event == "NAME_PLATE_UNIT_REMOVED" then onPlateRemoved(a)
    elseif event == "PLAYER_TARGET_CHANGED" then scanUnit("target", "target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then scanUnit("mouseover", "mouseover")
    elseif event == "PLAYER_ENTERING_WORLD" then
      if ns.Util.InPvPInstance() then
        for k in pairs(live) do live[k] = nil end
        for k in pairs(recentEngaged) do recentEngaged[k] = nil end
        if arrowFrame and arrowFrame:IsShown() then arrowFrame:Hide() end
      end
      N.SetEnabled(N.IsEnabled())
      if GetPVPLifetimeStats then
        local okHK, hk = pcall(GetPVPLifetimeStats)
        if okHK and not ns.Util.IsSecret(hk) and type(hk) == "number" then lastHKs = hk end
      end
    elseif event == "PLAYER_REGEN_DISABLED" then
      lastCombatAt = ns.Util.Now()
    elseif event == "PARTY_KILL" then
      if ns.Util.InPvPInstance() or ns.Util.IsSecret(a) or ns.Util.IsSecret(b) then return end
      local me = UnitGUID and UnitGUID("player")
      local pet = UnitGUID and UnitGUID("pet")
      if me and (a == me or (pet and a == pet)) and b then
        local key, fullName = ns.Util.KeyFromGUID(b)
        if key then N.RecordWin(key, fullName) end
      elseif me and b == me and a then
        local key, fullName = ns.Util.KeyFromGUID(a)
        if key then lastLossAt = ns.Util.Now(); storeSighting({ key = key, name = fullName or key, lastSeen = lastLossAt }, 0, 1); N.Refresh() end
      end
    elseif event == "PLAYER_DEAD" then
      if ns.Util.InPvPInstance() then return end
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
      lastCombatAt = ns.Util.Now()
      if frame.pendingListWidth then
        local w = frame.pendingListWidth
        frame.pendingListWidth = nil
        if listChild then listChild:SetWidth(w) end
      end
      if frame.pendingSavePos then
        frame.pendingSavePos = nil
        frame.pendingSaveHeight = nil
        pcall(frame.StopMovingOrSizing, frame)
        savePos()
      end
      if frame.pendingEnabled ~= nil then
        frame.pendingEnabled = nil
        N.SetEnabled(N.IsEnabled())
      end
      N.Refresh()
    elseif a then
      local source = tostring(a):find("^nameplate") and "plate" or "target"
      scanUnit(a, source)
    end
  end)
  watcher:SetScript("OnUpdate", function(self, elapsed)
    if ns.Util.InPvPInstance() then return end
    elapsed = elapsed or 0
    self.plateT = (self.plateT or 0) + elapsed
    if self.plateT >= PLATE_SCAN_INTERVAL then
      self.plateT = 0
      scanPlates()
    end
    self.dirT = (self.dirT or 0) + elapsed
    if self.dirT >= 0.03 then
      self.dirT = 0
      if arrowFrame and (arrowFrame:IsShown() or testTracker or next(live) ~= nil) then updateTargetArrow() end
    end
    self.t = (self.t or 0) + elapsed
    if self.t >= 5 then
      self.t = 0
      if listMode == 1 and next(live) ~= nil then N.Refresh() end
    end
  end)

  N.SetEnabled(N.IsEnabled())
  return true
end

ns.Events.On("BOUNTY_CHANGED", function()
  bountyTargets = nil
  syncKOS()
  if frame then queueRefresh() end
  if statsFrame and statsFrame:IsShown() then queueStatsRefresh() end
end)
