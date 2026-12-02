local _, ns = ...
ns.Spy = { active = false }
function ns.Spy.Init() return false end
function ns.Spy.KosKey() return nil end
function ns.Spy.IsListed() return false end
function ns.Spy.Toggle() return false, "removed" end
