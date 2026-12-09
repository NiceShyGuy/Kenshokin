local _, ns = ...

ns.Layer = { known = {}, hostedGuests = {} }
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
  if not unit or ns.Util.IsSecret(unit) then return nil end
  if UnitExists and not UnitExists(unit) then return nil end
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

local function validLayerID(id)
  if type(id) ~= "string" and type(id) ~= "number" then return nil end
  local s = tostring(id):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or s == "-" or isPlaceholder(s) then return nil end
  s = s:gsub("^Layer%s+", "")
  if s == "" or isPlaceholder(s) then return nil end
  return s
end

function L.NoteLayer(id, zone, source, sender, ts)
  local clean = validLayerID(id)
  if not clean then return nil end
  local now = ns.Util and ns.Util.Now and ns.Util.Now() or time()
  local t = tonumber(ts) or now
  if t > now + 300 or now - t > L.LAYER_TTL then return nil end
  local z = (type(zone) == "string" and zone ~= "" and zone ~= "-") and zone or zoneText() or "Unknown"
  local lk = tostring(L.Key(clean))
  local myKey = ns.Util and ns.Util.PlayerKey and ns.Util.PlayerKey() or nil
  local sk = (sender and ns.Util and ns.Util.NameKey) and ns.Util.NameKey(sender) or nil
  if sk then
    for otherKey, other in pairs(L.known) do
      if otherKey ~= lk and type(other) == "table" and type(other.peers) == "table" then
        other.peers[sk] = nil
      end
    end
  end
  local entry = L.known[lk]
  if not entry or t >= (entry.last or 0) then
    local peers = entry and entry.peers or {}
    entry = { id = clean, key = lk, zone = z, last = t, source = source or "local", peers = peers }
    L.known[lk] = entry
  end
  if sk and sk ~= myKey then
    entry.peers[sk] = now
  end
  if (source == "local" or source == "layerswap") and ns.Transport and ns.Transport.Send then
    local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or 0
    ns.Transport.Send("LAYER", { clean, tonumber(mapID) or 0, z, t })
  end
  return entry
end

function L.ImportLayerSwap()
  -- Do not import historical LayerSwapDB.layers with no active Kenshokin peer.
end

function L.CurrentID()
  local z = zoneText()
  if type(_G.LayerSwapDB) == "table" and type(_G.LayerSwapDB.own) == "table" and _G.LayerSwapDB.own.id then
    local own = _G.LayerSwapDB.own
    if not z or not own.zone or own.zone == z then
      local id = validLayerID(own.id)
      if id then
        L.NoteLayer(id, z or own.zone, "layerswap")
        return id, z or own.zone, "layerswap"
      end
    end
  end
  local detail = labelFrom(_G.LayerSwapPanel, "detail")
  if detail then
    local id, dz = detail:match("^(.-)%s+%-%s+(.+)$")
    local clean = validLayerID(id or detail)
    if clean then
      L.NoteLayer(clean, dz or z, "layerswap")
      return clean, dz or z, "layerswap"
    end
  end
  local mini = labelFrom(_G.LayerSwapMini, "text")
  if mini then
    local id = mini:match("^Layer%s+(%S+)")
    local clean = validLayerID(id)
    if clean then
      L.NoteLayer(clean, z, "layerswap")
      return clean, z, "layerswap"
    end
  end
  for _, id in pairs(canonical) do
    local clean = validLayerID(id)
    if clean then
      L.NoteLayer(clean, z, "shared")
      return clean, z, "shared"
    end
  end
  return nil, z, nil
end

