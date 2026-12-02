local _, ns = ...

ns.Gossip = {}
local G = ns.Gossip

function G.Fresh()
  local db, now, names = ns.DB.Get(), ns.Util.Now(), {}
  if not db then return names end
  for _, peer in pairs(db.peers) do
    if type(peer) == "table" and type(peer.name) == "string" and now - (tonumber(peer.seen) or 0) < 1800 then
      names[#names + 1] = peer.name
    end
  end
  table.sort(names)
  return names
end

function G.Trim()
  local db = ns.DB.Get()
  if not db then return end
  local list = {}
  for key, peer in pairs(db.peers) do
    list[#list + 1] = { key = key, seen = type(peer) == "table" and tonumber(peer.seen) or 0 }
  end
  local cap = ns.Protocol.LIMITS.MAX_PEERS
  if #list <= cap then return end
  table.sort(list, function(a, b) return a.seen > b.seen end)
  for index = cap + 1, #list do db.peers[list[index].key] = nil end
end

function G.Relay()
  return 0
end
