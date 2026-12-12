local _, ns = ...

ns.BankaiHubAdapter = {}
local A = ns.BankaiHubAdapter

local function split(payload)
  local fields = {}
  for field in (payload .. "~"):gmatch("(.-)~") do fields[#fields + 1] = field end
  return fields
end

local function cleanClass(value)
  return type(value) == "string" and value:match("^%u+$") or nil
end

local function profileInfo(name)
  if type(name) ~= "string" or name == "" then return nil end
  local db = _G.BankaiHubDB
  local profiles = type(db) == "table" and db.profiles
  local profile = type(profiles) == "table" and profiles[name]
  if type(profile) ~= "table" and type(profiles) == "table" then
    local wanted = name:lower()
    for profileName, candidate in pairs(profiles) do
      if type(profileName) == "string" and profileName:lower() == wanted and type(candidate) == "table" then profile = candidate; break end
    end
  end
  local info
  if type(profile) == "table" then
    local level = tonumber(profile.lvl)
    if level and (level < -1 or level > 100) then level = nil end
    local class = cleanClass(profile.class)
    local guild = type(profile.guild) == "string" and profile.guild ~= "" and profile.guild or nil
    local race = type(profile.race) == "string" and profile.race ~= "" and profile.race or nil
    if level or class or guild or race then info = { level = level, class = class, guild = guild, race = race } end
  end
  if (not info or not info.level or not info.guild or not info.class) and type(db) == "table" then
    for guildName, roster in pairs(type(db.rosters) == "table" and db.rosters or {}) do
      local members = type(roster) == "table" and roster.members
      local member = type(members) == "table" and members[name]
      if not member and type(members) == "table" then
        local wanted = name:lower()
        for memberName, candidate in pairs(members) do
          if type(memberName) == "string" and memberName:lower() == wanted and type(candidate) == "table" then member = candidate; break end
        end
      end
      if type(member) == "table" then
        info = info or {}
        local level = tonumber(member.lvl)
        if level and (level < -1 or level > 100) then level = nil end
        info.level = info.level or level
        info.class = info.class or cleanClass(member.class)
        info.race = info.race or (type(member.race) == "string" and member.race ~= "" and member.race or nil)
        info.guild = info.guild or (type(guildName) == "string" and guildName or nil)
        break
      end
    end
  end
  if info and next(info) then return info end
end

local function importProfile(name, target)
  local info = profileInfo(name)
  if target and info then ns.Targets.Touch(name, info) end
  return info
end

-- Bankai Hub cards carry class, level, guild and race; imports from before those cards
-- were read left our targets blank. Fill only the missing fields, without touching
-- lastSeen, once per profile set per session (a new card changes the count).
local profileBackfillStamp
local function backfillProfiles(reports)
  local profiles = type(_G.BankaiHubDB) == "table" and _G.BankaiHubDB.profiles
  if type(profiles) ~= "table" or type(reports) ~= "table" then return 0 end
  local stamp = 0
  for _ in pairs(profiles) do stamp = stamp + 1 end
  if stamp == 0 or stamp == profileBackfillStamp then return 0 end
  profileBackfillStamp = stamp
  local targets = ns.DB.Get().targets
  if type(targets) ~= "table" then return 0 end
  local filled = 0
  for _, report in pairs(reports) do
    if type(report) == "table" and report.origin == "bankaihub" and report.targetKey then
      local target = targets[report.targetKey]
      if type(target) == "table" and (target.class == nil or target.level == nil or target.guild == nil) then
        local info = profileInfo(target.name or report.target)
        if info then
          local changed = false
          if target.class == nil and info.class then target.class, changed = info.class, true end
          if target.level == nil and info.level then target.level, changed = info.level, true end
          if target.guild == nil and info.guild then target.guild, changed = info.guild, true end
          if target.race == nil and info.race then target.race, changed = info.race, true end
          if changed then filled = filled + 1 end
        end
      end
    end
  end
  if filled > 0 and ns.Events then ns.Events.Emit("BOUNTY_CHANGED") end
  return filled
end
A.ProfileInfo = profileInfo
A.BackfillProfiles = backfillProfiles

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

local function hubState(id, post, now)
  local hub = _G.BankaiHub
  local D = type(hub) == "table" and type(hub.ns) == "table" and hub.ns.D or nil
  if type(D) == "table" and type(D.BountyState) == "function" then
    local ok, state, by = pcall(D.BountyState, id)
    if ok and type(state) == "string" then return state, by end
  end
  local db = _G.BankaiHubDB
  if type(db) ~= "table" then return "open" end
  local claim = type(db.claims) == "table" and db.claims[id]
  if type(claim) == "table" then
    local paid = type(db.paid) == "table" and db.paid[id]
    local got = type(db.got) == "table" and db.got[id]
    if paid or (type(got) == "table" and got.ok) then return "paid", claim.by end
    return "claimed", claim.by
  end
  local created = type(post) == "table" and (tonumber(post.ts or post.at or post.created) or 0) or 0
  if created > 0 and created + 7 * 86400 <= (now or ns.Util.Now()) then return "over" end
  return "open"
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
      local state, claimedBy = hubState(id, p, now)
      if target and created > 0 and not p.del then
        if state == "open" then
          local cleanID = id:gsub("[%c:;~,|]", ""):sub(1, 80)
          if not (reports and reports["bankaihub:" .. cleanID]) then
            local poster = ns.Util.SafeName(p.author) or "BankaiHub"
            local info = profileInfo(target) or {}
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
              class = info.class, level = info.level, guild = info.guild,
              passive = true,
              verified = false,
            })
            if inserted then count = count + 1 end
          end
        elseif state == "claimed" or state == "paid" then
          ns.Bounties.NoteSource("bankaihub", id, state, false, claimedBy)
        else
          ns.Bounties.NoteSource("bankaihub", id, "void", false)
        end
      elseif p.del or p.void then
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
  backfillProfiles(reports)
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
      local info = profileInfo(target) or {}
      local inserted = ns.Bounties.Import({ target = target, poster = poster or sender, origin = "bankaihub", originRef = id,
        reward = { kind = amount > 0 and "gold" or "none", amount = amount }, note = tostring(fields[8] or ""):sub(1, 60),
        created = created, sourceExpires = created + 7 * 86400, expires = created + 30 * 86400,
        class = info.class, level = info.level, guild = info.guild,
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
    ns.Bounties.NoteSource("bankaihub", fields[2], "claimed", verified == true, fields[3])
  elseif tag == "BP" and #fields >= 4 then
    ns.Bounties.NoteSource("bankaihub", fields[2], "paid", verified == true, fields[3])
    ns.Events.Emit("BANKAIHUB_PAID", fields[2], fields[3], tonumber(fields[4]), sender)
  elseif tag == "BR" and #fields >= 4 then
    ns.Bounties.NoteSource("bankaihub", fields[2], fields[5] == "1" and "paid" or "claimed", verified == true, fields[3])
  elseif tag == "PD" and #fields >= 6 then
    ns.Events.Emit("BANKAIHUB_DETAILS", fields, sender)
  elseif tag == "E" and #fields >= 7 then
    local by, target = ns.Util.SafeName(fields[2]) or sender, ns.Util.SafeName(fields[3])
    local ts, x, y = tonumber(fields[4]), tonumber(fields[6]), tonumber(fields[7])
    if target and ts then
      importProfile(target)
      if ns.Targets and ns.Targets.Touch and #fields >= 10 then
        local level = tonumber(fields[9])
        if level and (level < -1 or level > 100) then level = nil end
        local class = fields[8]:match("^%u+$")
        local guild = fields[10]:gsub("[~|%c]", " "):match("^%s*(.-)%s*$"):sub(1, 30)
        ns.Targets.Touch(target, {
          class = class,
          level = level,
          guild = guild ~= "" and guild or nil,
        })
      end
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
  local class = type(target) == "table" and type(target.class) == "string" and (target.class:upper():match("^%u+$") or "") or ""
  local level = type(target) == "table" and tonumber(target.level) or ""
  local guild = type(target) == "table" and type(target.guild) == "string" and target.guild:gsub("[~|\r\n]", " "):sub(1, 30) or ""
  local msg = string.format("E~%s~%s~%d~%s~%s~%s~%s~%s~%s", ns.Util.PlayerName(), safe:sub(1, 40), tonumber(t) or now, z, xp, yp, class, level, guild)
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
