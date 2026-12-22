<p align="center">
  <img src="imgs/Kenshokin.png" width="192" alt="Kenshokin">
</p>

# Kenshokin

## Updates on Curseforge only

Bounties, enemy sightings, map pins, and PvP scores for World of Warcraft: Forever.

| <img src="https://raw.githubusercontent.com/NiceShyGuy/Kenshokin/refs/heads/main/imgs/Screenshot1.png" height="200" alt="Bounty Board"> | <img src="https://raw.githubusercontent.com/NiceShyGuy/Kenshokin/refs/heads/main/imgs/Screenshot2.png" height="200" alt="Map pins"> |
|:---:|:---:|
| <img src="https://raw.githubusercontent.com/NiceShyGuy/Kenshokin/refs/heads/main/imgs/Screenshot3.png" height="200" alt="Enemy Statistics"> | <img src="https://raw.githubusercontent.com/NiceShyGuy/Kenshokin/refs/heads/main/imgs/Screenshot4.png" height="200" alt="Kenshokin screenshot"> |
|:---:|:---:|

## Install

1. [Install/Download from CurseForge.](https://www.curseforge.com/wow/addons/kenshokin-bounty-wanted)
   Updated downloads will not be published here. Latest version [0.4.1](https://www.curseforge.com/wow/addons/kenshokin-bounty-wanted)
3. Put the `Kenshokin` folder in `Interface\AddOns`.
4. Restart the game or type `/reload`.
5. Open with `/kk`, the minimap button, or a key binding.

## Features

- **Bounty Board:** Browse and filter player and any-member guild bounties; sort by reward, **Most Seen** locations, or spotlight lists. See source, poster, witness, target details, gold and item rewards. Click **Map** to focus the target; right-click to track it across layers.
- **Post and sync:** Create or update one bounty per poster/target, including Beri-only, gold, item (one item per bounty), or no-cash-reward posts. BankaiHub and WantedDeadOrDead sync supported target details and fresh sightings without replacing an existing last-seen record. HeadHunter provides bounty imports and live sightings, not Kenshokin posting or profile edits.
- **Tracked hunts:** Fresh sightings from Kenshokin, BankaiHub, WantedDeadOrDead, or HeadHunter alert you and replace the old route with the newest coordinates. Track across layers to contact a spotter; Kenshokin can automatically join a known Kenshokin spotter's layer.
- **Leaders:** **Bounty Hunters** shows Beri and confirmed-kill history. **World PVP** shows wins and Kill Points (KP), with period filters and expandable kill history. Nemeses appear only when losses to that target exceed wins; **Ctrl+Right-click** your own nemesis to post a bounty.
- **Nearby and Enemy Statistics:** Detect enemy players, resolve pet/minion owners, show targeting alerts and KOS/bounty nameplates, and browse Nearby, Last Hour, Ignore, and KOS lists. Right-click to target or mark KOS; Alt+Right-click to ignore.
- **Maps:** World-map heatmap pins include sighting time, witness, zone, coordinates, and local win/loss history. Track chronological target trails and toggle combat-result win/loss skulls.
- **Settings:** Configure alerts, Nearby display, map skulls, and the default **60y** nameplate range. Character records are stored per character.

### Supporting other bounty addons

Kenshokin syncs update/version notices, online presence and blacklist data, layer reports, bounties and sightings, claims, Beri totals, and both leaderboards over **KenshokinNet**. It uses registered addon messages with negotiated `KENSHOKIN` through `KENSHOKIN6` prefixes, plus targeted addon whispers to known active peers. Same-realm peers are discovered from the channel roster. Cross-realm peers are reached through whispers to online Battle.net friends, remembered contacts, and players who greet from another realm; records received over a realm link are relayed to local peers and other known links.

As an additional channel path, Kenshokin queues `#KK`-prefixed chat lines and sends up to three during a player-triggered interaction (UI click/open or command). Queued lines wait for an interaction and are filtered out of chat windows. Kenshokin also accepts legacy `#KK` messages from older clients. Channel paths require joining `KenshokinNet`; the addon joins automatically unless you leave it manually. The outbound queues pace messages and retry API throttle or lockdown refusals. A successful API result means the client accepted a packet, not that every peer acknowledged delivery.

Sync starts on login/reload, retries conservatively when the main window opens, and can also be requested with `/kk sync` or from the layer refresh and leaderboard Share / Refresh controls. The command reports queue, send, receive, and retry counters.

To post a bounty from Lua, call:

```lua
KenshokinAPI.PostBounty({
  target = "Enemy", poster = "Poster", source = "MyAddon",
  gold = 2, silver = 50, copper = 0, note = "Camped", duration = 14,
  zone = "Elwynn Forest", mapID = 1429, x = 0.45, y = 0.60, layer = "123-456",
  class = "ROGUE", level = 60, race = "Human", guild = "Enemy Guild",
  guid = "Player-1-00000001", t = time(),
})
```

`reward = { kind = "gold", amount = copper }`, `{ kind = "item", itemID = id, count = n }`, or `{ kind = "none", amount = 0 }` can be passed instead of `gold`/`silver`/`copper` or `itemID`/`count`. `target` is required; `poster`, `source`, `note`, `duration`, location, target profile fields, and `t`/`seenAt` are optional. Kenshokin imports the bounty and publishes it through the network queue as an `EXT_POST` (`A`) record.

- **`EXT_POST` (`A`)** — external bounty post (20 fields): target, poster, source, reward type (`gold`/`item`/`none`), reward amount (copper), item ID, item count, note (`-` if none), duration in days (`7`/`14`/`30`), zone, map ID, x, y, layer, class, level, race, guild, GUID, timestamp.
- **`BOUNTY` (`B`)** — bounty sync/update (12 fields): ref, target, poster, reward type, reward amount (copper), note, created timestamp, expiry timestamp, verified (`1`/`0`), item ID, item count, source expiry timestamp.
- **`SIGHTING` (`S`)** — sighting report (13 fields): target name/key, timestamp, zone, map ID, x, y, layer, witness, class, level, race, guild, GUID. Accepted for a target with an open bounty when the timestamp is fresh and the sender is not the target.
- **`TARGET_META` (`M`)** — target profile and optional sighting (13 fields; 12-field legacy records are accepted): target, class, level, guild, race, GUID, zone, map ID, x, y, timestamp, witness, target faction (`A`/`H`).
- **`CLAIM` (`C`)** — claim notice (3 fields): bounty ID, hunter, claimed-at timestamp.
- **`PAID` (`P`)** — payment notice (2 fields): bounty ID, paid-at timestamp.
- **`REMOVE` (`X`)** — bounty removal (2 fields): bounty ID, reason (`withdrawn`; `settled` is also sent when a kill resolves a rewardless bounty but is ignored on receive).
- **`SCORE` (`E`)** — Beri totals (8 fields): player, day, week, month, all-time, timestamp, class, level.
- **`SCORE_QUERY` (`F`)** — leaderboard request (1 field): timestamp.
- **`KILL` (`G`)** — confirmed-kill history (12 fields): hunter, target, posters (`/`-separated), Beri amount, timestamp, hunter death count, gold (copper), items (`itemIDxCount/itemIDxCount`), target class, target level, hunter class, hunter level.
- **`PVP_WINS` (`V`)** — World PVP win total (5 fields): player, wins, timestamp, class, level.
- **`PVP_KILL` (`Y`)** — World PVP kill record (5 fields): killer, target, target class, target level, timestamp.
- **`LAYER` (`L`)** — layer report (4 fields): layer ID, map ID, zone, timestamp.
- **`SWAP_REQ` (`W`)** — layer swap request (4 fields): requester, target layer ID, zone, timestamp.
- **`SWAP_DONE` (`K`)** — layer swap completion (3 fields): host, requester, timestamp.
- **`HELLO` (`H`)** — peer greeting (2 fields): player, timestamp.
- **`PRESENCE` (`N`)** — peer heartbeat (3 fields): player, timestamp, then either addon version or ban list (`name/name` or `-`); current clients send separate version and ban-list records.
- **`CAPS` (`6`)** — transport capability notice (2 fields): player, supported prefix-lane count. Older clients ignore it and continue using `KENSHOKIN`.
- **`QUERY` (`Q`)** — catch-up request (2 fields): since timestamp, record limit.
- **`OFFER` (`O`)** — catch-up summary (3 fields): open-bounty count, newest timestamp, digest.
- **`DATA` (`D`)** — accepted catch-up wrapper (3 fields): two placeholder fields, then an encoded `BOUNTY` record (not sent by Kenshokin).
- **`RELAY` (`R`)** — accepted relay wrapper (3 fields): hop count, placeholder, then an encoded `BOUNTY` or `SIGHTING` record with `#` in place of `;` (not sent by Kenshokin).
- **`LAYER_QUERY` (`U`)** — request for current layer data (1 field): request timestamp.
- **`SCORE_STATUS` (`I`)** — leaderboard stream summary (4 fields): owner, revision, event count, digest.
- **`SCORE_DELTA` (`J`)** — incremental leaderboard update (6 fields): owner, base revision, new revision, event count, digest, encoded event payload.
- **`SCORE_SYNC_REQ` (`T`)** — leaderboard repair request (5 fields): stream owner, local revision, digest, partial snapshot revision, received-chunk bitmap.
- **`SCORE_CHUNK` (`Z`)** — leaderboard snapshot chunk (7 fields): stream owner, revision, chunk index, total chunks, event count, digest, encoded event payload.

Send a sighting to the `KenshokinNet` channel using the registered Kenshokin addon-message prefix. This Alliance example uses a fresh timestamp; use faction code `H` for Horde. The target must have an open bounty, and the sender must not be the target.

```lua
local function base36(value)
  local digits, encoded = "0123456789abcdefghijklmnopqrstuvwxyz", ""
  repeat
    local remainder = value % 36
    encoded = digits:sub(remainder + 1, remainder + 1) .. encoded
    value = math.floor(value / 36)
  until value == 0
  return encoded
end

local prefix = "KENSHOKIN"
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
  C_ChatInfo.RegisterAddonMessagePrefix(prefix)
end
local channelID = GetChannelName("KenshokinNet")
if channelID and channelID > 0 and C_ChatInfo and C_ChatInfo.SendAddonMessage then
  local fields = {
    "Enemy", base36(time()), "Elwynn Forest", base36(1429),
    "0.4500", "0.6000", "-", "MyCharacter", "ROGUE", base36(60),
    "Human", "Enemy Guild", "Player-1-00000001",
  }
  local result = C_ChatInfo.SendAddonMessage(prefix, "1AS:" .. table.concat(fields, ";"), "CHANNEL", tostring(channelID))
  local accepted = Enum and Enum.SendAddonMessageResult
    and result == Enum.SendAddonMessageResult.Success
  if not accepted then
    print("KenshokinNet rejected the sighting packet: " .. tostring(result))
  end
end
```

For addon integrations that receive traffic, register the same prefix and handle `CHAT_MSG_ADDON`. Restrict channel traffic to `KenshokinNet`; direct replies arrive as `WHISPER` messages. Send a peer-specific response with `C_ChatInfo.SendAddonMessage(prefix, wireMessage, "WHISPER", peerName)`. These packets are addon data and will not appear as ordinary chat lines:

```lua
local prefix = "KENSHOKIN"
C_ChatInfo.RegisterAddonMessagePrefix(prefix)
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, receivedPrefix, message, distribution, sender, _, _, _, channelName)
  if receivedPrefix ~= prefix then return end
  local channel = type(channelName) == "string" and channelName:gsub("^%d+%.%s*", "") or ""
  if distribution == "CHANNEL" and channel ~= "KenshokinNet" then return end
  if distribution ~= "CHANNEL" and distribution ~= "WHISPER" then return end
  -- Validate and dispatch the protocol record for this sender and route.
end)
```

To receive the player-triggered channel-chat fallback, listen to `CHAT_MSG_CHANNEL` too. It uses the same protocol payload after the `#KK ` marker and is filtered from chat windows:

```lua
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:SetScript("OnEvent", function(_, _, message, _, _, _, channelName, _, _, _, baseName)
  local channel = type(baseName) == "string" and baseName
    or (type(channelName) == "string" and channelName:gsub("^%d+%.%s*", "") or "")
  if channel:lower() ~= "kenshokinnet" or type(message) ~= "string" or message:sub(1, 4) ~= "#KK " then return end
  local wireMessage = message:sub(5)
  -- Validate and dispatch wireMessage using the same protocol parser.
end)
```

### Claiming rewards

Confirmed kills award Beri automatically. After a combat-log-confirmed kill, select the bounty and click **Claim**. Kenshokin prepares a zero-copper claim email to the poster; if no mailbox is open, it queues the request until your next mailbox visit. You must send the email yourself. For BankaiHub bounties, Kenshokin attempts BankaiHub's native claim API; if it does not successfully resolve the claim, use BankaiHub's own claim workflow. If Kenshokin does not resolve a Wanted: Dead or... Dead or HeadHunter bounty, complete the claim through that addon using its own process.

The poster sends the gold or item reward separately. Kenshokin automatically closes an eligible bounty when matching non-COD mail arrives from its poster with enough gold and, for item rewards, the required item ID and quantity. For combined gold-and-item rewards, both are required. If the mail cannot be matched, verify payment and click **Reward Claimed**.

## Optional companion addons

Kenshokin works on its own. These addons can provide additional bounty sources or features:

- [Wanted: Dead or... Dead](https://www.curseforge.com/wow/addons/wanted-dead-or-dead)
- [HeadHunter - Wanted: Dead or Alive](https://www.curseforge.com/wow/addons/headhunter-wanted-dead-or-alive)
- [Bankai Hub](https://www.curseforge.com/wow/addons/bankai-hub) — some features require membership in a supported guild.
- [Layer-Swap](https://www.curseforge.com/wow/addons/layer)
- [OpenMap](https://www.curseforge.com/wow/addons/openmap)
- [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever)

Use **Set 3rd-party settings** in Kenshokin Settings to apply recommended companion settings. It applies the following:

**Wanted: Dead or... Dead**
- Alerts → Enemy Detection: detect enemy players — off
- Alerts → Enemy Detection: auto-open nearby window — off
- Alerts → Zone Fill Warning: skip enemy capital cities — off
- Alerts → Alerts: alert for nothing, sound off, stealth alarm off
- Alerts → Cards: death card off, calling cards off, revenge and evened toasts off, your record on enemy tooltips off
- Alerts → When an enemy targets you: targeted warning off
- Alerts → Sounds: enemy, KoS/bounty, stealth, and targeted sounds — none
- Nearby Window → Window: background 25%, size 80%, hide after 10m
- Nearby Window → Rows: compact layout, no row items
- World PvP → Hotspots: rising-zone alerts off
- Sharing and Display ? Sharing: alert others when you see a KoS or bounty ? off, carry bounty notices across factions off
- Sharing and Display ? Display: enemies on world map off, bounty trails on world map off, tools page off
- Sharing and Display → Kill proof and check: proof screenshots off
- Sharing and Display → Maps: current stats on the map off
- Fight Layer → Fight layer: off

**Bankai Hub**
- Tell me about new posts → Shout-out banners (60s and epics): off
- Enemies and the map → Enemy list: off
- Enemies and the map → Enemy list sounds: off
- Enemies and the map → Guild on my world map: off

**HeadHunter - Wanted: Dead or Alive**
- General → Alerts: alerts off, sound off, popups off, bully/deadbeat alerts off, duel spot alerts off
- General → HeadHunterSync: screenshots off, relay on
- Display → Display: PvP areas and WANTED skulls on the map on, WANTED tooltip line off, organizer/HeadHunter/bully/Deadbeat/gold bounty/Vendetta marks off, minimap button on
- PvP → PvP areas: PvP alert and map mark range never, fights near me on, ask for a layer invite on
- Raise a glass: popups off, sounds off, glasses raised to me off

## Help

[Discord](https://discord.com/invite/aP9CjWE) · [Report an issue](https://github.com/NiceShyGuy/Kenshokin/issues)

## Support

[Ko-fi](https://ko-fi.com/NiceShyGuy)
