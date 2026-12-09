local _, ns = ...

ns.MapBlizzard = {}
local M = ns.MapBlizzard

local function parentOf(canvas)
  local scroll = canvas and canvas.ScrollContainer and canvas.ScrollContainer.Child
  return scroll or canvas
end

function M.RefreshNow()
  local provider = M.provider
  if not provider or not provider.mapCanvas then return end
  if IsInInstance and IsInInstance() then return end
  if WorldMapFrame and not WorldMapFrame:IsShown() then return end
  if ns.MapOpen and ns.MapOpen.Stitched and ns.MapOpen.Stitched() then
    ns.Pins.Hide(provider)
    return
  end
  local mapID = ns.Pins.MapID(provider.mapCanvas)
  local settings = ns.DB.Get() and ns.DB.Get().settings or {}
  if not mapID or ns.Pins.InstanceMap(mapID) or settings.heatMap == false then
    ns.Pins.Hide(provider)
    return
  end
  local parent = parentOf(provider.mapCanvas)
  -- The map calls RefreshAllData/SetMapID/OnShow hooks several times per open; skip
  -- the data pass and marker restyle when nothing that affects the pins changed.
  local scale = ns.Pins.CanvasScale and ns.Pins.CanvasScale(parent) or 1
  local width = parent and parent.GetWidth and parent:GetWidth() or 0
  local sig = table.concat({
    tostring(mapID), tostring(settings.mapWindow), tostring(ns.Heat.epoch),
    tostring(ns.Pins.selectedTargetKey), tostring(width), tostring(scale),
  }, "|")
  if M._sig == sig then return end
  M._sig = sig
  M.last = GetTime()
  local points = ns.Heat.Aggregates(mapID, settings.mapWindow)
  -- Sync reuses the provider's marker frames; Clear + Place rebuilt every marker
  -- (and its textures) each time the map opened or changed map.
  if ns.Pins.Sync then
    ns.Pins.Sync(parent, provider, points, false)
  else
    ns.Pins.Clear(provider)
    for _, cell in ipairs(points) do
      local marker = ns.Pins.Place(parent, cell)
      if marker then provider.markers[#provider.markers + 1] = marker end
    end
    if ns.Pins.Spread then ns.Pins.Spread(parent, provider) end
  end
end

local refreshQueued = false
-- Pin building is deferred one frame so the click that opens the map (or changes
-- map) never pays for it; repeated hook calls in the same frame coalesce.
function M.Refresh()
  if refreshQueued then return end
  if not (C_Timer and C_Timer.After) then return M.RefreshNow() end
  refreshQueued = true
  C_Timer.After(0, function()
    refreshQueued = false
    M.RefreshNow()
  end)
end

if ns.Diagnostics then ns.Diagnostics.Wrap(M, "RefreshNow", "map.BlizzardRefresh") end

function M.Init()
  if not WorldMapFrame or not WorldMapFrame.AddDataProvider or not MapCanvasDataProviderMixin then return false end
  if M.provider then return true end
  local provider = CreateFromMixins(MapCanvasDataProviderMixin)
  provider.markers = {}
  function provider:OnAdded(canvas) self.mapCanvas = canvas; M._sig = nil; M.Refresh() end
  function provider:OnRemoved() ns.Pins.Clear(self); self.mapCanvas = nil; M._sig = nil end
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
