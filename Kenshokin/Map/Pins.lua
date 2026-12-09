local _, ns = ...

ns.Pins = {}
local P = ns.Pins

function P.Clear(provider)
  for _, marker in ipairs(provider.markers or {}) do
    marker:Hide()
    marker:SetParent(nil)
  end
  provider.markers = {}
end

-- Hide markers but keep their frames for reuse the next time the map is shown.
function P.Hide(provider)
  for _, marker in ipairs(provider.markers or {}) do marker:Hide() end
end

local function classColor(classFile)
  if classFile and _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[classFile] then
    local c = _G.RAID_CLASS_COLORS[classFile]
    return c.r or 1, c.g or 0.25, c.b or 0.15
  end
  return 1, 0.25, 0.15
end

local function classLabel(classFile)
  if type(classFile) ~= "string" or classFile == "" then return "" end
  if _G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[classFile] then
    return _G.LOCALIZED_CLASS_NAMES_MALE[classFile]
  end
  return classFile:sub(1, 1):upper() .. classFile:sub(2):lower()
end

local function ageText(t)
  if type(t) ~= "number" or t <= 0 then return "?" end
  local d = math.max(0, ns.Util.Now() - t)
  if d < 60 then return d .. "s ago" end
  if d < 3600 then return math.floor(d / 60) .. "m ago" end
  if d < 86400 then return math.floor(d / 3600) .. "h ago" end
  return math.floor(d / 86400) .. "d ago"
end

local RACE_MAP = {
  scourge = "Undead", ["morto-vivo"] = "Undead", ["no-muerto"] = "Undead", ["no-muerta"] = "Undead",
  ["mort-vivant"] = "Undead", untoter = "Undead",
  nightelf = "Night Elf", ["elfo nocturno"] = "Night Elf", ["elfa nocturna"] = "Night Elf",
  ["elfo de la noche"] = "Night Elf", ["elfa de la noche"] = "Night Elf", ["elfo noturno"] = "Night Elf",
  ["elfe de la nuit"] = "Night Elf", nachtelf = "Night Elf",
  bloodelf = "Blood Elf", ["elfo de sangre"] = "Blood Elf", ["elfa de sangre"] = "Blood Elf",
  ["elfo sangrento"] = "Blood Elf", ["elfe de sang"] = "Blood Elf", blutelf = "Blood Elf",
  highelf = "High Elf", ["elfo noble"] = "High Elf", ["elfo nobre"] = "High Elf",
  ["haut-elfe"] = "High Elf", hochelf = "High Elf",
  humano = "Human", humana = "Human", humain = "Human", mensch = "Human",
  enano = "Dwarf", enana = "Dwarf", ["anão"] = "Dwarf", nain = "Dwarf", zwerg = "Dwarf",
  gnomo = "Gnome", gnoma = "Gnome", gnom = "Gnome",
  orco = "Orc", orque = "Orc", ork = "Orc",
  trol = "Troll",
  tauren = "Tauren",
  draenei = "Draenei",
  goblin = "Goblin",
  worgen = "Worgen", huargen = "Worgen",
}

local function raceLabel(race)
  if type(race) ~= "string" or race == "" then return nil end
  return RACE_MAP[race:lower()] or race
end

local function zoneLabel(s, cell)
  if type(s) ~= "table" then return "?" end
  local mapID = tonumber(s.mapID) or (cell and tonumber(cell.mapID))
  local z = ns.Util and ns.Util.MapName and ns.Util.MapName(mapID)
  if not z or z == "" then z = s.zoneName or s.zone end
  z = (z and z ~= "") and z or "?"
  if type(s.x) == "number" and type(s.y) == "number" then
    return string.format("%s (%.1f, %.1f)", z, s.x * 100, s.y * 100)
  end
  return z
end

