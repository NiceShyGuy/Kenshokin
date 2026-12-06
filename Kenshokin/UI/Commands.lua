local _, ns = ...

ns.Commands = {}

local function show(tab)
  if ns.MainWindow and ns.MainWindow.ShowTab then ns.MainWindow.ShowTab(tab) else ns.MainWindow.Toggle() end
end

function ns.Commands.DumpText()
  local db = ns.DB.Get()
  local function count(bucket, stopAt)
    local n = 0
    if type(bucket) == "table" then
      for _ in pairs(bucket) do n = n + 1; if stopAt and n >= stopAt then return tostring(n) .. "+" end end
    end
    return tostring(n)
  end
  local lines = {
    string.format("Kenshokin %s schema %s persisted %s reports %s peers %s", ns.version or "?", tostring(db and db.schema), tostring(ns.DB and ns.DB.Persisted()), count(db and db.reports, 1001), count(db and db.peers, 501)),
  }
  if ns.Diagnostics and ns.Diagnostics.Lines then
    for _, line in ipairs(ns.Diagnostics.Lines()) do lines[#lines + 1] = line end
  end
  if ns.Adapter and ns.Adapter.Lines then
    ns.Adapter.Init()
    for _, line in ipairs(ns.Adapter.Lines()) do lines[#lines + 1] = line end
  end
  if ns.Layer and ns.Layer.Current then
    local label, source = ns.Layer.Current()
    lines[#lines + 1] = string.format("Layer: %s (%s)", tostring(label), tostring(source or "unread"))
  end
  return table.concat(lines, "\n")
end

function ns.Commands.Phase0Text()
  local lines = {}
  local function say(text) lines[#lines + 1] = text end
  local build = (GetBuildInfo and select(2, GetBuildInfo())) or "unread"
  say("client build " .. tostring(build) .. ". Network delivery is not measured from this command.")
  local addons = C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function" and type(C_AddOns.GetAddOnInfo) == "function"
  say("C_AddOns loaded/info " .. tostring(addons == true))
  local api = _G.OpenMapAPI
  local stitched = api and type(api.IsStitched) == "function" and select(1, pcall(api.IsStitched)) or false
  say("OpenMapAPI " .. tostring(type(api) == "table") .. " IsStitched callable " .. tostring(type(api) == "table" and type(api.IsStitched) == "function") .. " call-ok " .. tostring(stitched == true))
  local panel = _G.LayerSwapPanel
  say("LayerSwapPanel " .. tostring(type(panel) == "table") .. " layer field " .. tostring(type(panel) == "table" and panel.layer ~= nil))
  say("SavedVariables, KenshokinNet delivery, and BankaiHub channel delivery still need two clients.")
  return table.concat(lines, "\n")
end

function ns.Commands.Run(text)
  local command, rest = tostring(text or ""):match("^(%S*)%s*(.-)$")
  command = (command or ""):lower()
  local extra = rest:match("^(%S*)")
  extra = extra and extra:lower() or ""
  if command == "" then
    ns.MainWindow.Toggle()
  elseif command == "post" then
    show(4)
    if ns.MainWindow.Prefill then ns.MainWindow.Prefill(rest) end
  elseif command == "board" then
    show(1)
  elseif command == "top" then
    if ns.MainWindow.SetPeriod then ns.MainWindow.SetPeriod(extra == "all" and "all" or extra == "day" and "day" or extra == "month" and "month" or "week") end
    show(2)
  elseif command == "ban" then
    local action, name = rest:match("^(%S+)%s*(.-)$")
    action = action and action:lower() or ""
    if action == "clear" and name ~= "" then
      print(ns.BlacklistUI.Remove(name) and "Kenshokin: ban cleared." or "Kenshokin: name not banned.")
    elseif action == "list" or action == "" then
      local any = false
      for key, ban in pairs(ns.BlacklistUI.Rows() or {}) do
        if type(ban) == "table" then
          any = true
          print(string.format("Kenshokin: ban %s - %s", ban.name or key, ban.reason or ""))
        end
      end
      if not any then print("Kenshokin: no bans.") end
      show(5)
    else
      show(3)
    end
  elseif command == "dispute" then
    if rest == "" or not ns.Payments or not ns.Payments.Dispute then
      print("Kenshokin: /kk dispute <bountyID>")
    else
      print(ns.Payments.Dispute(rest) and "Kenshokin: dispute opened for 7 days." or "Kenshokin: that bounty cannot be disputed.")
    end
  elseif command == "layer" then
    local label, source = ns.Layer.Current()
    print(string.format("Kenshokin: %s (%s).", label, source or "unread"))
  elseif command == "ignore" then
    if rest == "" or extra == "list" then
      local db = ns.DB.Get()
      local any = false
      for key, entry in pairs(db.ignored or {}) do
        any = true
        print(string.format("Kenshokin: ignoring %s", (type(entry) == "table" and entry.name) or key))
      end
      if not any then print("Kenshokin: no ignored players.") end
    elseif ns.Nearby and ns.Nearby.ToggleIgnore then
      local added = ns.Nearby.ToggleIgnore(rest)
      if added == nil then print("Kenshokin: invalid name.") end
    else
      print("Kenshokin: nearby list is unavailable.")
    end
  elseif command == "kos" then
    if rest == "" or extra == "list" then
      local db = ns.DB.Get()
      local any = false
      for key, entry in pairs(db.kos or {}) do
        any = true
        print(string.format("Kenshokin: KOS %s", (type(entry) == "table" and entry.name) or key))
      end
      if not any then print("Kenshokin: KOS is empty.") end
    elseif extra == "remove" then
      local name = rest:match("^%S+%s*(.-)$")
      if name ~= "" and ns.Nearby and ns.Nearby.RemoveKOS then
        print(ns.Nearby.RemoveKOS(name) and "Kenshokin: removed from KOS." or "Kenshokin: not in KOS.")
      end
    elseif ns.Nearby and ns.Nearby.AddKOS then
      print(ns.Nearby.AddKOS(rest) and "Kenshokin: added to KOS." or "Kenshokin: invalid name.")
    else
      print("Kenshokin: nearby list is unavailable.")
    end
  elseif command == "map" then
    if extra == "off" or extra == "on" then ns.SettingsUI.Set("heatMap", extra == "on") end
    print("Kenshokin: heat map is " .. tostring(ns.SettingsUI.Get("heatMap")) .. ".")
  elseif command == "popup" then
    if extra == "off" or extra == "on" then ns.SettingsUI.Set("popup", extra == "on") end
    print("Kenshokin: popup is " .. tostring(ns.SettingsUI.Get("popup")) .. ".")
  elseif command == "sync" then
    ns.Transport.Send("HELLO", { ns.Util.PlayerName(), ns.Util.Now() })
    print("Kenshokin: sync hello queued.")
  elseif command == "adapters" then
    ns.Adapter.Init()
    for _, line in ipairs(ns.Adapter.Lines()) do print("Kenshokin: " .. line) end
  elseif command == "export" then
    local value = ns.DB.Export()
    if value then ns.Discord.Copy(value) else print("Kenshokin: export unavailable.") end
  elseif command == "import" and rest ~= "" then
    print(ns.DB.Import(rest) and "Kenshokin: data imported." or "Kenshokin: invalid export string.")
  elseif command == "phase0" then
    print("Kenshokin phase0:\n" .. ns.Commands.Phase0Text())
  elseif command == "test" and extra == "tracker" then
    if ns.Nearby and ns.Nearby.SetTestTracker then
      ns.Nearby.SetTestTracker(rest:lower() ~= "tracker off")
    end
  elseif command == "dump" then
    print(ns.Commands.DumpText())
  else
    local help = ns.Locale and ns.Locale("HELP") or "post, board, heat, top, ban list, ban clear, ignore, kos, spy, dispute, layer, map, popup, sync, adapters, dump, export, import, phase0."
    print("Kenshokin: /kk " .. help)
    ns.MainWindow.Toggle()
  end
  if ns.Transport and ns.Transport.Flush then ns.Transport.Flush() end
end
