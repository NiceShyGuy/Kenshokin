local _, ns = ...

ns.MapOpen = {}
local M = ns.MapOpen

local ns_drawQueued = false
local draw

local function queueDraw()
  if not (C_Timer and C_Timer.After) then if draw then draw() end; return end
  if ns_drawQueued then return end
  ns_drawQueued = true
  C_Timer.After(0, function()
    ns_drawQueued = false
    if draw then draw() end
  end)
end

local function canvasPoint(api, cell)
  if type(cell) ~= "table" then return nil end
  if cell.continent and cell.worldX and cell.worldY and type(api.CanvasFromWorldPos) == "function" then
    local ok, x, y = pcall(api.CanvasFromWorldPos, cell.continent, cell.worldX, cell.worldY)
    if ok and type(x) == "number" and type(y) == "number" then return x, y end
  end
  if type(api.WorldFromMap) ~= "function" or type(cell.mapID) ~= "number" or type(cell.x) ~= "number" or type(cell.y) ~= "number" then
    return nil
  end
  local ok, u, v = pcall(api.WorldFromMap, cell.mapID, cell.x, cell.y)
  if not ok or type(u) ~= "number" or type(v) ~= "number" then return nil end
  local host = WorldMapFrame and ns.Pins.MapID(WorldMapFrame)
  if not host or type(api.MapFromWorld) ~= "function" then return nil end
  local placed, x, y = pcall(api.MapFromWorld, host, u, v)
  if not placed or type(x) ~= "number" or type(y) ~= "number" then return nil end
  return x, y
end

function M.Stitched()
  local api = M.api or _G.OpenMapAPI
  if type(api) ~= "table" or type(api.IsStitched) ~= "function" then return false end
  local ok, stitched = pcall(api.IsStitched)
  return ok and stitched == true
end

local function overlay()
  if M.overlay or not WorldMapFrame then return M.overlay end
  local parent = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child or WorldMapFrame
  M.overlay = CreateFrame("Frame", nil, parent)
  M.overlay:SetAllPoints(parent)
  M.overlay:EnableMouse(false)
  M.pins = { markers = {} }
  M.overlay:SetScript("OnUpdate", function(self, elapsed)
    if not self:IsShown() or (IsInInstance and IsInInstance()) then return end
    self._scaleElapsed = (self._scaleElapsed or 0) + (elapsed or 0)
    if self._scaleElapsed < 0.25 then return end
    self._scaleElapsed = 0
    if ns_drawQueued then return end
    local api = M.api
    if api and M.Stitched() then
      local host = WorldMapFrame and ns.Pins and ns.Pins.MapID and ns.Pins.MapID(WorldMapFrame)
      local w = self.GetWidth and self:GetWidth() or 0
      local art = type(api.ArtTopLevel) == "function" and tonumber(api.ArtTopLevel()) or 1
      if host ~= M._lastHost or math.abs(w - (M._lastW or 0)) > 0.5 or art ~= M._lastArt then
        M.Redraw()
        return
      end
    end
    if ns.Pins and ns.Pins.Rescale then ns.Pins.Rescale(self, M.pins) end
  end)
  return M.overlay
end

local function refreshBlizzard()
  if ns.MapBlizzard and ns.MapBlizzard.Refresh then
    ns.MapBlizzard.last = nil
    ns.MapBlizzard.Refresh()
  end
end

