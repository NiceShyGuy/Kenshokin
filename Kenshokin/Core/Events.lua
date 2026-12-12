local _, ns = ...
ns.Events = { handlers = {} }
local E = ns.Events
function E.On(name, callback)
  if type(name) ~= "string" or type(callback) ~= "function" then return false end
  local list = E.handlers[name] or {}
  E.handlers[name] = list
  list[#list + 1] = callback
  return true
end
function E.Emit(name, ...)
  local list = E.handlers[name]
  if not list then return end
  local start = type(debugprofilestop) == "function" and debugprofilestop() or nil
  for _, callback in ipairs(list) do
    local ok, err = pcall(callback, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
  if start and ns.Diagnostics and ns.Diagnostics.Add then
    ns.Diagnostics.Add("event." .. name, debugprofilestop() - start)
  end
end