function L.KnownLayers(zoneFilter)
  local curID, curZone = L.CurrentID()
  local myKey = ns.Util and ns.Util.PlayerKey and ns.Util.PlayerKey() or nil
  local now = ns.Util and ns.Util.Now and ns.Util.Now() or time()
  local out = {}
  for k, entry in pairs(L.known) do
    if type(entry) ~= "table" or now - (entry.last or 0) > L.LAYER_TTL then
      L.known[k] = nil
    else
      for pk, pt in pairs(entry.peers or {}) do
        if pk == myKey or now - pt > L.LAYER_TTL then entry.peers[pk] = nil end
      end
      local peerCount = 0
      for _ in pairs(entry.peers or {}) do peerCount = peerCount + 1 end
      local isCurrent = curID ~= nil and L.Same(curID, entry.id)
      if not isCurrent and peerCount == 0 then
        L.known[k] = nil
      elseif not zoneFilter or entry.zone == zoneFilter then
        out[#out + 1] = {
          id = entry.id,
          key = entry.key,
          zone = entry.zone,
          last = entry.last,
          source = entry.source,
          peerCount = peerCount,
          isCurrent = isCurrent,
        }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.isCurrent ~= b.isCurrent then return a.isCurrent end
    local az = (a.zone == curZone) and 1 or 0
    local bz = (b.zone == curZone) and 1 or 0
    if az ~= bz then return az > bz end
    if a.last ~= b.last then return a.last > b.last end
    return tostring(a.id) < tostring(b.id)
  end)
  return out
end

local lastBroadcastID, lastBroadcastZone, lastBroadcastAt = nil, nil, 0

function L.BroadcastCurrent(force)
  if not ns.Transport or not ns.Transport.Send then return false end
  local id, z = L.CurrentID()
  if not id then return false end
  local now = GetTime and GetTime() or 0
  local changed = id ~= lastBroadcastID or z ~= lastBroadcastZone
  if not force and not changed and now - lastBroadcastAt < 120 then
    return false
  end
  lastBroadcastID, lastBroadcastZone, lastBroadcastAt = id, z, now
  local mapID = C_Map and C_Map.GetBestMapForUnit and select(2, pcall(C_Map.GetBestMapForUnit, "player")) or 0
  ns.Transport.Send("LAYER", { id, tonumber(mapID) or 0, z or "-", ns.Util.Now() })
  return true
end

local function leaveGroup()
  local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
  if type(leave) == "function" then pcall(leave) end
end

local function completePendingSwap()
  local p = L.pendingSwap
  if not p then return end
  L.pendingSwap = nil
  if ns.Transport and ns.Transport.Send then
    ns.Transport.Send("SWAP_DONE", { p.host or "-", ns.Util.PlayerName(), ns.Util.Now() })
    if ns.Transport.Flush then ns.Transport.Flush() end
  end
  local autoLeave = (ns.SettingsUI and ns.SettingsUI.Get and ns.SettingsUI.Get("autoLeaveLayerSwap") == true)
    or (ns.DB and ns.DB.Get and ns.DB.Get().settings and ns.DB.Get().settings.autoLeaveLayerSwap == true)
  if autoLeave and IsInGroup and IsInGroup() then
    local swapGroup = {
      startedAt = GetTime and GetTime() or 0,
      leaveAt = (GetTime and GetTime() or 0) + 6,
    }
    L.autoLeaveGroup = swapGroup
    local function leaveAfterDelay()
      if L.autoLeaveGroup ~= swapGroup then return end
      if IsInGroup and IsInGroup() then
        leaveGroup()
      end
      L.autoLeaveGroup = nil
    end
    if C_Timer and C_Timer.After then C_Timer.After(6, leaveAfterDelay) else leaveAfterDelay() end
  end
  if ns.Util and ns.Util.Print then
    if autoLeave then
      ns.Util.Print("Layer swap complete (" .. tostring(p.targetLayer) .. "). Auto-leaving group in 6 seconds.")
    else
      ns.Util.Print("Layer swap complete (" .. tostring(p.targetLayer) .. "). Staying in group to keep layer; leave manually when ready.")
    end
  end
end