draw = function()
  local api = M.api
  if not WorldMapFrame or not WorldMapFrame:IsShown() then
    if M.overlay then M.overlay:Hide() end
    return
  end
  if IsInInstance and IsInInstance() then
    if M.overlay then M.overlay:Hide() end
    return
  end
  local db = ns.DB.Get()
  if not db or not db.settings or db.settings.heatMap == false then
    if M.overlay then M.overlay:Hide() end
    refreshBlizzard()
    return
  end
  if not api or not M.Stitched() then
    if M.overlay then M.overlay:Hide() end
    refreshBlizzard()
    return
  end
  if IsInInstance and IsInInstance() then return end
  local frame = overlay()
  if not frame then return end
  if ns.MapBlizzard and ns.MapBlizzard.provider then
    if ns.Pins.Hide then ns.Pins.Hide(ns.MapBlizzard.provider) else ns.Pins.Clear(ns.MapBlizzard.provider) end
  end
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  if settings.heatMap == false then
    frame:Hide()
    refreshBlizzard()
    return
  end
  local parent = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child or WorldMapFrame
  frame:SetParent(parent)
  frame:SetAllPoints(parent)
  local art = type(api.ArtTopLevel) == "function" and tonumber(api.ArtTopLevel()) or 1
  local baseLvl = parent.GetFrameLevel and parent:GetFrameLevel() or 1
  frame:SetFrameLevel(math.min(9490, math.max(art + 2500, baseLvl + 2500)))
  M._lastHost = WorldMapFrame and ns.Pins and ns.Pins.MapID and ns.Pins.MapID(WorldMapFrame) or nil
  M._lastW = frame.GetWidth and frame:GetWidth() or 0
  M._lastArt = art
  frame:Show()
  local sig = table.concat({
    tostring(M._lastHost), tostring(M._lastW), tostring(art),
    tostring(settings.mapWindow), tostring(selected), tostring(ns.Heat and ns.Heat.epoch),
  }, "|")
  if M._drawSig == sig then return end
  M._drawSig = sig
  local points = {}
  local cells = ns.Heat and ns.Heat.Stitched(settings.mapWindow) or {}
  local selected = ns.Pins and ns.Pins.selectedTargetKey
  local limit = math.min(120, #cells)
  for index = 1, #cells do
    local cell = cells[index]
    local hasSelected = false
    if selected and index > limit then
      for _, t in ipairs(cell.targets or {}) do
        if t.key == selected then hasSelected = true; break end
      end
    end
    if index <= limit or hasSelected then
      local x, y = canvasPoint(api, cell)
      if x and y then
        points[#points + 1] = {
          x = x, y = y, count = cell.count, intensity = cell.intensity,
          targets = cell.targets, lead = cell.lead, class = cell.class,
        }
      end
    end
  end
  if selected then
    local foundSel = false
    for _, point in ipairs(points) do
      local targets = point.targets or {}
      for index = #targets, 1, -1 do
        if targets[index].key == selected then
          foundSel = true
          if index > 1 then table.insert(targets, 1, table.remove(targets, index)) end
          point.lead, point.class = targets[1], targets[1].class
          local s = targets[1].sighting
          if type(s) == "table" and tonumber(s.mapID) and type(s.x) == "number" and type(s.y) == "number" then
            local sx, sy = canvasPoint(api, { mapID = tonumber(s.mapID), x = s.x, y = s.y })
            if sx and sy then point.x, point.y = sx, sy end
          end
          break
        end
      end
    end
    if not foundSel and ns.Targets and ns.Targets.Get and ns.Bounties and ns.Bounties.ForTarget and ns.Bounties.ForTarget(selected) then
      local t = ns.Targets.Get(selected)
      local s = t and t.lastSighting
      local smap = type(s) == "table" and (tonumber(s.mapID) or (ns.Util and ns.Util.ZoneNameToMapID and ns.Util.ZoneNameToMapID(s.zoneName or s.zone)))
      if smap and type(s.x) == "number" and type(s.y) == "number" then
        local sx, sy = canvasPoint(api, { mapID = smap, x = s.x, y = s.y })
        if sx and sy then
          local lead = { key = selected, name = t.name, class = t.class, level = t.level, t = tonumber(s.t) or 0, sighting = s }
          points[#points + 1] = { x = sx, y = sy, count = 1, intensity = 1, targets = { lead }, lead = lead, class = t.class }
        end
      end
    end
  end
  ns.Pins.Sync(frame, M.pins, points)
end

function M.Redraw()
  queueDraw()
end

function M.Init()
  local api = _G.OpenMapAPI
  if type(api) ~= "table" or (api.major and api.major ~= 1) then
    M.active = false
    return false
  end
  M.api = api
  M.active = type(api.IsStitched) == "function"
  overlay()
  if type(api.RegisterCallback) == "function" then
    pcall(api.RegisterCallback, api, ns, "OpenMap_StitchedChanged", queueDraw)
    pcall(api.RegisterCallback, api, ns, "OpenMap_ViewChanged", queueDraw)
  end
  if type(api.RegisterMenuToggle) == "function" then
    pcall(api.RegisterMenuToggle, api, "Kenshokin", {
      id = "kenshokin.heat", label = "Kenshokin heat", section = "Other addons",
      get = function()
        local settings = ns.DB.Get() and ns.DB.Get().settings
        return not settings or settings.heatMap ~= false
      end,
      set = function(value)
        if ns.SettingsUI then ns.SettingsUI.Set("heatMap", value and true or false) end
        queueDraw()
      end,
    })
  end
  if ns.Events and ns.Events.On then
    ns.Events.On("BOUNTY_SPOTTED", function()
    if WorldMapFrame and WorldMapFrame:IsShown() then queueDraw() end
  end)
  end
  if WorldMapFrame and hooksecurefunc and WorldMapFrame.SetMapID then
    hooksecurefunc(WorldMapFrame, "SetMapID", queueDraw)
  end
  if WorldMapFrame and WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", queueDraw)
  end
  if ns.Diagnostics then ns.Diagnostics.Wrap(M, "Redraw", "map.OpenMapRedraw") end
  draw()
  return M.active
end
