# Change Log

## 0.1.0

- Added persistent all-time Berī totals to the Leaders tab; choose **All time** or run `/kk top all`. Lifetime results depend on local saved data.

- A killing blow collects all Berī on that player and sets the score to 0. Berī-only posts are removed. Reward posts stay until Paid, or for 7 days. A verified reward still unpaid after 7 days is removed and that poster is banned. An unverified reward is removed with no ban. The board expands to show each poster and an unclaimed reward.
- Posts always go out on KenshōkinNet. Settings has no switch to turn that off.
- The addon list category is PvP. The player readme covers everyday use, commands, and the beta tester request. CurseForge and WoWInterface copies of the readme and changelog stay out of version control.
- Kenshōkin sends its own records as `#KK ` chat lines on the `KenshōkinNet` channel, the same kind of channel BankaiHub uses for `#BH `. A click or a slash command sends up to 3 queued lines. The protocol body is capped at 251 bytes so the marked line stays within 255 characters. The addon does not send whispers, guild chat, party chat, or raid chat. `SendAddonMessage` on a custom channel stays unused because Forever does not deliver those. A claim notice is the `CLAIM` line on that channel. The 3-day reminder only queues mail.
- The composer posts gold, an item (id and count), or no reward, for 7, 14, or 30 days.
- Right-click a target to add or remove Spy KOS. Adding posts a no-reward bounty and writes the KOS entry. Removing only drops an entry Kenshōkin added. A KOS row the player made, or one the player already deleted in Spy, is left alone. Target rows show kills, deaths, and a text sparkline.
- The heat tab draws the twelve strongest cells for the current window. The board can filter verified or unverified posts and a minimum payable gold amount. Expanded rows show zone, last sighting, and expiry. List clicks stay on the row that was clicked.
- Known guilds keep per-addon flags and a last-confirmed time. A guild packet updates that time and records the addon the first time it is seen. It does not add a guild that was not listed. Adapter lines include the last packet time. The leaderboard has a Copy Discord button. Settings can cycle unverified reports through grey, show, and hide.
- `Locales/enUS.lua` supplies the window title, tab names, and slash help. `Kenshokin/.pkgmeta` packages the addon as `Kenshokin`.
- Every slash command has a control in the window. Settings shows the layer read and whether Spy is loaded, and it has buttons for sync, export, diagnostics, the local client check, and vault import. The board has a Dispute button for the selected post. The heat map can be turned off from Settings.
- Vendored `LibStub`, `CallbackHandler-1.0`, `LibDataBroker-1.1`, and `LibDBIcon-1.0`. The minimap button is a LibDataBroker launcher. If those libraries fail to register, the native button is used.
- Nameplate and unit tooltips add a Kenshōkin line with payable gold, Berī, and the layer label when that player has an open bounty. `Bindings.xml` binds a window toggle.
- Presence messages include the local ban list. A trusted peer's bans mark that poster untrusted. `/kk ban list`, `/kk spy status`, and `/kk dispute <bountyID>` are available. `/kk phase0` prints local client facts. `docs/phase0.md` records that the two-client checks are still unmeasured.
- A target's Berī is 100 for each poster who still has a live unclaimed bounty. The same poster’s later bounty adds nothing, and importing the same bounty again adds nothing. A kill banks that total and sets the score to 0.
- The board filters by faction, source, state, reward, and minimum Berī. Each target row expands into one line per post. That poster’s 100 shows on their earliest open bounty.
- OpenMap draws heat on the stitched canvas. A map point goes through `WorldFromMap`, then onto the current map with `MapFromWorld`. A cell that already has continent yards uses `CanvasFromWorldPos`. Blizzard pins stay off while the stitched view is up.
- A GankYouVeryMuch `S` line records that player's top victim. It does not store the sender's death total as a kill on the sender. Wanted `amount` stays in copper. A whole-gold `gold` field under 1000 is still scaled. A received relay record can still be decoded. Kenshōkin does not re-send it.
- Vault import keeps a report's claim state and its original duration, capped at 30 days.
- Saved variables bind `KenshōkinDB` and `KenshōkinCharDB`, mirrored to `KenshokinDB` and `KenshokinCharDB`. Schema 3 drops bad report rows, records whether older data loaded, and adds a `K2:` vault string.
- Wire format is `1<A|H><TYPE>:` with `~` records, `;` fields, and base36 numbers. A channel line is `#KK ` plus that body, at most 255 characters. Addon messages are not used for Kenshōkin's own records.
- Bounties support gold, item, and no-reward posts, source expiry, and the states open, claimed, paid, expired, void, declined, and dispute. The same origin id updates in place and does not credit Berī twice.
- A claim pays Berī only to that claim’s hunter. Other live reports on the target stay in the score. The ledger keeps 90 days.
- Transport limits: outbox 200, 30 s duplicates, presence every 10 minutes, 500 peers, 3 channel lines per click. Catch-up records wait in that same queue. Modules: `Net/Presence.lua`, `Net/Gossip.lua`, `Net/CatchUp.lua`.
- Sightings from other players require presence, an open bounty, a fresh timestamp, and a sender who is not the target.
- HeadHunter posters use reason index, copper, and base36 times. BankaiHub posts use `id, kind, author, time, target, reward, notes` and the channel is joined only when BankaiHub is absent. Hitlist, DeathNote, and GankYouVeryMuch decoders follow the installed addons. Wanted guild chunks are not turned into bounties unless Wanted’s own decoder is loaded.
- Spy ignores KOS rows that existed before the bridge, skips friends, guildmates, ignores, and self, and removes only its own rows after 30 days with no open bounty.
- `/kk` opens Board, Targets, Heat, Leaders, Bans, Addons, and Settings. The board can search, sort, claim, and copy a Discord block. The composer takes gold and a 7/14/30 day duration.
- The bounty popup waits out combat, collapses repeat alerts for 60 seconds, and can track, copy, or open the board.
- Layer words from this client’s creatures are private on build 71037 and newer. Heat pins refresh every 10 seconds and stay off instance maps.
- Payment mail is filled only at an open mailbox. Sending mail does not mark a bounty paid. A verified reward left unpaid for 7 days is deleted and the poster is banned. Dispute pauses that clock.
- Added a minimap launcher, MIT `LICENSE`, and static tests for banking, the vault, bad packets, and HeadHunter’s poster line.
- Not checked inside the WoW Forever client. `docs/phase0.md` lists each in-client question as unmeasured.
- Created the user-facing README with title `Kenshōkin ( Bounty / Wanted )`, support, Discord, and Ko-fi information.
- Added the initial addon tree and TOC.
- Added `/kk` with bounty, leaderboard, and settings tabs.
- Added basic bounty records, encounter tracking, the Spy bridge, transport scaffolding, and a BankaiHub text heuristic.