local _, ns = ...

ns.Passive = { prefixes = { WNTD = "WantedDeadOrDead", HeadHunter = "HeadHunter" }, buffers = {} }
local P = ns.Passive
local MAX_ASSEMBLIES, TIMEOUT = 32, 30

local guildMembers = {}
local function refreshGuildMembers()
  wipe(guildMembers)
  if not IsInGuild or not IsInGuild() or not GetGuildRosterInfo then return end
  for index = 1, GetNumGuildMembers and GetNumGuildMembers() or 0 do
    local name = GetGuildRosterInfo(index)
    local key = ns.Util.NameKey(name)
    if key then guildMembers[key] = true end
  end
end

local function guildSender(sender)
  if type(sender) ~= "string" or ns.Util.IsSecret(sender) then return false end
  local wanted = ns.Util.NameKey(sender)
  if not wanted then return false end
  if not P.guildRosterReady then refreshGuildMembers(); P.guildRosterReady = true end
  return guildMembers[wanted] == true
end

local function knownGuildAllows()
  local db = ns.DB.Get()
  if not db or not next(db.knownGuilds) then return true end
  local guild = GetGuildInfo and GetGuildInfo("player")
  if type(guild) ~= "string" then return false end
  return db.knownGuilds[ns.Util.NameKey(guild)] ~= nil
end

function P.Reassemble(prefix, sender, message, pattern)
  local tag, id, part, total, body = message:match(pattern)
  part, total = tonumber(part), tonumber(total)
  if not tag or not id or #id > 24 or not part or not total or total < 1 or total > 24 or part < 1 or part > total then return nil end
  local now, key = GetTime(), prefix .. "\0" .. sender .. "\0" .. tag .. "\0" .. id
  for assemblyKey, assembly in pairs(P.buffers) do
    if now - assembly.at > TIMEOUT then P.buffers[assemblyKey] = nil end
  end
  local assembly = P.buffers[key]
  if not assembly then
    local count = 0
    for _ in pairs(P.buffers) do count = count + 1 end
    if count >= MAX_ASSEMBLIES then return nil end
    assembly = { parts = {}, total = total, tag = tag, at = now }
    P.buffers[key] = assembly
  end
  if assembly.total ~= total or assembly.tag ~= tag then P.buffers[key] = nil; return nil end
  if assembly.parts[part] and assembly.parts[part] ~= body then P.buffers[key] = nil; return nil end
  assembly.parts[part] = body
  for index = 1, total do if not assembly.parts[index] then return nil end end
  P.buffers[key] = nil
  return assembly.tag, table.concat(assembly.parts)
end

function P.Init()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
  if type(register) == "function" then
    for prefix in pairs(P.prefixes) do pcall(register, prefix) end
  end
end

local function confirmGuild(prefix)
  local db = ns.DB.Get()
  local guild = GetGuildInfo and GetGuildInfo("player")
  if not db or type(guild) ~= "string" then return end
  local row = db.knownGuilds[ns.Util.NameKey(guild)]
  if type(row) ~= "table" then return end
  row.confirmed = ns.Util.Now()
  if type(row.addons) ~= "table" then row.addons = {} end
  local addon = P.prefixes[prefix]
  if addon and row.addons[addon] == nil then row.addons[addon] = true end
  if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch(addon) end
end

function P.OnMessage(prefix, message, distribution, sender)
  if not P.prefixes[prefix] or type(message) ~= "string" or #message > 255 then return end
  if prefix == "WNTD" then
    if distribution ~= "GUILD" or not guildSender(sender) or not knownGuildAllows() then return end
  elseif distribution ~= "GUILD" and distribution ~= "CHANNEL" and distribution ~= "WHISPER" then
    return
  end
  if prefix == "WNTD" and ns.Adapter and ns.Adapter.State and ns.Adapter.State("WantedDeadOrDead", "WantedDeadOrDead") == "loaded" then
    return
  end
  local db = ns.DB.Get()
  if db then
    local lp = db.stats.lastPassive
    if type(lp) ~= "table" then lp = {}; db.stats.lastPassive = lp end
    lp.prefix, lp.sender, lp.at = prefix, sender, ns.Util.Now()
  end
  if distribution == "GUILD" then confirmGuild(prefix) end
  if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch(P.prefixes[prefix]) end
  if prefix == "WNTD" and ns.WantedAdapter and ns.WantedAdapter.OnGuild then
    ns.WantedAdapter.OnGuild(message, sender)
  elseif prefix == "HeadHunter" and ns.HeadHunterAdapter and ns.HeadHunterAdapter.OnMessage then
    ns.HeadHunterAdapter.OnMessage(message, sender)
  end
end

ns.Events.On("CHAT_MSG_ADDON", P.OnMessage)
ns.Events.On("GUILD_ROSTER_UPDATE", function() P.guildRosterReady = false end)
ns.Events.On("PLAYER_GUILD_UPDATE", function() P.guildRosterReady = false end)
