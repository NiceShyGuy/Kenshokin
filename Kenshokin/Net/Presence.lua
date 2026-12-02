local _, ns = ...

ns.Presence = {}
local P = ns.Presence

function P.Note(name, hasPresence)
  local db = ns.DB.Get()
  local key = ns.Util.NameKey(name)
  if not db or not key or key == ns.Util.PlayerKey() then return false end
  local peer = db.peers[key] or {}
  peer.name = ns.Util.SafeName(name) or peer.name or name
  peer.seen = ns.Util.Now()
  if hasPresence then peer.presence = peer.seen end
  db.peers[key] = peer
  if ns.Gossip then ns.Gossip.Trim() end
  return true
end

function P.Trusted(name)
  local db = ns.DB.Get()
  local key = ns.Util.NameKey(name)
  local peer = db and key and db.peers[key]
  if not peer or type(peer.presence) ~= "number" then return false end
  return math.abs(ns.Util.Now() - peer.presence) <= 1800
end

local function banField(db)
  local names = {}
  for key in pairs(db.bans or {}) do
    if type(key) == "string" and not key:find("[/;~,|:#%c]") then names[#names + 1] = key end
  end
  table.sort(names)
  local parts, size = {}, 0
  for _, name in ipairs(names) do
    local piece = (#parts == 0) and name or ("/" .. name)
    if size + #piece > 160 then break end
    parts[#parts + 1] = name
    size = size + #piece
  end
  if #parts == 0 then return "-" end
  return table.concat(parts, "/")
end

function P.Apply(fields, sender)
  if type(fields) ~= "table" then return false end
  P.Note(fields[1] or sender, true)
  local key = ns.Util.NameKey(fields[1] or sender)
  local peer = key and ns.DB.Get() and ns.DB.Get().peers[key]
  if not peer then return false end
  peer.bans = {}
  if type(fields[3]) == "string" and fields[3] ~= "-" then
    for name in fields[3]:gmatch("[^/]+") do
      local banKey = ns.Util.NameKey(name)
      if banKey then peer.bans[banKey] = true end
    end
  end
  return true
end

function P.Tick()
  local db = ns.DB.Get()
  if not db or not ns.Transport then return end
  local now = ns.Util.Now()
  if now - (P.last or 0) < ns.Protocol.LIMITS.PRESENCE_EVERY then return end
  P.last = now
  ns.Transport.Send("PRESENCE", { ns.Util.PlayerName(), now, banField(db) })
end
