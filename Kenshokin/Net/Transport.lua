local _, ns = ...

ns.Transport = { queue = {}, direct = {}, seen = {}, peers = {}, recipients = {}, roster = {}, offline = {}, lastSent = 0, tokens = ns.Protocol.LIMITS.BURST }
local T = ns.Transport
local LIMITS = ns.Protocol.LIMITS

local RETRY = { AddonMessageThrottle = true, ChannelThrottle = true, GeneralError = true }
local PERMANENT = {
  InvalidPrefix = true, InvalidMessage = true, InvalidChatType = true, NotInGroup = true,
  TargetRequired = true, InvalidChannel = true, NotInGuild = true,
}

function T.Classify(result)
  if result == nil or result == true or result == 0 or result == "Success" then return "ok" end
  if result == false then return "rejected" end
  local name = ns.Protocol.ResultName(result)
  local enum = Enum and Enum.SendAddonMessageResult
  if enum and type(result) == "number" then
    for key, value in pairs(enum) do
      if value == result and type(key) == "string" then name = key end
    end
  end
  if name == "Success" then return "ok" end
  if RETRY[name] then return "throttled" end
  if PERMANENT[name] then return "rejected" end
  return "rejected"
end

T.CHANNEL = "KenshokinNet"
T.MARK = "#KK "
local SAY_MAX = 3

local function channelID()
  if not GetChannelName then return nil end
  local id = GetChannelName(T.CHANNEL)
  if not id or id == 0 then return nil end
  return id
end

local function ourChannel(channelName, baseName)
  local name = (type(baseName) == "string" and baseName ~= "" and baseName) or (type(channelName) == "string" and channelName:gsub("^%d+%.%s*", "") or "")
  return type(name) == "string" and name:lower() == T.CHANNEL:lower()
end

function T.Join()
  if channelID() then return true end
  if InCombatLockdown and InCombatLockdown() then return false end
  if IsInInstance and IsInInstance() then return false end
  local join = JoinChannelByName or (C_ChatInfo and C_ChatInfo.JoinChannelByName)
  if type(join) ~= "function" then return false end
  pcall(join, T.CHANNEL)
  if ChatFrame_RemoveChannel then
    for index = 1, NUM_CHAT_WINDOWS or 10 do
      local frame = _G["ChatFrame" .. index]
      if frame then pcall(ChatFrame_RemoveChannel, frame, T.CHANNEL) end
    end
  end
  return channelID() ~= nil
end

function T.AddRecipient(name, presence)
  if ns.Presence then return ns.Presence.Note(name, presence) end
  return false
end

function T.DiscoverGroup()
  if not GetNumGroupMembers or not GetRaidRosterInfo then return end
  local db = ns.DB.Get()
  if db and db.settings.groupSync == false then return end
  for index = 1, GetNumGroupMembers() do
    local name = GetRaidRosterInfo(index)
    if name then T.AddRecipient(name, false) end
  end
end

function T.DiscoverGuild()
  local db = ns.DB.Get()
  if not db or not db.settings.guildDiscovery or not IsInGuild or not IsInGuild() or not GetGuildRosterInfo then return end
  for index = 1, GetNumGuildMembers and GetNumGuildMembers() or 0 do
    local name = GetGuildRosterInfo(index)
    if name then T.AddRecipient(name, false) end
  end
end

local URGENT_KINDS = {
  BOUNTY = true, CLAIM = true, PAID = true, REMOVE = true, EXT_POST = true, SWAP_REQ = true, SWAP_DONE = true,
}

-- The client's "No player named ..." line can arrive minutes after our whisper (other sync addons see up to ~2
-- minutes), so a name the game could not find is neither whispered nor reported again for this long.
local NOT_FOUND_SECONDS = 600

local function isOffline(key)
  local at = key and T.offline and T.offline[key]
  if not at then return false end
  local now = GetTime and GetTime() or 0
  if now - at < NOT_FOUND_SECONDS then return true end
  T.offline[key] = nil
  return false
end

local whispered = {}

local function noteWhisper(target)
  local key = ns.Util.NameKey(target)
  if not key then return end
  local now = GetTime and GetTime() or 0
  whispered[key] = now
  if now - (T.whisperPrune or 0) < 60 then return end
  T.whisperPrune = now
  for nameKey, at in pairs(whispered) do
    if now - at > NOT_FOUND_SECONDS then whispered[nameKey] = nil end
  end
