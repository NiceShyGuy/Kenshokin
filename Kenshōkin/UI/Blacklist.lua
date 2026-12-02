local _, ns = ...
ns.BlacklistUI = {}
local B = ns.BlacklistUI
function B.Rows() return ns.DB.Get().bans end
function B.Add(name, reason)
  name = ns.Util.SafeName(name)
  local key = name and ns.Util.NameKey(name)
  if not key then return false end
  ns.DB.Get().bans[key] = { name = name, reason = tostring(reason or ""):sub(1, 120), at = ns.Util.Now() }
  return true
end
function B.Remove(name)
  local key = ns.Util.NameKey(name)
  if not key then return false end
  ns.DB.Get().bans[key] = nil
  return true
end
function B.Contains(name)
  local key = ns.Util.NameKey(name)
  return key ~= nil and ns.DB.Get().bans[key] ~= nil
end
function B.Warned(name)
  if B.Contains(name) then return true end
  local key = ns.Util.NameKey(name)
  local db = key and ns.DB.Get()
  if not db or not ns.Presence then return false end
  for _, peer in pairs(db.peers) do
    if type(peer) == "table" and type(peer.bans) == "table" and peer.bans[key] and ns.Presence.Trusted(peer.name) then
      return true
    end
  end
  return false
end
