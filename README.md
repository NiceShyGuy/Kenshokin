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
   Updated downloads will not be published here. Latest version [0.3.7](https://www.curseforge.com/wow/addons/kenshokin-bounty-wanted)
3. Put the `Kenshokin` folder in `Interface\AddOns`.
4. Restart the game or type `/reload`.
5. Open with `/kk`, the minimap button, or a key binding.

## Features

- **Board:** Browse, search, and sort (including **Most Seen** by unique zone/coordinate sightings) individual and any-member guild bounties, with `Seen #x:` counts, class-colored targets, posters, `by <witness>` attribution, and source tags, plus **Most Wanted / Most Notorious / Most Escalated** spotlight cards. Select a target to view details, right-click to track it across layers, or click **Map** to send Kenshokin behind the map and zoom/center on its pin (clicking a map pin brings Kenshokin back to the front).
- **Post:** Create or update a bounty (one active bounty per poster per target). Rewards may include Beri, gold, or items (Beri is score, not money).
- **Leaders:** Two-column leaderboard showing **Bounty Hunters** (Beri totals and confirmed-kill history) and **World PVP** (per-character win counts, top 3 nemeses, and killed-enemy history). Double-click a World PVP row to expand; **Ctrl+Right-click** your own nemesis to post a bounty.
- **Nearby:** View detected enemy players, pet/minion owner resolution, standalone KOS/bounty skull nameplate markers, and raid-style enemy targeting alerts. Click a row to target, right-click to add a Beri-only bounty and mark KOS, or Alt+Right-click to toggle Ignore.
- **Enemy Statistics:** Open from Nearby using the note icon. Browse Statistics, Nearby, Last Hour, Ignore, and KOS (with active bounty targets and seen guild-bounty members synced as KOS). Right-click a player to add KOS; use the **Clear** dropdown (**Clear Enemy Seen** / **Clear Inactive KOS**).
- **World Map:** Heatmap pins (`9x9` when zoomed in) with witness/time/zone/coords and local win/loss tooltips, right-click target trail tracking with chronological arrowheads (when **All heatmap pins** is enabled, hiding other targets' pins until untracked), plus toggleable combat-result **win/loss skull pins**.
- **Settings:** Configure alerts, map win/loss skulls, Nearby display, and **Max nameplate distance (60y)** (enabled by default). All character data is stored per-character.

### Supporting other bounty addons

Kenshokin shares bounties, sightings, target details, claims, leaderboard/PvP records, and layer data with other addons over **KenshokinNet**. To post a bounty from Lua, call:

```lua
KenshokinAPI.PostBounty({
  target = "Enemy", poster = "Poster", source = "MyAddon",
  gold = 2, silver = 50, copper = 0, note = "Camped", duration = 14,
  zone = "Elwynn Forest", mapID = 1429, x = 0.45, y = 0.60, layer = "123-456",
  class = "ROGUE", level = 60, race = "Human", guild = "Enemy Guild",
  guid = "Player-1-00000001", t = time(),
})
```

`reward = { kind = "gold", amount = copper }`, `{ kind = "item", itemID = id, count = n }`, or `{ kind = "none", amount = 0 }` can be passed instead of `gold`/`silver`/`copper` or `itemID`/`count`. `target` is required; `poster`, `source`, `note`, `duration`, location, target profile fields, and `t`/`seenAt` are optional. Kenshokin imports the bounty and broadcasts it as an `EXT_POST` (`A`) record.

Other addons can also speak the wire protocol directly: send an addon message with prefix `KENSHOKIN` over `GUILD`, `PARTY`, `RAID`, or `WHISPER`, or send `#KK <body>` in the `KenshokinNet` channel. The body is `1<A|H><TAG>:<fields>`, with fields separated by `;` and packed records by `~`; numeric fields are base36, text cannot contain `;~,|:#` or control characters, and a message is at most 255 bytes (251 after `#KK `). All records below are sent and received by Kenshokin unless marked otherwise.

- **`EXT_POST` (`A`)** — external bounty post (20 fields): target, poster, source, reward type (`gold`/`item`/`none`), reward amount (copper), item ID, item count, note (`-` if none), duration in days (`7`/`14`/`30`), zone, map ID, x, y, layer, class, level, race, guild, GUID, timestamp.
- **`BOUNTY` (`B`)** — bounty sync/update (12 fields): ref, target, poster, reward type, reward amount (copper), note, created timestamp, expiry timestamp, verified (`1`/`0`), item ID, item count, source expiry timestamp.
- **`SIGHTING` (`S`)** — sighting report (13 fields): target name/key, timestamp, zone, map ID, x, y, layer, witness, class, level, race, guild, GUID. Accepted for a target with an open bounty when the timestamp is fresh and the sender is not the target.
- **`TARGET_META` (`M`)** — target profile and optional sighting (12 fields): target, class, level, guild, race, GUID, zone, map ID, x, y, timestamp, witness.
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
- **`PRESENCE` (`N`)** — peer heartbeat (3 fields): player, timestamp, ban list (`name/name` or `-`).
- **`QUERY` (`Q`)** — catch-up request (2 fields): since timestamp, record limit.
- **`OFFER` (`O`)** — catch-up summary (3 fields): open-bounty count, newest timestamp, digest.
- **`DATA` (`D`)** — accepted catch-up wrapper (3 fields): two placeholder fields, then an encoded `BOUNTY` record (not sent by Kenshokin).
- **`RELAY` (`R`)** — accepted relay wrapper (3 fields): hop count, placeholder, then an encoded `BOUNTY` or `SIGHTING` record with `#` in place of `;` (not sent by Kenshokin).

### Claiming rewards

Confirmed kills award Beri automatically. To prepare a gold or item reward, visit a mailbox, select the killed target, and click **Claim**. Click **Reward Claimed** after payment; matching reward mail closes the bounty automatically. Companion-addon rewards require that addon and any permissions it requires.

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
- Alerts → Enemy Detection: auto-open nearby window — off
- Alerts → Alerts: alert for nothing, sound off, stealth alarm off
- Alerts → Cards: death card off, calling cards off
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
