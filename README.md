<p align="center">
  <img src="imgs/Kenshokin.png" width="256" height="256" alt="Kenshokin icon">
</p>

# Kenshokin ( Bounty / Wanted ) Addon for World of Warcraft Forever

| <img src="imgs/Screenshot1.png" height="200" alt="Kenshokin Bounty Board"> | <img src="imgs/Screenshot2.png" height="200" alt="Kenshokin map heat pins"> |
|:---:|:---:|

World PvP bounty board for WoW: Forever.

**This addon is in beta and looking for testers.** If you try it, tell us what worked and what broke. A short note in Discord with your client version and what you were doing is enough.

Kenshokin gathers wanted players and bounty reports into one resizable window. You can post bounties, browse reports, see where targets were spotted on World Map and OpenMap, track nearby enemies in an always-visible floating frame, and keep score called Beri. Companion-synced bounties from any source are listed on the Board and heat map, while your own sightings never push same-faction players.

Locally created gold bounties can also be posted to Wanted: Dead or... Dead when the target's player GUID is known and Wanted's own rules permit the post. HeadHunter and Bankai Hub remain import-only: they expose no supported cross-addon posting API.

## Beri

Beri is notoriety, not gold.

- Each different person who posts a bounty on a player adds 100 Beri to that target.
- The same person posting another bounty on a player adds nothing.
- Seeing or importing the same bounty again adds nothing.
- A confirmed combat-log kill automatically awards the target's current Beri to the hunter and resets the target's score to 0.
- Only bounty hunters earn Beri on confirmed kills; posters do not receive Beri for posting.
- Leaders supports **Day**, **Week**, **Month**, and **All** totals, synchronized over `KenshokinNet` (or `/kk top all`).

## Install

1. Place the `Kenshokin` folder in WoW Forever's `Interface\AddOns` folder.
2. Restart the game, or type `/reload`.
3. Type `/kk`, click the minimap button, or bind the window under Addons in the key bindings menu.

