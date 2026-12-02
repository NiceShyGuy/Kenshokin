local _, ns = ...

ns.MapOpen = {}
local M = ns.MapOpen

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
  return M.overlay
end

local function refreshBlizzard()
  if ns.MapBlizzard and ns.MapBlizzard.Refresh then
    ns.MapBlizzard.last = nil
    ns.MapBlizzard.Refresh()
  end
end

local function draw()
  local api = M.api
  if not api or not M.Stitched() then
    if M.overlay then M.overlay:Hide() end
    refreshBlizzard()
    return
  end
  local frame = overlay()
  if not frame then return end
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  if settings.heatMap == false then
    frame:Hide()
    refreshBlizzard()
    return
  end
  local parent = WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child or WorldMapFrame
  frame:SetParent(parent)
  frame:SetAllPoints(parent)
  local art = type(api.ArtTopLevel) == "function" and api.ArtTopLevel() or 1
  frame:SetFrameLevel((tonumber(art) or 1) + 1)
  frame:Show()
  local points = {}
  local cells = ns.Heat and ns.Heat.Stitched(settings.mapWindow) or {}
  for index = 1, math.min(80, #cells) do
    local cell = cells[index]
    local x, y = canvasPoint(api, cell)
    if x and y then
      points[#points + 1] = { x = x, y = y, count = cell.count, intensity = cell.intensity }
    end
  end
  ns.Pins.Sync(frame, M.pins, points)
  refreshBlizzard()
end

function M.Redraw()
  draw()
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
    pcall(api.RegisterCallback, api, ns, "OpenMap_StitchedChanged", draw)
    pcall(api.RegisterCallback, api, ns, "OpenMap_ViewChanged", draw)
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
        draw()
      end,
    })
  end
  draw()
  return M.active
end
