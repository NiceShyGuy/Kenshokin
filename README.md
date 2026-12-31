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
   Updated downloads will not be published here. Latest version [0.5.3](https://www.curseforge.com/wow/addons/kenshokin-bounty-wanted)
3. Put the `Kenshokin` folder in `Interface\AddOns`.
4. Restart the game or type `/reload`.
5. Open with `/kk`, the minimap button, or a key binding.

## Join the Kenshokin community

Help other players find you - and help Kenshokin reach everyone.

Kenshokin is a network: the more people who use it, the more bounties, sightings, enemy statistics, and leaderboard updates reach everyone.

**Why joining helps you and everyone else**
- **More peers discovered:** Community members are found automatically, even outside your guild, party, or KenshokinNet channel.
- **Cross-realm bridge:** Battle.net game data carries Kenshokin sync between realms and layers.
- **Stronger relay:** Online members relay the messages they receive, helping isolated players connect to the wider network.
- **Faster intel:** More connected players means fresher target sightings, bounties, and World PVP records.

Joining is optional and takes about a minute. WoW does not let addons join communities or open a browser, so copy the invite link and open it yourself.

**Community invite link:** <https://launch.battle.net/invite/XLLLy4rs7OG>

## Features

- **Bounty Board:** Browse and filter player and any-member guild bounties; sort by reward, **Most Seen** locations, or spotlight lists. See source, poster, witness, target details, gold and item rewards. Click **Map** to focus the target; right-click to track it across layers.
- **Post and sync:** Create or update one bounty per poster/target, including Beri-only, gold, item (one item per bounty), or no-cash-reward posts. BankaiHub and WantedDeadOrDead sync supported target details and fresh sightings without replacing an existing last-seen record. HeadHunter provides bounty imports and live sightings, not Kenshokin posting or profile edits.
- **Tracked hunts:** Fresh sightings from Kenshokin, BankaiHub, WantedDeadOrDead, or HeadHunter alert you and replace the old route with the newest coordinates. Track across layers to contact a spotter; Kenshokin can automatically join a known Kenshokin spotter's layer.
- **Leaders:** **Bounty Hunters** shows Beri and confirmed-kill history. **World PVP** shows wins and Kill Points (KP), with period filters and expandable kill history. Nemeses appear only when losses to that target exceed wins; **Ctrl+Right-click** your own nemesis to post a bounty.
- **Nearby and Enemy Statistics:** Detect enemy players, resolve pet/minion owners, show targeting alerts and KOS/bounty nameplates, and browse Nearby, Last Hour, Ignore, and KOS lists; Enemy Statistics records only local encounters. Right-click to target or mark KOS; Alt+Right-click to ignore.
- **Kill streaks and Revenge:** Floating combat text and SFX announcer callouts for **Revenge** and kill streak tiers 1–11 (**Slayer** through **Killjoy**) on a 25-second streak window in world PvP (including party-assisted kills) and battlegrounds. Your highest world PvP streak badge syncs and displays beside KP on the **World PVP** leaderboard. Configure text, sounds, and **SFX** volume or preview tiers with **Test kill streak** in **Settings**.
- **Maps:** World-map heatmap pins include sighting time, witness, zone, coordinates, and local win/loss history. Track chronological target trails and toggle combat-result win/loss skulls.
- **Settings:** Configure alerts, Nearby display, map skulls, and the default **60y** nameplate range. Character records are stored per character.

### Supporting other bounty addons

Kenshokin automatically discovers peers and syncs presence, layers, bounties, sightings, leaderboards, and blacklists over every permitted route: guild, party/raid, `KenshokinNet` channel addon messages, click-flushed `#KK` chat, six rotated `KENSHOKIN` whisper lanes, and the `KENSB` Battle.net game-data bridge. Peers forward unseen records up to five hops with duplicate suppression; catch-up runs on login/reload and window open. `KenshokinNet` is hidden from chat frames, and Kenshokin is silent in chat unless **Debug messages** is enabled.

For posting bounties, use the public API; Kenshokin handles peer discovery and propagation:

```lua
KenshokinAPI.PostBounty({
  target = "Enemy", poster = "Poster", source = "MyAddon",
  gold = 2, silver = 50, copper = 0, note = "Camped", duration = 14,
  zone = "Elwynn Forest", mapID = 1429, x = 0.45, y = 0.60, layer = "123-456",
  class = "ROGUE", level = 60, race = "Human", guild = "Enemy Guild",
  guid = "Player-1-00000001", t = time(),
})
```

`reward = { kind = "gold", amount = copper }`, `{ kind = "item", itemID = id, count = n }`, or `{ kind = "none", amount = 0 }` can replace `gold`/`silver`/`copper` or `itemID`/`count`. Only `target` is required.

If your addon runs its own peer network, register your own prefix and handle discovery, pacing, fragmentation, duplicate suppression, and hop limits yourself. Do not construct Kenshokin's internal `RELAY` envelopes.

```lua
local PREFIX = "MYADDON"
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
C_ChatInfo.SendAddonMessage(PREFIX, encodedPayload, "WHISPER", knownPeer)
```

Protocol messages use `1` + faction (`A`/`H`) + record letter + `:`; fields are `;`-separated, numeric values base-36, and packed records `~`-separated. Public/compatible records are `EXT_POST` (`A`, 20 fields), `BOUNTY` (`B`, 12), `SIGHTING` (`S`, 13), and `TARGET_META` (`M`, 13; legacy 12 accepted). Remaining records are internal sync messages (`CLAIM`, `PAID`, `REMOVE`, `SCORE`, `SCORE_QUERY`, `KILL`, `PVP_WINS`, `PVP_KILL`, `LAYER`, `SWAP_REQ`, `SWAP_DONE`, `HELLO`, `DISCOVER`, `PRESENCE`, `CAPS`, `QUERY`, `OFFER`, `DATA`, `RELAY`, `LAYER_QUERY`, `SCORE_STATUS`, `SCORE_DELTA`, `SCORE_SYNC_REQ`, `SCORE_CHUNK`).

To send a compatible sighting to one known Kenshokin peer, whisper a `SIGHTING` record directly (replace `KnownPeer`; use `H` for Horde; the target must have an open bounty and cannot be the sender):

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

local PREFIX = "KENSHOKIN"
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local fields = {
  "Enemy", base36(time()), "Elwynn Forest", base36(1429),
  "0.4500", "0.6000", "-", "MyCharacter", "ROGUE", base36(60),
  "Human", "Enemy Guild", "Player-1-00000001",
}
local result = C_ChatInfo.SendAddonMessage(PREFIX, "1AS:" .. table.concat(fields, ";"), "WHISPER", "KnownPeer")
local accepted = Enum and Enum.SendAddonMessageResult and result == Enum.SendAddonMessageResult.Success
if not accepted then
  -- Queue a retry or report failure through your addon's own UI.
end
```

For receiving integrations, register `KENSHOKIN` and handle `CHAT_MSG_ADDON`; handle `BN_CHAT_MSG_ADDON` under `KENSB` for Battle.net game data. Shared records may arrive on guild, party/raid, `KenshokinNet` channel, whisper, click-sent `#KK ` channel chat, or `KENSB`; validate the sender and route before dispatch.

```lua
local PREFIX = "KENSHOKIN"
C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:SetScript("OnEvent", function(_, _, prefix, message, distribution, sender, _, _, _, channelName)
  if prefix ~= PREFIX then return end
  if distribution ~= "GUILD" and distribution ~= "PARTY" and distribution ~= "RAID"
      and distribution ~= "CHANNEL" and distribution ~= "WHISPER" then return end
  if distribution == "CHANNEL" and not tostring(channelName):find("KenshokinNet", 1, true) then return end
  -- Validate and dispatch the protocol record for this sender and route.
end)
```

Guild, party/raid, channel, and whisper addon-message routes carry the shared protocol; `CHANNEL` records belong to `KenshokinNet`, and `#KK ` channel chat carries the wire after the marker. Battle.net game data arrives on `BN_CHAT_MSG_ADDON` under `KENSB`.

### Claiming rewards

Confirmed kills award Beri automatically. After a combat-log-confirmed kill, select the bounty and click **Claim**. Kenshokin prepares a zero-copper claim email to the poster; if no mailbox is open, it queues the request until your next mailbox visit. You must send the email yourself. For BankaiHub bounties, Kenshokin attempts BankaiHub's native claim API; if it does not successfully resolve the claim, use BankaiHub's own claim workflow. If Kenshokin does not resolve a Wanted: Dead or... Dead or HeadHunter bounty, complete the claim through that addon using its own process.

The poster sends the gold or item reward separately. Kenshokin automatically closes an eligible bounty when matching non-COD mail arrives from its poster with enough gold and, for item rewards, the required item ID and quantity. For combined gold-and-item rewards, both are required. If the mail cannot be matched, verify payment and click **Reward Claimed**.

## Optional companion addons

Kenshokin works on its own. These addons can provide additional bounty sources or features:

- [Wanted: Dead or... Dead](https://www.curseforge.com/wow/addons/wanted-dead-or-dead)
- [HeadHunter - Wanted: Dead or Alive](https://www.curseforge.com/wow/addons/headhunter-wanted-dead-or-alive)
- [Bankai Hub](https://www.curseforge.com/wow/addons/bankai-hub) -> some features require membership in a supported guild.
- [Layer-Swap](https://www.curseforge.com/wow/addons/layer)
- [OpenMap](https://www.curseforge.com/wow/addons/openmap)
- [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever)

Use **Set 3rd-party settings** in Kenshokin Settings to apply recommended companion settings and reload the UI so reload-dependent changes take effect.

**Wanted: Dead or... Dead**
- Warnings -> Enemies near me: off
- Warnings -> TARGETED when an enemy targets me: off
- Learning -> Tips card on my target: off
- News and Notices → Raid changes and reminders: off
- News and Notices → Raid starting question: off
- News and Notices → Layer swap notice: off
- Alerts -> Enemy Detection: detect enemy players: off
- Alerts -> Enemy Detection: auto-open nearby window: off
- Alerts -> Zone Fill Warning: skip enemy capital cities: off
- Alerts -> Alerts: alert for nothing, sound: off, stealth alarm: off
- Alerts -> Cards: death card: off, calling cards: off, revenge and evened toasts: off, your record on enemy tooltips: off
- Alerts -> When an enemy targets you: targeted warning: off
- Alerts -> Sounds: enemy, KoS/bounty, stealth, and targeted sounds -> none
- Nearby Window -> Window: background 25%, size 80%, hide after 10m
- Nearby Window -> Rows: compact layout, no row items
- World PvP -> Hotspots: rising-zone alerts: off
- Sharing and Display -> Sharing: alert others when you see a KoS or bounty: off, carry bounty notices across factions: off
- Sharing and Display -> Display: enemies on world map: off, bounty trails on world map: off, tools page: off
- Sharing and Display -> Kill proof and check: proof screenshots: off
- Sharing and Display -> Maps: current stats on the map: off
- Maps -> World maps: Your kills and deaths: off; Minimap: Kills and deaths on the minimap: off
- Nameplates -> PvP ranks: Show PvP ranks: off
- Enemy tips -> On the card: Live tips: off; Learning: tips card on my target: off
- Alerts: sounds muted; Snooze all until I turn it back on
- Alerts -> Screen warnings: enemy alerts: off, blacklist warnings: off, targeted warning: off with persistence and names: off, streak callouts: off, announce streaks to nobody
- Alerts -> Cards and pop-ups: raid-forming toast: off; bounty news, challenge done, badge/medal/rank toasts, and duel challenge window: off
- Alerts -> Sounds: targeted and kill-streak sounds: off
- Alerts -> Quiet places: only PvP-flagged enemies: off, only when attackable: off, quiet on flight paths on, quiet in all zone types
- Alerts -> Quiet in neutral towns: enemy alerts/TARGETED, other players' sightings, zone-fill warnings, Nearby window opening, and enemy tips all: off
- Groups -> Tell me when a raid forms: off
- Fight Layer -> Fight layer: off
- Settings -> Ranks -> Where ranks show: Rank on nameplates, Rank over the target frame, Show the class card on enemy targets, Belt banners, and Belt animations: off
- Settings -> Ranks -> Reading ranks: Read players' honorable kills: off
- Settings -> Sharing and display -> Display: Show enemies on the world map, Show bounty trails on the world map, and Remind me about the Wanted app: off
- Settings -> Sharing and display -> Nameplate badges: Badges above enemy players' nameplates, Bounty badge, Kill on Sight badge, Healer badges on enemies, Healer badges on friendly players, and Look at players' talents: off; Badge size: small

**Bankai Hub**
- Tell me about new posts -> Shout-out banners (60s and epics): off
- Tell me about new posts -> Pop-ups for these: off
- Enemies and the map -> Enemy list: off
- Enemies and the map -> Remind me to /bow after a Horde kill: off
- Enemies and the map -> Enemy list sounds: off
- Enemies and the map -> Guild on my world map: off

**HeadHunter - Wanted: Dead or Alive**
- General -> Alerts: alerts: off, sound: off, popups: off, bully/deadbeat alerts: off, Vendetta alerts: off, duel spot alerts: off
- General -> HeadHunterSync: screenshots: off, relay on
- Display -> Display: PvP areas and WANTED skulls on the map on, WANTED tooltip line: off, organizer/HeadHunter/bully/Deadbeat/gold bounty/Vendetta marks: off, minimap button on
- PvP -> PvP areas: PvP alert and map mark range never, fights near me on, ask for a layer invite on
- Raise a glass: popups: off, sounds: off, glasses raised to me: off

## Help

[Discord](https://discord.com/invite/aP9CjWE) - [Report an issue](https://github.com/NiceShyGuy/Kenshokin/issues)

## Support

[Ko-fi](https://ko-fi.com/NiceShyGuy)
