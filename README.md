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
   Updated downloads will not be published here. Latest version [0.3.0](https://www.curseforge.com/wow/addons/kenshokin-bounty-wanted)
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
