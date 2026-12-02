local _, ns = ...

ns.HitlistAdapter = {}
local A = ns.HitlistAdapter
local FS, RS = "\031", "\030"

local function split(text, separator)
  local out = {}
  for value in (text .. separator):gmatch("(.-)" .. separator) do out[#out + 1] = value end
  return out
end

function A.Decode(message)
  if type(message) ~= "string" or #message > 255 or message:sub(1, 1) ~= "1" then return nil end
  local tag, id, part, total, payload = message:match("^1([^:])([^:]+):(%d+)/(%d+):(.*)$")
  part, total = tonumber(part), tonumber(total)
  if not tag or #id > 16 or not part or not total or total < 1 or total > 24 or part < 1 or part > total then return nil end
  return { tag = tag, id = id, part = part, total = total, payload = payload }
end

function A.Consume(text, sender)
  if type(text) ~= "string" or #text > 2000 then return 0 end
  local count, now = 0, ns.Util.Now()
  for _, raw in ipairs(split(text, RS)) do
    if raw ~= "" then
      local fields = split(raw, FS)
      if fields[1] == "B" and #fields == 16 then
        local id, author, updated = fields[2], fields[3], tonumber(fields[4])
        local key, name, surname = fields[5], fields[6], fields[7]
        local points, status = tonumber(fields[13]), fields[16]
        local expected = "B:" .. tostring(author or ""):lower() .. ":" .. tostring(key or "")
        local target = ns.Util.SafeName(((name or "") .. " " .. (surname or "")):gsub("%s+", " "))
        if id == expected and target and author and updated and points and status == "active"
          and points >= 1 and points <= 100000 and updated >= 1600000000 and updated <= now + 600 then
          if ns.Bounties.Import({
            target = target, poster = ns.Util.SafeName(author:gsub("%-", " ")) or sender,
            origin = "hitlist", originRef = id, reward = { kind = "none", amount = 0 },
            note = ns.Util.Sanitize(fields[14] ~= "" and fields[14] or ("Hitlist points " .. points), 60),
            created = updated, expires = updated + 30 * 86400, passive = true, verified = false,
          }) then count = count + 1 end
        end
      elseif fields[1] == "D" and #fields == 7 and fields[5] == "approved" then
        ns.Events.Emit("HITLIST_VERDICT", fields, sender)
      end
    end
  end
  return count
end

function A.OnMessage(prefix, message, distribution, sender)
  if prefix ~= "HitlistG" or distribution ~= "GUILD" or type(sender) ~= "string" then return end
  local piece = A.Decode(message)
  if not piece then return end
  local pending = A.pending or {}
  A.pending = pending
  local key, now = sender .. "\0" .. piece.id, GetTime()
  for assemblyKey, assembly in pairs(pending) do
    if now - assembly.at > 30 then pending[assemblyKey] = nil end
  end
  local openCount = 0
  for _ in pairs(pending) do openCount = openCount + 1 end
  local assembly = pending[key]
  if not assembly then
    if openCount >= 32 then return end
    assembly = { total = piece.total, tag = piece.tag, parts = {}, at = now }
    pending[key] = assembly
  end
  if assembly.total ~= piece.total or assembly.tag ~= piece.tag then pending[key] = nil; return end
  if assembly.parts[piece.part] and assembly.parts[piece.part] ~= piece.payload then pending[key] = nil; return end
  assembly.parts[piece.part] = piece.payload
  for index = 1, assembly.total do
    if not assembly.parts[index] then return end
  end
  pending[key] = nil
  if piece.tag == "B" or piece.tag == "D" then A.Consume(table.concat(assembly.parts), sender) end
end

function A.Init()
  local register = C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix
  if type(register) == "function" then pcall(register, "HitlistG") end
  local hitlist = _G.Hitlist
  if type(hitlist) == "table" and hitlist.Bounties and type(hitlist.Bounties.List) == "function" then
    local ok, list = pcall(hitlist.Bounties.List, hitlist.Bounties, true)
    if ok and type(list) == "table" then
      for _, bounty in pairs(list) do
        if type(bounty) == "table" then
          local target = ns.Util.SafeName(((bounty.name or "") .. " " .. (bounty.surname or "")):gsub("%s+", " "))
          if target and bounty.id then
            ns.Bounties.Import({
              target = target, poster = ns.Util.SafeName(bounty.author) or "Hitlist", origin = "hitlist",
              originRef = tostring(bounty.id), reward = { kind = "none", amount = 0 },
              note = ns.Util.Sanitize(bounty.reason or "Hitlist points", 60),
              created = tonumber(bounty.updated) or ns.Util.Now(), verified = true, passive = false,
            })
          end
        end
      end
    end
  end
end
