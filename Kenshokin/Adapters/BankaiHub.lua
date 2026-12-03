local _, ns = ...

ns.BankaiHubAdapter = {}
local A = ns.BankaiHubAdapter

local function split(payload)
  local fields = {}
  for field in (payload .. "~"):gmatch("(.-)~") do fields[#fields + 1] = field end
  return fields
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

function A.ImportSavedVariables()
  if ns.Adapter.State("BankaiHub", "BankaiHub") ~= "loaded" then return 0 end
  local db = _G.BankaiHubDB
  if type(db) ~= "table" or type(db.posts) ~= "table" then return 0 end
  local count, now = 0, ns.Util.Now()
  local openRefs = {}
  for id, post in pairs(db.posts) do
    if type(post) == "table" and post.kind == "bounty" then
      local paid = type(db.paid) == "table" and db.paid[id] ~= nil
      local claimed = type(db.claims) == "table" and db.claims[id] ~= nil
      local created = tonumber(post.ts)
      local expired = not created or (now - created >= 7 * 86400)
      if not post.del and not paid and not claimed and not expired then
        local target, poster = ns.Util.SafeName(post[1]), ns.Util.SafeName(post.author)
        local amount = moneyCopper(post[2])
        if target and amount and amount >= 0 and amount <= 2147480000 and created <= now + 300 then
          openRefs[tostring(id)] = true
          local inserted = ns.Bounties.Import({
            target = target, poster = poster or "BankaiHub", origin = "bankaihub", originRef = tostring(id),
            reward = { kind = amount > 0 and "gold" or "none", amount = amount },
            note = tostring(post[3] or ""):sub(1, 60), created = created, sourceExpires = created + 7 * 86400,
            expires = created + 30 * 86400, verified = true, passive = false,
          })
          if inserted then
            count = count + 1
            local saved = ns.DB.Get().reports["bankaihub:" .. tostring(id)]
            if saved and ns.Bounties.BroadcastExternal then ns.Bounties.BroadcastExternal(saved) end
          end
        end
      elseif ns.Bounties and ns.Bounties.NoteSource then
        ns.Bounties.NoteSource("bankaihub", id, (paid or claimed) and "paid" or "void", true)
      end
    end
  end
  local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
  if kdb and type(kdb.reports) == "table" and ns.Bounties and ns.Bounties.NoteSource then
    local toClose = {}
    for _, report in pairs(kdb.reports) do
      if type(report) == "table" and report.origin == "bankaihub" and report.state == "open"
          and report.originRef and not openRefs[tostring(report.originRef)] then
        toClose[#toClose + 1] = report.originRef
      end
    end
    for _, ref in ipairs(toClose) do
      ns.Bounties.NoteSource("bankaihub", ref, "void", true)
    end
  end
  return count
end

function A.Apply(fields, sender, verified)
  local tag = fields[1]
  if tag == "P" and #fields >= 8 and fields[3] == "bounty" then
    local id, poster, created = fields[2], ns.Util.SafeName(fields[4]), tonumber(fields[5])
    local target, amount = ns.Util.SafeName(fields[6]), moneyCopper(fields[7])
    if id and #id <= 80 and target and amount and amount >= 0 and amount <= 2147480000 and created and created > 0 then
      local inserted = ns.Bounties.Import({
        target = target, poster = poster or sender, origin = "bankaihub", originRef = id,
        reward = { kind = amount > 0 and "gold" or "none", amount = amount },
        note = tostring(fields[8] or ""):sub(1, 60), created = created, sourceExpires = created + 7 * 86400,
        expires = created + 30 * 86400, passive = not verified, verified = verified == true,
      })
      if inserted and verified and ns.Bounties.BroadcastExternal then
        local saved = ns.DB.Get().reports["bankaihub:" .. tostring(id)]
        if saved then ns.Bounties.BroadcastExternal(saved) end
      end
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
  elseif tag == "E" and #fields >= 5 then
    local by = ns.Util.SafeName(fields[2]) or sender
    local target = ns.Util.SafeName(fields[3])
    local ts = tonumber(fields[4])
    local zone = fields[5] ~= "" and fields[5] or nil
    local xPct, yPct = tonumber(fields[6]), tonumber(fields[7])
    if target and ts and ns.Sightings and ns.Sightings.RecordExternal then
      ns.Sightings.RecordExternal(target, {
        t = ts, zoneName = zone,
        x = xPct and xPct >= 0 and xPct <= 100 and (xPct / 100) or nil,
        y = yPct and yPct >= 0 and yPct <= 100 and (yPct / 100) or nil,
        by = by, source = "BankaiHub",
      })
    end
  end
end

local lastBankaiSent = {}

function A.SendSighting(targetName, zoneName, t, x, y)
  if ns.Adapter.State("BankaiHub", "BankaiHub") ~= "loaded" then return false end
  local tkey = ns.Util and ns.Util.NameKey and ns.Util.NameKey(targetName)
  local target = tkey and ns.Targets and ns.Targets.Get and ns.Targets.Get(tkey)
  if target and ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return false end
  if not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function" then return false end
  if type(IsInGuild) ~= "function" or not IsInGuild() then return false end
  local safe = ns.Util.SafeName(targetName)
  if not safe then return false end
  local now = ns.Util.Now()
  local key = ns.Util.NameKey(safe) or safe
  if lastBankaiSent[key] and now - lastBankaiSent[key] < 60 then return false end
  lastBankaiSent[key] = now
  local me = ns.Util.PlayerName()
  local z = tostring(zoneName or ""):gsub("[~|\r\n]", " "):sub(1, 40)
  local xp = type(x) == "number" and string.format("%.0f", x * 100) or ""
  local yp = type(y) == "number" and string.format("%.0f", y * 100) or ""
  local msg = string.format("E~%s~%s~%d~%s~%s~%s", me, safe:sub(1, 40), tonumber(t) or now, z, xp, yp)
  pcall(C_ChatInfo.SendAddonMessage, "BANKAIHUB", msg, "GUILD")
  return true
end

function A.Init()
  A.ImportSavedVariables()
  if A.initialized then return end
  A.initialized = true
  ns.Events.On("BANKAIHUB_TEXT", function(text, sender, channel)
    if ns.Adapter.State("BankaiHub", "BankaiHub") == "loaded" then return end
    if type(text) ~= "string" or text:sub(1, 4) ~= "#BH " or type(sender) ~= "string" then return end
    if tostring(channel or ""):match("^BankaiHubData%d*$") == nil then return end
    local payload = text:sub(5):match("^(.-)~#%x%x%x%x%x%x%x%x$") or text:sub(5)
    payload = payload:gsub("~#%x%x%x%x%x%x%x%x$", "")
    if #payload == 0 or #payload > 240 or payload:find("|", 1, true) then return end
    A.Apply(split(payload), sender, false)
    if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("BankaiHub") end
  end)
end
