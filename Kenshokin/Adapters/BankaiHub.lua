local _, ns = ...

ns.BankaiHubAdapter = {}
local A = ns.BankaiHubAdapter

local function split(payload)
  local fields = {}
  for field in (payload .. "~"):gmatch("(.-)~") do fields[#fields + 1] = field end
  return fields
end

local function importProfile(name, target)
  local db = _G.BankaiHubDB
  local profiles = type(db) == "table" and db.profiles
  local profile = type(profiles) == "table" and profiles[name]
  if type(profile) ~= "table" then
    local wanted = name:lower()
    for profileName, candidate in pairs(type(profiles) == "table" and profiles or {}) do
      if type(profileName) == "string" and profileName:lower() == wanted and type(candidate) == "table" then profile = candidate; break end
    end
  end
  local level = profile and tonumber(profile.lvl)
  local guild = profile and type(profile.guild) == "string" and profile.guild ~= "" and profile.guild or nil
  if not level or not guild then
    for guildName, roster in pairs(type(db) == "table" and type(db.rosters) == "table" and db.rosters or {}) do
      local members = type(roster) == "table" and roster.members
      local member = type(members) == "table" and members[name]
      if not member and type(members) == "table" then
        local wanted = name:lower()
        for memberName, candidate in pairs(members) do
          if type(memberName) == "string" and memberName:lower() == wanted and type(candidate) == "table" then member = candidate; break end
        end
      end
      if type(member) == "table" then
        level = level or tonumber(member.lvl)
        guild = guild or (type(guildName) == "string" and guildName or nil)
        break
      end
    end
  end
  if target and (level or guild) then ns.Targets.Touch(name, { level = level, guild = guild }) end
end

local function moneyCopper(value)
  if type(value) ~= "string" and type(value) ~= "number" then return nil end
  value = tostring(value)
  local gold, silver, copper = value:match("^(%d+)g%s*(%d+)s%s*(%d+)c$")
  if gold then return tonumber(gold) * 10000 + tonumber(silver) * 100 + tonumber(copper) end
  gold, silver = value:match("^(%d+)g%s*(%d+)s$")
  if gold then return tonumber(gold) * 10000 + tonumber(silver) * 100 end
  gold = value:match("^(%d+)g$")
  if gold then return tonumber(gold) * 10000 end
  return tonumber(value)
end

local function importSavedVariablesNow()
  if ns.Adapter.State("BankaiHub", "BankaiHub") ~= "loaded" then return 0 end
  local db = _G.BankaiHubDB
  if type(db) ~= "table" then return 0 end
  local count, now = 0, ns.Util.Now()
  local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
  local reports = kdb and kdb.reports
  for id, p in pairs(type(db.posts) == "table" and db.posts or {}) do
    if type(id) == "string" and type(p) == "table" and p.kind == "bounty" then
      local rawTarget = type(p[1]) == "string" and p[1]:match("^%s*(.-)%s*$") or ""
      local target = ns.Util.SafeName(p[1]) or (rawTarget ~= "" and rawTarget or nil)
      local created = tonumber(p.ts or p.at or p.created) or 0
      local amount = moneyCopper(p[2]) or 0
      if target and created > 0 and not p.del and not p.void and not p.paid and not p.claimed then
        local cleanID = id:gsub("[%c:;~,|]", ""):sub(1, 80)
        if not (reports and reports["bankaihub:" .. cleanID]) then
          local poster = ns.Util.SafeName(p.author) or "BankaiHub"
          local inserted = ns.Bounties.Import({
            target = target,
            poster = poster,
            origin = "bankaihub",
            originRef = id,
            reward = { kind = amount > 0 and "gold" or "none", amount = amount },
            note = tostring(p[3] or ""):sub(1, 60),
            created = created,
            sourceExpires = created + 7 * 86400,
            expires = created + 30 * 86400,
            passive = true,
            verified = false,
          })
          if inserted then count = count + 1 end
        end
      elseif p.void then
        ns.Bounties.NoteSource("bankaihub", id, "void", false)
      elseif p.paid then
        ns.Bounties.NoteSource("bankaihub", id, "paid", false)
      end
    end
  end
  if not A.bulkImported then
    A.bulkImported = true
    local lastSeen = type(db.lastSeen) == "table" and db.lastSeen or {}
    for key, entry in pairs(lastSeen) do
      if type(key) == "string" and type(entry) == "table" then
        local name = key:gsub("%-", " ")
        local ts, x, y = tonumber(entry.ts), tonumber(entry.x), tonumber(entry.y)
        local targetKey = ns.Util.NameKey(name)
        if targetKey and ts and ts > 0 and ts <= now + 300 and ns.Bounties.ForTarget(targetKey) then
          local target = ns.Targets.Get(targetKey)
          importProfile(name, target)
          local latest = target and target.lastSighting
          if not latest or ts >= (tonumber(latest.t) or 0) then
            if ns.Sightings.RecordExternal(name, {
              t = ts, zoneName = entry.zone, x = x, y = y, coordScale = "percent",
              by = "BankaiHub", source = "BankaiHub",
            }) then count = count + 1 end
          end
        end
      end
    end
  end
  return count
end

function A.ImportSavedVariables()
  if ns.Bounties and ns.Bounties.WithBulk then
    return ns.Bounties.WithBulk(importSavedVariablesNow) or 0
  end
  return importSavedVariablesNow()
end

function A.Apply(fields, sender, verified)
  if type(fields) ~= "table" then return false end
  local tag = fields[1]
  if tag == "P" and #fields >= 8 and fields[3] == "bounty" then
    local id, poster, created = fields[2], ns.Util.SafeName(fields[4]), tonumber(fields[5])
    local target, amount = ns.Util.SafeName(fields[6]), moneyCopper(fields[7])
    if id and #id <= 80 and target and amount and amount >= 0 and amount <= 2147480000 and created and created > 0 then
      local inserted = ns.Bounties.Import({ target = target, poster = poster or sender, origin = "bankaihub", originRef = id,
        reward = { kind = amount > 0 and "gold" or "none", amount = amount }, note = tostring(fields[8] or ""):sub(1, 60),
        created = created, sourceExpires = created + 7 * 86400, expires = created + 30 * 86400,
        passive = not verified, verified = verified == true })
      if inserted and verified and ns.Bounties.BroadcastExternal then
        local saved = ns.DB.Get().reports["bankaihub:" .. tostring(id)]
        if saved then ns.Bounties.BroadcastExternal(saved) end
      end
      return inserted == true
    end
  elseif tag == "X" and #fields >= 5 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "void", verified == true)
  elseif tag == "B" and #fields >= 4 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "paid", verified == true)
  elseif tag == "BP" and #fields >= 4 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "paid", verified == true)
    ns.Events.Emit("BANKAIHUB_PAID", fields[2], fields[3], tonumber(fields[4]), sender)
  elseif tag == "PD" and #fields >= 6 then
    ns.Events.Emit("BANKAIHUB_DETAILS", fields, sender)
  elseif tag == "E" and #fields >= 7 then
    local by, target = ns.Util.SafeName(fields[2]) or sender, ns.Util.SafeName(fields[3])
    local ts, x, y = tonumber(fields[4]), tonumber(fields[6]), tonumber(fields[7])
    if target and ts then
      importProfile(target)
      ns.Sightings.RecordExternal(target, { t = ts, zoneName = fields[5], x = x, y = y, coordScale = "percent", by = by, source = "BankaiHub" })
    end
  end
  return false
end

local lastBankaiSent = {}
function A.SendSighting(targetName, zoneName, t, x, y)
  if ns.Adapter.State("BankaiHub", "BankaiHub") ~= "loaded" then return false end
  local key = ns.Util.NameKey(targetName)
  local target = key and ns.Targets.Get(key)
  if target and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return false end
  if not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function" or type(IsInGuild) ~= "function" or not IsInGuild() then return false end
  local safe = ns.Util.SafeName(targetName)
  if not safe then return false end
  local now = ns.Util.Now()
  key = key or safe
  if lastBankaiSent[key] and now - lastBankaiSent[key] < 60 then return false end
  lastBankaiSent[key] = now
  local z = tostring(zoneName or ""):gsub("[~|\r\n]", " "):sub(1, 40)
  local xp = type(x) == "number" and string.format("%.0f", x * 100) or ""
  local yp = type(y) == "number" and string.format("%.0f", y * 100) or ""
  local msg = string.format("E~%s~%s~%d~%s~%s~%s", ns.Util.PlayerName(), safe:sub(1, 40), tonumber(t) or now, z, xp, yp)
  pcall(C_ChatInfo.SendAddonMessage, "BANKAIHUB", msg, "GUILD")
  return true
end

function A.Init()
  A.ImportSavedVariables()
  if A.initialized then return end
  A.initialized = true
  ns.Events.On("BANKAIHUB_TEXT", function(text, sender, channel)
    if ns.Adapter.State("BankaiHub", "BankaiHub") == "loaded" then return end
    if type(text) ~= "string" or text:sub(1, 4) ~= "#BH " or #text > 240 or type(sender) ~= "string" then return end
    if not tostring(channel or ""):match("^BankaiHubData%d*$") then return end
    local payload = text:sub(5):match("^(.-)~#%x%x%x%x%x%x%x%x$") or text:sub(5)
    payload = payload:gsub("~#%x%x%x%x%x%x%x%x$", "")
    if #payload == 0 or #payload > 240 or payload:find("|", 1, true) then return end
    local fields = split(payload)
    if fields[1] ~= "E" then return end
    A.Apply(fields, sender, false)
    if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("BankaiHub") end
  end)
end