end

-- Names the client could not find: "No player named 'X' is currently playing." in any locale.
local function missingPlayer(message)
  if type(message) ~= "string" or message == "" then return nil end
  local missing = message:match("No player named '([^']+)'")
  if missing then return missing end
  local format = _G.ERR_CHAT_PLAYER_NOT_FOUND_S
  if type(format) ~= "string" then return nil end
  local pattern = format:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)")
  return message:match("^" .. pattern .. "$")
end

local function ourWhisperFailed(message)
  local missing = missingPlayer(message)
  local key = missing and ns.Util.NameKey(missing)
  local at = key and whispered[key]
  if not at then return false end
  local now = GetTime and GetTime() or 0
  if now - at > NOT_FOUND_SECONDS then
    whispered[key] = nil
    return false
  end
  return true
end

local function channelDisplayIndex()
  if not GetNumDisplayChannels or not GetChannelDisplayInfo then return nil end
  local count = tonumber((GetNumDisplayChannels())) or 0
  local wanted = T.CHANNEL:lower()
  for i = 1, count do
    local name = GetChannelDisplayInfo(i)
    if type(name) == "string" then
      local clean = (name:match("^%d+%.%s*(.+)$") or name):lower()
      if clean == wanted then return i end
    end
  end
  return nil
end

local rosterPending, lastRosterAt = false, 0

local function applyChannelRoster(idx, onDone)
  local count = idx and tonumber((select(5, GetChannelDisplayInfo(idx)))) or 0
  if count <= 0 or not (C_ChatInfo and C_ChatInfo.GetChannelRosterInfo) then
    if type(onDone) == "function" then onDone(T.roster) end
    return
  end
  local meKey = ns.Util.PlayerKey()
  local fresh = {}
  for r = 1, math.min(count, 500) do
    local ok, name = pcall(C_ChatInfo.GetChannelRosterInfo, idx, r)
    if ok and type(name) == "string" and not ns.Util.IsSecret(name) then
      local safe = ns.Util.SafeName(name)
      local key = safe and ns.Util.NameKey(safe)
      if key and key ~= meKey and not isOffline(key) then
        fresh[key] = safe
        T.AddRecipient(safe, false)
      end
    end
  end
  T.roster = fresh
  if type(onDone) == "function" then onDone(fresh) end
end

function T.ReadRoster(onDone, force)
  local now = GetTime and GetTime() or 0
  if rosterPending then return false end
  if not force and lastRosterAt > 0 and now - lastRosterAt < 15 then
    if type(onDone) == "function" then onDone(T.roster) end
    return true
  end
  local idx = channelDisplayIndex()
  if not idx then return false end
  local cf = _G.ChannelFrame
  if cf and cf.IsShown and cf:IsShown() then return false end
  lastRosterAt = now
  if SetSelectedDisplayChannel then pcall(SetSelectedDisplayChannel, idx) end
  if C_Timer and C_Timer.After then
    rosterPending = true
    C_Timer.After(2, function()
      rosterPending = false
      local cur = channelDisplayIndex() or idx
      applyChannelRoster(cur, onDone)
    end)
  else
    applyChannelRoster(idx, onDone)
  end
  return true
end

