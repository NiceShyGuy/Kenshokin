local _, ns = ...

ns.Spy = {}
local S = ns.Spy
local THIRTY_DAYS = 30 * 86400

local function characterKey()
  return ns.Util.PlayerKey()
end

local function charTable(name)
  local db = ns.DB.Char()
  if not db then return nil end
  db[name] = db[name] or {}
  db[name][characterKey()] = db[name][characterKey()] or {}
  return db[name][characterKey()]
end

local function excluded(key, targetName)
  local db = _G.SpyPerCharDB
  if db and db.IgnoreData and db.IgnoreData[key] then return true end
  if ns.Util.SameCharacter(targetName or key, ns.Util.PlayerName()) then return true end
  if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(targetName or key) then return true end
  local guild = GetGuildInfo and GetGuildInfo("player")
  if guild and IsInGuild and IsInGuild() and GetGuildRosterInfo then
    local wanted = ns.Util.NameKey(targetName or key)
    for index = 1, GetNumGuildMembers and GetNumGuildMembers() or 0 do
      local name = GetGuildRosterInfo(index)
      if ns.Util.NameKey(name) == wanted then return true end
    end
  end
  return false
end

function S.Init()
  S.active = ns.Adapter.State("Spy", "Spy") == "loaded" and type(_G.Spy) == "table"
  if not S.active or S.frame then return S.active end
  S.frame = CreateFrame("Frame")
  S.frame:SetScript("OnUpdate", function(_, elapsed)
    S.elapsed = (S.elapsed or 0) + elapsed
    if S.elapsed >= 30 then S.elapsed = 0; S.Reconcile() end
  end)
  S.Reconcile(true)
  return true
end

function S.KosKey(name)
  local spy = _G.Spy
  if type(spy) ~= "table" or type(spy.TypedPlayerName) ~= "function" then return nil end
  local ok, key = pcall(spy.TypedPlayerName, spy, name)
  if not ok or type(key) ~= "string" or key == "" then return nil end
  return key
end

function S.IsListed(name)
  local db = _G.SpyPerCharDB
  local key = S.KosKey(name)
  if not key or not db or type(db.KOSData) ~= "table" then return false end
  return db.KOSData[key] ~= nil
end

function S.Toggle(name)
  name = ns.Util.SafeName(name)
  if not name then return false, "invalid" end
  if not S.active then S.Init() end
  if not S.active then return false, "absent" end
  local settings = ns.DB.Get() and ns.DB.Get().settings
  if not settings or settings.spyBridge == false then return false, "bridge" end
  if InCombatLockdown and InCombatLockdown() then return false, "combat" end
  local spy, db = _G.Spy, _G.SpyPerCharDB
  if not db or type(db.KOSData) ~= "table" or type(spy) ~= "table" then return false, "nodata" end
  local key = S.KosKey(name)
  if not key or excluded(key, name) then return false, "excluded" end
  local ours = charTable("spy")
  if not ours then return false, "nosave" end
  if db.KOSData[key] then
    if not ours[key] then return false, "player" end
    if type(spy.RemoveKOSData) ~= "function" then return false, "remove" end
    local removed = pcall(spy.RemoveKOSData, spy, key)
    if not removed then return false, "remove" end
    ours[key] = nil
    if type(spy.RegenerateKOSGuildList) == "function" then pcall(spy.RegenerateKOSGuildList, spy) end
    if spy.db and spy.db.profile and spy.db.profile.ShareKOSBetweenCharacters and type(spy.RegenerateKOSCentralList) == "function" then
      pcall(spy.RegenerateKOSCentralList, spy)
    end
    if type(spy.RefreshCurrentList) == "function" then pcall(spy.RefreshCurrentList, spy) end
    return true, "off"
  end
  if ours[key] then return false, "removed" end
  local report, err = ns.Bounties.Post(name, { kind = "none", amount = 0 }, "Spy KOS", "kenshokin", nil, true, 30)
  if not report then return false, err or "post" end
  return true, "on"
end