function L.RequestSwap(targetLayerID, targetZone)
  local clean = validLayerID(targetLayerID)
  if not clean then return false, "Invalid layer." end
  local curID, curZone = L.CurrentID()
  if curID and L.Same(curID, clean) then
    return false, "Already on that layer."
  end
  if IsInGroup and IsInGroup() and not L.pendingSwap then
    return false, "Leave your current group before requesting a layer swap."
  end
  if not ns.Transport or not ns.Transport.Send then return false, "Transport unavailable." end
  local z = (type(targetZone) == "string" and targetZone ~= "") and targetZone or curZone or "-"
  L.pendingSwap = {
    targetLayer = clean,
    targetKey = L.Key(clean),
    zone = z,
    requestedAt = GetTime and GetTime() or 0,
  }
  ns.Transport.Send("SWAP_REQ", { ns.Util.PlayerName(), clean, z, ns.Util.Now() })
  if ns.Transport.Flush then ns.Transport.Flush() end
  if ns.Util and ns.Util.Print then
    ns.Util.Print("Requested layer swap to " .. clean .. (z ~= "-" and (" (" .. z .. ")") or "") .. " from Kenshokin peers.")
  end
  return true
end

function L.GetTrackedTarget()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  return db and db.trackedTargetKey or nil
end

function L.CheckTrackedTarget(key)
  local tracked = L.GetTrackedTarget()
  if not tracked or (key and key ~= tracked) then return false end
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(tracked)
  local s = target and target.lastSighting
  if type(s) ~= "table" or not s.layer then return false end
  local curID, curZone = L.CurrentID()
  if curID and L.Same(curID, s.layer) then return false end
  if curZone and s.zoneName and s.zoneName ~= "" and curZone ~= s.zoneName then return false end
  local now = GetTime and GetTime() or 0
  if L.lastAutoSwapAt and now - L.lastAutoSwapAt < 15 then return false end
  L.lastAutoSwapAt = now
  return L.RequestSwap(s.layer, s.zoneName)
end

function L.SetTrackedTarget(targetKey)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if not db then return nil end
  local key = targetKey and (ns.Util.NameKey(targetKey) or targetKey) or nil
  if key and db.trackedTargetKey == key then
    db.trackedTargetKey = nil
    return nil
  end
  db.trackedTargetKey = key
  if key then L.CheckTrackedTarget(key) end
  return db.trackedTargetKey
end

