local _, ns = ...

ns.WantedAdapter = { buffers = {} }
local A = ns.WantedAdapter
local TAG = "Z"

local function importRecord(record, verified)
  if type(record) ~= "table" then return false end
  local data = record.data or record
  if type(data) ~= "table" or data.sig then data = record.data or data end
  local target = ns.Util.SafeName(data.targetName)
  if not target then return false end
  local copper
  if data.amount ~= nil then
    copper = tonumber(data.amount) or 0
  else
    copper = tonumber(data.gold) or 0
    if copper > 0 and copper < 1000 then copper = copper * 10000 end
  end
  if copper < 0 or copper > 2147483647 or copper ~= math.floor(copper) then return false end
  local timestamp = tonumber(record.t or data.t) or ns.Util.Now()
  local ref = tostring(data.id or data.target or (target .. ":" .. timestamp))
  return ns.Bounties.Import({
    target = target, poster = ns.Util.SafeName(data.owner or data.poster) or "WantedDeadOrDead",
    origin = "wanted", originRef = ref, reward = { kind = copper > 0 and "gold" or "none", amount = copper },
    note = tostring(data.reason or "WantedDeadOrDead bounty"):sub(1, 60), created = timestamp,
    sourceExpires = timestamp + 7 * 86400, expires = timestamp + 30 * 86400,
    verified = verified == true, passive = verified ~= true,
  })
end

function A.OnRecord(record, isOwn)
  return importRecord(record, isOwn == true)
end

function A.OnGuild(message, sender)
  local tag, payload = ns.Passive.Reassemble("WNTD", sender, message, "^(%u+):(%w+):(%d+)/(%d+):(.*)$")
  if not tag then return false end
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or not wanted.Sync or type(wanted.Sync.Decode) ~= "function" then
    ns.Events.Emit("WANTED_OPAQUE", tag, sender)
    return false
  end
  local ok, decoded = pcall(wanted.Sync.Decode, wanted.Sync, payload)
  if not ok or type(decoded) ~= "table" or decoded.sig or (decoded.data and decoded.data.sig) then return false end
  local count = 0
  local function walk(node)
    if type(node) ~= "table" or node.sig then return end
    if type(node.data) == "table" and node.data.targetName and not node.data.sig then
      if importRecord(node, false) then count = count + 1 end
    end
    for _, value in pairs(node) do
      if type(value) == "table" then walk(value) end
    end
  end
  walk(decoded)
  return count > 0
end

function A.Init()
  local wanted = _G.Wanted
  if type(wanted) ~= "table" or not wanted.Sync or type(wanted.Sync.RegisterPlugin) ~= "function" then return false end
  if not A.registered then
    A.registered = true
    pcall(wanted.Sync.RegisterPlugin, wanted.Sync, TAG, function(data, sender)
      if ns.Adapter and ns.Adapter.Touch then ns.Adapter.Touch("WantedDeadOrDead") end
      if type(data) ~= "table" or data.v or data.fw or data.sig then return end
      ns.Events.Emit("WANTED_PLUGIN", data, sender)
    end, { priority = 3 })
  end
  if wanted.Store and type(wanted.Store.Iterator) == "function" then
    local ok, iterator = pcall(wanted.Store.Iterator, wanted.Store, "bounty")
    if ok and type(iterator) == "function" then
      for record in iterator do A.OnRecord(record, true) end
    end
  end
  if wanted.Store and type(wanted.Store.OnRecord) == "function" then
    pcall(wanted.Store.OnRecord, wanted.Store, "bounty", A.OnRecord)
  end
  A.active = true
  return true
end
