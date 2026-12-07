local _, ns = ...

ns.CompanionPosts = {}
local P = ns.CompanionPosts
P.sent = {}

local function targetInfo(report)
  return ns.Targets and ns.Targets.Get and ns.Targets.Get(report.targetKey)
end

local function playerGuid(report, target)
  local guid = (target and target.guid) or report.targetGUID
  return type(guid) == "string" and guid:find("^Player%-") and guid or nil
end

local function signature(report)
  local reward = report.reward or {}
  return table.concat({
    tostring(reward.kind or "none"),
    tostring(reward.amount or 0),
    tostring(reward.itemID or 0),
    tostring(reward.count or 0),
    tostring(report.note or ""),
    tostring(report.expires or 0),
  }, ":")
end

local function goldCopper(report)
  local reward = report.reward or {}
  local copper = reward.kind == "gold" and math.floor(tonumber(reward.amount) or 0) or 0
  return copper > 0 and copper or nil
end

-- WantedDeadOrDead takes gold only. Post it the first time, raise it when the reward grows, and
-- withdraw and repost when it shrinks or loses its gold: the addon cannot lower a bounty in place.
function P.Wanted(report)
  local wanted = _G.Wanted
  local bounties = wanted and wanted.Bounties
  if type(bounties) ~= "table" or type(bounties.Post) ~= "function" then
    return false, "WantedDeadOrDead post API unavailable"
  end
  local target = targetInfo(report)
  local guid = playerGuid(report, target)
  if not guid and type(bounties.ResolveName) == "function" then
    local ok, found = pcall(bounties.ResolveName, bounties, report.target)
    if ok and type(found) == "string" then guid = found end
  end
  local existing
  if guid and type(bounties.GetMyOpen) == "function" then
    local ok, found = pcall(bounties.GetMyOpen, bounties, guid)
    if ok and type(found) == "table" then existing = found end
  end
  local copper = goldCopper(report)
  if not copper then
    if existing and type(bounties.Withdraw) == "function" then
      local ok, withdrew, err = pcall(bounties.Withdraw, bounties, existing)
      if ok and withdrew then return true, "withdrawn" end
      return false, "WantedDeadOrDead could not withdraw: " .. tostring(err or "unknown")
    end
    return false, "WantedDeadOrDead only accepts gold bounties"
  end
  if not guid then return false, "target Player GUID unknown" end
  local player = wanted.Store and type(wanted.Store.GetPlayer) == "function" and wanted.Store:GetPlayer(guid) or nil
  if player and player.faction and type(UnitFactionGroup) == "function" and player.faction == UnitFactionGroup("player") then
    return false, "WantedDeadOrDead requires opposite-faction target"
  end
  if existing then
    local current = 0
    if type(bounties.GetAmount) == "function" then
      local ok, amount = pcall(bounties.GetAmount, bounties, existing)
      if ok then current = math.floor(tonumber(amount) or 0) end
    end
    if current == copper then return true, "current" end
    if copper > current and type(bounties.Raise) == "function" then
      local ok, raised, err = pcall(bounties.Raise, bounties, existing, copper - current)
      if ok and raised then return true, "raised" end
      return false, "WantedDeadOrDead could not raise: " .. tostring(err or "unknown")
    end
    if type(bounties.Withdraw) ~= "function" then
      return false, "WantedDeadOrDead cannot lower this bounty"
    end
    local ok, withdrew, err = pcall(bounties.Withdraw, bounties, existing)
    if not ok or not withdrew then
      return false, "WantedDeadOrDead could not replace: " .. tostring(err or "unknown")
    end
  end
  local ok, bounty, err = pcall(bounties.Post, bounties, guid, report.target, copper)
  if not ok then return false, tostring(bounty) end
  if type(bounty) ~= "table" then return false, tostring(err or "WantedDeadOrDead rejected post") end
  return true, "posted"
end

local function bankaiReward(D, report)
  local reward = report.reward or {}
  if reward.kind == "gold" and (tonumber(reward.amount) or 0) > 0 then
    if type(D.MoneyText) == "function" then return D.MoneyText(reward.amount) end
    return tostring(math.floor(reward.amount / 10000)) .. "g"
  end
  if reward.kind == "item" and (tonumber(reward.itemID) or 0) > 0 then
    return "{i:" .. math.floor(reward.itemID) .. "}"
  end
  return nil
end

