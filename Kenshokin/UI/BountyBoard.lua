local _, ns = ...

ns.BountyBoard = {}

local function visible(report, filters)
  filters = filters or {}
  local mode = filters.unverified or (ns.DB.Get() and ns.DB.Get().settings.unverified) or "grey"
  if mode == "hide" and not report.verified then return false end
  if filters.state and filters.state ~= "any" and report.state ~= filters.state then return false end
  if filters.origin and filters.origin ~= "any" and report.origin ~= filters.origin then return false end
  if filters.faction and filters.faction ~= "any" and report.faction ~= filters.faction then return false end
  if filters.reward == "gold" and (not report.reward or report.reward.kind ~= "gold") then return false end
  if filters.reward == "item" and (not report.reward or report.reward.kind ~= "item") then return false end
  if filters.reward == "none" and report.reward and report.reward.kind ~= "none" then return false end
  if filters.trust == "verified" and report.verified ~= true then return false end
  if filters.trust == "unverified" and report.verified == true then return false end
  local query = tostring(filters.query or ""):lower()
  if query ~= "" then
    local zone, guild = "", report.guild or ""
    if ns.Targets and ns.Targets.Get then
      local target = ns.Targets.Get(report.targetKey)
      if target then
        zone = target.zone or (target.lastSighting and target.lastSighting.zoneName) or ""
        guild = guild ~= "" and guild or (target.guild or "")
      end
    end
    local blob = (report.target or "") .. " " .. (report.poster or "") .. " " .. (report.origin or "") .. " " .. (report.note or "") .. " " .. zone .. " " .. guild
    if not blob:lower():find(query, 1, true) then return false end
  end
  return true
end

function ns.BountyBoard.Rows(sortBy, filters)
  local totals, now = {}, ns.Util.Now()
  for _, report in ipairs(ns.Bounties.List()) do
    if visible(report, filters) then
      local row = totals[report.targetKey]
      if not row then
        row = { target = report.target, targetKey = report.targetKey, beri = 0, gold = 0, statedGold = 0, reports = {}, seen = {}, posters = {} }
        totals[report.targetKey] = row
      end
      local eventID = report.beriEventID or report.id
      if eventID and not row.seen[eventID] then
        row.seen[eventID] = true
        local poster = ns.Beri and ns.Beri.PosterKey(report)
        local counts = ns.Beri and ns.Beri.Counts and ns.Beri.Counts(report)
        if counts and poster and not row.posters[poster] then
          row.posters[poster] = true
          row.beri = row.beri + 100
        elseif not ns.Beri then
          row.beri = row.beri + 100
        end
      end
      if report.reward and report.reward.kind == "gold" then
        row.statedGold = row.statedGold + (tonumber(report.reward.amount) or 0)
        if report.verified and report.payoutObligation then row.gold = row.gold + (tonumber(report.reward.amount) or 0) end
      end
      row.reports[#row.reports + 1] = report
      row.latest = math.max(row.latest or 0, tonumber(report.created) or now)
      row.trust = ns.Theme.Trust(report)
    end
  end
  local out = {}
  for _, row in pairs(totals) do
    if #row.reports > 0 then
      table.sort(row.reports, function(a, b) return (tonumber(a.created) or 0) > (tonumber(b.created) or 0) end)
      local goldOK = not filters or not filters.minGold or filters.minGold <= 0 or row.gold >= filters.minGold
      if goldOK and (not filters or not filters.minBeri or row.beri >= filters.minBeri) then out[#out + 1] = row end
    end
  end
  table.sort(out, function(a, b)
    local av = sortBy == "gold" and (a.statedGold or a.gold or 0) or a.beri
    local bv = sortBy == "gold" and (b.statedGold or b.gold or 0) or b.beri
    if av == bv then
      if a.latest == b.latest then return a.target < b.target end
      return a.latest > b.latest
    end
    return av > bv
  end)
  return out
end

local function place(key)
  local target = ns.Targets and ns.Targets.Get and ns.Targets.Get(key)
  local sighting = target and target.lastSighting
  if type(sighting) ~= "table" then return "" end
  local zone = sighting.zoneName or sighting.zone or target.zone
  if not zone or zone == "" then return "" end
  if type(sighting.x) == "number" and type(sighting.y) == "number" then
    return string.format("%s · %.1f, %.1f", zone, sighting.x * 100, sighting.y * 100)
  end
  return zone
end

function ns.BountyBoard.Lines(sortBy, filters, expanded)
  expanded = expanded or {}
  local lines = {}
  for _, row in ipairs(ns.BountyBoard.Rows(sortBy, filters)) do
    local open = expanded[row.targetKey] == true
    local where = place(row.targetKey)
    local suffix = where ~= "" and (" · " .. where) or ""
    lines[#lines + 1] = {
      kind = "target", record = row,
      label = string.format("%s %s · %d Beri · %d posts · %s%s", open and "▾" or "▸", row.target, row.beri, #row.reports, ns.Util.CopperToGold(row.gold), suffix),
    }
    if open then
      for _, report in ipairs(row.reports) do
        local reward = report.reward or {}
        local paid = report.state == "paid"
        local offer = "Beri only"
        if reward.kind == "gold" and (tonumber(reward.amount) or 0) > 0 then
          offer = ns.Util.CopperToGold(reward.amount) .. (paid and " · reward paid" or " · unclaimed reward")
        elseif reward.kind == "item" and (tonumber(reward.count) or 0) > 0 then
          offer = "item x" .. tostring(reward.count) .. (paid and " · reward paid" or " · unclaimed reward")
        end
        lines[#lines + 1] = {
          kind = "report", record = report,
          label = string.format("    %s · %s · %s · %s", report.poster or report.owner or report.author or "Unknown poster", report.origin or "unknown source", offer, report.state or ""),
        }
      end
    end
  end
  return lines
end
