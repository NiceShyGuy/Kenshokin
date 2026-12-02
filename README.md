# Kenshōkin ( Bounty / Wanted )

World PvP bounty board for WoW: Forever.

**This addon is in beta and looking for testers.** If you try it, tell us what worked and what broke. A short note in Discord with your client version and what you were doing is enough.

Kenshōkin gathers wanted players and bounty reports into one window. You can post a bounty, browse other reports, see where people were last spotted, and keep a score called Berī.

## Berī

Berī is notoriety, not gold.

- Each different person who posts a bounty on a player adds 100 Berī.
- The same person posting another bounty on that player adds nothing.
- Seeing or importing the same bounty again adds nothing.
- A kill collects the target’s current Berī for the hunter and resets that target’s score to 0. Previously collected Berī remains on the leaderboard.
- Leaders supports day, week, month, and all-time totals. Select **All time** in the Leaders tab or use `/kk top all`.

## Install

1. Place the `Kenshokin` folder in WoW Forever’s `Interface\AddOns` folder.
2. Restart the game, or type `/reload`.
3. Type `/kk`, click the minimap button, or bind the window under Addons in the key bindings menu.

Kenshōkin works on its own. Spy, WantedDeadOrDead, HeadHunter, BankaiHub, DeathNote, Hitlist, GankYouVeryMuch, LayerSwap, and OpenMap are optional. The Addons tab names anything that is missing.

## The window

| Tab | What it is for |
|---|---|
| Board | Search, filter, and claim bounties |
| Targets | Players you have seen, with kills, deaths, and a short heat line |
| Heat | Where sightings have clustered |
| Leaders | Berī for the day, week, month, or all time |
| Bans | Posters blocked for a verified reward left unpaid for 7 days |
| Addons | Which related addons are installed, and guilds you have written down |
| Settings | New bounty, warnings, backup, and a status line |

## Post a bounty

`/kk post Name` opens the composer. You can also fill it from the Settings tab, or left-click a name on the Targets tab.

Choose gold, an item, or no reward. Add a short note and a duration of 7, 14, or 30 days, then press Post.

Posts go out on KenshōkinNet. A click in the window, or any `/kk` command, sends a few waiting lines. Sightings that happen on their own wait for that next click. The channel stays out of your chat window.

A reward marked with ~ came from an outside report. Kenshōkin shows it and does not treat it as money owed.

## Kills, Berī, and payment

Click a name on the board to open the list of people who posted on that player. Each line shows the poster and, when they offered gold or an item, that the reward is still unclaimed.

When you, your pet, or a group member lands the killing blow on a wanted player:

1. All of that player’s Berī is collected for the hunter, and the score becomes 0.
2. Posts that offered only Berī are removed.
3. Posts with a reward stay on the board until the reward is confirmed, or for 7 days.

Press Paid once the reward has arrived. That removes the post. Press Claim if the killing blow was not recorded and you have seen the target yourself. You cannot claim your own bounty.

The payment steps are placed in chat so you can copy them. Ask the poster to mail the reward. A useful subject is `Kenshōkin bounty` followed by the claim id. Kenshōkin can fill the mail window the next time a mailbox is open. You press Send. Kenshōkin never sends the mail.

A verified reward that is still unpaid after 7 days is removed, and that poster is banned. A reward marked with ~ is removed after 7 days and does not ban anyone. Press Dispute, or type `/kk dispute` and the bounty id, to pause those 7 days.

Attach any kill screenshot yourself. Kenshōkin cannot upload one, and it cannot force a payment.

## Bans

`/kk ban list` opens the Bans tab and prints current bans. `/kk ban clear Name` removes one. A banned poster’s new bounties stay visible and are marked untrusted.

## Other addons

Reports can also come from Spy, WantedDeadOrDead, HeadHunter, BankaiHub, DeathNote, Hitlist, and GankYouVeryMuch when those addons are sharing them. `/kk adapters` prints what this character can see.

With Spy loaded, turn on **Mirror posts to Spy**. Right-click a target to add kill-on-sight, which also posts a no-reward bounty. Right-click again to remove only an entry Kenshōkin added. An entry you made in Spy stays in Spy.

LayerSwap can show a layer label. Treat it as a hint. OpenMap can draw the heat on its stitched world map. Heat pins stay off inside instances. `/kk map off` hides the world-map heat.

A wanted player’s tooltip can show payable gold, Berī, and the layer label. The warning popup waits until you leave combat, and it can be turned off with `/kk popup off`.

## Leaderboard

`/kk top`, `/kk top day`, `/kk top week`, `/kk top month`, or `/kk top all` opens the Leaders tab. The Leaders tab also has an **All time** toggle. **Copy Discord** builds a block for you to paste. Kenshōkin does not post to Discord for you.

## If your list is empty after a reload

On Settings, press Export and keep that text somewhere safe. If a later login comes up empty, paste it into the import box and press Import.

**Dump** copies a short status line you can paste into a bug report.

## Commands

- `/kk` opens or closes the window
- `/kk post Name` composes a bounty
- `/kk board` opens the board
- `/kk heat` opens the heat tab
- `/kk top`, `/kk top day`, `/kk top week`, `/kk top month`, `/kk top all` opens the leaderboard
- `/kk ban list` and `/kk ban clear Name`
- `/kk spy on`, `/kk spy off`, and `/kk spy` for the Spy bridge
- `/kk dispute` followed by the bounty id
- `/kk layer` prints the layer label
- `/kk map on` and `/kk map off`
- `/kk popup on` and `/kk popup off`
- `/kk sync` asks other Kenshōkin players for recent posts
- `/kk adapters` prints the related-addon status
- `/kk export` copies a backup
- `/kk import` followed by a backup string restores it
- `/kk dump` copies a status block for a bug report

## Support

Discord invite: <https://discord.gg/aP9CjWE>

Bounty proof channel: <https://discord.com/channels/384123053593853954/1577351135000400083>

Ko-fi: <https://ko-fi.com/NiceShyGuy>

When you report a problem, include your WoW Forever version, the addon version, what you clicked, and any error text. Do not share account names, passwords, or payment details beyond the bounty itself.

## License

MIT.
