local _, ns = ...

ns.Discord = {}
local INVITE = "https://discord.gg/aP9CjWE"
local PROOF = "https://discord.com/channels/384123053593853954/1577351135000400083"

function ns.Discord.ClaimText(report)
  if type(report) ~= "table" then return "" end
  local target = ns.DB.Get() and ns.DB.Get().targets[report.targetKey]
  local classLine = target and target.class and (" (" .. tostring(target.level or "?") .. " " .. target.class .. ")") or ""
  local layer = "Layer unknown"
  if target and target.lastSighting and target.lastSighting.layerLabel then layer = target.lastSighting.layerLabel
  elseif target and target.lastSighting and target.lastSighting.layerSource == "shared" and target.lastSighting.layer then
    layer = tostring(target.lastSighting.layer)
  end
  return table.concat({
    "**BOUNTY CLAIM — Kenshokin**",
    "",
    "Target:   " .. tostring(report.target or "unknown") .. classLine,
    "Poster:   " .. tostring(report.poster or "unknown"),
    "Hunter:   " .. tostring(report.hunter or ns.Util.PlayerName()),
    "Reward:   " .. ns.Theme.Reward(report),
    "Beri:     " .. tostring(target and target.beri or 0),
    "Bounty:   " .. tostring(report.id or "unknown"),
    "Zone:     " .. tostring(target and (target.zone or (target.lastSighting and target.lastSighting.zoneName)) or "unknown") .. " · " .. layer,
    "Killed:   " .. date("%Y-%m-%d %H:%M", report.claimedAt or ns.Util.Now()),
    "",
    "Invite: " .. INVITE,
    "Attach your own screenshot in #bounty-claims.",
    PROOF,
  }, "\n")
end

function ns.Discord.LeaderboardText(period, rows)
  local lines = { "**Kenshokin — " .. tostring(period or "week") .. "**", "" }
  if type(rows) ~= "table" or #rows == 0 then
    lines[#lines + 1] = "No scores in this window."
  else
    for index, row in ipairs(rows) do
      lines[#lines + 1] = string.format("%d. %s — %d Beri", index, tostring(row.name or row.key or "?"), tonumber(row.amount) or 0)
    end
  end
  return table.concat(lines, "\n")
end

function ns.Discord.Copy(text)
  if type(text) ~= "string" then return false end
  if ChatFrame_OpenChat then
    ChatFrame_OpenChat(text)
    return true
  end
  print(text)
  return false
end

function ns.Discord.Invite()
  return INVITE, PROOF
end