-- Bankai Hub exposes its addon namespace on the global BankaiHub table for plug-ins. Post through
-- its own data layer so the bounty is signed and shares the same wire format as the Hub's UI.
function P.BankaiHub(report)
  local hub = _G.BankaiHub
  local hubNS = hub and hub.ns
  local D = hubNS and hubNS.D
  local N = hubNS and hubNS.N
  if type(D) ~= "table" or type(D.NewPost) ~= "function" or type(D.Posts) ~= "function"
      or type(N) ~= "table" or type(N.Send) ~= "function" then
    return false, "Bankai Hub post API unavailable"
  end
  if type(N.Member) == "function" and N.Member() ~= true then
    return false, "Bankai Hub guild membership required"
  end
  local rewardText = bankaiReward(D, report)
  if not rewardText then return false, "Bankai Hub requires a gold or item reward" end
  local me = type(N.Me) == "function" and N.Me() or ns.Util.PlayerName()
  local target = tostring(report.target or "")
  local notes = tostring(report.note or ""):sub(1, 60)
  local existingID
  if type(D.BountyState) == "function" then
    for _, entry in ipairs(D.Posts("bounty")) do
      local post = entry and entry.post
      if type(post) == "table" and post.author == me and D.BountyState(entry.id) == "open"
          and tostring(post[1] or ""):lower() == target:lower() then
        existingID = entry.id
        if tostring(post[2] or "") == rewardText and tostring(post[3] or "") == notes then
          return true, "current"
        end
        break
      end
    end
  end
  local msg
  if existingID and type(D.EditPost) == "function" then
    msg = D.EditPost(existingID, target, rewardText, notes)
  end
  local created = false
  if type(msg) ~= "string" or msg == "" then
    msg = D.NewPost(me, "bounty", target, rewardText, notes)
    created = true
  end
  if type(msg) ~= "string" or msg == "" then return false, "Bankai Hub rejected post" end
  local id = msg:match("^P~([^~]+)~")
  if not id then return false, "Bankai Hub post id missing" end
  if N.Send(msg) == false then return false, "Bankai Hub channel unavailable" end
  return true, created and "posted" or "updated"
end

local ADAPTERS = {
  { "WantedDeadOrDead", P.Wanted },
  { "BankaiHub", P.BankaiHub },
}

function P.Post(report)
  if type(report) ~= "table" or report.origin ~= "kenshokin" or report.posterKey ~= ns.Util.PlayerKey() then return end
  if report.state ~= "open" then return end
  local db = ns.DB and ns.DB.Get and ns.DB.Get()
  if type(db) ~= "table" or type(db.reports) ~= "table" or not db.reports[report.id] then return end
  if P.busy then return end
  local sig = signature(report)
  P.sent = P.sent or {}
  P.posted = P.posted or {}
  local sent = P.sent[report.id]
  if type(sent) ~= "table" or sent.sig ~= sig then
    sent = { sig = sig }
    P.sent[report.id] = sent
  end
  local postedBefore = P.posted[report.id] or {}
  P.busy = true
  local statuses = {}
  for _, adapter in ipairs(ADAPTERS) do
    local name = adapter[1]
    if sent[name] ~= true and ns.Adapter.State(name) == "loaded" then
      local ok, result, detail = pcall(adapter[2], report)
      if not ok then
        statuses[#statuses + 1] = name .. ": " .. tostring(result)
      elseif result then
        sent[name] = true
        postedBefore[name] = true
        P.posted[report.id] = postedBefore
        if detail ~= "current" then statuses[#statuses + 1] = name .. ": " .. tostring(detail or "posted") end
      elseif postedBefore[name] then
        statuses[#statuses + 1] = name .. ": " .. tostring(detail or "update failed")
      end
    end
  end
  P.busy = false
  P.notified = P.notified or {}
  if ns.Adapter.State("HeadHunter") == "loaded" and not P.notified.headhunter then
    P.notified.headhunter = true
    statuses[#statuses + 1] = "HeadHunter: no cross-addon post API"
  end
  if #statuses > 0 then ns.Util.Print("Companion bounty sync: " .. table.concat(statuses, "; ")) end
end

-- HeadHunter keeps its namespace private to its own addon chunk, so it has no supported
-- cross-addon way to post or update a bounty.
function P.HeadHunter()
  return false, "HeadHunter exposes no cross-addon Lua API"
end

ns.Events.On("BOUNTY_CHANGED", function(report)
  P.Post(report)
end)
