local _, ns = ...

ns.HeadHunterAdapter = {}
local A = ns.HeadHunterAdapter

local REASONS = {
  "Ganked", "Camped", "Outnumbered", "Ambush", "Flight path", "Questing", "Other",
}

local function fromB36(s)
  if type(s) ~= "string" or s == "" then return nil end
  local n = tonumber(s, 36)
  if not n or n ~= math.floor(n) or n < 0 then return nil end
  return n
end

function A.Decode(message, sender)
  if type(message) ~= "string" then return nil end
  local ver, _, kind, body = message:match("^(%d)([AH])([A-Z]):(.+)$")
  if ver ~= "1" or kind ~= "W" or not body then return nil end
  local out = {}
  for rec in body:gmatch("[^~]+") do
    local owner, target, reasonS, goldS, untilS, tS = rec:match("^([^;]+);([^;]+);([^;]+);([^;]+);([^;]+);([^;]+)$")
    if owner and target and not target:find("^guid:") then
      local reasonIdx = fromB36(reasonS)
      local gold = fromB36(goldS)
      local untilT = fromB36(untilS)
      local created = fromB36(tS)
      local safeTarget = ns.Util.SafeName(target)
      local safePoster = ns.Util.SafeName(owner) or ns.Util.SafeName(sender) or "HeadHunter"
      if safeTarget and gold and gold > 0 and gold <= 2147483647 and untilT and created then
        local copper = gold
        out[#out + 1] = {
          target = safeTarget,
          poster = safePoster,
          origin = "headhunter",
          originRef = safePoster .. ":" .. safeTarget .. ":" .. created,
          reward = { kind = "gold", amount = copper },
          note = (reasonIdx and REASONS[reasonIdx]) or "HeadHunter bounty",
          created = created,
          sourceExpires = untilT,
          expires = created + 30 * 86400,
          verified = false,
          passive = true,
        }
      end
    end
  end
  return #out > 0 and out or nil
end

local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"

