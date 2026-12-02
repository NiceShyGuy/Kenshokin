local _, ns = ...
ns.TargetUI = {}
local U = ns.TargetUI
function U.Rows(query)
  query = tostring(query or ""):lower()
  local rows = {}
  for _, target in ipairs(ns.Targets.List()) do
    if query == "" or (target.name or ""):lower():find(query, 1, true) then rows[#rows + 1] = target end
  end
  return rows
end
function U.Profile(key)
  local target = ns.Targets.Get(key)
  if not target then return nil end
  local reports = {}
  for _, report in ipairs(ns.Bounties.List()) do if report.targetKey == key then reports[#reports + 1] = report end end
  target.reports = reports
  return target
end
