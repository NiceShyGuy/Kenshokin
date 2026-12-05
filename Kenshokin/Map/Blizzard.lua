local _, ns = ...

ns.MapBlizzard = {}
local M = ns.MapBlizzard

local function parentOf(canvas)
  local scroll = canvas and canvas.ScrollContainer and canvas.ScrollContainer.Child
  return scroll or canvas
end

function M.Refresh()
  local provider = M.provider
  if not provider or not provider.mapCanvas then return end
  if IsInInstance and IsInInstance() then return end
  if WorldMapFrame and not WorldMapFrame:IsShown() then return end
  if ns.MapOpen and ns.MapOpen.Stitched and ns.MapOpen.Stitched() then
    ns.Pins.Clear(provider)
    return
  end
  if M.last and GetTime() - M.last < 10 then return end
  M.last = GetTime()
  ns.Pins.Clear(provider)
  local mapID = ns.Pins.MapID(provider.mapCanvas)
  if not mapID or ns.Pins.InstanceMap(mapID) then return end
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  if settings.heatMap == false then return end
  local parent = parentOf(provider.mapCanvas)
  for _, cell in ipairs(ns.Heat.Aggregates(mapID, settings.mapWindow)) do
    local marker = ns.Pins.Place(parent, cell)
    if marker then provider.markers[#provider.markers + 1] = marker end
  end
  if ns.Pins.Spread then ns.Pins.Spread(parent, provider) end
end

if ns.Diagnostics then ns.Diagnostics.Wrap(M, "Refresh", "map.BlizzardRefresh") end

function M.Init()
  if not WorldMapFrame or not WorldMapFrame.AddDataProvider or not MapCanvasDataProviderMixin then return false end
  if M.provider then return true end
  local provider = CreateFromMixins(MapCanvasDataProviderMixin)
  provider.markers = {}
  function provider:OnAdded(canvas) self.mapCanvas = canvas; M.Refresh() end
  function provider:OnRemoved() ns.Pins.Clear(self); self.mapCanvas = nil end
  function provider:RefreshAllData() M.Refresh() end
  WorldMapFrame:AddDataProvider(provider)
  if hooksecurefunc and WorldMapFrame.SetMapID then
    hooksecurefunc(WorldMapFrame, "SetMapID", function() M.last = nil; M.Refresh() end)
  end
  if WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", function() M.last = nil; M.Refresh() end)
  end
  if WorldMapFrame.ScrollContainer and hooksecurefunc and WorldMapFrame.ScrollContainer.OnCanvasScaleChanged then
    hooksecurefunc(WorldMapFrame.ScrollContainer, "OnCanvasScaleChanged", function() M.last = nil; M.Refresh() end)
  end
  if ns.Events and ns.Events.On then
    ns.Events.On("BOUNTY_SPOTTED", function()
      if WorldMapFrame and WorldMapFrame:IsShown() then M.last = nil; M.Refresh() end
    end)
  end
  M.provider = provider
  return true
end
