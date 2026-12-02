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

function P.Place(parent, cell)
  if not parent or not cell or cell.x < 0 or cell.x > 1 or cell.y < 0 or cell.y > 1 then return nil end
  local marker = CreateFrame("Frame", nil, parent)
  local size = math.min(24, 8 + (cell.count or 1) * 2)
  marker:SetSize(size, size)
  local texture = marker:CreateTexture(nil, "OVERLAY")
  texture:SetAllPoints()
  texture:SetColorTexture(1, 0.15, 0.05, math.min(0.85, 0.2 + (cell.intensity or 0) * 0.65))
  local width, height = parent:GetWidth(), parent:GetHeight()
  if not width or width <= 0 then return nil end
  marker:SetPoint("CENTER", parent, "TOPLEFT", cell.x * width, -cell.y * height)
  marker:Show()
  return marker
end

function P.Sync(parent, provider, points)
  if not provider then return end
  provider.markers = provider.markers or {}
  local width = parent and parent.GetWidth and parent:GetWidth() or 0
  local height = parent and parent.GetHeight and parent:GetHeight() or 0
  local used = 0
  for _, cell in ipairs(points or {}) do
    local x, y = tonumber(cell.x), tonumber(cell.y)
    if parent and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 and width > 0 then
      used = used + 1
      local marker = provider.markers[used]
      if not marker then
        marker = CreateFrame("Frame", nil, parent)
        marker.texture = marker:CreateTexture(nil, "OVERLAY")
        marker.texture:SetAllPoints()
        provider.markers[used] = marker
      end
      marker:SetParent(parent)
      marker:ClearAllPoints()
      marker:SetSize(math.min(24, 8 + (cell.count or 1) * 2), math.min(24, 8 + (cell.count or 1) * 2))
      marker.texture:SetColorTexture(1, 0.15, 0.05, math.min(0.85, 0.2 + (cell.intensity or 0) * 0.65))
      marker:SetPoint("CENTER", parent, "TOPLEFT", x * width, -y * height)
      marker:Show()
    end
  end
  for index = used + 1, #provider.markers do provider.markers[index]:Hide() end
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