function S.AddForReport(report)
  local settings = ns.DB.Get() and ns.DB.Get().settings
  if not S.active or not settings or settings.spyBridge == false or (InCombatLockdown and InCombatLockdown()) then return false end
  local spy, db = _G.Spy, _G.SpyPerCharDB
  if not db or type(db.KOSData) ~= "table" or type(db.PlayerData) ~= "table" then return false end
  if type(spy.TypedPlayerName) ~= "function" or type(spy.AddKOSData) ~= "function" then return false end
  local ok, key = pcall(spy.TypedPlayerName, spy, report.target)
  if not ok or type(key) ~= "string" or key == "" or excluded(key, report.target) then return false end
  if db.KOSData[key] or (db.IgnoreData and db.IgnoreData[key]) then return false end
  local ours = charTable("spy")
  if not ours then return false end
  ours[key] = { addedAt = ns.Util.Now(), bountyID = report.id, reason = report.note or "Kenshōkin bounty" }
  local added, result = pcall(spy.AddKOSData, spy, key)
  if not added or result == false then ours[key] = nil; return false end
  if type(spy.UpdatePlayerStatus) == "function" then
    pcall(spy.UpdatePlayerStatus, spy, key, nil, nil, nil, nil, nil, true, nil, nil)
  end
  db.PlayerData[key] = db.PlayerData[key] or {}
  db.PlayerData[key].kos = 1
  if type(spy.SetKOSReason) == "function" and LibStub then
    local localeOK, locale = pcall(function()
      return LibStub("AceLocale-3.0", true):GetLocale("Spy", true)
    end)
    if localeOK and locale and locale.KOSReasonOther then
      pcall(spy.SetKOSReason, spy, key, locale.KOSReasonOther, ours[key].reason)
    end
  end
  return true
end

function S.Reconcile(firstRun)
  local spy, db = _G.Spy, _G.SpyPerCharDB
  local settings = ns.DB.Get() and ns.DB.Get().settings
  if not S.active or not settings or settings.spyBridge == false or not db or type(db.KOSData) ~= "table" then return end
  if type(spy.TypedPlayerName) ~= "function" then return end
  local ours, baseline = charTable("spy"), charTable("spyBaseline")
  local now, open, changed = ns.Util.Now(), {}, false
  if firstRun and baseline and not next(baseline) then
    for key in pairs(db.KOSData) do baseline[key] = true end
  end
  for _, report in pairs(ns.DB.Get().reports) do
    if (report.state == "open" or report.state == "claimed" or report.state == "dispute") and report.expires > now then
      local ok, key = pcall(spy.TypedPlayerName, spy, report.target)
      if ok and key then open[key] = true end
    end
  end
  for key in pairs(db.KOSData) do
    if not ours[key] and not (baseline and baseline[key]) and not excluded(key) and not firstRun then
      local target = ns.Util.SafeName(tostring(key):gsub("%-", " "))
      if target then
        ns.Bounties.Import({
          target = target, origin = "spy", originRef = characterKey() .. ":" .. key .. ":" .. now,
          poster = ns.Util.PlayerName(), reward = { kind = "none", amount = 0 },
          note = "Spy KOS", verified = true, passive = false,
        })
      end
    end
  end
  for key, record in pairs(ours) do
    local oldEnough = now - (tonumber(record.addedAt) or now) >= THIRTY_DAYS
    if db.KOSData[key] and not open[key] and oldEnough and not (InCombatLockdown and InCombatLockdown()) then
      if type(spy.RemoveKOSData) == "function" then pcall(spy.RemoveKOSData, spy, key) end
      ours[key] = nil
      changed = true
    end
  end
  if changed then
    if type(spy.RegenerateKOSGuildList) == "function" then pcall(spy.RegenerateKOSGuildList, spy) end
    if spy.db and spy.db.profile and spy.db.profile.ShareKOSBetweenCharacters and type(spy.RegenerateKOSCentralList) == "function" then
      pcall(spy.RegenerateKOSCentralList, spy)
    end
    if type(spy.RefreshCurrentList) == "function" then pcall(spy.RefreshCurrentList, spy) end
  end
end
