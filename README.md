# Kenshokin ( Bounty / Wanted )

World PvP bounty board for WoW: Forever.

**This addon is in beta and looking for testers.** If you try it, tell us what worked and what broke. A short note in Discord with your client version and what you were doing is enough.

Kenshokin gathers wanted players and bounty reports into one window. You can post bounties, browse reports, see where targets were spotted on the World Map and OpenMap, track nearby enemies in an always-visible floating frame, and keep score called Beri.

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

Kenshokin works on its own. `WantedDeadOrDead`, `BankaiHub`, `HeadHunter`, `LayerSwap`, and `OpenMap` are optional.

## The window

| Tab | What it is for |
|---|---|
| Board | Search, sort, inspect all unique posters and last-seen zone/layer, right-click to track a target across layers, jump to **Map**, prepare claim mail (at an open mailbox, requires confirmed kill on current character), close out claimed rewards, and copy Discord text |
| Leaders | Beri earned for Day, Week, Month, or All time, with peer sync and Discord export |
| Blacklist | Posters blocked for verified rewards left unpaid |
| Post | Create a new bounty with optional gold, silver, and copper reward |
| Settings | Alerts, kill-proof screenshots, world-map heat, peer sync, Dump / Client check copy box, and Purge leaderboard |

Click the current layer/zone label in the window header to view known layers and request a group invite from Kenshokin peers (who auto-invite and remove you after swapping). Right-click any Board listing to track a single target across layers (`[TRACKED]`). External addons can also post bounties with full target, sighting, and layer data via `KenshokinAPI.PostBounty` or `"KENSHOKIN"` `EXT_POST` addon messages.

On the World Map and OpenMap, each target's latest sighting renders as a class-colored pin (overlapping pins at the same location fan out automatically). Selecting a bounty or clicking **Map** highlights its pin with a gold and black contrast border, and left-clicking any map pin opens Kenshokin, switches to **Board**, selects that target, and scrolls to its listing.

## Nearby tracker

An always-visible floating frame lists detected enemy players nearby:
- Bounty targets are marked with a skull icon in the list and a skull raid marker over their head in the wild.
- An enemy targeting you triggers a single `TARGETING YOU: <FullName>` warning and alert sound.
- Wins and losses (`W-L`) accumulate in the sightings list, including losses when targeting enemies kill you.
- Click **L** to open the sortable **Enemy Statistics** window (Name, Level, Class, Wins, Losses, Zone, Seen).
- Click **X** to hide the frame (also toggled via **Nearby enemy frame** in Settings).
- Right-click any player in either view to prefill the **Post** tab.

## Claiming rewards

- Confirmed combat-log kills (`PARTY_KILL`) automatically award Beri to the hunter and keep rewarded bounties listed marked `[KILLED]`.
- Pressing **Claim** requires a confirmed kill and an open mailbox (`MailFrame`), prefilling mail to the bounty poster.
- When a matching `Kenshokin bounty <id>` payout mail from the poster arrives in your inbox, the bounty closes automatically; otherwise the hunter can click **Reward Claimed** to close it out.

## Claiming extra rewards

Kenshokin tracks confirmed combat-log kills, awards Beri, and handles claim mail on its own. However, to automatically claim extra rewards in **BankaiHub** or **WantedDeadOrDead**:
- **WantedDeadOrDead**: Must be installed and enabled (no guild membership required; Wanted signs its own claim records).
- **BankaiHub**: Must be installed and enabled **and** you must be a member of the guild (BankaiHub requires guild-link signatures for channel claims).
- **HeadHunter**: No install or guild membership required to import live gold bounty posts (`HeadHunterSync` / `HeadHunterSync2` `HH1:` broadcasts). To also import **past** posts saved before login, `HeadHunter` should be installed and enabled.

## Recommended companion addon settings

You can apply all of these automatically by clicking **Set 3rd-party settings** in Kenshokin's **Settings** tab (which updates settings in third-party addons `WantedDeadOrDead` and `HeadHunter`; run `/reload` if `HeadHunter` is installed).

### WantedDeadOrDead
- **Alerts -> Enemy Detection**: Open the nearby window when an enemy appears: off
- **Alerts -> Alerts**: Alert for: Nothing, Alert sounds: off, Stealth alarm: off
- **Alerts -> Cards**: Show a card when a player kills you: off, Show calling cards: off
- **Alerts -> When an enemy targets you**: Show a TARGETED warning: off
- **Alerts -> Sounds**: Enemy: None, KoS and bounty: None, Stealth: None, Targeted: None
- **Nearby Window -> Window**: Window background: 25%, Window Size: 80%, Hide it after no enemies for: 10m
- **Nearby Window -> Rows**: Row layout: Always compact, Show in each row: None
- **Sharing and Display -> Sharing**: Alert me when others see a KoS or bounty target: off
- **Sharing and Display -> Display**: Show enemies on the world map: off, Show the Tools page: off
- **Sharing and Display -> Kill proof and check**: Take a proof screenshot when I kill a bounty target: off
- **Sharing and Display -> Maps**: Current stats on the map: off

### HeadHunter
- **General -> Alerts**: Alerts: off, Alert sound: off, Popup: off, Bully and Deadbeat alerts: off, Duel spot alerts: off
- **General -> HeadHunterSync**: Screenshots of my PvP deaths and catches: off, Relay for other HeadHunters: on
- **Display -> Display**: PvP areas and WANTED skulls on the map: on, WANTED line on enemy tooltips: off, Show organizer marks: off, Show HeadHunter marks: off, Show bully and Deadbeat marks: off, Show gold bounty marks: off, Minimap button: on
- **PvP -> PvP areas**: PvP alerts reach the whole continent from: never, PvP map marks reach the whole continent from: Never, Alert fights near me: on, Ask for an invite on another layer: on
- **Raise a glass -> When others bust a WANTED player**: Raise a glass popups: off, Cheer when the poster shows (sound): off
- **Raise a glass -> When others raise a glass to my catch**: Glasses raised to me: off, Cheer for glasses to my catch (sound): off
