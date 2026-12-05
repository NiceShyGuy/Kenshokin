local _, ns = ...

ns.Transport = { queue = {}, seen = {}, peers = {}, recipients = {}, lastSent = 0, tokens = ns.Protocol.LIMITS.BURST }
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

function T.Send(kind, fields)
  local message = ns.Protocol.Encode(kind, fields, ns.Util.FactionCode(), 255 - #T.MARK)
  if not message or #T.queue >= LIMITS.MAX_OUTBOX then return false end
  T.queue[#T.queue + 1] = message
  return true
end

function T.Flush()
  local say = SendChatMessage or (C_ChatInfo and C_ChatInfo.SendChatMessage)
  if type(say) ~= "function" then return 0 end
  local id = channelID()
  if not id then
    T.Join()
    id = channelID()
  end
  if not id then return 0 end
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
  end
  if T.frame then return end
  T.frame = CreateFrame("Frame")
  T.frame:SetScript("OnUpdate", function(_, elapsed)
    T.presence = (T.presence or 0) + elapsed
    if T.presence >= LIMITS.PRESENCE_EVERY then
      T.presence = 0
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
  if kind == "BOUNTY" then
    ns.Bounties.ImportWire(fields, sender)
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
    if ns.CatchUp then ns.CatchUp.Offer(sender, 0) end
    T.Send("QUERY", { 0, 50 }, sender, true)
    T.Send("SCORE_QUERY", { ns.Util.Now() }, sender, true)
  elseif kind == "PRESENCE" then
    if ns.Presence and ns.Presence.Apply then ns.Presence.Apply(fields, sender)
    else T.AddRecipient(fields[1] or sender, true) end
  elseif kind == "QUERY" then
    if ns.CatchUp then ns.CatchUp.Send(sender, tonumber(fields[1]) or 0) end
  elseif kind == "OFFER" then
    local newest = tonumber(fields[2]) or 0
    local localNewest = 0
    for _, report in ipairs(ns.Bounties.List()) do localNewest = math.max(localNewest, report.created or 0) end
    if newest > localNewest then T.Send("QUERY", { localNewest, 50 }, sender, true) end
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

function T.OnMessage(prefix, message, distribution, sender)
  if prefix ~= ns.Protocol.PREFIX or distribution ~= "CHANNEL" then return end
  if type(sender) ~= "string" or ns.Util.SameCharacter(sender, ns.Util.PlayerName()) or ns.Util.IsSecret(sender) then return end
  if type(message) ~= "string" or #message > 255 then return end
  local kind, _, faction, records = ns.Protocol.Decode(message)
  if not kind or not records then return end
  local accepted, senderKey = false, nil
  for _, fields in ipairs(records) do
    local ok, key = handle(kind, fields, sender, distribution, faction, false)
    if ok then accepted, senderKey = true, key end
  end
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
  if type(message) ~= "string" or #message == 0 or #message > 255 or not message:match("^1[AH]A:") then return end
  if distribution ~= "CHANNEL" and distribution ~= "GUILD" and distribution ~= "PARTY" and distribution ~= "RAID" and distribution ~= "WHISPER" then return end
  local kind, _, faction, records = ns.Protocol.Decode(message)
  if kind ~= "EXT_POST" or not records then return end
  for _, fields in ipairs(records) do
    handle(kind, fields, sender or ns.Util.PlayerName(), distribution, faction, false)
  end
end)
ns.Events.On("PLAYER_ENTERING_WORLD", function()
  T.Join()
  T.Send("HELLO", { ns.Util.PlayerName(), ns.Util.Now() })
end)