local function onPinEnter(self)
  local cell = self.cell
  if not cell or not GameTooltip then return end
  GameTooltip:SetOwner(self, (cell.x or 0) > 0.5 and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
  local info = cell.lead or (cell.targets and cell.targets[1]) or {}
  local r, g, b = classColor(info.class or cell.class)
  GameTooltip:SetText(info.name or "Unknown target", r, g, b)
  if info.guild and info.guild ~= "" then
    GameTooltip:AddLine("<" .. tostring(info.guild) .. ">", 0.25, 1, 0.25)
  end
  local desc = {}
  if info.level and info.level > 0 then
    if ns.Theme and ns.Theme.DifficultyColor then
      local lr, lg, lb = ns.Theme.DifficultyColor(info.level)
      desc[#desc + 1] = string.format("|cff%02x%02x%02xLevel %d|r", math.floor(lr * 255 + 0.5), math.floor(lg * 255 + 0.5), math.floor(lb * 255 + 0.5), info.level)
    else
      desc[#desc + 1] = "Level " .. tostring(info.level)
    end
  end
  local rLbl = raceLabel(info.race)
  if rLbl and rLbl ~= "" then desc[#desc + 1] = rLbl end
  local cl = classLabel(info.class or cell.class)
  if cl ~= "" then desc[#desc + 1] = cl end
  if #desc > 0 then GameTooltip:AddLine(table.concat(desc, " "), 0.85, 0.85, 0.85) end
  local report = info.key and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(info.key)
  if type(report) == "table" then
    local beri = ns.Beri and ns.Beri.ForTarget and ns.Beri.ForTarget(info.key) or 0
    local db = ns.DB and ns.DB.Get and ns.DB.Get()
    local mode = (db and db.settings and db.settings.unverified) or "grey"
    local totalGold = 0
    if ns.Bounties and ns.Bounties.List then
      for _, r in ipairs(ns.Bounties.List()) do
        if r.targetKey == info.key and r.state == "open" and (mode ~= "hide" or r.verified == true) and r.reward and r.reward.kind == "gold" then
          totalGold = totalGold + (tonumber(r.reward.amount) or 0)
        end
      end
    end
    local rw = (totalGold > 0 and ns.Util and ns.Util.CopperToGold and ns.Util.CopperToGold(totalGold))
      or (ns.Theme and ns.Theme.Reward and ns.Theme.Reward(report))
      or "no reward"
    GameTooltip:AddLine(string.format("Bounty: %s (%d Beri)", rw, beri), 0.94, 0.72, 0.25)
  end
  local s = info.sighting
  if type(s) == "table" then
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Last seen", zoneLabel(s, cell) .. ", " .. ageText(s.t), 1, 1, 1, 0.65, 0.68, 0.72)
    if s.layer and s.layer ~= "" then
      GameTooltip:AddDoubleLine("Layer", tostring(s.layer), 1, 1, 1, 0.65, 0.68, 0.72)
    end
    local cnt = info.sightingsCount or cell.count or 1
    GameTooltip:AddDoubleLine("Seen", string.format("%d time%s", cnt, cnt == 1 and "" or "s"), 1, 1, 1, 0.65, 0.68, 0.72)
    GameTooltip:AddDoubleLine("You won / they won", string.format("%d / %d", info.wins or 0, info.losses or 0), 1, 1, 1, 0.65, 0.68, 0.72)
    GameTooltip:AddLine(" ")
    local by = s.by
    if by and by ~= "" and by ~= "WantedDeadOrDead" and by ~= "HeadHunter" and by ~= "External" then
      GameTooltip:AddLine("Seen here " .. ageText(s.t) .. " by " .. tostring(by), 0.65, 0.68, 0.72)
    else
      GameTooltip:AddLine("Seen here " .. ageText(s.t), 0.65, 0.68, 0.72)
    end
  end
  if (_G.C_AddOns and _G.C_AddOns.IsAddOnLoaded and _G.C_AddOns.IsAddOnLoaded("ShortestPathForever"))
    or (_G.IsAddOnLoaded and _G.IsAddOnLoaded("ShortestPathForever")) then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shift-click to plan a journey here", 0.25, 0.85, 0.25)
  end
  GameTooltip:Show()
end

local function onPinLeave()
  if GameTooltip then GameTooltip:Hide() end
end

local function onPinMouseUp(self, button)
  if button ~= "LeftButton" then return end
  if IsShiftKeyDown and IsShiftKeyDown() then
    if _G.WorldMapFrame and type(_G.WorldMapFrame.ProcessCanvasClickHandlers) == "function" then
      local ok, handled = pcall(_G.WorldMapFrame.ProcessCanvasClickHandlers, _G.WorldMapFrame, "LeftButton")
      if ok and handled then return end
    end
    local s = self.cell and self.cell.lead and self.cell.lead.sighting
    local mapID = s and tonumber(s.mapID) or (_G.WorldMapFrame and _G.WorldMapFrame.GetMapID and _G.WorldMapFrame:GetMapID())
    local x = (s and tonumber(s.x)) or (self.cell and self.cell.x)
    local y = (s and tonumber(s.y)) or (self.cell and self.cell.y)
    if mapID and x and y and _G.C_Map and _G.C_Map.SetUserWaypoint and _G.UiMapPoint and _G.UiMapPoint.CreateFromCoordinates then
      local pt = _G.UiMapPoint.CreateFromCoordinates(mapID, x, y)
      if pt then
        pcall(_G.C_Map.SetUserWaypoint, pt)
        if _G.C_SuperTrack and _G.C_SuperTrack.SetSuperTrackedUserWaypoint then
          pcall(_G.C_SuperTrack.SetSuperTrackedUserWaypoint, true)
        end
        if _G.ShortestPathForeverTravelToPinButton and type(_G.ShortestPathForeverTravelToPinButton.Click) == "function" then
          pcall(_G.ShortestPathForeverTravelToPinButton.Click, _G.ShortestPathForeverTravelToPinButton)
        end
      end
    end
    return
  end
  local key = self.cell and self.cell.lead and self.cell.lead.key
  if not key then return end
  P.selectedTargetKey = key
  if ns.MainWindow and ns.MainWindow.SelectTarget then
    ns.MainWindow.SelectTarget(key)
  end
  if ns.MapOpen and ns.MapOpen.Stitched and ns.MapOpen.Stitched() and ns.MapOpen.Redraw then
    ns.MapOpen.Redraw()
  elseif ns.MapBlizzard and ns.MapBlizzard.Refresh then
    ns.MapBlizzard.last = nil
    ns.MapBlizzard.Refresh()
  end
end

local function setupMarker(marker)
  marker:EnableMouse(true)
  marker:SetScript("OnEnter", onPinEnter)
  marker:SetScript("OnLeave", onPinLeave)
  marker:SetScript("OnMouseUp", onPinMouseUp)
end

local function canvasScale(parent)
  if parent and type(parent.GetEffectiveScale) == "function" then
    local base = (_G.WorldMapFrame and type(_G.WorldMapFrame.GetEffectiveScale) == "function" and _G.WorldMapFrame:GetEffectiveScale())
      or (_G.UIParent and type(_G.UIParent.GetEffectiveScale) == "function" and _G.UIParent:GetEffectiveScale())
      or 1
    local ok, eff = pcall(parent.GetEffectiveScale, parent)
    if ok and type(eff) == "number" and eff > 0 and base > 0 then
      return math.max(0.2, math.min(4, eff / base))
    end
  end
  local sc = _G.WorldMapFrame and _G.WorldMapFrame.ScrollContainer
  if sc and type(sc.GetCanvasScale) == "function" then
    local ok, s = pcall(sc.GetCanvasScale, sc)
    if ok and type(s) == "number" and s > 0 then
      return math.max(0.2, math.min(4, s))
    end
  end
  return 1
end

function P.Spread(parent, provider)
  if not parent or not provider or not provider.markers then return end
  local width = parent.GetWidth and parent:GetWidth() or 0
  local height = parent.GetHeight and parent:GetHeight() or 0
  if width <= 1 or height <= 1 then
    for _, marker in ipairs(provider.markers) do marker:Hide() end
    return
  end
  local scale = canvasScale(parent)
  provider._lastScale = scale
  local active = {}
  for _, marker in ipairs(provider.markers) do
    if marker._placed and marker._x and marker._y then
      active[#active + 1] = {
        m = marker,
        px = marker._x * width * scale,
        py = -marker._y * height * scale,
        k = (marker.cell and marker.cell.lead and marker.cell.lead.key) or "",
      }
    end
  end
  if #active > 120 then
    for _, item in ipairs(active) do
      item.m:SetScale(1 / scale)
      item.m:ClearAllPoints()
      item.m:SetPoint("CENTER", parent, "TOPLEFT", item.px, item.py)
      item.m:Show()
    end
    return
  end
  local used, buckets = {}, {}
  local cellSize, thresh2 = 11, 11 * 11
  for i, item in ipairs(active) do
    local bx, by = math.floor(item.px / cellSize), math.floor(item.py / cellSize)
    item.bx, item.by = bx, by
    local key = (bx + 5000) * 10000 + (by + 5000)
    local bucket = buckets[key] or {}
    bucket[#bucket + 1] = i
    buckets[key] = bucket
  end
  for i = 1, #active do
    if not used[i] then
      local seed = active[i]
      used[i] = true
      local group = { seed }
      for ox = -1, 1 do
        for oy = -1, 1 do
          local bucket = buckets[(seed.bx + ox + 5000) * 10000 + (seed.by + oy + 5000)]
          for _, j in ipairs(bucket or {}) do
            if not used[j] then
              local dx = active[j].px - seed.px
              local dy = active[j].py - seed.py
              if dx * dx + dy * dy <= thresh2 then
                used[j] = true
                group[#group + 1] = active[j]
              end
            end
          end
        end
      end
      if #group == 1 then
        local it = group[1]
        it.m:SetScale(1 / scale)
        it.m:ClearAllPoints()
        it.m:SetPoint("CENTER", parent, "TOPLEFT", it.px, it.py)
        it.m:Show()
      else
        table.sort(group, function(a, b) return a.k < b.k end)
        local cx, cy = 0, 0
        for _, it in ipairs(group) do cx, cy = cx + it.px, cy + it.py end
        cx, cy = cx / #group, cy / #group
        local n = #group
        local rad = n == 2 and 7 or (n <= 4 and 10 or 13)
        for idx, it in ipairs(group) do
          local ox, oy = 0, 0
          if n == 2 then
            ox = idx == 1 and -7 or 7
          else
            local ang = (2 * math.pi * (idx - 1)) / n
            ox = math.cos(ang) * rad
            oy = math.sin(ang) * rad
          end
          it.m:SetScale(1 / scale)
          it.m:ClearAllPoints()
          it.m:SetPoint("CENTER", parent, "TOPLEFT", cx + ox, cy + oy)
          it.m:Show()
        end
      end
    end
  end
end

function P.Rescale(parent, provider)
  if not parent or not provider or not provider.markers then return end
  local scale = canvasScale(parent)
  if provider._lastScale and math.abs(scale - provider._lastScale) < 0.01 then return end
  P.Spread(parent, provider)
end

function P.CanvasScale(parent)
  return canvasScale(parent)
end

local function isSelectedCell(cell)
  local sel = P.selectedTargetKey
  if not sel or type(cell) ~= "table" then return false end
  return cell.lead and cell.lead.key == sel
end

local function ensureLayers(marker)
  if not marker.bg then
    marker.bg = marker:CreateTexture(nil, "BACKGROUND")
    marker.bg:SetAllPoints()
  end
  if not marker.goldRing then
    marker.goldRing = marker:CreateTexture(nil, "BORDER")
    marker.goldRing:SetPoint("TOPLEFT", 1, -1)
    marker.goldRing:SetPoint("BOTTOMRIGHT", -1, 1)
    marker.goldRing:SetColorTexture(1, 0.82, 0.12, 1)
  end
  if not marker.innerBlack then
    marker.innerBlack = marker:CreateTexture(nil, "ARTWORK")
    marker.innerBlack:SetPoint("TOPLEFT", 3, -3)
    marker.innerBlack:SetPoint("BOTTOMRIGHT", -3, 3)
    marker.innerBlack:SetColorTexture(0, 0, 0, 0.9)
  end
  if not marker.texture then
    marker.texture = marker:CreateTexture(nil, "OVERLAY")
  end
end

local function styleMarker(marker, cell, baseLvl, openMapOffset)
  ensureLayers(marker)
  local selected = isSelectedCell(cell)
  local pad = selected and 4 or 1
  marker:SetSize(selected and 16 or 10, selected and 16 or 10)
  marker.bg:SetColorTexture(0, 0, 0, selected and 0.9 or 0.85)
  marker.goldRing:SetShown(selected)
  marker.innerBlack:SetShown(selected)
  marker.texture:ClearAllPoints()
  marker.texture:SetPoint("TOPLEFT", pad, -pad)
  marker.texture:SetPoint("BOTTOMRIGHT", -pad, pad)
  local r, g, b = classColor(cell.class)
  marker.texture:SetColorTexture(r, g, b, selected and 1 or math.min(0.95, 0.65 + (cell.intensity or 0) * 0.3))
  local offset = selected and (openMapOffset and 30 or 2600) or (openMapOffset and 5 or 2500)
  marker:SetFrameLevel(math.min(9500, baseLvl + offset))
end

function P.Place(parent, cell)
  if not parent or not cell or cell.x < 0 or cell.x > 1 or cell.y < 0 or cell.y > 1 then return nil end
  local width, height = parent:GetWidth(), parent:GetHeight()
  if not width or width <= 1 or not height or height <= 1 then return nil end
  local marker = CreateFrame("Frame", nil, parent)
  marker:Hide()
  marker:SetScale(0.01)
  local baseLvl = parent.GetFrameLevel and parent:GetFrameLevel() or 1
  styleMarker(marker, cell, baseLvl, false)
  marker.cell = cell
  marker._x = cell.x
  marker._y = cell.y
  marker._placed = true
  setupMarker(marker)
  return marker
end

function P.Sync(parent, provider, points, openMapOffset)
  if not provider or (IsInInstance and IsInInstance()) then return end
  provider.markers = provider.markers or {}
  local width = parent and parent.GetWidth and parent:GetWidth() or 0
  local height = parent and parent.GetHeight and parent:GetHeight() or 0
  local used = 0
  for _, cell in ipairs(points or {}) do
    local x, y = tonumber(cell.x), tonumber(cell.y)
    if parent and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 and width > 1 and height > 1 then
      used = used + 1
      local marker = provider.markers[used]
      if not marker then
        marker = CreateFrame("Frame", nil, parent)
        marker:Hide()
        marker:SetScale(0.01)
        setupMarker(marker)
        provider.markers[used] = marker
      else
        marker:Hide()
      end
      marker.cell = cell
      marker._x = x
      marker._y = y
      marker._placed = true
      if marker:GetParent() ~= parent then marker:SetParent(parent) end
      local baseLvl = parent.GetFrameLevel and parent:GetFrameLevel() or 1
      styleMarker(marker, cell, baseLvl, openMapOffset ~= false)
    end
  end
  for index = used + 1, #provider.markers do
    provider.markers[index]._placed = false
    provider.markers[index]:Hide()
  end
  P.Spread(parent, provider)
end

function P.MapID(canvas)
  if not canvas or type(canvas.GetMapID) ~= "function" then return nil end
  if securecall then
    local ok, id = pcall(securecall, canvas.GetMapID, canvas)
    if ok then return id end
  end
  local ok, id = pcall(canvas.GetMapID, canvas)
  return ok and id or nil
end

function P.InstanceMap(mapID)
  if IsInInstance and IsInInstance() then return true end
  if not mapID or not C_Map or type(C_Map.GetMapInfo) ~= "function" then return false end
  local ok, info = pcall(C_Map.GetMapInfo, mapID)
  if not ok or type(info) ~= "table" then return false end
  local dungeon = Enum and Enum.UIMapType and Enum.UIMapType.Dungeon
  local raid = Enum and Enum.UIMapType and Enum.UIMapType.Raid
  return info.mapType == dungeon or info.mapType == raid or info.mapType == 4 or info.mapType == 5
end
