local _, ns = ...

ns.CompanionPosts = {}
local P = ns.CompanionPosts

local function targetInfo(report)
  return ns.Targets and ns.Targets.Get and ns.Targets.Get(report.targetKey)
end

local function playerGuid(report, target)
  local guid = (target and target.guid) or report.targetGUID
  return type(guid) == "string" and guid:find("^Player%-") and guid or nil
end

function P.Wanted(report)
  local wanted = _G.Wanted
  local bounties = wanted and wanted.Bounties
  if type(bounties) ~= "table" or type(bounties.Post) ~= "function" then
    return false, "WantedDeadOrDead post API unavailable"
  end
  local target = targetInfo(report)
  local guid = playerGuid(report, target)
  if not guid then return false, "target Player GUID unknown" end
  local reward = report.reward or {}
  if reward.kind ~= "gold" or (tonumber(reward.amount) or 0) <= 0 then
    return false, "WantedDeadOrDead only accepts gold bounties"
  end
  local player = wanted.Store and wanted.Store.GetPlayer and wanted.Store:GetPlayer(guid)
  if player and player.faction and player.faction == UnitFactionGroup("player") then
    return false, "WantedDeadOrDead requires opposite-faction target"
  end
  local ok, bounty, err = pcall(bounties.Post, bounties, guid, report.target, reward.amount)
  return ok and bounty ~= nil, ok and (err or "WantedDeadOrDead rejected post") or "WantedDeadOrDead post failed"
end

-- HeadHunter's namespace is private to its addon chunk; no supported cross-addon post API.
function P.HeadHunter()
  return false, "HeadHunter exposes no cross-addon Lua API"
end

-- BankaiHub likewise only shares its namespace between its own files.
function P.BankaiHub()
  return false, "Bankai Hub exposes no cross-addon Lua API"
end

function P.Post(report)
  if type(report) ~= "table" or report.posterKey ~= ns.Util.PlayerKey() or report.origin ~= "kenshokin" then return end
  P.sent = P.sent or {}
  local statuses = {}
  for _, adapter in ipairs({ { "WantedDeadOrDead", P.Wanted } }) do
    local key = adapter[1] .. ":" .. report.id
    if ns.Adapter.State(adapter[1]) == "loaded" and not P.sent[key] then
      local ok, result, detail = pcall(adapter[2], report)
      statuses[#statuses + 1] = adapter[1] .. ": " .. (ok and result and "posted" or tostring(ok and detail or result))
      if ok and result then P.sent[key] = true end
    end
  end
  if #statuses > 0 then ns.Util.Print("Companion bounty sync: " .. table.concat(statuses, "; ")) end
end

ns.Events.On("BOUNTY_CHANGED", function(report)
  if type(report) ~= "table" or report.origin ~= "kenshokin" or report.posterKey ~= ns.Util.PlayerKey() then return end
  for _, posted in ipairs(ns.Bounties.List()) do
    if posted.id == report.id then P.Post(report); return end
  end
end)
