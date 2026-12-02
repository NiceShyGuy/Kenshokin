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

local function labelFrom(object, field)
  local text = object and object[field]
  if not text or type(text.GetText) ~= "function" then return nil end
  if text.IsShown and not text:IsShown() then return nil end
  local ok, value = pcall(text.GetText, text)
  if ok and type(value) == "string" and value ~= "" and value ~= "Current layer" and value ~= "New layer" then
    return value
  end
  return nil
end

function L.Current()
  local panel = labelFrom(_G.LayerSwapPanel, "layer") or labelFrom(_G.LayerSwapMini, "text")
  if panel then return panel, "layerswap" end
  if L.Private() then return "Layer unknown", "private" end
  for _, id in pairs(canonical) do
    if id then return tostring(id), "shared" end
  end
  return "Layer unknown", nil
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
  for voteID, count in pairs(counts) do
    if count >= 2 then
      canonical[key] = canonical[key] or voteID
      return canonical[key], "shared"
    end
  end
  local quiet = not L.transferredAt or now - L.transferredAt >= L.SHARD_QUIET
  if not canonical[key] and quiet and now - (L.startedAt or now) >= L.STALE_FOR and counts[id] == 1 then
    return nil, "provisional"
  end
  return nil, nil
end

function L.Init()
  L.startedAt = GetTime()
  if L.frame then return end
  L.frame = CreateFrame("Frame")
  L.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  if L.frame.RegisterEvent then pcall(L.frame.RegisterEvent, L.frame, "SHARD_TRANSFER") end
  L.frame:SetScript("OnEvent", function(_, event)
    if event == "SHARD_TRANSFER" or event == "PLAYER_ENTERING_WORLD" then L.MarkTransfer() end
  end)
end
