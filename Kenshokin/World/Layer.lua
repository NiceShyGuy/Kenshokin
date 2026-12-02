local _, ns = ...

ns.Layer = {}
local L = ns.Layer
local votes, canonical, seen = {}, {}, {}

L.PRIVATE_BUILD, L.STALE_FOR, L.SHARD_QUIET, L.VOTES, L.LAYER_TTL = 71037, 10, 3, 5, 3600

function L.Key(id)
  if type(id) ~= "string" then return id end
  return id:match("^(%d+)%-") or id
end

function L.Same(a, b)
  if a == nil or b == nil then return false end
  return a == b or L.Key(a) == L.Key(b)
end

function L.Build()
  if not GetBuildInfo then return 0 end
  local _, _, _, build = GetBuildInfo()
  return tonumber(build) or 0
end

function L.Private()
  return L.Build() >= L.PRIVATE_BUILD
end

function L.MarkTransfer()
  L.transferredAt = GetTime()
  seen = {}
end

local function zoneText()
  if type(GetRealZoneText) == "function" then
    local ok, z = pcall(GetRealZoneText)
    if ok and type(z) == "string" and z ~= "" and not ns.Util.IsSecret(z) then return z end
  end
  return nil
end

local function isPlaceholder(value)
  if type(value) ~= "string" or value == "" then return true end
  local low = value:lower()
  if low:find("unknown", 1, true) or low:find("detecting", 1, true) or low:find("flight", 1, true) then return true end
  if value == "Current layer" or value == "New layer" then return true end
  return false
end

local function labelFrom(object, field)
  local text = object and object[field]
  if not text or type(text.GetText) ~= "function" then return nil end
  local ok, value = pcall(text.GetText, text)
  if ok and not isPlaceholder(value) then return value end
  return nil
end

function L.Current()
  local z = zoneText()
  local panel = labelFrom(_G.LayerSwapPanel, "layer")
  local detail = labelFrom(_G.LayerSwapPanel, "detail")
  if panel then
    if detail and detail:find(" - ", 1, true) then
      local id, dz = detail:match("^(.-)%s+%-%s+(.+)$")
      if id and dz then return panel .. " (" .. id .. ") - " .. dz, "layerswap" end
    end
    return z and (panel .. " - " .. z) or panel, "layerswap"
  end
  if detail then
    local id, dz = detail:match("^(.-)%s+%-%s+(.+)$")
    if id and dz then
      return "Layer " .. id .. " - " .. dz, "layerswap"
    end
    return z and ("Layer " .. detail .. " - " .. z) or ("Layer " .. detail), "layerswap"
  end
  if type(_G.LayerSwapDB) == "table" and type(_G.LayerSwapDB.own) == "table" and _G.LayerSwapDB.own.id then
    local own = _G.LayerSwapDB.own
    if not z or not own.zone or own.zone == z then
      local id = tostring(own.id)
      return z and ("Layer " .. id .. " - " .. z) or ("Layer " .. id), "layerswap"
    end
  end
  local mini = labelFrom(_G.LayerSwapMini, "text")
  if mini then
    local short = mini:match("^(Layer%s+%S+)") or mini
    return z and (short .. " - " .. z) or short, "layerswap"
  end
  if LibStub then
    local ldb = LibStub("LibDataBroker-1.1", true)
    local obj = ldb and ldb:GetDataObjectByName("LayerSwap")
    if obj and not isPlaceholder(obj.text) then
      return z and not obj.text:find(z, 1, true) and (obj.text .. " - " .. z) or obj.text, "layerswap"
    end
  end
  if L.Private() then return z and ("Layer unknown - " .. z) or "Layer unknown", "private" end
  for _, id in pairs(canonical) do
    if id then
      local full = tostring(id)
      return z and ("Layer " .. full .. " - " .. z) or ("Layer " .. full), "shared"
    end
  end
  return z and ("Layer unknown - " .. z) or "Layer unknown", nil
end

function L.Observe(unit)
  if L.Private() then return nil, "private" end
  if UnitPlayerControlled and UnitPlayerControlled(unit) then return nil end
  local guid = UnitGUID and UnitGUID(unit)
  if ns.Util.IsSecret(guid) or type(guid) ~= "string" then return nil end
  local kind, _, server, _, zone = strsplit("-", guid)
  if (kind ~= "Creature" and kind ~= "Vehicle") or not server or not zone then return nil end
  local now = GetTime()
  if L.transferredAt and now - L.transferredAt < L.STALE_FOR and seen[guid] then return nil, "private" end
  seen[guid] = true
  local key = zone
  votes[key] = votes[key] or {}
  local list, id = votes[key], server .. "-" .. zone
  local found = false
  for _, vote in ipairs(list) do
    if vote.guid == guid then vote.t, found = now, true end
  end
  if not found then list[#list + 1] = { id = id, t = now, guid = guid } end
  while #list > L.VOTES do table.remove(list, 1) end
  local counts = {}
  for _, vote in ipairs(list) do
    if now - vote.t <= L.LAYER_TTL then counts[vote.id] = (counts[vote.id] or 0) + 1 end
  end
  local quiet = not L.transferredAt or now - L.transferredAt >= L.SHARD_QUIET
  for voteID, count in pairs(counts) do
    if count >= 2 or (quiet and count >= 1) then
      canonical[key] = canonical[key] or voteID
      return canonical[key], "shared"
    end
  end
  return nil, nil
end

function L.Init()
  L.startedAt = GetTime()
  if L.frame then return end
  L.frame = CreateFrame("Frame")
  L.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  L.frame:RegisterEvent("PLAYER_TARGET_CHANGED")
  L.frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
  L.frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  if L.frame.RegisterEvent then pcall(L.frame.RegisterEvent, L.frame, "SHARD_TRANSFER") end
  L.frame:SetScript("OnEvent", function(_, event, unit)
    if event == "SHARD_TRANSFER" then
      L.MarkTransfer()
    elseif event == "PLAYER_ENTERING_WORLD" then
      seen = {}
      L.Observe("target")
      L.Observe("mouseover")
      if C_NamePlate and type(C_NamePlate.GetNamePlates) == "function" then
        local ok, plates = pcall(C_NamePlate.GetNamePlates)
        if ok and type(plates) == "table" then
          for _, plate in ipairs(plates) do
            local u = type(plate) == "table" and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
            if u then L.Observe(u) end
          end
        end
      end
    elseif event == "PLAYER_TARGET_CHANGED" then
      L.Observe("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
      L.Observe("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" and unit then
      L.Observe(unit)
    end
  end)
end
