local _, ns = ...
ns.Diagnostics = { samples = {}, messages = {} }
local D = ns.Diagnostics

function D.Add(name, elapsed)
  local sample = D.samples[name]
  if not sample then
    sample = { count = 0, total = 0, max = 0 }
    D.samples[name] = sample
  end
  sample.count, sample.total = sample.count + 1, sample.total + elapsed
  if elapsed > sample.max then sample.max = elapsed end
end

function D.Measure(name, fn, ...)
  local start = type(debugprofilestop) == "function" and debugprofilestop() or nil
  local results = { pcall(fn, ...) }
  if start then D.Add(name, debugprofilestop() - start) end
  if not results[1] then
    if geterrorhandler then geterrorhandler()(results[2]) end
    return
  end
  table.remove(results, 1)
  return unpack(results)
end

function D.Wrap(object, method, name)
  if type(object) ~= "table" or type(object[method]) ~= "function" then return end
  local original = object[method]
  object[method] = function(...)
    return D.Measure(name, original, ...)
  end
end

function D.Lines()
  local lines = { "Kenshokin profile (debugprofilestop ms; since reload):" }
  for name, sample in pairs(D.samples) do
    lines[#lines + 1] = string.format("%s count %d total %.1f max %.1f", name, sample.count, sample.total, sample.max)
  end
  for prefix, count in pairs(D.messages) do lines[#lines + 1] = string.format("CHAT_MSG_ADDON %s x%d", prefix, count) end
  if #lines == 1 then lines[#lines + 1] = "No measured calls yet." end
  return lines
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, prefix)
  if type(prefix) ~= "string" then return end
  D.messages[prefix] = (D.messages[prefix] or 0) + 1
end)