local function toB36(n)
  n = math.floor(tonumber(n) or 0)
  if n < 0 then return nil end
  if n == 0 then return "0" end
  local out = {}
  while n > 0 do
    local r = (n % 36) + 1
    out[#out + 1] = B36:sub(r, r)
    n = math.floor(n / 36)
  end
  local rev = {}
  for i = #out, 1, -1 do rev[#rev + 1] = out[i] end
  return table.concat(rev)
end

local lastSent = {}

function A.SendSighting(targetName, mapID, t, x, y)
  if not C_ChatInfo or type(C_ChatInfo.SendAddonMessage) ~= "function" then return false end
  local safe = ns.Util.SafeName(targetName)
  local tkey = safe and ns.Util and ns.Util.NameKey and ns.Util.NameKey(safe)
  local target = tkey and ns.Targets and ns.Targets.Get and ns.Targets.Get(tkey)
  if target and ns.Util and ns.Util.IsEnemyTarget and not ns.Util.IsEnemyTarget(target) then return false end
  mapID, t = tonumber(mapID), tonumber(t)
  if not safe or not mapID or not t then return false end
  local now = ns.Util.Now()
  local key = ns.Util.NameKey(safe) or safe
  if lastSent[key] and now - lastSent[key] < 60 then return false end
  lastSent[key] = now
  local fac = UnitFactionGroup and UnitFactionGroup("player") == "Horde" and "H" or "A"
  local xb = x and toB36(math.max(0, math.min(999, math.floor(x * 1000)))) or ""
  local yb = y and toB36(math.max(0, math.min(999, math.floor(y * 1000)))) or ""
  local msg = string.format("1%sL:%s;%s;%s;%s;%s", fac, safe, toB36(mapID), toB36(t), xb, yb)
  local sent = false
  if type(GetChannelName) == "function" then
    local id = tonumber((GetChannelName("HeadHunterSync"))) or 0
    if id > 0 then
      pcall(C_ChatInfo.SendAddonMessage, "HeadHunter", msg, "CHANNEL", tostring(id))
      sent = true
    end
  end
  if type(IsInGuild) == "function" and IsInGuild() then
    pcall(C_ChatInfo.SendAddonMessage, "HeadHunter", msg, "GUILD")
    sent = true
  end
  return sent
end

local function decodeHHCoord(s)
  local n = fromB36(s)
  return (n and n <= 999) and (n / 1000) or nil
end

local function resolveOutlaw(outlawId)
  if type(outlawId) ~= "string" or outlawId == "" then return nil end
  local db = _G.HeadHunter_DB
  local enemy = type(db) == "table" and type(db.enemies) == "table" and db.enemies[outlawId]
  if not enemy and type(db) == "table" and type(db.homes) == "table" then
    for _, home in pairs(db.homes) do
      if type(home) == "table" and type(home.enemies) == "table" and home.enemies[outlawId] then
        enemy = home.enemies[outlawId]
        break
      end
    end
  end
  if type(enemy) == "table" then
    return ns.Util.SafeName(enemy.key or enemy.name), enemy
  end
  if not outlawId:find("^guid:") then
    return ns.Util.SafeName(outlawId), nil
  end
  return nil
end

function A.OnMessage(message, sender)
  if type(message) == "string" then
    local ver, _, kind, body = message:match("^(%d)([AH])([A-Z]):(.+)$")
    if ver == "1" and kind == "L" and body and ns.Sightings and ns.Sightings.RecordExternal then
      local outlawId, mapS, tS, xS, yS = body:match("^([^;]+);([^;]+);([^;]+);([^;]*);([^;]*)$")
      local mapID, t = fromB36(mapS), fromB36(tS)
      local name, enemy = resolveOutlaw(outlawId)
      if name and mapID and t then
        return ns.Sightings.RecordExternal(name, {
          t = t, mapID = mapID, x = decodeHHCoord(xS), y = decodeHHCoord(yS),
          by = ns.Util.SafeName(sender) or "HeadHunter",
          class = enemy and enemy.class, level = enemy and enemy.level,
          race = enemy and enemy.race, guild = enemy and enemy.guild,
          guid = enemy and enemy.guid, source = "HeadHunter",
        })
      end
      return false
    end
  end
  local list = A.Decode(message, sender)
  if not list then return false end
  local count = 0
  for _, entry in ipairs(list) do
    if ns.Bounties and ns.Bounties.Import(entry) then count = count + 1 end
  end
  return count > 0
end

local function importPosters(posters, enemies, now, bountyPay, activeRefs)
  if type(posters) ~= "table" then return 0 end
  local hh = _G.HeadHunter
  local count = 0
  for id, p in pairs(posters) do
    if type(p) == "table" and p.target then
      local copper = math.floor(tonumber(p.gold) or 0)
      local untilT = tonumber(p["until"]) or (now + 7 * 86400)
      local created = tonumber(p.t) or now
      local rawTarget = p.target
      local enemyInfo = type(enemies) == "table" and (enemies[rawTarget] or enemies[tostring(rawTarget):lower()]) or nil
      if type(enemyInfo) == "table" then
        rawTarget = enemyInfo.key or enemyInfo.name or rawTarget
      else
        enemyInfo = nil
      end
      local target = ns.Util.SafeName(rawTarget)
      if target and not enemyInfo and type(enemies) == "table" then
        local e = enemies[target] or enemies[target:lower()]
        if type(e) == "table" then enemyInfo = e end
      end
      if target and enemyInfo and ns.Targets and ns.Targets.Touch then
        ns.Targets.Touch(target, {
          class = enemyInfo.class,
          level = tonumber(enemyInfo.level),
          race = enemyInfo.race,
          guild = enemyInfo.guild,
          guid = enemyInfo.guid,
        })
      end
      local poster = ns.Util.SafeName(p.owner) or "HeadHunter"
      local ref = tostring(id or (poster .. ":" .. (target or "") .. ":" .. created))
      local pay = type(bountyPay) == "table" and bountyPay[id] or nil
      local payState = type(pay) == "table" and tostring(pay.status or "") or nil
      local paid = payState == "paid"
      local cleanRef = ref:gsub("[%c:;~,|]", ""):sub(1, 80)
      local hhActive = true
      if hh and hh.Bounties and type(hh.Bounties.IsActive) == "function" then
        local okAct, resAct = pcall(hh.Bounties.IsActive, hh.Bounties, p, now)
        if okAct then hhActive = resAct == true end
      end
      if target and copper > 0 and copper <= 2147483647 and untilT > now and not pay and hhActive and ns.Bounties then
        if activeRefs then activeRefs[cleanRef] = true end
        local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
        local existing = kdb and kdb.reports and kdb.reports["headhunter:" .. cleanRef]
        if existing then
          if existing.sourceState == "paid" or existing.sourceState == "claimed" or existing.sourceState == "void"
              or existing.sourceState == "declined" then
            existing.sourceState = nil
            if ns.Events then ns.Events.Emit("BOUNTY_CHANGED", existing) end
          end
          if existing.state == "void" then
            existing.state = "open"
            if ns.Beri then ns.Beri.Credit(existing) end
            if ns.Events then ns.Events.Emit("BOUNTY_CHANGED", existing) end
          end
        else
          local ok = ns.Bounties.Import({
            target = target,
            poster = poster,
            origin = "headhunter",
            originRef = ref,
            reward = { kind = "gold", amount = copper },
            note = (tonumber(p.reason) and REASONS[tonumber(p.reason)]) or "HeadHunter bounty",
            created = created,
            sourceExpires = untilT,
            expires = created + 30 * 86400,
            verified = false,
            passive = true,
          })
          if ok then count = count + 1 end
        end
      elseif ns.Bounties and ns.Bounties.NoteSource then
        if activeRefs then activeRefs[cleanRef] = true end
        local state = paid and "paid" or (pay and "claimed" or "void")
        ns.Bounties.NoteSource("headhunter", cleanRef, state, false, type(pay) == "table" and pay.hunter or nil)
      end
    end
  end
  return count
end

local function importReports(reports)
  if type(reports) ~= "table" or not ns.Sightings or not ns.Sightings.RecordExternal then return 0 end
  local count = 0
  for _, r in pairs(reports) do
    if type(r) == "table" and tonumber(r.t) then
      local by = (type(r.victim) == "table" and (r.victim.name or r.victim.key)) or r.relayedBy or r.receivedBy or "HeadHunter"
      local mapID = tonumber(r.mapID or r.zone)
      if type(r.killer) == "table" and (r.killer.name or r.killer.key) then
        if ns.Sightings.RecordExternal(r.killer.name or r.killer.key, {
          t = r.t, mapID = mapID, x = r.x, y = r.y, coordScale = "percent", by = by,
          class = r.killer.class, level = r.killer.level, race = r.killer.race, guild = r.killer.guild,
          guid = r.killer.guid, source = "HeadHunter",
        }) then count = count + 1 end
      end
      if type(r.assists) == "table" then
        for _, assist in ipairs(r.assists) do
          if type(assist) == "table" and (assist.name or assist.key) then
            if ns.Sightings.RecordExternal(assist.name or assist.key, {
              t = r.t, mapID = mapID, x = r.x, y = r.y, coordScale = "percent", by = by,
              class = assist.class, level = assist.level, race = assist.race, guild = assist.guild,
              guid = assist.guid, source = "HeadHunter",
            }) then count = count + 1 end
          end
        end
      end
    end
  end
  return count
end

local function importHotspots(hotspots)
  if type(hotspots) ~= "table" or not ns.Sightings or not ns.Sightings.RecordExternal then return 0 end
  local count = 0
  for _, h in pairs(hotspots) do
    if type(h) == "table" then
      local mapID = tonumber(h.zone or h.mapID)
      if mapID and type(h.fighters) == "table" then
        for name, f in pairs(h.fighters) do
          if type(f) == "table" and f.side == "enemy" and tonumber(f.last) then
            if ns.Sightings.RecordExternal(name, {
              t = f.last, mapID = mapID, by = h.by or "HeadHunter",
              class = f.class, level = f.level, race = f.race, guild = f.guild, guid = f.guid, source = "HeadHunter",
            }) then count = count + 1 end
          end
        end
      end
    end
  end
  return count
end

function A.Init()
  if ns.Bounties and ns.Bounties.WithBulk then
    return ns.Bounties.WithBulk(A.InitNow)
  end
  return A.InitNow()
end

function A.InitNow()
  local db = _G.HeadHunter_DB
  if type(db) ~= "table" then return false end
  local now = ns.Util.Now()
  local activeRefs = {}
  local bulk = not A.bulkImported
  A.bulkImported = true
  local count = importPosters(db.posters, db.enemies, now, db.bountyPay, activeRefs)
  if bulk then
    importReports(db.reports)
    importHotspots(db.hotspots)
  end
  if type(db.homes) == "table" then
    for _, home in pairs(db.homes) do
      if type(home) == "table" then
        count = count + importPosters(home.posters, home.enemies, now, home.bountyPay or db.bountyPay, activeRefs)
        if bulk then
          importReports(home.reports)
          importHotspots(home.hotspots)
        end
      end
    end
  end
  local kdb = ns.DB and ns.DB.Get and ns.DB.Get()
  if next(activeRefs) ~= nil and kdb and type(kdb.reports) == "table" and ns.Bounties and ns.Bounties.NoteSource then
    local toClose = {}
    for _, report in pairs(kdb.reports) do
      if type(report) == "table" and report.origin == "headhunter" and report.state == "open"
          and report.originRef and not activeRefs[tostring(report.originRef)] then
        toClose[#toClose + 1] = report.originRef
      end
    end
    for _, ref in ipairs(toClose) do
      ns.Bounties.NoteSource("headhunter", ref, "void", false)
    end
  end
  return count > 0
end