local function peerTargets(limit)
  local list, seenKeys = {}, {}
  local meKey = ns.Util.PlayerKey()
  local now = ns.Util.Now()
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  local candidates = {}
  local added = {}
  local function addCandidate(k, name, score)
    if not k or k == meKey or added[k] or isOffline(k) or type(name) ~= "string" or name == "" then return end
    added[k] = true
    candidates[#candidates + 1] = { key = k, name = name, score = score or 0 }
  end
  for k, peer in pairs(type(db and db.peers) == "table" and db.peers or {}) do
    if type(peer) == "table" and type(peer.name) == "string" then
      local seenAt = tonumber(peer.presence or peer.seen) or 0
      if now - seenAt <= 1800 then
        local onlineBonus = (T.roster and T.roster[k]) and 1000000000 or 0
        addCandidate(k, peer.name, seenAt + onlineBonus)
      end
    end
  end
  for k, name in pairs(T.roster or {}) do
    addCandidate(k, name, 500000000)
  end
  for k, name in pairs(T.recipients or {}) do
    addCandidate(k, name, 0)
  end
  table.sort(candidates, function(a, b) return (a.score or 0) > (b.score or 0) end)
  for _, c in ipairs(candidates) do
    if not seenKeys[c.key] then
      seenKeys[c.key] = true
      list[#list + 1] = c.name
      if #list >= (limit or 20) then break end
    end
  end
  return list
end

local function enqueueDirect(chatType, msg, target, priority)
  if type(msg) ~= "string" or msg == "" then return false end
  if chatType == "WHISPER" and target and isOffline(ns.Util.NameKey(target)) then return false end
  T.direct = T.direct or {}
  if #T.direct >= LIMITS.MAX_DIRECT then return false end
  local item = { chatType = chatType, target = target, msg = msg }
  if priority then table.insert(T.direct, 1, item) else T.direct[#T.direct + 1] = item end
  return true
end

function T.FlushDirect()
  local sendAddon = C_ChatInfo and C_ChatInfo.SendAddonMessage
  if type(sendAddon) ~= "function" then return 0 end
  T.direct = T.direct or {}
  local sent = 0
  while T.direct[1] and (T.tokens or 0) >= 1 do
    local item = T.direct[1]
    if item.chatType == "WHISPER" and item.target and isOffline(ns.Util.NameKey(item.target)) then
      table.remove(T.direct, 1)
    else
      local ok, res = pcall(sendAddon, ns.Protocol.PREFIX, item.msg, item.chatType, item.target)
      local cls = ok and T.Classify(res) or "rejected"
      if cls == "throttled" then break end
      table.remove(T.direct, 1)
      if cls == "ok" then
        T.tokens = math.max(0, (T.tokens or 1) - 1)
        sent = sent + 1
        if item.chatType == "WHISPER" then noteWhisper(item.target) end
      end
    end
  end
  return sent
end

function T.SendPacked(kind, records, target, priority)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings and db.settings.sync == false then return 0 end
  if type(records) ~= "table" or #records == 0 then return 0 end
  if target and ns.Util.SameCharacter(target, ns.Util.PlayerName()) then return 0 end
  if target and isOffline(ns.Util.NameKey(target)) then return 0 end
  local remaining = {}
  for i, rec in ipairs(records) do remaining[i] = rec end
  local faction = ns.Util.FactionCode()
  local queued = 0
  while #remaining > 0 do
    local wire, used = ns.Protocol.Pack(kind, remaining, faction)
    if not wire or not used or #used == 0 then
      table.remove(remaining, 1)
    else
      local usedSet = {}
      for _, idx in ipairs(used) do usedSet[idx] = true end
      local nextRemaining = {}
      for i, rec in ipairs(remaining) do
        if not usedSet[i] then nextRemaining[#nextRemaining + 1] = rec end
      end
      remaining = nextRemaining
      if target then
        if enqueueDirect("WHISPER", wire, target, priority == true) then queued = queued + 1 end
      else
        if IsInGuild and IsInGuild() then enqueueDirect("GUILD", wire, nil, priority == true) end
        if IsInGroup and IsInGroup() then
          local groupType = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
          enqueueDirect(groupType, wire, nil, priority == true)
        end
        for _, peerName in ipairs(peerTargets(20)) do
          enqueueDirect("WHISPER", wire, peerName, priority == true)
        end
        queued = queued + 1
      end
    end
  end
  if queued > 0 then T.FlushDirect() end
  return queued
end

function T.Send(kind, fields, target, silent, priority)
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if db and db.settings and db.settings.sync == false then return false end
  local urgent = priority == true or URGENT_KINDS[kind] == true
  local queued = false
  if not target then
    local message = ns.Protocol.Encode(kind, fields, ns.Util.FactionCode(), 255 - #T.MARK)
    if message and #T.queue < LIMITS.MAX_OUTBOX then
      if urgent then table.insert(T.queue, 1, message) else T.queue[#T.queue + 1] = message end
      queued = true
    end
  end
  local wire = ns.Protocol.Encode(kind, fields, ns.Util.FactionCode())
  if wire then
    if target then
      if not ns.Util.SameCharacter(target, ns.Util.PlayerName()) then
        if enqueueDirect("WHISPER", wire, target, urgent) then queued = true end
      end
    else
      if IsInGuild and IsInGuild() then
        if enqueueDirect("GUILD", wire, nil, urgent) then queued = true end
      end
      if IsInGroup and IsInGroup() then
        local groupType = (IsInRaid and IsInRaid()) and "RAID" or "PARTY"
        if enqueueDirect(groupType, wire, nil, urgent) then queued = true end
      end
      if urgent or kind == "HELLO" then
        for _, peerName in ipairs(peerTargets(20)) do
          if enqueueDirect("WHISPER", wire, peerName, urgent) then queued = true end
        end
      end
    end
    T.FlushDirect()
  end
  return queued
end

function T.Flush()
  T.FlushDirect()
  local say = SendChatMessage or (C_ChatInfo and C_ChatInfo.SendChatMessage)
  if type(say) ~= "function" then return 0 end
  -- Deprecated chat sends can trigger ADDON_ACTION_BLOCKED from secure UI callbacks.
  -- SWAP and other state changes already use addon-message WHISPERS/GUILD/GROUP.
  local id = channelID()
  if not id then
    T.Join()
    id = channelID()
  end
  if not id or (InCombatLockdown and InCombatLockdown()) then return 0 end
  local sent = 0
  while sent < SAY_MAX and T.queue[1] do
    local ok = pcall(say, T.MARK .. T.queue[1], "CHANNEL", nil, id)
    if not ok then break end
    table.remove(T.queue, 1)
    sent = sent + 1
  end
  if sent > 0 then T.lastSent = GetTime() end
  return sent
end

function T.CatchUp(target, since)
  if ns.CatchUp then return ns.CatchUp.Send(target, since) end
  return 0
end

function T.Beacon()
  if not T.Send("HELLO", { ns.Util.PlayerName(), ns.Util.Now() }) then return false end
  return T.Flush() > 0
end

function T.Init()
  if C_ChatInfo and type(C_ChatInfo.RegisterAddonMessagePrefix) == "function" then
    pcall(C_ChatInfo.RegisterAddonMessagePrefix, ns.Protocol.PREFIX)
  end
  T.Join()
  if ChatFrame_AddMessageEventFilter and not T.filtered then
    T.filtered = true
    ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL", function(_, _, message, _, _, _, channelName, _, _, _, baseName)
      if ns.Util.IsSecret(message) or ns.Util.IsSecret(channelName) then return false end
      if ourChannel(channelName, baseName) then return true end
      return type(message) == "string" and message:sub(1, #T.MARK) == T.MARK
    end)
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, message)
      if ns.Util.IsSecret(message) then return false end
      return ourWhisperFailed(message)
    end)
  end
  if T.frame then return end
  T.frame = CreateFrame("Frame")
  T.frame:SetScript("OnUpdate", function(_, elapsed)
    elapsed = elapsed or 0
    T.tokens = math.min(LIMITS.BURST, (T.tokens or 0) + elapsed * LIMITS.PER_SECOND)
    T.directTick = (T.directTick or 0) + elapsed
    if T.directTick >= 0.5 then
      T.directTick = 0
      if T.direct and T.direct[1] then T.FlushDirect() end
    end
    T.presence = (T.presence or 0) + elapsed
    if T.presence >= LIMITS.PRESENCE_EVERY then
      T.presence = 0
      T.ReadRoster()
      if ns.Presence then ns.Presence.Tick() end
    end
  end)
  local db = ns.DB.Get()
  if db then
    for key, peer in pairs(db.peers) do
      if type(peer) == "table" and type(peer.name) == "string" then T.recipients[key] = peer.name end
    end
  end
  T.DiscoverGroup()
end

local lastSeenPrune = 0
local function remember(sender, message)
  local key = ns.Util.NameKey(sender)
  if not key then return nil end
  local now, cacheKey = GetTime(), key .. "\0" .. message
  if now - lastSeenPrune >= LIMITS.DUP_WINDOW then
    lastSeenPrune = now
    for seenKey, at in pairs(T.seen) do
      if now - at > LIMITS.DUP_WINDOW then T.seen[seenKey] = nil end
    end
  end
  if T.seen[cacheKey] then return nil end
  T.seen[cacheKey] = now
  return key
end

local function contentFresh(body)
  if type(body) ~= "string" or body == "" then return false end
  local now = GetTime and GetTime() or 0
  local key = "\0" .. body
  if T.seen[key] then return false end
  T.seen[key] = now
  return true
end

local function handle(kind, fields, sender, distribution, faction, nested)
  local key = remember(sender, kind .. ":" .. table.concat(fields, ";"))
  if not key then return end
  T.AddRecipient(sender, kind == "PRESENCE" or kind == "HELLO")
  if kind == "SCORE" then if ns.Beri then ns.Beri.ImportScore(fields, sender) end; return true, key end
  if kind == "SCORE_QUERY" then if ns.Beri then ns.Beri.PublishLeaderboard(sender) end; return true, key end
  if kind == "KILL" then if ns.Beri and ns.Beri.ImportKill then ns.Beri.ImportKill(fields, sender) end; return true, key end
  if kind == "BOUNTY" then
    local inserted = ns.Bounties.ImportWire(fields, sender)
    if inserted and ns.CatchUp and ns.CatchUp.OnReceive then ns.CatchUp.OnReceive() end
  elseif kind == "SIGHTING" then
    ns.Sightings.ImportWire(fields, sender)
  elseif kind == "CLAIM" and ns.Payments then
    ns.Payments.ImportClaim(fields, sender)
  elseif kind == "PAID" and ns.Payments then
    ns.Payments.ImportPaid(fields, sender)
  elseif kind == "REMOVE" and ns.Payments then
    ns.Payments.ImportRemove(fields, sender)
  elseif kind == "HELLO" then
    T.Send("PRESENCE", { ns.Util.PlayerName(), ns.Util.Now() }, sender, true)
    if ns.CatchUp and ns.CatchUp.OnHello then
      ns.CatchUp.OnHello(sender)
    elseif ns.CatchUp then
      ns.CatchUp.Offer(sender, 0)
    end
    T.Send("SCORE_QUERY", { ns.Util.Now() }, sender, true)
  elseif kind == "PRESENCE" then
    if ns.Presence and ns.Presence.Apply then ns.Presence.Apply(fields, sender)
    else T.AddRecipient(fields[1] or sender, true) end
  elseif kind == "QUERY" then
    if ns.CatchUp then ns.CatchUp.Send(sender, tonumber(fields[1]) or 0) end
  elseif kind == "OFFER" then
    if ns.CatchUp and ns.CatchUp.OnOffer then
      ns.CatchUp.OnOffer(sender, tonumber(fields[1]) or 0, tonumber(fields[2]) or 0, tonumber(fields[3]) or 0)
    else
      local newest = tonumber(fields[2]) or 0
      local localNewest = 0
      for _, report in ipairs(ns.Bounties.List()) do localNewest = math.max(localNewest, report.created or 0) end
      if newest > localNewest then T.Send("QUERY", { localNewest, 50 }, sender, true) end
    end
  elseif kind == "DATA" then
    local innerKind, innerFields = ns.Protocol.Decode(fields[3])
    if innerKind == "BOUNTY" then ns.Bounties.ImportWire(innerFields, sender) end
  elseif kind == "RELAY" then
    local hops = tonumber(fields[1])
    local body = type(fields[3]) == "string" and fields[3]:gsub("#", ";") or ""
    if hops and hops < LIMITS.GOSSIP_MAX_HOPS and not nested then
      local innerKind, innerFields = ns.Protocol.Decode(body)
      if (innerKind == "BOUNTY" or innerKind == "SIGHTING") and handle(innerKind, innerFields, sender, distribution, faction, true) then
        if contentFresh(body) and ns.Gossip then ns.Gossip.Relay(body, hops, key) end
      end
    end
  elseif kind == "LAYER" then
    ns.Events.Emit("LAYER_REPORT", fields, sender)
  elseif kind == "SWAP_REQ" then
    ns.Events.Emit("SWAP_REQ", fields, sender)
  elseif kind == "SWAP_DONE" then
    ns.Events.Emit("SWAP_DONE", fields, sender)
  elseif kind == "EXT_POST" and ns.Bounties and ns.Bounties.ImportExternalPost then
    ns.Bounties.ImportExternalPost(fields, sender)
  end
  return true, key
end

function T.Dispatch(kind, records, sender, distribution, faction)
  local accepted, senderKey = false, nil
  for _, fields in ipairs(records) do
    local ok, key = handle(kind, fields, sender, distribution, faction, false)
    if ok then accepted, senderKey = true, key end
  end
  return accepted, senderKey
end

if ns.Diagnostics then ns.Diagnostics.Wrap(T, "Dispatch", "net.Dispatch") end

function T.OnMessage(prefix, message, distribution, sender)
  if prefix ~= ns.Protocol.PREFIX or distribution ~= "CHANNEL" then return end
  if type(sender) ~= "string" or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) or ns.Util.IsSecret(sender) then return end
  if type(message) ~= "string" or #message > 255 then return end
  local kind, _, faction, records = ns.Protocol.Decode(message)
  if not kind or not records then return end
  local function process()
    T.Dispatch(kind, records, sender, distribution, faction)
  end
  if ns.Bounties and ns.Bounties.WithBulk then ns.Bounties.WithBulk(process) else process() end
end

if ns.Diagnostics then ns.Diagnostics.Wrap(T, "OnMessage", "net.OnMessage") end

function T.OnChannel(message, sender, _, channelName, _, _, _, _, baseName)
  if ns.Util.IsSecret(message) or ns.Util.IsSecret(sender) or ns.Util.IsSecret(channelName) then return end
  if not ourChannel(channelName, baseName) then return end
  if type(message) ~= "string" or message:sub(1, #T.MARK) ~= T.MARK then return end
  if type(sender) ~= "string" or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) then return end
  local body = message:sub(#T.MARK + 1)
  if #body == 0 or #body > 255 then return end
  T.OnMessage(ns.Protocol.PREFIX, body, "CHANNEL", sender)
end

ns.Events.On("CHAT_MSG_CHANNEL", T.OnChannel)
ns.Events.On("CHAT_MSG_ADDON", function(prefix, message, distribution, sender)
  if prefix ~= ns.Protocol.PREFIX or distribution == "CHANNEL" then return end
  if ns.Util.IsSecret(message) or ns.Util.IsSecret(sender) then return end
  if type(message) ~= "string" or #message == 0 or #message > 255 then return end
  if type(sender) == "string" and ns.Util.SameCharacter(sender, ns.Util.PlayerName()) then return end
  if distribution ~= "CHANNEL" and distribution ~= "GUILD" and distribution ~= "PARTY" and distribution ~= "RAID" and distribution ~= "WHISPER" then return end
  local kind, _, faction, records = ns.Protocol.Decode(message)
  if not kind or not records then return end
  local function process()
    T.Dispatch(kind, records, sender or ns.Util.PlayerName(), distribution, faction)
  end
  if ns.Bounties and ns.Bounties.WithBulk then ns.Bounties.WithBulk(process) else process() end
end)
ns.Events.On("CHAT_MSG_SYSTEM", function(message)
  if ns.Util.IsSecret(message) then return end
  local missing = missingPlayer(message)
  if not missing then return end
  local key = ns.Util.NameKey(missing)
  if not key then return end
  T.offline[key] = GetTime and GetTime() or 0
  -- Do not keep offering catch-up/greetings to a name the client cannot find: this clears it from the whisper
  -- targets (peerTargets) and gossip relays until the player speaks to us again.
  local db = ns.DB.Get()
  local peer = db and db.peers and db.peers[key]
  if type(peer) == "table" then
    peer.seen, peer.presence = nil, nil
  end
  if T.roster then T.roster[key] = nil end
  if T.recipients then T.recipients[key] = nil end
end)
ns.Events.On("PLAYER_ENTERING_WORLD", function()
  T.Join()
  if not channelID() and C_Timer and C_Timer.After then
    C_Timer.After(2, T.Join)
    C_Timer.After(5, T.Join)
  end
  if ns.CatchUp and ns.CatchUp.OnEnteringWorld then
    ns.CatchUp.OnEnteringWorld()
  else
    T.Send("HELLO", { ns.Util.PlayerName(), ns.Util.Now() })
  end
end)