For full functionality, the recommended dependencies are:
- [Wanted: Dead or... Dead](https://www.curseforge.com/wow/addons/wanted-dead-or-dead)
- [HeadHunter - Wanted: Dead or Alive](https://www.curseforge.com/wow/addons/headhunter-wanted-dead-or-alive)
- [Bankai Hub](https://www.curseforge.com/wow/addons/bankai-hub)
- [Layer-Swap](https://www.curseforge.com/wow/addons/layer)
- [Shortest Path Forever](https://www.curseforge.com/wow/addons/shortest-path-forever)
- [OpenMap](https://www.curseforge.com/wow/addons/openmap)

[Bankai Hub](https://www.curseforge.com/wow/addons/bankai-hub) needs you to be a member of a Bankai community guild to take full advantage of the addon: members can post bounties, claim rewards, and sync over its guild channel, while outsiders can only browse its boards. Kenshokin imports Bankai Hub bounties and sightings from its saved data and guild-channel broadcasts when the addon is installed.

## The window

| Tab | What it is for |
|---|---|
| Board | Search, sort, inspect totaled Beri/gold and all unique posters (Ctrl+Left-click a listing to expand/collapse individual posters below it), double-click your own open bounty to edit and refresh its timer, right-click to track a target across layers, jump to **Map**, prepare claim mail (at an open mailbox, requires a confirmed kill on the current character), close out claimed rewards, and copy Discord text |
| Leaders | Beri earned for Day, Week, Month, or All time, with peer sync and Discord export |
| Blacklist | Posters blocked for verified rewards left unpaid |
| Post | Create a new bounty with optional gold, silver, and copper reward |
| Settings | Alerts, alert sound picker preview, kill-proof screenshots, world-map heat, all heatmap pins, peer sync, nearby frame, tracking arrow (beta), max nameplate distance (60y), 3rd-party settings, Dump / Client check copy box, and Purge leaderboard |

Click the current layer/zone label in the window header to view known layers and request a group invite from Kenshokin peers (who auto-invite and remove you after swapping). The list shows your current layer plus layers where other Kenshokin users are active; your own other layers are hidden. Right-click any Board listing to track a single target across layers (`[TRACKED]`). External addons can also post bounties with full target, sighting, and layer data via `KenshokinAPI.PostBounty` or `"KENSHOKIN"` `EXT_POST` addon messages.

Board rows start with the target's level in Blizzard difficulty colors, append <Guild> when known, and show Last seen zone, coordinates, and relative age (s/m/h/d ago). The sort dropdown offers **Beri**, **Gold**, **Last Seen**, **Nearest**, **Difficulty**, and **Guild**; **Nearest** ranks same-map targets by distance, then same-zone targets. Select a row and press Up/Down to move through the list.

On the World Map and OpenMap, each target's latest sighting renders as a class-colored pin by default (enable **All heatmap pins** in Settings to show every sighting and cycle through them with **Map**; overlapping pins at the same location fan out automatically). Selecting a bounty or clicking **Map** highlights its pin with a gold and black contrast border, and left-clicking any map pin opens Kenshokin, switches to **Board**, selects that target, and scrolls to its listing. Pin tooltips show the difficulty-colored level and `<Guild>` when known.

Kenshokin records level, class, race, and guild when it spots a target, when you post a bounty, and from Wanted: Dead or... Dead and HeadHunter - Wanted: Dead or Alive saved data on load and reload. Guild names are sent with sightings to companions that accept them (Wanted: Dead or... Dead, HeadHunter - Wanted: Dead or Alive where available); sightings for your own faction are never pushed to companions or other Kenshokin users.

Only open, visible Bounty Board targets appear as map pins; ordinary enemy sightings and closed bounties are excluded.

## Nearby tracker

An always-visible floating frame lists detected enemy players nearby (dynamically sizing height up to 9 rows with mouse-wheel scrolling up to 50, and a width-only resize grip). Player detection uses unit identity, `Player-` GUID checks, and faction APIs to ignore NPCs; when the client cannot determine faction, valid nearby player units are still listed. Bounty sightings update the board and map only—no bounty-spotted popup or sound:
- Bounty targets are marked with a skull (or existing raid target) icon in the list.
- An enemy targeting you highlights its Nearby row with a red background and class-colored name and plays an alert sound.
- Left-click a row to target that player with a secure `/targetexact` macro. During combat the row list keeps the names it had when combat started, so a click always targets the name shown.
- Optional **Show tracking arrow** (Settings, beta, off by default) shows a movable directional arrow toward your current target or an enemy targeting you.
- Wins and losses (`W-L`) accumulate in the sightings list, including losses when targeting enemies kill you.
- Use < / > to cycle **Nearby**, **Last Hour**, **Ignore**, and **KOS**; click the note icon for the resizable, sortable **Enemy Statistics** window (Statistics, Nearby, Last Hour, Ignore, KOS).
- Click **X** to hide the frame (also toggled via **Nearby enemy frame** in Settings).
- Right-click any player in either view to automatically post a Beri-only bounty and add them to KOS without opening the main window; Alt+Right-click toggles Ignore.

## Claiming rewards

- Confirmed combat-log kills (`PARTY_KILL`) automatically award Beri to the hunter and keep rewarded bounties listed marked `[KILLED]`.
- Pressing **Claim** requires a confirmed kill and an open mailbox (MailFrame), prefilling claim mail for the poster (stepping through each unprepared poster on multi-poster targets, or targeting the selected poster when expanded).
- When a matching `Kenshokin bounty <id>` payout mail from the poster arrives in your inbox, the bounty closes automatically; otherwise the hunter can click **Reward Claimed** to close it out.

## Claiming extra rewards

Kenshokin tracks confirmed combat-log kills, awards Beri, and handles claim mail on its own. However, to automatically claim extra rewards in **Bankai Hub** or **Wanted: Dead or... Dead**:
- **Wanted: Dead or... Dead**: Must be installed and enabled (no guild membership required; Wanted signs its own claim records).
- **Bankai Hub**: Must be installed and enabled **and** you must be a member of the guild (Bankai Hub requires guild-link signatures for channel claims).
- **HeadHunter - Wanted: Dead or Alive**: No install or guild membership required to import live gold bounty posts (`HeadHunterSync` / `HeadHunterSync2` `HH1:` broadcasts). To also import **past** posts saved before login, HeadHunter should be installed and enabled.

## Recommended companion addon settings

You can apply all of these automatically by clicking **Set 3rd-party settings** in Kenshokin's **Settings** tab (which updates settings in third-party addons Wanted: Dead or... Dead, Bankai Hub, and HeadHunter - Wanted: Dead or Alive; run `/reload` if HeadHunter is installed).

### Bankai Hub
- **Settings -> Enemy list**: off (toggle manually in Bankai Hub)

### Wanted: Dead or... Dead
- **Alerts -> Enemy Detection**: Open the nearby window when an enemy appears: off
- **Alerts -> Alerts**: Alert for: Nothing, Alert sounds: off, Stealth alarm: off
- **Alerts -> Cards**: Show a card when a player kills you: off, Show calling cards: off
- **Alerts -> When an enemy targets you**: Show a TARGETED warning: off
- **Alerts -> Sounds**: Enemy: None, KoS and bounty: None, Stealth: None, Targeted: None
- **World PvP -> Hotspots**: Rising-zone alerts: off
- **Nearby Window -> Window**: Window background: 25%, Window Size: 80%, Hide it after no enemies for: 10m
- **Nearby Window -> Rows**: Row layout: Always compact, Show in each row: None
- **Sharing and Display -> Sharing**: Alert me when others see a KoS or bounty target: off
- **Sharing and Display -> Display**: Show enemies on the world map: off, Show the Tools page: off
- **Sharing and Display -> Kill proof and check**: Take a proof screenshot when I kill a bounty target: off
- **Sharing and Display -> Maps**: Current stats on the map: off


### HeadHunter - Wanted: Dead or Alive
- **General -> Alerts**: Alerts: off, Alert sound: off, Popup: off, Bully and Deadbeat alerts: off, Duel spot alerts: off
- **General -> HeadHunterSync**: Screenshots of my PvP deaths and catches: off, Relay for other HeadHunters: on
- **Display -> Display**: PvP areas and WANTED skulls on the map: on, WANTED line on enemy tooltips: off, Show organizer marks: off, Show HeadHunter marks: off, Show bully and Deadbeat marks: off, Show gold bounty marks: off, Minimap button: on
- **PvP -> PvP areas**: PvP alerts reach the whole continent from: never, PvP map marks reach the whole continent from: Never, Alert fights near me: on, Ask for an invite on another layer: on
- **Raise a glass -> When others bust a WANTED player**: Raise a glass popups: off, Cheer when the poster shows (sound): off
- **Raise a glass -> When others raise a glass to my catch**: Glasses raised to me: off, Cheer for glasses to my catch (sound): off

## Community

If you need help or have questions about this application, the best way to get support is by joining the Discord.

To join the Discord, click on this invite link: [Discord](https://discord.com/invite/aP9CjWE)

## Donations

If you enjoy using this project and find it helpful, please consider supporting its development. Your support helps to ensure the project's continued development, bug fixes, and improvements.

If you would like to make a financial contribution to support development, you can donate using the following method:

- [Ko-fi](https://ko-fi.com/NiceShyGuy)

Your donation, no matter the size, is greatly appreciated and will help to support future development and maintenance. Thank you for your generosity!

## Other Ways to Support

- Share this project.
- Report any issues you encounter or suggest new features and improvements by creating a new issue on the GitHub repository.
- Contribute to the project by submitting pull requests with bug fixes, new features, or improvements to the code or documentation.
- Star the repository on GitHub to show your appreciation for the project.