function L.Init()
  L.startedAt = GetTime()
  if L.frame then return end
  L.frame = CreateFrame("Frame")
  L.frame:RegisterEvent("PLAYER_ENTERING_WORLD")
  L.frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
  L.frame:RegisterEvent("PLAYER_TARGET_CHANGED")
  L.frame:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
  L.frame:RegisterEvent("NAME_PLATE_UNIT_ADDED")
  L.frame:RegisterEvent("PARTY_INVITE_REQUEST")
  L.frame:RegisterEvent("GROUP_ROSTER_UPDATE")
  pcall(L.frame.RegisterEvent, L.frame, "SHARD_TRANSFER")
  L.frame:SetScript("OnEvent", function(_, event, arg1)
    if event == "SHARD_TRANSFER" then
      L.MarkTransfer()
      if L.pendingSwap and L.pendingSwap.joinedAt then completePendingSwap() end
      L.BroadcastCurrent(true)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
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
      L.BroadcastCurrent(true)
    elseif event == "PLAYER_TARGET_CHANGED" then
      L.Observe("target")
      L.BroadcastCurrent()
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
      if ns.Util.IsSecret(UnitGUID and UnitGUID("mouseover")) then return end
      L.Observe("mouseover")
    elseif event == "NAME_PLATE_UNIT_ADDED" and arg1 then
      L.Observe(arg1)
    elseif event == "PARTY_INVITE_REQUEST" and arg1 then
      local p = L.pendingSwap
      if p and (GetTime() - p.requestedAt) <= 30 then
        p.host = arg1
        p.joinedAt = GetTime()
        if type(AcceptGroup) == "function" then pcall(AcceptGroup) end
        if type(StaticPopup_Hide) == "function" then pcall(StaticPopup_Hide, "PARTY_INVITE") end
      end
    elseif event == "GROUP_ROSTER_UPDATE" then
      local p = L.pendingSwap
      if p and p.joinedAt and IsInGroup and IsInGroup() then
        local curID = L.CurrentID()
        if curID and L.Same(curID, p.targetLayer) then
          completePendingSwap()
        end
      end
    end
  end)
  local tick, broadcastTick = 0, 0
  L.frame:SetScript("OnUpdate", function(_, elapsed)
    tick = tick + elapsed
    if tick < 1 then return end
    tick = 0
    broadcastTick = broadcastTick + 1
    if broadcastTick >= 60 then
      broadcastTick = 0
      L.BroadcastCurrent()
    end
    local now = GetTime()
    local p = L.pendingSwap
    if p then
      if p.joinedAt and IsInGroup and IsInGroup() then
        local curID = L.CurrentID()
        if (curID and L.Same(curID, p.targetLayer)) or (now - p.joinedAt >= 12) then
          completePendingSwap()
        end
      elseif not p.joinedAt and now - p.requestedAt > 30 then
        L.pendingSwap = nil
      end
    end
    for gk, guest in pairs(L.hostedGuests) do
      if now - (guest.invitedAt or 0) > 15 then
        if IsInGroup and IsInGroup() and UnitIsGroupLeader and UnitIsGroupLeader("player") then
          local uninvite = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
          if type(uninvite) == "function" then pcall(uninvite, guest.name) end
        end
        L.hostedGuests[gk] = nil
      end
    end
  end)
  if ns.Events and ns.Events.On then
    ns.Events.On("LAYER_REPORT", function(fields, sender)
      if type(fields) == "table" and fields[1] then
        L.NoteLayer(fields[1], fields[3], "peer", sender, tonumber(fields[4]))
      end
    end)
    ns.Events.On("SWAP_REQ", function(fields, sender)
      if type(fields) ~= "table" or not fields[1] or not fields[2] then return end
      local requester, reqLayer, reqZone, ts = fields[1], fields[2], fields[3], tonumber(fields[4]) or 0
      if ns.Util.SameCharacter(requester, ns.Util.PlayerName()) then return end
      if math.abs(ns.Util.Now() - ts) > 30 then return end
      if InCombatLockdown and InCombatLockdown() then return end
      if IsInInstance and IsInInstance() then return end
      if IsInGroup and IsInGroup() and not (UnitIsGroupLeader and UnitIsGroupLeader("player")) then return end
      local curID = L.CurrentID()
      if not curID or not L.Same(curID, reqLayer) then return end
      local rk = ns.Util.NameKey(requester) or requester
      local prev = L.hostedGuests[rk]
      local now = GetTime()
      if prev and now - (prev.invitedAt or 0) < 15 then return end
      L.hostedGuests[rk] = { name = requester, invitedAt = now, layer = curID }
      local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
      if type(invite) == "function" then pcall(invite, requester) end
    end)
    ns.Events.On("SWAP_DONE", function(fields)
      if type(fields) ~= "table" or not fields[2] then return end
      local host, requester = fields[1], fields[2]
      local rk = ns.Util.NameKey(requester) or requester
      if not L.hostedGuests[rk] and not (host ~= "-" and ns.Util.SameCharacter(host, ns.Util.PlayerName())) then return end
      L.hostedGuests[rk] = nil
      if IsInGroup and IsInGroup() and UnitIsGroupLeader and UnitIsGroupLeader("player") then
        local uninvite = (C_PartyInfo and C_PartyInfo.UninviteUnit) or UninviteUnit
        if type(uninvite) == "function" then pcall(uninvite, requester) end
      end
    end)
    ns.Events.On("BOUNTY_SPOTTED", function(target)
      if type(target) == "table" and target.key then
        L.CheckTrackedTarget(target.key)
      end
    end)
  end
end
