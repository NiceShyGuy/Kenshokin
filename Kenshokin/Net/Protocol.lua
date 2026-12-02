local _, ns = ...

ns.Protocol = {}
local P = ns.Protocol
P.VERSION = "1"
P.PREFIX = "KENSHOKIN"
P.MAX_MESSAGE = 255
P.TYPES = { HELLO = "H", PRESENCE = "N", BOUNTY = "B", SIGHTING = "S", CLAIM = "C", PAID = "P", REMOVE = "X", QUERY = "Q", OFFER = "O", DATA = "D", RELAY = "R", LAYER = "L", SCORE = "E", SCORE_QUERY = "F" }
P.LIMITS = { FLUSH = 3, COMBAT_FLUSH = 10, BURST = 4, PER_SECOND = 1, MAX_OUTBOX = 200, MAX_DIRECT = 150, DUP_WINDOW = 30, PRESENCE_EVERY = 600, GOSSIP_FANOUT = 3, GOSSIP_MAX_HOPS = 5, MAX_PEERS = 500 }
local COUNTS = { HELLO = 2, PRESENCE = 3, BOUNTY = 12, SIGHTING = 8, CLAIM = 3, PAID = 2, REMOVE = 2, QUERY = 2, OFFER = 3, DATA = 3, RELAY = 3, LAYER = 4, SCORE = 3, SCORE_QUERY = 1 }
local NUMERIC = { HELLO = { [2] = true }, PRESENCE = { [2] = true }, BOUNTY = { [5] = true, [7] = true, [8] = true, [10] = true, [11] = true, [12] = true }, SIGHTING = { [2] = true, [4] = true }, CLAIM = { [3] = true }, PAID = { [2] = true }, QUERY = { [1] = true, [2] = true }, OFFER = { [1] = true, [2] = true, [3] = true }, DATA = { [2] = true }, RELAY = { [1] = true }, LAYER = { [2] = true, [4] = true }, SCORE = { [2] = true, [3] = true }, SCORE_QUERY = { [1] = true } }
local RAW = { RELAY = { [3] = true }, DATA = { [3] = true } }
local function base36(value)
  local n = tonumber(value)
  if not n or n < 0 or n ~= n then return nil end
  n = math.floor(n)
  if n == 0 then return "0" end
  local out, digits = "", "0123456789abcdefghijklmnopqrstuvwxyz"
  while n > 0 do local r = n % 36; out = digits:sub(r + 1, r + 1) .. out; n = math.floor(n / 36) end
  return out
end
local function unbase36(value)
  if type(value) ~= "string" or value == "" or #value > 12 or not value:match("^[0-9a-z]+$") then return nil end
  return tonumber(value, 36)
end
local function clean(value) return tostring(value):gsub("[;~,|:#]", " "):gsub("%c", " ") end
local function kindFor(tag)
  for kind, wire in pairs(P.TYPES) do if wire == tag then return kind, COUNTS[kind] end end
end
local function encodeFields(kind, fields)
  local count = COUNTS[kind]
  if type(fields) ~= "table" or #fields ~= count then return nil end
  local parts = {}
  for i = 1, count do
    if fields[i] == nil then return nil end
    local value
    if RAW[kind] and RAW[kind][i] then value = tostring(fields[i]); if value == "" or value:find("[%c;~,|]") then return nil end
    elseif NUMERIC[kind] and NUMERIC[kind][i] then value = base36(fields[i])
    else value = clean(fields[i]) end
    if value == nil or value == "" then return nil end
    parts[i] = value
  end
  return table.concat(parts, ";")
end
function P.Encode(kind, fields, faction, maxLen)
  local tag = P.TYPES[kind]
  local body = tag and encodeFields(kind, fields)
  if not body then return nil end
  local message = P.VERSION .. (faction == "H" and "H" or "A") .. tag .. ":" .. body
  if #message > (tonumber(maxLen) or P.MAX_MESSAGE) or #message > P.MAX_MESSAGE then return nil end
  return message
end
function P.Pack(kind, records, faction)
  local tag = P.TYPES[kind]
  if not tag or type(records) ~= "table" then return nil, nil end
  local header = P.VERSION .. (faction == "H" and "H" or "A") .. tag .. ":"
  local bodies, used = {}, {}
  for index, fields in ipairs(records) do
    local body = encodeFields(kind, fields)
    if body and #header + #table.concat(bodies, "~") + (#bodies > 0 and 1 or 0) + #body <= P.MAX_MESSAGE then bodies[#bodies + 1], used[#used + 1] = body, index end
  end
  if #bodies == 0 then return nil, nil end
  return header .. table.concat(bodies, "~"), used
end
local function decodeFields(kind, raw)
  local fields = {}
  for value in (raw .. ";"):gmatch("(.-);") do fields[#fields + 1] = value end
  if #fields ~= COUNTS[kind] then return nil end
  for i = 1, #fields do
    if NUMERIC[kind] and NUMERIC[kind][i] then local n = unbase36(fields[i]); if n == nil then return nil end; fields[i] = tostring(n)
    elseif fields[i] == "" then return nil end
  end
  return fields
end
function P.Decode(message)
  if type(message) ~= "string" or #message == 0 or #message > P.MAX_MESSAGE then return nil end
  local version, faction, tag, payload = message:match("^(%d)([AH])([^:]):(.*)$")
  if version ~= P.VERSION or payload == "" then return nil end
  local name = kindFor(tag)
  if not name then return nil end
  local records = {}
  for raw in (payload .. "~"):gmatch("(.-)~") do local fields = decodeFields(name, raw); if not fields then return nil end; records[#records + 1] = fields end
  if #records == 0 then return nil end
  return name, records[1], faction, records
end
function P.ResultName(result)
  local names = { [0] = "Success", [1] = "InvalidPrefix", [2] = "InvalidMessage", [3] = "AddonMessageThrottle", [4] = "InvalidChatType", [5] = "NotInGroup", [6] = "TargetRequired", [7] = "InvalidChannel", [8] = "ChannelThrottle", [9] = "GeneralError", [10] = "NotInGuild" }
  if type(result) == "number" then return names[result] end
  if type(result) == "string" then return result end
end
