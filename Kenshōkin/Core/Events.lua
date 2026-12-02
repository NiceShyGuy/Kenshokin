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
  for _, callback in ipairs(E.handlers[name] or {}) do
    local ok, err = pcall(callback, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end
