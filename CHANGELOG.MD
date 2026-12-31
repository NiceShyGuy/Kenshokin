# Change Log

## 0.5.3
- Fixed `groupRoute()` in `Net/Transport.lua` to check `LE_PARTY_CATEGORY_HOME` vs. `LE_PARTY_CATEGORY_INSTANCE` so Kenshokin never sends `PARTY`/`RAID` addon messages inside instance-only or queued battleground groups (preventing `"You aren't in a party."` system messages).
- Hardened offline/missing peer handling in `Net/Transport.lua` and `Net/Gossip.lua` to prevent repeated whispers and `"No player named '<name>' is currently playing."` errors:
  - Added `markTargetOffline()` to record `T.offline[key]`, purge queued direct whispers for that target, clear peer/roster/recipient entries, and call `Gossip.MarkOffline()`.
  - Gated `T.Send()`, `T.GreetPeer()`, and `T.FlushDirect()` on `isOffline(key)` (returning `"target_offline"` / dropping queued items immediately on failure), and cleared `T.offline[key]` when real inbound traffic arrives via `T.AddRecipient(name, true)`.
  - Added `Gossip.MarkOffline(name)` to remove missing peers from gossip candidates and drop their queued `RELAY` items, and updated `Gossip.Tick()` to drop `"target_offline"` relays instead of stalling the queue.
- Guarded `info.isSelf` and `info.presence` with `not isSecretValue(...)` in `T.DiscoverClubs()` (`Net/Transport.lua`) to fix secret-value comparison errors when browsing communities inside battlegrounds.
- Gated battleground kill streaks in `World/KillStreak.lua` on `UnitAffectingCombat("player")` so out-of-combat proximity honorable kills no longer trigger callouts (the HK baseline still updates so they do not burst on the next fight).

## 0.5.2
- Fixed false **Killing blow** win attribution on nearby enemy players the user never fought:
  - Stopped marking nearby enemies as engaged solely because both the player and the enemy were in combat (e.g., fighting separate mobs). `recentEngaged` now requires the enemy to be your target or targeting you.
  - Stopped `UNIT_DIED` and `CHAT_MSG_COMBAT_HOSTILE_DEATH` from crediting a win based solely on recent combat proximity; `UNIT_DIED` still feeds `recentDeaths` for legitimate HK assist matching.
  - Removed the `handlePartyKill()` fallback that credited a dead enemy player when you killed an NPC/mob (`Creature-` GUID).
  - Added `assist = "Assist"` to map encounter tooltip labels (`Map/Pins.lua`) and tagged `CHAT_MSG_COMBAT_HONOR_GAIN` wins as `"assist"`.
- Restored single-click row selection on the **World PVP** leaderboard.
- Fixed existing **Kenshokin** bounties disappearing from the Bounty Board (leaving only the **BankaiHub** copy and disabling double-click editing) when the target lacked `race`/`faction` metadata or used an unmapped race: `Util.IsHuntableBounty()` now resolves `origin == "kenshokin"` via `TargetFaction()`, matching `wanted` and `headhunter`, while still rejecting known same-faction targets and keeping `B.Post()` strict.

## 0.5.1
- Fixed the **Nearby** window failing to update and resize live during combat: moved secure `/targetexact` targeting buttons and their combat click blockers onto a separate `UIParent`-owned overlay (`KenshokinNearbyClickLayer`), matching `WantedDeadOrDead_Nearby`, so `KenshokinNearbyFrame`, `listScroll`, `listChild`, and `displayRows` have no protected children and can render new nameplate/mouseover enemies and resize immediately mid-combat.
- Added `isEnemyOrOppositeFaction()` checks in `UI/Nearby.lua` so opposite-faction players are detected even when `UnitIsEnemy()` returns `false` on unflagged or sanctuary-transition states, matching `BankaiHub/Scout.lua` and `WantedDeadOrDead/Recorder.lua`.
- Fixed `KenshokinNearbyClickLayer` alignment across UI scale changes, dragging, resizing, scrolling, and hide events; deferred `SetClampedToScreen` changes and scroll-offset shifts while secure click buttons are active in combat; and allowed right-click KOS/bounty/ignore and tooltips directly on newly added combat display rows.
- Removed a stray `recordRecentDeath(key, name, ...)` call in `scanPetUnit()` where `name` was undefined (`ownerName` is used for pet owners).

## 0.5.0
- Removed protected channel-list UI calls from roster refresh; Kenshokin now reads the channel roster passively without selecting a channel or printing its member list.
- Fixed Bankai Hub bounty sighting sync to use the installed addon's saved last-seen data and `E~` broadcast; initial bounty posts and reason edits now share recent target coordinates and available class/level/guild data even though Bankai Hub does not expose `Scout.SeedSighting()`.
- Added the Kill Streak and Revenge system (`World/KillStreak.lua`) with floating combat text and SFX audio callouts (`Revenge` plus tiers 1–11: `Slayer` through `Killjoy`, 25s streak window, cap at 11, feign-death guard, world PvP confirmed kills/assists, and battleground session HK tracking), highest streak badge and tooltip on **World PVP** leaderboard rows, `PVP_WINS` / ScoreSync `bestStreak` sync (max-merged across alts and kept on peer purge), and a **Test kill streak** button.
- Simplified Settings audio controls to a single **SFX** volume slider (`Sound_SFXVolume`) with the `SFX` label to the left of the slider, removed the duplicate volume slider from the **KOS sound** row, and applied `space-around` spacing to the 3 Settings columns and the 5 bottom Settings buttons (`Dump` through `Copy community invite`).
- Moved the **World PVP** killstreak badge to the left of KP (with dynamic name truncation to prevent overlap) and anchored the `Kills` / `KP` toggle back beside the **World PVP** header.
- Added party/assist kill credit for both KOS and non-KOS enemies in `UI/Nearby.lua`: records enemy deaths from `PARTY_KILL`, `UNIT_DIED`, and dead nameplate/mouseover scans, reads `GetPVPSessionStats()` (with lifetime fallback) for honorable kill increases, and delays/retries HK assist matching so party-assisted kills credit both **Enemy Statistics** and the **World PVP** leaderboard.
- Added automatic win reconciliation (`reconcileLocalWins` in `Data/Beri.lua`) inside `SyncLocalPvPWins()` so logged-in characters and alts match their recorded **Enemy Statistics** / encounter wins and KP on the **World PVP** leaderboard.
- Updated the **Nearby** window to keep rendering new nameplate and mouseover enemies live during combat (`displayRows` separated from secure targeting buttons) while pinning existing pre-combat enemies in their slots (`combatSlots`) so their `/targetexact` buttons remain clickable throughout the fight, keeping red targeting highlights and SFX warning sounds active and deferring frame resizing until combat ends.

## 0.4.9
- Deferred Kenshokin's first LayerSwap layer read and broadcast until after channel initialization to avoid calling LayerSwap's SendAddonMessage wrapper inside the channel-join stack.
- Split account-wide and per-character storage cleanly between `KenshokinDB` (shared) and `KenshokinCharDB` (per-character) with automatic merging and cleanup of leftover character-only keys from `KenshokinDB`. Shared data keeps `sharedKos`, `alts`, `pvpWins` (for World PvP subrows and nemesis analysis across alts), `beri`, `scoreSyncOwners` / `scoreSyncManifests`, `reports` (`bounties` alias), `closed`, `bans` (with `source`), `banRemoved`, and `peers` (with trust timestamps). `PurgeLeaderboard()` now clears peer entries only while keeping all of your own alts' data.
- Removed World PvP kills with unknown/0 target level (0 KP) and hid any World PvP leaderboard row with `0` kills or `0` KP in every period so targets whose level changes later cannot award wrong KP.
- Made the blacklist fully shared and relayed across all peers: all peers merge and relay all 30-day posting bans, fixed auto-ban expiry normalization (`at` / `since`) in `Dunning.lua`, allowed re-banning reinstated posters for new unpaid confirmed kills, and disabled the **Post** tab buttons/inputs with a red expiry notice when the logged-in player is banned.
- Consolidated refresh logic into a unified `Transport.RefreshSource()` / `Transport.RequestFullRefresh()` routine shared by the new Bounty Board **Refresh** button, `/kk sync`, Leaders **Share / Refresh**, and automatic background polls (with **HeadHunter** importing bounty posters only, **WantedDeadOrDead** supporting `opts.force`, and `channelReady()` resetting `repairTick` to avoid double beacons).
- Added a **Refresh** button and live progress bar (`+ Post Bounty` ÃƒÂ¢Ã¢â‚¬Â Ã‚Â `Refresh` ÃƒÂ¢Ã¢â‚¬Â Ã‚Â progress bar) to the Bounty Board header, and added a circular `x` clear button inside every addon-owned text input (via shared `Theme.MakeInput` / `Theme.AttachClearButton`) with proper right padding and change-event triggering.
- Fixed `RefreshSource("core")` forwarding `force` / `peerOnly` arguments into `Transport.Beacon(force, opts.peerOnly)`, added per-step debug chat messages for both **Refresh** and **Share / Refresh** when Debug Messages is enabled, and updated the Bounty Board progress bar to show a live `Next sync in mm:ss` countdown when idle.
- Fixed clear (`x`) buttons disappearing after callers invoked `EditBox:SetScript("OnTextChanged", ...)` by wrapping `SetScript` inside `Theme.AttachClearButton` and hooking `OnTextSet`/`OnShow`, restoring clear buttons on Board search, Leaders search, Blacklist inputs, and Post tab inputs.
- Enforced valid `class` and `level` (`> 0`) on both the **Bounty Hunters** and **World PVP** leaderboards: added O(1) indexed **BankaiHub** lookups (`profiles`, `lastSeen`, `rosters`, `joins` with lowercase and normalized `NameKey` matching and negative caching to prevent lag), fixed `BackfillCompanionInfo()` crash on flat `db.beri.remoteKills` records, rejected incomplete external companion claims on import, and pruned non-local/non-alt leaderboard entries whose class or level cannot be resolved.
- Updated tooltips across **Bounty Hunters** (added spacing between actions, removed `"Each line lists a unique target..."`, spaced subrow `Recorded by`/`Click:`/`Double-click:`), **World PVP** nemeses (removed `("Nemesis # Losses")`), **Bounty actions** (added `:` after `Double-click:` and `Right-click:` with spacing between actions across all variants), and **Current Layer** (shifted left so it no longer overlaps the layer dropdown).
- Consolidated shared enemy metadata and formatting helpers (`RACE_MAP`, `RaceLabel`, `ClassLabel`, `ProperCase`, `ClassColor`, `ClassText`, `GuildText`, `LevelText`, `TypeText`, `RaceClassText`, `AgeText`) into `Data/Targets.lua` for **Nearby**, **Enemy Statistics**, and **Heatmap Pins** with no DB restructuring; removed the word `Level` from heatmap pin tooltips.
- Consolidated Enemy Statistics `Name`, `Lvl`, and `Class` columns into a single **`Enemy`** column showing class-colored full character name, green `<Guild Name>`, Blizzard difficulty-colored level, and race/class type; updated Enemy Statistics tooltips to move **`Active Bounty`** to the top and color-code the character name, guild, level/type, zone/coords, info labels (`Source:`, `Addon:`, `Seen:`), and command labels (`Right-click:`, `Ctrl+Right-click:`, `Alt+Right-click:`).
- Expanded **Set 3rd-party settings** for Wanted: Dead or... Dead to disable PvP ranks (after `/reload`), live enemy tips, and alerts; mute sounds and snooze all alerts until manually re-enabled; turn off world-map/minimap kill and death markers and the specified warning, streak, toast, and duel notices; and quiet every zone while keeping flight-path quieting on.
- Updated **Set 3rd-party settings** to disable Bankai Hub pop-ups and Horde-kill `/bow` reminders plus HeadHunter Vendetta alerts; clicking the button now reloads the UI after applying companion settings.
- Updated **Set 3rd-party settings** for the current WantedDeadOrDead options: Enemies near me, TARGETED when an enemy targets me, and the Tips card on my target are off.

## 0.4.8

- Reduced initial **Map** button stutter on Bounty Board listings: placed the selected target pin first and batched new map marker frame creation (`25`/frame via `C_Timer.After(0)`) with cancellation guards in `Pins.Sync()` (reusing pooled frames on subsequent opens), deferred the initial `OpenMapAPI.ShowWorld()` glide by one frame after `WorldMapFrame:Show()`, gated `OpenMap_ViewChanged` redraws to active tracked all-pin trails, and wrapped `ui.openMapTo` and `map.OpenMapDraw` in `Diagnostics`.
- Added one-shot stale target pruning (`pruneStaleTargets`) in `DB.Init()` to remove `db.targets` (and matching `db.sightings`) entries older than 30 days that have no kills/deaths and are not referenced by KOS, `enemySightings`, active bounties (including guild bounty members), or `encounters`.
- Class-colored Bounty Board poster names across main rows, subrows, and the detail pane by resolving unknown poster classes through companion adapters (`BankaiHub` profiles/rosters, plus `HeadHunter` if exposed), cached with `WANTED_CLASS_TTL` and skipping synthetic addon names.
- Fixed forged self-attribution and relay-sender spoofing across sightings and imports: `TARGET_META` expanded from 13 to 14 fields (preserving legacy 12- and 13-field decoding) and rejects legacy sourceless `TARGET_META` spotter names from pre-0.4.8 peers; `S.ImportWire()` now uses `fields[8]` (with local-self validation) instead of the relay sender; `remember()` preserves local and source-bearing entries atomically and skips `byMe` heat on `shared` records; `Bounties.Import()`, `Bounties.ImportExternalPost()`, `Wanted.lua`, and `BankaiHub.lua` no longer substitute bounty posters or relay senders as sighting spotters.
- Auto-repaired poisoned legacy `shared = true`, sourceless sightings in `DB.lua` ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â including multi-witness forged groups (e.g., `Akarias Groggins` / `Shlarpie Groggins` / `Nice Shyguy` at the same timestamp/coords) and matching `0/0` `enemySightings` rows ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Â deduplicating identical repaired entries and preferring any genuine local or source-bearing entry.
- Updated Enemy Statistics row tooltips to show both **`Source: <Full Character Name | Unknown>`** (actual spotter) and **`Addon: <Kenshokin | BankaiHub | WantedDeadOrDead | HeadHunter | Unknown>`** (recording addon), without defaulting external or legacy records to the local player or `Kenshokin`.

## 0.4.7

- Fixed a peer-trimming regression at the `500`-peer cap: replaced forced per-message `Gossip.Trim(true)` in `Presence.Note()` with hysteresis (`MAX_PEERS + 50` ceiling, trimming back to `500` at most once every `30s`), eliminating the 4ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Å“6ÃƒÆ’Ã¢â‚¬â€ allocation jump on incoming `CHAT_MSG_ADDON` / `BN_CHAT_MSG_ADDON` messages.
- Added a `10s` cooldown to `Transport.DiscoverGuild()` and a `60s` per-peer cooldown to `T.AddRecipient()` calls in `DiscoverGuild()`, `DiscoverGroup()`, and `applyChannelRoster()`.
- Closed remaining profiling blind spots for stutter diagnosis: wrapped `Transport` frame events/updates, roster/channel/join/beacon/filter helpers, `Sightings.OnUpdate` / `FlushMetadataQueue`, `Layer.OnEvent` / `OnUpdate`, `Dunning.Tick`, `Channel.OnEvent`, `CatchUp.Send` / `OnOffer`, and `Wanted.pumpChanged`; added a `SPIKE` ring buffer (last 10 calls `>= 15 ms` or `>= 4096 KB`) and internal table census (`TABLES` / `GOSSIP`) to the diagnostic dump.
- Reduced redundant `WantedDeadOrDead` polling: once `Store.OnRecord` listeners are active, full `Model:GetBoard()` scans run every `300s` instead of every `60s`.
- Reduced city overhead with friendly nameplates enabled: removed the per-plate closure allocation in `Util.NamePlateUnit()`, added an enemy-only check before player/KOS lookups in `Nameplates.lua` (plus `0.25s` refresh coalescing and state-change guards), stopped tracking friendly plate tokens in `Nearby.lua`'s `activePlateUnits`, skipped `Layer.Observe()` on `NAME_PLATE_UNIT_ADDED` once a layer is known, raised out-of-combat `PLATE_SCAN_INTERVAL` to `0.5s`, lazily hoisted `PlayerMapPosition()` once per scan, added a `20s` negative cache for unresolved pet tooltip lookups, gated `updateTargetArrow()` to `0.2s` when idle/hidden, and added `Diagnostics` wrappers for `nearby.scanPlates`, `nearby.updateTargetArrow`, `nameplates.OnAdded`, and `nameplates.RefreshAll`.
- Prevented `ScoreSync.Tick()` from staying hot nonstop: added `ScoreSync.IsHot()` (`0.5s` streaming/dirty, `1.0s` waiting on retries/partials, `2.0s` idle), shortened abandoned incoming assembly TTL to `45s`, capped retries at `3` with a `30s` per-owner failure cooldown, and skipped `syncLocal()` on requests when `rt.localDirty` is false.
- Debounced `BN_FRIEND_*` (`10s`) and `CLUB_*` (`15s`) discovery events, time-sliced `DiscoverClubs()` to `150` members per tick, skipped redundant `Gossip.OnPeerCandidate()` calls inside `registerBridgeTarget()`, enforced `Gossip.Trim(true)` when inserting past `MAX_PEERS` (fixing `peers 501+`), passed pre-decoded message `kind` through `linkKind` / `Gossip.Spread` / `Gossip.Forward` / `queueEnvelope` to avoid decoding each wire 3ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Å“4ÃƒÆ’Ã¢â‚¬â€, and raised `T.pumpTick` to `0.5s`.
- Trimmed remaining companion poll work: added a `600s` per-target retry cooldown for incomplete metadata in `Wanted.lua` and cached raw post signatures in `BankaiHub.lua` to skip unchanged `bountyReward()` / `Import()` work.
- Eliminated the `Gossip.Trim()` and eligible-peer cache-invalidation storm at the 500-peer cap: `Presence.Note()` now tracks peer count and trims only when inserting a new peer past `MAX_PEERS`, `Gossip.Trim()` throttles and avoids allocating/sorting wrapper tables unless trimming is needed, `Gossip.OnPeer()` / `Gossip.OnPeerCandidate()` invalidate the eligible-peer cache only on actual state changes, and `Transport.DiscoverPeer()` cools down redundant rediscoveries for `60s`.
- Eliminated the 60-second `BankaiHub` poll spike: raised `PROFILE_CACHE_SECONDS` to `600`, indexed `BankaiHubDB.rosters` once per cache window instead of scanning guilds linearly per miss, and skipped `Bounties.Import()` / `NoteSource()` / `enrichTarget()` for unchanged open bounties.
- Cut wasted allocations in `WantedDeadOrDead`, `Bounties.upgrade()`, and `Transport.OnMessage()`: `Wanted.lua` now skips unchanged board records and already-synced targets during 60s polls, `Bounties.lua` short-circuits no-op `upgrade()` calls without invalidating caches or emitting `BOUNTY_CHANGED`, and `Transport.OnMessage()` wraps `Dispatch` in `Bounties.WithBulk()` only for mutating message kinds.
- Added `allocKB` memory-allocation tracking to `Events.Emit()` alongside `Diagnostics.Wrap()` so the diagnostic dump reports event-handler allocations as well.
- Eliminated the 60-second single-frame stutter spike by staggering background **BankaiHub**, **WantedDeadOrDead**, **HeadHunter**, and sweep/nameplate maintenance across separate 15-second ticks instead of running all companion SavedVariables imports in one frame.
- Added a 60-second positive/negative cache to `companionPlayerInfo()` in `Beri.lua` and debounced `SCORE_CHANGED` / `CLAIM_CHANGED` leaderboard refreshes (`0.25s`) to remove `150ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Å“282 ms` spikes during leaderboard updates.
- Deferred tab list painting by one frame on `ShowTab` so switching tabs responds immediately without stacking with incoming addon messages.
- Cut `ScoreSync.Tick()` and `Transport` background overhead: throttled `ScoreSync.Tick()` to `0.5s` active / `2.0s` idle, capped retry requests to `3` owners per tick with exponential backoff, raised `T.pumpTick` to `0.35s`, and extended incoming wire deduplication TTL to `5s`.

## 0.4.6

- Restored the 60-second background refresh so Kenshokin re-imports the latest bounties and state changes from BankaiHub, WantedDeadOrDead, and HeadHunter while logged in, instead of only reading them at load/login. New companion posts received after login now appear on the Bounty Board without requiring a `/reload`.
- Added uniform trusted kill credit for confirmed claims from **BankaiHub**, **WantedDeadOrDead**, and **HeadHunter**: reported killers automatically receive Beri and appear on both the **Bounty Hunters** and **World PvP** leaderboards (deduplicated per companion claim, target, and killer), with `Recorded by <Addon>` attribution shown in expanded subrow tooltips on both leaderboards.
- Added 3-way payment routing: **BankaiHub** and **WantedDeadOrDead** bounties use Kenshokin's mail/obligation flow and push paid/confirmed updates back through the companion when loaded; **HeadHunter** bounties direct posters with HeadHunter loaded to pay natively; when the poster does not have the companion installed, Kenshokin handles payment via mail and syncs through peers only.
- Reduced high-peer city stutters and Lua GC churn: cached online eligible gossip peers with in-place `sentAt` pruning, capped per-tick gossip envelope/relay bursts, short-circuited and throttled idle `ScoreSync.Tick()`, deduplicated incoming wire strings before decoding/dispatching, and added profiler wrappers for `Gossip.Tick` and `Transport` flush/discovery paths.
- Gated **BankaiHub**, **WantedDeadOrDead**, and **HeadHunter** leaderboard claims strictly to active Kenshokin bounties, and retroactively resolved/persisted hunter and target class/level colors across both **Bounty Hunters** and **World PvP** leaderboards from companion adapters (also fixed a `Beri.lua` local scoping error in `RecordExternalClaim`).
- Improved layer reporting consistency: filtered dungeon/raid instance IDs out of layer observation and broadcasts, added passive discovery across `questnpc`, `focus`, and active nameplates while unknown, broadcast immediately on newly discovered layers, and shortened the unchanged-layer heartbeat to `60s`.

## 0.4.5

- Fixed World PVP Nemesis tracking: losses update totals, nemeses sort by losses then most recent loss, local lists rebuild from enemy statistics and encounter history (including saved target loss counts) on login/reload, and corrected events sync to online peers after adapter imports. Received peer PvP rows persist locally, legacy `PVP_WINS` summaries merge into existing rows without wiping kills, nemeses, or KP, and cached score-sync streams restore missing rows.
- Added a sortable, searchable **Source** column (and exact `YYYY-MM-DD HH:MM` timestamp in row tooltips) to **Enemy Statistics** showing the spotter's full character name or canonical addon name (`Kenshokin`, `BankaiHub`, `WantedDeadOrDead`, or `HeadHunter`). Wins, losses, and pet/player sightings now consistently record zone, coordinates, and spotter name, backfill missing legacy fields on reload, prune incomplete `0/0` non-KOS sightings, and stop fabricating `lastSeen` timestamps on metadata imports.
- Enforced strict KOS/Bounty and win/loss isolation: companion addons (`BankaiHub`, `WantedDeadOrDead`, `HeadHunter`) only update sightings with valid zone and coordinates for KOS or bountied targets (individual or guild-wide) and never alter wins/losses; imported companion bounties are automatically added to KOS and Enemy Statistics with available sighting data and spotter/poster attribution; non-KOS/non-bounty enemies stay strictly local to Kenshokin.
- Updated guild-wide bounty tracking so members spotted by Kenshokin or `WantedDeadOrDead` are marked KOS in Nearby and Enemy Statistics, added or updated under the guild bounty's Bounty Board sub-rows with zone, coordinates, timestamp, and spotter attribution, and forwarded from Kenshokin to `WantedDeadOrDead`.
- Fixed Enemy Statistics to show only locally encountered enemies: peer/companion-addon sightings no longer update personal stats or create auto-KOS rows, existing external-only/auto-KOS records are cleaned on reload, and local WantedDeadOrDead win/loss totals stay visible. Enemy Statistics now uses the actual last sighting time instead of the latest profile touch.
- Suppressed the "No player named ... is currently playing" chat errors from peer-whisper sync.
- Expanded peer discovery and sync across every WoW Forever route: guild, party/raid, `KenshokinNet` channel addon messages, click-flushed `#KK` chat, six rotated `KENSHOKIN` whisper lanes, and `KENSB` Battle.net game data. Added roster/Battle.net/`C_Club` discovery, five-hop gossip with duplicate suppression, login/window catch-up, and layer publication/requests on join and discovery.
- Added **Copy community invite** and `/kk community` for the Battle.net community link (no browser launch). **Debug messages** defaults off and gates chat output; `KenshokinNet` roster/notice and `#KK` lines are filtered from chat.
- Added a community prompt on entering the world that explains how joining the Kenshokin Battle.net community expands peer discovery and cross-realm sync, with **Don't show again**, **Copy invite link** (selects the URL for Ctrl+C; no browser launch or auto-join), and **OK**.
- Hardened multi-route delivery with lane rotation, click-only `#KK` flushing, party/group gossip coverage, local/Battle.net redistribution, and higher discovery/relay/outbox limits.

## 0.4.4

- Expanded the WantedDeadOrDead recommendations to disable rank and class-card overlays, belt callouts, map displays, app reminders, and enemy badges; healer/talent badges are disabled and badge size is set to small.

## 0.4.3

- Improved HeadHunter imports to recognize shared bounty lists and ruleset-specific channels while confirming entries before import.
- Fixed window resizing, dropdown dismissal and layer-button toggling; clicking sort options now updates the bounty board order.
- World PVP leaderboard sync now shares each player's class and level and retains that information in received rows.

## 0.4.2

- Layer picker now displays up to six rows without a scrollbar and enables scrolling for larger lists; all dropdown menus close when clicking outside the menu.
- Reworked sync so all application data, including online presence, layers and swaps, bounties and sightings, both leaderboards, and blacklist snapshots, is sent and received over paced, hop-limited addon-message whisper gossip. KenshokinNet is used only to discover same-realm roster members; no channel-addon or `#KK` data fallback is used or accepted. Cross-realm peers are discovered through Battle.net, remembered contacts, and incoming greetings. Gossip fragments larger records, queues messages until peers are discovered, reassembles them before processing, and suppresses duplicate forwarding.
- Layer refresh now shares your current layer and asks peers to report theirs; leaderboard refresh publishes local changes and requests peer snapshots. Refresh traffic uses addon whispers without the channel-chat fallback, with feedback while peer responses are pending.
- Bounty posts and updates are now queued immediately for peer-whisper gossip without channel-chat fallback. Bounty board catch-up starts on login, reload, or relaunch and is retriggered by opening the main window no more than once every five minutes.
- Fixed the main-window resize grip so the opposite corner stays anchored while resizing and the grip follows the cursor.

## 0.4.1

- Corrected addon-message prefix registration result handling so failed registrations cannot be mistaken for available transport lanes.

## 0.4.0

- Rebuilt KenshokinNet sync on the registered addon-message channel transport: an eight-message opening burst with paced refill, result-aware retry and lockdown handling, online peer discovery, targeted whisper replies, and periodic repair for version/presence, layer, bounty, and leaderboard data. Sync also starts on login/reload, is conservatively retried when the main window opens, and can be requested from the layer refresh and leaderboard share/refresh controls.
- Removed the combat-only pause from the outbound KenshokinNet queue; queued messages continue flushing while the client is joined to the channel, subject to existing rate limits.
- Added a bounded deferred KenshokinNet outbox and atomic packed-batch admission; legacy kill sync and bounty catch-up retry on saturation, failed bounty pulls retain their retry eligibility, and layer/presence state is only marked sent after queue acceptance.
- Fixed layer IDs disagreeing with LayerSwap by preferring its live current-layer display over cached creature-GUID or reload readings.
- Poll LayerSwap's current display once per second so layer changes without a game event are published promptly over KenshokinNet instead of waiting for the heartbeat.

## 0.3.9

- Rebuilt Bounty Hunters and World PVP leaderboard sync over `KenshokinNet` as a revisioned, checksummed per-player event stream: compact status announcements and live deltas for changes, chunked snapshot catch-up with verification and resume on login, relog, reload, or missed updates, and peer-relayed cached snapshots when an owner is offline. Purging re-fetches peers, and legacy score/kill messages are still accepted.
- Reduced UI and event hitches during bounty bursts: cached active bounty listings, skipped redundant full same-faction scans on reads, coalesced metadata/mail/companion change events, deferred companion target imports to a time-budgeted queue, limited heatmap aggregation to active bounty targets, and formatted only visible board rows while keeping all bounty, layer, and map features unchanged.
- Added on-demand layer updates over `KenshokinNet`: a `Refresh` button beside "Known Layers (click to request swap)" broadcasts a layer query, and every receiving Kenshokin client immediately replies with its current layer and presence beacon. Opening the Known Layers menu also requests fresh layer data.
- Fixed the update-available notice for users on older Kenshokin versions: `HELLO` stays two-field compatible, and presence now sends the addon version in its own field so older clients display a clean `Update available: v...` notice while ban lists continue to sync separately.
- Fixed the online count and layer list on login, relog, reload, and relaunch: joining `KenshokinNet` now immediately publishes the local layer, replies with presence, and requests every online peer's layer. Any received protocol message refreshes that peer's online presence, the verified `KenshokinNet` channel roster now counts as online while fresh, and presence beacons run more frequently with a shorter `5m` online window.
- Scoped Blacklist bans to new bounty posts only: blacklisted players can still update the addon, edit existing bounties, hunt bounties, and participate in World PvP. Only the bounty hunter who confirmed-killed that specific bounty post's target and has not been paid its gold and/or item reward can ban its poster; paid rewards cannot be banned, and eligible unpaid posters can receive automatic bans.

## 0.3.8

- Truncated long target and sighting text before the reward column; made bounty-row tooltip instructions conditional on expandability and ownership, and corrected right-click guidance. Tracking a bounty now alerts on fresh Kenshokin, BankaiHub, WantedDeadOrDead, and HeadHunter sightings, replaces prior tracked-target routes when newer coordinates arrive, and offers a two-message `inv` invite request to any identifiable spotter. Kenshokin sightings can automatically request a layer swap.
- Tracked-target journeys now use Shortest Path Forever's removable TomTom-compatible waypoint shim when enabled, or its public route API when the shim is unavailable, so fresh sightings replace prior routes without requiring TomTom.
- World PVP no longer lists an enemy as a nemesis when the hunter has at least as many wins as losses against them in the selected period.
- Added composite gold-and-item bounty rewards with shift-click insertion for unbound bag items, quality-colored item links and tooltips, editable reward preservation, and KenshokinNet updates. BankaiHub item rewards now import and display alongside gold; item values affect Most Escalated and value rankings through Auctionator's cached price (or vendor value) without displaying that price as extra gold. Fixed board editing and bag shift-click capture so item rewards can be tested and updated.
- Limited each bounty to one item reward, normalized legacy multi-item counts to one, and deduplicated source-mirrored reward records per poster when displaying and sorting bounty value. Kept the main window within the game viewport on load/show/scale changes and preserved access to its resize grip; reduced MainWindow top-level locals to avoid Lua's 200-local limit.
- Synced Kenshokin no-reward bounty posts to BankaiHub and imported no-reward bounties from its board.
- Companion bounty creation and edits update available target metadata and seed a genuine saved sighting only when the companion has none, preserving existing last-seen data and the original timestamp. The Update action directly retries BankaiHub target-data sync after editing; BankaiHub stores the seed locally and accepts it from peers only when no sighting exists, while normal live-sighting messages still require a recent timestamp. WantedDeadOrDead's timestamp-less sharing remains limited to sightings no older than 30 seconds. BankaiHub's Scout alert toggle does not block saving a sighting. Actual observations use native live-sighting paths when addon validation and sharing settings allow; cached discoveries are not relabeled as fresh. WantedDeadOrDead imports no longer invent a reason note when its bounty data provides none. BankaiHub receives reward/note edits; WantedDeadOrDead mirrors gold only. HeadHunter bounty posting/profile edits remain unsupported, while its native live-spotted path continues to apply only to watched outlaws.
- Fixed BankaiHub import of silver/copper-only and comma-formatted rewards; Bounty Board reason/notes now preserve source punctuation and smileys through display and KenshokinNet sync, the search counter shows posts only, BankaiHub imports open posts only, and WantedDeadOrDead displays source-board-visible posts with their source status, including pending-signature claims without treating them as open hunts.
- Blocked same-faction bounty creation, import, display, and companion-addon sharing for Kenshokin, HeadHunter, and WantedDeadOrDead; Wanted any-member guild bounties use known guild-member faction to reject same-faction targets, and new Wanted guild posts retain their faction when known. When faction metadata is unavailable, the existing Wanted source-faction fallback remains. BankaiHub bounty posts trust that addon's faction validation and are not filtered. Same-faction removals for the guarded sources propagate through KenshokinNet.
- Restored HeadHunter and WantedDeadOrDead bounty rows whose target race/profile is unavailable by deriving the target faction from the source poster faction, while continuing to reject known same-faction targets; added a live search-result count beside the Bounty Board sort control.
- Added a World PVP leaderboard sort toggle for Kills or KP, with KP selected by default.
- Fixed bounty Beri settlement: each live bounty contributes 100 Beri per unique poster; claimed no-reward reports (including stale saved reports) are deleted, blocked from source re-import, and synchronized over KenshokinNet; outstanding gold/item obligations remain available for payment.
- Fixed Most Notorious ranking so equal unique-poster counts are broken by total Beri-plus-gold value, then report count.
- Retroactively filled individual and multi-poster bounty reports from saved enemy-stat profiles, including class, level, guild, race/GUID, and latest zone/coordinates/sighting time; BankaiHub last-seen race now also feeds faction validation. Guild bounty subrows merge member profiles, and backfilled metadata is shared over KenshokinNet on startup and peer catch-up.
- Updated **Set 3rd-party settings** to disable WantedDeadOrDead enemy detection, enemy-capital city skipping, revenge/evened toasts, and enemy tooltip records.
- Fixed persistent wrong-zone heatmap pins by repairing near-origin coordinates only when corroborated by nearby sightings for the same target, map, and zone; removing unconfirmed coordinates from both saved sightings and enemy profiles; and applying the same fail-closed check before new external or peer sightings are stored. This also handles stale validation flags, validates live player positions against parent-map coordinates and map rectangles, correctly normalizes WantedDeadOrDead percentage coordinates below 1%, and places stitched-map pins through OpenMap's map-fraction transforms.
- Fixed World PVP leaderboard sub-rows keeping or missing the dark-red nemesis highlight when rows are reused: row styling cache keys now include custom row background colors so only the top 3 `Nemesis` rows stay highlighted red and regular kill rows never inherit stale red backgrounds.
- Replaced Wins on the World PVP leaderboard with Kill Points (`KP = enemy level / 60`, rounded to 2 decimal places half-up) on both player rows and individual kill sub-rows, computed `[+X Kills]` and total KP directly from the player's kill history so counts always match, fixed seeded bounty kill class/level/count propagation, and broadcast live `PVP_KILL` updates immediately.
- Fixed `Day` / `Week` / `Month` / `All` consistency between Bounty Hunters and World PVP: tracked per-kill and per-nemesis timestamps so repeat kills or losses on the same target are filtered accurately per period, seeded guild-bounty victims and ledger claims cleanly into World PVP, refreshed player class/level on World PVP rows, and aligned clock-skew tolerance across both leaderboards.
- Fixed inflated online peer counts (such as `227 Online`) and slow layer detection: verified `KenshokinNet` is the active display channel before reading the channel roster, cleared stale roster state when empty, counted only verified active Kenshokin peers (`15m` presence/layer window), reduced creature layer detection to 1 creature immediately (including after shard transfers/swaps and via `npc`/`questnpc` probes), and broadcast the local layer immediately upon joining `KenshokinNet`.
- Routed all Kenshokin-to-Kenshokin protocol traffic exclusively through `#KK` messages in `KenshokinNet`: removed/disabled addon-message, guild, party, raid, whisper, and direct-peer fallbacks; automatic channel join and queued flush now handle all peer communications. Supported third-party PvP addon protocols remain enabled.
- Made expanded sub-lists on both the Bounty Hunters and World PVP leaderboards scrollable (9-row viewport) whenever a player has more than 9 sub-rows, capping displayed kill/bounty rows at 20 with a 21st summary row showing the remaining kill count and total Beri/gold (Bounty Hunters) or remaining KP (World PVP).

## 0.3.7

- Fixed layer reporting for other KenshokinNet peers: layer reports are now sent promptly over the `KenshokinNet` channel instead of waiting for a UI action to flush the queue.
- Updated the Known Layers dropdown to show at most 9 layers at a time with mouse-wheel scrolling when more layers are known.

## 0.3.6

- Reduced Bounty Board hitching and memory churn: board rows now render through a pooled visible-window list instead of creating a row frame and fonts for every bounty, poster class lookups share a cached lookup table refreshed once a minute, guild-member and seen-count caches rebuild only for the requested guild or data change, and board search is debounced (`0.15s`).
- Fixed `MainWindow.lua` exceeding Lua's 200-local limit (moved shared constants into the existing `C` table and removed dead code), restoring `ns.MainWindow` loading, and guarded `Commands.Run` against a nil `MainWindow`.
- Fixed Enemy Statistics showing only KOS targets instead of regular enemies seen and fought: active-bounty KOS sync now keys per target instead of report ID, stale shared KOS entries are pruned, auto-KOS records no longer stamp `lastSeen` as now, KOS entries no longer consume the ordinary sighting cap, and Win/Loss history is reconciled from target profiles and encounters even when a sighting record is missing.

## 0.3.5

- Matched win/loss skull pin size on the World Map and OpenMap to unselected heatmap pins at every zoom (`9px` zoomed in, `10px` zoomed out instead of `6px`).
- Updated the `10s` `channelWatch` check in `Kenshokin/Net/Transport.lua` to run `compactEmptyChannels()` whenever `KenshokinNet` is already joined (out of combat and instances), cleaning up any `Empty` channel gaps left behind after initial login/reload timers finish.
- Fixed enemy players missing from the Nearby window when hovered, targeted, or shown on nameplates: removed the `UnitCanAttack` rejection from `Nearby.scanUnit`, tracked nameplate tokens from `NAME_PLATE_UNIT_ADDED` / `NAME_PLATE_UNIT_REMOVED`, resolved nameplate frames through `NamePlateBaseMixin:GetUnit()` (`unitToken`), switched `Sightings.Spot` to `UnitIsEnemy`, and restored `N.Refresh()` row creation, showing, and hiding for rows beyond the list length.
- Fixed blocked `KenshokinNearbyFrame:SetHeight()` actions during combat by deferring Nearby frame resizing, anchoring, list-child height, row text anchors, and scroll clamping to `PLAYER_REGEN_ENABLED`.

## 0.3.4

- Fixed Enemy Statistics encounter win/loss reconciliation reading `entry.r` instead of `entry.result` (`"W"` / `"L"`), so existing win/loss records in `db.encounters` now populate `Win` and `Loss` counts immediately on load.

## 0.3.3

- Fixed Enemy Statistics `Win` / `Loss` counts showing `0 / 0` when a win or loss was already recorded on the heatmap or map skull pins: `targetInfo()`, `statisticsItems()`, and `refreshStats()` now reconcile counts across `enemySightings`, `targets`, and `encounters`.
- Hardened `KenshokinNet` channel persistence across logins, reloads, combat, deaths, and instances: switched `T.Join()` to prefer `JoinPermanentChannel`, joined `1s` after reload (`8s` on fresh login), tracked `joinWaits` during combat/instances to rejoin on `PLAYER_REGEN_ENABLED` (`+1s`) or instance exit, added `PLAYER_ALIVE`, `PLAYER_UNGHOST`, `CHANNEL_UI_UPDATE`, `CHANNEL_LEFT`, and `ZONE_CHANGED_NEW_AREA` rejoin handlers plus a `10s` channel-presence watch, and compacted `Empty` channel gaps (`4s` after reload, `11s` after login) after channels settle.

## 0.3.2

- Fixed inconsistent `KenshokinNet` joining on reload/login by removing `compactEmptyChannels` channel-swap churn and calling `JoinChannelByName` directly with backoff retries on `CHANNEL_UI_UPDATE` and `PLAYER_REGEN_ENABLED`.
- Fixed inaccurate initial heatmap sighting coordinates when right-clicking a target in the Nearby or Enemy Statistics windows to post a bounty after releasing spirit: right-click posting now seeds the sighting from the target's last-seen `live` or `enemySightings` coordinates (`fx`, `fy`, `mapID`, `lastSeen`), and `Nearby.scanUnit` / `Sightings.Spot` / `Bounties.Post` skip recording player coordinates while `UnitIsGhost("player")` is true.

## 0.3.1

- Hardened `KenshokinNet` channel auto-join and persistence: deferred joining until `PLAYER_ENTERING_WORLD` (instead of `ADDON_LOADED`), alternated `JoinPermanentChannel` / `JoinChannelByName` with automatic retries (`+1s`, `+4s`, `+8s`, post-combat, and on `YOU_LEFT` / `THROTTLED` notices), hid the channel from chat tabs asynchronously after join, and prevented companion channel sync (`BankaiHubData*` / `HeadHunterSync`) from occupying slots before `KenshokinNet` joins.

## 0.3.0

- Enemy players whose pet or minion targets you now show up in Nearby as targeting you and trigger the raid alert, with targeting, engagement and alerts attributed to the pet's owner player (resolved from unit owner/tooltip data, carrying the owner's name, class, level and guild).
- Fixed kill and loss attribution when pets/minions or NPCs land the killing blow: kills by your own pet count as wins and feed Enemy Statistics/Bounty Board/Leaderboard, and deaths to an enemy pet/minion or NPC while an enemy player was targeting you are recorded as a Loss using the death recap (resolving pet/minion killers to their owner) with a single recent-target fallback and Feign Death/stale-recap guards.
- Added win/loss skull pins to the world map and OpenMap: a green skull where you won and a red skull where you lost, placed at the fight location, with tooltips showing the opponent, result, class, level, guild and time plus shift-click waypoint support, sourced from the Enemy Statistics win/loss history.
- Heatmap pin tooltips now read **You won / they won** from Kenshokin's own Enemy Statistics win/loss history instead of target profiles that companion addons or shared imports can populate, and local wins/losses sync back to the target profile so the map and Enemy Statistics always agree without companion addons installed.
- Added a **Map win/loss skulls** checkbox in Settings to disable the combat-result skull pins without affecting heatmap pins; encounter history is stored locally (up to 2,000 entries) and excluded from `DB.Export` snapshots.
- Verified standalone operation without companion addons (`WantedDeadOrDead`, `BankaiHub`, `HeadHunter`) and fixed `ns.VERSION` initialization in `Core\Init.lua` so peer version checks and the header display `0.3.0` reliably.
- Split the Leaders tab into two equal-width, resize-responsive columns sharing a single scrollbar: **Bounty Hunters** (existing Beri/gold/kill-history leaderboard) and **World PVP** (rank, level, class-colored name, and gold win count), with a persistent `pvpWins` tally that survives Enemy Statistics clears, counts open-world bounty kills, retroactively totals past kills, and syncs over `KenshokinNet` (`PVP_WINS`) alongside leaderboard shares; also retroactively seeds win/loss map skull pins from past `enemySightings` data.
- Restricted poster bans so a bounty poster can only be banned by the bounty hunter who confirmed-killed their target and has not received or claimed the reward (via mailbox auto-claim or **Reward Claimed**).
- Added expandable **World PVP** sub-rows showing each character's top 3 nemeses (level, class-colored name, orange loss count on a red background) followed by killed enemies with per-target kill counts and timestamps, synced across alts and `KenshokinNet` (`PVP_KILL`); double-clicking expands/collapses with a hover tooltip, and Ctrl+Right-clicking a nemesis posts a bounty with reason `"Nemesis # Losses"`.
- Switched all Kenshokin SavedVariables storage (`DB.Get()`) to per-character (`KenshokinCharDB`) so every feature (bounties, Enemy Statistics, encounters, World PVP, Beri, settings, and bans) is isolated per character.
- Added a dropdown to the Enemy Statistics **Clear** button with **Clear Enemy Seen** (keeps KOS entries) and **Clear Inactive KOS** options.
- Synced active individual bounty targets and seen members of active any-member guild bounties into **Enemy Statistics** and **Nearby** as KOS across all alts (without adding `<Guild Name>`-only rows), backfilling class, level, zone, and normalized coordinates and deduplicating entries.
- Migrated `beri` and `pvpWins` from `KenshokinDB` into per-character `KenshokinCharDB` on login so existing **Bounty Hunters** and **World PVP** leaderboard data is preserved.
- Fixed sighting witness attribution across WantedDeadOrDead (`seenBy`), HeadHunter, BankaiHub, and external bounty imports so non-witnesses (local player, poster, owner, victim) are never recorded as witnesses, bumped SavedVariables schema to `10` to deduplicate and clean legacy fabricated sightings, and updated heatmap tooltips to proper-case all target/guild/encounter/witness names while hiding synthetic provenance labels.
- Added `| by <Character Name>` witness attribution after `Seen:` on Bounty Board rows, selected bounty details, and guild-member sub-rows/details, and synced Enemy Statistics witness/zone/map metadata with sighting records.
- Added standalone KOS/active-bounty skull markers above enemy nameplates (`World\Nameplates.lua`) using `UI-RaidTargetingIcon_8` without requiring companion addons.
- Extended **Set 3rd-party settings** to also disable WantedDeadOrDead **Show enemies on the world map**, **Show bounty trails on the world map**, and **Carry bounty notices across factions**, plus HeadHunter **Show Vendetta marks**.
- Improved sighting deduplication and sync: same-spot sightings from relays or the same witness merge in-place, new witnesses at the same spot increment sighting counts, newer sightings in another zone/spot move the pin, `TARGET_META` (`M`) syncs target metadata across peers, account-wide `WantedDB` `ownSeen` no longer attributes witnesses to the current character, and schema 15 clears legacy witnesses while preserving zone, coordinates, timestamps, and heat.
- Added `[??]` / `Level ??` display for skull-level (`-1`) targets across the board, Nearby, and map tooltips without overwriting known positive levels.
- Class-colored target, poster, and `by <witness>` names plus colored `Source:` tags across Bounty Board rows, selected detail bar, and Most Wanted / Most Notorious / Most Escalated spotlight cards (with level tags and muted default text for Priest visibility).
- Eliminated UI lag when selecting pins/spotlight cards, expanding sub-rows, or switching tabs via cached guild/Wanted class lookups and `paintRows` widget diffing.
- Zoomed-in map pins (`scale >= 2`) resize to `9x9`; clicking **Map** lowers the main window behind the World Map / OpenMap, centers the target pin, and zooms in to max zoom, while clicking a heatmap pin raises the main window back to the front.
- Right-clicking any heatmap pin with **All heatmap pins** enabled tracks that target, hides all other targets' heatmap pins, and draws a chronological arrowhead trail from its first known position to its last (right-click again to untrack and show other pins; shown in the pin tooltip).
- Added unique sighting counts (`Seen #x: zone (coords) - timestamp`) to single-target bounty rows, selected details, and guild-member sub-rows (deduplicated by zone and coordinates, matching heatmap pins), plus a **Sort: Most Seen** option underneath **Most Escalated** that sorts single targets and guild-member sub-rows by unique sightings.

## 0.2.9

- Poster bans on the Blacklist now expire and are automatically removed after 30 days.

## 0.2.8

- Imported companion bounties now fill their missing target data from the source addon itself: WantedDeadOrDead bounties copy the poster's last sighting (zone, map position, class, level, race, guild), HeadHunter uses its enemy record's last map, and Bankai Hub reads its `lastSeen` records plus profile and roster cards. Existing imports are refreshed on the normal poll without re-saving rewards or emitting duplicate changes.
- A source addon's expiry now wins immediately, not just at the next sweep: raised WantedDeadOrDead bounties keep their extended expiry, old posts stop counting as active the moment their source expires, and the 30-day Kenshokin cap no longer keeps a stale import on the board.
- Guild bounties (WantedDeadOrDead's `<Guild>` targets) read as **Any member of <Guild>** on the board, with `[# Seen]` members and an expandable level, name, zone/coords and last-seen list. Kills of any guild member are confirmed (with the guild named in the proof and claim mail), appear in Bounty Hunters as `[Killed]` or `[# Killed]`, and never close the bounty on collection; WantedDeadOrDead still expires or removes it. A target's own name always displays alongside the green guild suffix instead of being hidden by it.
- Guild member kills now count unique victims for `[# Killed]`, so killing the same member again updates their repeat count without inflating the total, while kills of members known only from Nearby/sightings still resolve their guild and add the member sub-row with `[Killed]`. Newly discovered guild members are added to the sub-rows, their location is shared with companion addons and Kenshokin peers, and Nearby still flags them KOS/skull with the raid alarm; guild kills always queue the proof screenshot even when no other poster bounty exists.
- Double-clicking a Leaderboard kill sub-row jumps to its Bounty Board listing (or queues claim mail to the original poster if removed) and tracks `[Claimed]` / `[Unclaimed]` reward status, with updated hover tooltips.
- Post tab now narrows Reason / Note to match Target Character, adds an Item Reward field (supporting shift-clicked/dragged item links or IDs alongside gold, with combined gold + item reward/mail text), and adds a separated right-hand **Target Guild (Any Member)** form with per-member-kill gold reward and Reason / Note; `Ctrl+Right-click` in Nearby or Enemy Statistics also posts a guild bounty, and Kenshokin posters can cancel their own bounties with **Cancel Bounty**.
- Settings **KOS sound** now loads all available `SOUNDKIT` sounds (excluding excessively long names) into a searchable dropdown with a Play/Stop toggle and Master Volume slider, Blacklist inputs include placeholder hints, tab buttons are evenly justified without a background container, and the header displays the current version with automatic peer-based update detection.
- The Board now opens with three headline targets above the search: Most Wanted (highest combined Beri and gold), Most Notorious (most unique posters, then most bounties), and Most Escalated (largest price growth since the first bounty). Click one to jump to its row; the bounty list shrinks to make room without changing the window size. Beri + Gold is the new first and default sort, and the sort menu now also offers Most Wanted, Most Notorious, Most Escalated and Last Bounty; picking a sort jumps the list back to the top.
- Guild bounty polish: the expand control and seen count are one gold tag (`[+7 Seen]` / `[-7 Seen]`), seen members keep their class colour (Nearby's sighting fills in a class the target profile lost) and can be clicked to show level, name, guild, zone/coords and last seen, and a guild bounty's own poster and source are no longer repeated in its sub-list.
- The header now shows how many Kenshokin users are online (including you) in gold beside the layer name. The layer list explains itself: your own layer is read from creature GUIDs the same way LayerSwap 1.14 does (so it stays current after a shard transfer and is broadcast to peers), a peer on your layer is counted as `(Current Ãƒâ€šÃ‚Â· N here)`, layers seen in another zone are shown but disabled because the game only swaps layers with a host in your zone, and any online peer that has not sent a layer is called out instead of leaving a one-row list unexplained.
- Guild member sub-rows now read `[53] Name | Tanaris (52.3, 27.8)` - the zone and coordinates follow a separator instead of being wrapped in a second pair of brackets. Selecting a guild member also enables the Map button and draws their last-seen spot as a class-colored heatmap pin on the world map.
- Bounty target names on the board and hunter and killed-target names on the leaderboard now use class colors when the class is known. On the leaderboard a selected hunter row gets the hunter's class-colored background and a selected killed-target sub-row gets the target's class-colored background; unselected sub-rows stay plain. Selecting a guild member sub-row on the board also tints its background with the member's class color.
- Reduced stutter and latency during companion/wire sync and sighting bursts: `BOUNTY_SPOTTED` fires once per target after a bulk import instead of nested per record, the Wanted adapter queues and time-slices changed targets over frames with one shared bulk flush, already-tracked Wanted targets skip repeated name/guild note writes, repeated Wanted enrichment skips unchanged profiles, board refresh from sightings is debounced, bulk imports share the active-bounty/Beri pass, and event/measurement wrappers allocate less.

## 0.2.7

- Cut overhead from the huge Wanted (`WNTD`) addon stream: its loaded state is cached instead of a pcall'd addon lookup on every message. `/kk` debug profiling now also covers addon dispatch, event callbacks, nearby refresh, sighting import, and bounty sweep so future hitches can be traced to a handler.
- Updated Bankai Hub sync to the 1.15 schema: shared sightings now carry class, level, and guild; claims (`B`), payments (`BP`), and killer confirmations (`BR`) map to claimed/paid instead of being read as paid; saved posts follow the addon's `claims`/`paid`/`got` tables and `D.BountyState`.
- Wanted imports preserve the poster's `Name-Realm` origin and copy class, race, level, and target guild onto the bounty target.
- HeadHunter bounties now read the poster's payment status (`claimed`, `paid`, `unpaid`) instead of treating any payment row as paid, and a poster that becomes active again reopens its bounty.
- Bankai Hub 1.15.107 support: its new packed kill/kudos lines don't touch the bounty protocol, so no extra handling is needed. Bankai Hub bounties now take class, level, guild, and race from its profile cards, and existing Bankai Hub bounties are backfilled once per card set without changing their last-seen times.

## 0.2.6

- Layer swaps now match LayerSwap's 6-second auto-leave delay. **Auto leave layer swap** defaults off; when enabled, Kenshokin waits 6 seconds after swap completion before leaving the group, avoiding immediate returns to the original layer. Checkbox sits under **Proof screenshot on bounty kill**.
- Fixed layer-swap requests triggering `[ADDON_ACTION_BLOCKED]` through deprecated `SendChatMessage`: transport skips channel sends during combat; addon-message delivery remains available.
- Moved **Hide Wanted nearby window** beneath **Nearby delay remove (s)**.
- Added configurable **Nearby** removal delay (default `3` seconds, `0ÃƒÂ¢Ã¢â€šÂ¬Ã¢â‚¬Å“60s`) under **Settings -> Nearby delay remove (s)**; enemies linger after nameplates leave range. Settings checkboxes reorganized into 3 balanced 4-row columns.
- Reduced map, import, and mailbox lag: heatmap pins reuse marker frames, duplicate map refreshes are skipped, drawing is deferred one frame, bulk companion imports share one Beri/change pass, inbox scans debounce and skip when no claimable bounty exists.
- Fixed Leaderboard class/level sync and kill-poster attribution: class/level persist for same-account alts, `SCORE`/`KILL` packets relay via `SCORE_QUERY`, poster names resolve from local events/reports, and rows refresh on new data.
## 0.2.5

- Fixed bounty kill & mailbox reward handling: posters killing their own bounty targets still collect the target's total Beri and close out their own bounty without generating/queuing self-mail (while keeping other posters' gold/item bounties on multi-poster targets claimable as `[KILLED]`); non-poster kills auto-claim Beri, mark `[KILLED]` while keeping secondary gold/item bounties listed, switch to Send Mail with `0` copper prefilled on mailbox open, and auto-close bounties when matching reward mail arrives in the inbox or **Reward Claimed** is clicked.
- Added expandable kill-history sub-rows to the Leaderboard (double-click a hunter to view one combined line per unique target killed showing total claimed Beri, gold, items, all bounty poster names, and timestamp) with a gold `[+N Kills]` counter matching the Bounty Board's `[+N Poster]` posts, Leaderboard search across hunter names, killed targets, and bounty posters, plus `KenshokinNet` kill-history sync (`KILL`) for verification.
- Fixed Leaderboard Beri math: each hunter's total now always equals the sum of their listed kills, and legacy duplicate claim records, non-100 scores, and stale shared aggregates from older versions are repaired automatically on load.
- Changed Bounty Board interaction to double-click: double-click a target with multiple posters to expand or collapse its poster rows, and double-click your own poster row to edit and refresh its timer.
- Fixed the Post tab submit button so erasing or changing the target name while editing switches **Update Bounty** back to **Post Bounty**.
- Bounty edits now resync to companion addons: **Wanted: Dead or... Dead** receives gold added to an existing bounty and updates it in place (raising, or withdrawing and reposting when the reward is lowered), while bounties without gold stay Kenshokin-only; **Bankai Hub** receives gold or item posts for community guild members and edits the existing post. **HeadHunter** remains import-only because it exposes no cross-addon post API.
- Added hover tooltips to Bounty Board and Leaderboard rows explaining double-click and right-click actions, anchored above the row's right end.
- Leaderboard selection now tints the selected hunter row and, when expanded, every kill-history row with each player's class color and shows level tags, with each target's level captured when the kill was recorded.
- Hid the client's `No player named '...' is currently playing.` lines caused by sync whispers to peers that are no longer reachable, and stopped re-whispering (or relaying gossip to) those names until the player is seen again.
- Kept the nameplate-distance option enabled by default; reapplies the 60y setting at login and world entry, including reloads.
- On confirmed kills, removed bounty posts with no outstanding gold/item reward. Posts with unclaimed gold/item rewards remain marked red `[KILLED]` until claimed; cleanup also runs when payments settle and on login.
- Fixed Enemy Statistics cleanup: preserves KOS records, caps other sightings at the 1,000 newest, and Clear removes non-KOS sightings without touching Ignore data.
- Fixed Enemy Statistics scrolling and resizing: scrollbar stops above the resize grip, list fills available space, and scrolling no longer errors.
- **Set 3rd-party settings** now disables Bankai Hub shout-out banners, enemy list, enemy-list sounds, and guild map display.

## 0.2.4

- Paused Nearby, target arrow, sighting capture, and bounty kill attribution inside Battlegrounds/Arenas and hardened unit/map/class/level/name reads against `1.60.1` secret values to eliminate Battleground errors.

## 0.2.3

- Removed automatic `SetRaidTarget` raid-marking on nearby bounty units to eliminate `[ADDON_ACTION_FORBIDDEN]` in WoW Forever `1.60.1`, while safely reading existing raid target icons with secret-value checks.
- Added strict NPC protection (`Player-` GUID and `IsPlayerUnit` checks across Nearby, Enemy Statistics, Sightings, Targets, and kill attribution) plus load-time cleanup of non-player records so NPCs like Southsea Pirate are never tracked or counted.

## 0.2.2

- Removed the `TARGETING YOU` overlay banner behind the Nearby window; Nearby rows targeting you now use a red background with the enemy's class-colored name.
- Fixed WoW Forever multi-word enemy kill attribution (`PARTY_KILL`, `UNIT_DIED`, honor/hostile-death fallbacks, and GUID/surname matching) so winning a battle records the win in Enemy Statistics, auto-claims Beri, and marks Bounty Board entries `[KILLED]`.
- Fixed `KenshokinNet` bounty broadcasting and login/reload catch-up sync: empty notes no longer drop wire encoding, clicking **Post Bounty** / **Reward Claimed** / tabs immediately flushes high-priority messages, `KenshokinNet` channel roster discovery + digest-based packed `CatchUp` pushes past active bounties and pulls missed bounties whenever any Kenshokin user reloads/relogs/relaunches, and closed-bounty tombstones prevent resurrected claims; also guarded Nearby drag/resize against combat lockdown (`ADDON_ACTION_BLOCKED`).
- Fixed Nearby frame sizing so the resize grip adjusts width only while height dynamically grows/shrinks up to 9 players (with mouse-wheel scrolling up to 50 detected players when more than 9 are nearby).
- Updated heatmap pins so each bounty target shows only their last-seen pin by default, and added an **All heatmap pins** toggle in Settings (with **Map** button cycling through all pins when enabled).
- Right-clicking a player in Nearby or Enemy Statistics now automatically posts a Beri-only bounty (`kind = "none"`, no gold reward, no reason) and adds them to KOS without opening the main window, and legacy KOS entries (e.g. from older versions) are retroactively posted to the Bounty Board as Beri-only bounties when sighted.
- Double-clicking a bounty you posted on the Bounty Board opens the Post tab pre-filled with that bounty's target, reward, and reason so you can update it and refresh its expiration timer.

- Updated **Max nameplate distance** from Classic Era's `41y` cap to WoW Forever's `60y` maximum (`nameplateMaxDistance = 60`, restoring client default `45y` when toggled off).

## 0.2.1

- Fixed heatmap pin tooltips showing `0 Beri` and totaled Beri and gold rewards across all active posters on Bounty Board rows, selected detail text, and map pin tooltips.
- Added `Ctrl+Left-click` on Bounty Board listings to expand or collapse all individual posters and their rewards directly below the target row.
- Added multi-poster claiming support: killed/claimed bounties remain listed on the Board until paid or closed, **Claim** steps through each unprepared poster at the mailbox (or targets a selected expanded poster), **Reward Claimed** closes either the selected poster or all posters on the target, and Discord/kill-proof text includes all posters and totals.

## 0.2.0

- Made the main Kenshokin window resizable (`920x560` to `1400x1000`) with a bottom-right resize grip.
- Added **Max nameplate distance (41y)** setting (enabled by default, sets `/console nameplateMaxDistance 41`).
- Enemy Statistics: removed `Ctrl+Right-click` KOS toggle; right-clicking to post a bounty now automatically adds the player to KOS.
- Imported all active bounties (including multi-word names and cross-faction/all-source companion bounties) from `BankaiHub`, `HeadHunter`, and `WantedDeadOrDead`, and properly sync/close expired or withdrawn bounties.
- Added relative `Last seen` timestamps to Bounty Board rows and detail text; fixed the **Map** button and heat-map pins for zone-only sightings, and restricted heat-map pins strictly to active open Bounty Board targets.
- Eliminated UI, `OnUpdate`, map, and `CHAT_MSG_ADDON` frame stutters (cached active bounty index and map names, in-place sighting pruning, single-pass bulk adapter import, early no-op exits in `NoteSource`, active-tab-only refresh, row/frame pooling, coalesced `OpenMap` redraws without cache invalidation on `Map` clicks, and skipping redundant `WNTD` / `BANKAIHUB` / `GUILD_ROSTER_UPDATE` work).

## 0.1.8

- Added the optional tracking arrow for your current target or a recent enemy targeting you; the beta setting is off by default.
- Improved arrow bearings using live unit world positions, player facing, and map-axis geometry; `/kk test tracker` now forces a visible preview, with `/kk test tracker off` to disable it.
- Fixed the targeting-arrow checkbox layout and shortened the proof-screenshot and Wanted nearby-window labels.
- Nearby rows for enemies targeting you retain the red background and show the enemy's class-colored name when available.
- Windows now follow the client Accessibility font size and rescale to stay on screen at any UI scale.

## 0.1.7

- Reduced map-button stutters by caching stitched heat-map data across target selections and separating selected-target highlighting from aggregation.
- Fixed broken board separators and improved diagnostic copy-box wrapping and scrolling.

## 0.1.6

- Import and merge latest bounty sightings from BankaiHub, HeadHunter, WantedDeadOrDead, and Kenshokin; newest timestamps control board details and heat-map position. Existing bounty compatibility retained.
- Normalize imported addon percentage coordinates before map placement.
- Import BankaiHub target level and guild from exact-name profile or roster matches when available.

## 0.1.5

- Deferred map-overlay redraws until after the World Map opens; skipped hidden-map redraws and canceled queued OpenMap redraws when closing the map.
- Reduced heat-map filtering cost by building the active-bounty target lookup once per aggregation instead of rescanning bounty reports for every target.
- Removed full bounty-expiration sweeps from Board list reads; expiration sweeping now runs on the periodic refresh, and the closed Board no longer refreshes every tick.

## 0.1.4

- Reduced map redraw overhead: stitched-map mode skips redundant Blizzard pin refreshes; OpenMap scale checks are throttled to 0.25 seconds.

## 0.1.3

- Restricted heat-map pins and aggregates to active bounty targets; unrelated enemy sightings no longer appear.

## 0.1.2

- Bounty sightings update the board/map without popup or sound; Nearby targeting warnings and sounds are limited to bounty targets.
- Fixed Nearby player detection when `UnitIsEnemy` has no result; safely handle restricted targeting values.
- Added optional outbound gold-bounty posting to WantedDeadOrDead when target GUID and its eligibility checks permit. HeadHunter and Bankai Hub remain import-only; no supported cross-addon post API.

## 0.1.1

- Bounty sightings now update board/map only; disabled bounty-spotted popups and sounds. Nearby targeting warnings/sounds apply only when the nearby enemy is a bounty target.
- Fixed Nearby detection so valid player units remain listed when `UnitIsEnemy` has no faction result; safely ignore restricted targeting values.
- Added optional outbound posting of locally created gold bounties to WantedDeadOrDead when a known player GUID and Wanted eligibility checks permit it; HeadHunter and Bankai Hub remain import-only because neither exposes a supported cross-addon posting API.
- Guild names now display green in heat-map pin tooltips, Bounty Board rows, and selected bounty details.
- Skipped a 60-second `HELLO` ticker: each peer `HELLO` triggers a 50-bounty catch-up plus presence and score sync, while live pushes already deliver changes. Periodic re-sync remains manual (10-15 minutes or zone-change beacon).
- **Set 3rd-party settings** now also turns off `WantedDeadOrDead` **World PvP -> Hotspots -> Rising-zone alerts** (`settings.detect.risingAlerts = false`).
- Left-clicking a Nearby row now targets that player through a secure `/targetexact` macro; the row list pauses during combat so a click always targets the name shown.
- An enemy targeting you now shows a live direction arrow (`Ahead`, `Left`, `Right`, `Behind`) beside the Nearby title, following their nameplate as you move and turn.
- Fixed `/kk post`, Nearby right-click prefill, and Enemy Statistics right-click prefill to open the **Post** tab instead of **Settings**.
- **Set 3rd-party settings** now turns off **Bankai Hub -> Settings -> Enemy list**.
- Bumped the addon version to `0.1.1`.

## 0.1.0

- Added a 60-second background refresh ticker that polls `WantedDeadOrDead`, `HeadHunter`, and `BankaiHub` and repaints the Bounty Board (`Last seen` ages, open state, detail bar) without opening the Board tab.
- Replaced the cycling sort button with a dropdown offering **Beri**, **Gold**, **Last Seen**, **Nearest**, **Difficulty**, and **Guild**, and added Up/Down arrow navigation through Board rows from the keyboard.
- Showed difficulty-colored levels (`GetQuestDifficultyColor`) before each Board row target and in selected detail text and pin tooltips, and sorted `Sort: Difficulty` from lowest to highest known level.
- Displayed `<Guild>` in Board rows, selected detail text, and pin tooltips; collected guild names from Kenshokin sightings and posts plus `WantedDeadOrDead`/`HeadHunter` saved data on load/reload, and forwarded guild data to companions that support it.
- Restricted the Board and heat map to opposite-faction targets, and blocked outbound `SIGHTING`/`EXT_POST`/companion pushes for same-faction targets.
- Fixed known-layer list to show only the current layer plus layers with other active Kenshokin users, ignoring historical `LayerSwapDB.layers`, excluding yourself from peers, and dropping users who moved to another layer.
- Based sighting timestamps on `WantedDeadOrDead` `ownSeen` instead of `lastSeen`, merged same-reporter same-spot sightings within 30 seconds in place, and bumped SavedVariables to schema `7` to deduplicate older `WantedDeadOrDead` sightings on reload.
- Reconciled open bounties against companion state on load, reload, and live events for `WantedDeadOrDead` (`OpenIterator`, claim/withdraw/payment), `HeadHunter` (`bountyPay`, `until`, `Bounties:IsActive`), and `BankaiHub` (`del`, `paid`, `claims`, expiry, claim messages), closing stale Board rows automatically.
- Added an alert sound dropdown and **Play** preview button in **Settings**, and added `ShortestPathForever` to `## OptionalDeps:` for Shift-click journey planning from map pins.
- Rendered one heat map pin per target (`Heat.Aggregates` keyed by `targetKey`) with automatic pixel-space fan-out (`Pins.Spread`) so overlapping targets at the same zone/coords remain visible and independently clickable.
- Highlighted the selected bounty's heat map pin with a gold ring and inner/outer black contrast borders, and made left-clicking any heat map pin open Kenshokin on **Board**, select the matching target, and scroll the list to it.
- Added hover tooltips to all **Settings** checkboxes and buttons explaining each option and action.
- Fixed `WantedAdapter` `BOUNTY_CHANGED` syncing (`report.target`), added `BankaiHub` bounty sharing over `KenshokinNet` (`EXT_POST`) so other `Kenshokin` users report sightings for `BankaiHub` targets, and added live `1*L:` (`SPOTTED`) decoding in `HeadHunterAdapter`.
- Reordered main window tabs to `Board`, `Leaders`, `Blacklist`, `Post`, `Settings` and split **Post** reward input into separate Gold, Silver, and Copper fields.
- Displayed all unique posters and last-seen `layer` in the Bounty Board selection detail bar (updated live on sightings) and heat map pin tooltips (omitted from Board rows).
- Added per-zone known-layer registry (`LayerSwapDB.layers` and `LAYER` peer reports), clickable header layer/zone picker with `SWAP_REQ`/`SWAP_DONE` auto-invite and auto-remove over `KenshokinNet`, and right-click `[TRACKED]` cross-layer target tracking on Board rows.
- Added single-shot `EXT_POST` (`"A"`) data-channel protocol (`"KENSHOKIN"` addon prefix and `KenshokinNet` `#KK `) plus `_G.KenshokinAPI.PostBounty` for external addons to post bounties with full target, sighting, and layer data.
- Fixed companion sighting pushes to send only supported fields/prefixes (`WantedDeadOrDead` `QueueSighting` with race `r`, `HeadHunter` prefix `"HeadHunter"`, `BankaiHub` prefix `"BANKAIHUB"` `E~` over `GUILD`).
- Added **Set 3rd-party settings** button in **Settings** to apply recommended `WantedDeadOrDead` and `HeadHunter` settings (syncing checkboxes immediately), plus **Hide WantedDeadOrDead nearby window** toggle (`disableWantedNearby`, enabled by default).
- Updated **Nearby** window rows to use class-colored backgrounds and show Blizzard difficulty-colored levels before the enemy's full name (`(<level>) <FullName>`).
- Upgraded heat map pins to compact `10x10` class-colored markers that rescale cleanly on zoom, draw above map/dungeon icons in both `WorldMapFrame` and `OpenMap` (including `SetMapID`/`ArtTopLevel` zoom transitions), and support `ShortestPathForever` Shift-click journey planning.
- Updated heat map pin tooltips to show the latest target's class-colored name, `<Guild>`, English-normalized race and `C_Map` zone name, level/class, bounty/Beri, last-seen coords/age, sighting count, wins/losses, and spotter name when available.
- Added automatic stamped `KENSHOKIN: KILL PROOF` screenshot capture on confirmed bounty kills (`Take a proof screenshot when I kill a bounty target` in Settings).
- Normalized `WantedDeadOrDead` `0..100` coordinates, imported full `Wanted.db.players`/hotspot/bounty-hook metadata, forwarded `Player-...` GUIDs across 13-field `SIGHTING` packets, and called `TrackTarget` (`NoteName`, `NoteGuild`, `SetKoS`) for known bounty targets.
- Polished Bounty Board UI: full-width rows, class-colored selection highlight, ProperCase source in the detail bar, `Map` button centering on `OpenMap` and `WorldMapFrame`, and native `BankaiHub` claim submission with mailbox fallback.
- Added last-seen zone, coordinates, and age to Bounty Board posts, plus a **Map** button that opens World Map / OpenMap to the target's last-seen zone and refreshes heat map pins.
- Imported historical and live sightings for active bounty targets from `HeadHunter` (`reports` and `hotspots`) and `WantedDeadOrDead` (`SightingIterator` and `GetPlayer`).
- Forwarded Kenshokin sightings to `HeadHunter` (`HH1` `L:` over `HeadHunterSync` / `GUILD`) and `WantedDeadOrDead` (`Wanted.Sync:QueueSighting`), and auto-refreshed the Bounty Board and heat maps on `BOUNTY_SPOTTED` regardless of sender blacklist status.
- Greyed out Board action buttons (`Claim`, `Reward Claimed`, `Copy for Discord`, `Map`) when no post is selected, and required a confirmed kill on the current character for `Claim` / `Reward Claimed`.
- Bumped SavedVariables schema to `6` to reset pre-kill `claimed` flags across `reports` and `beri.events`, removed the `~` prefix on passive gold rewards, and read `LayerSwapPanel.detail` for `Layer <id> - <Zone>`.
- Imported `WantedDeadOrDead` bounties now resolve the actual poster name (`record.origin`) so claim mail and auto-payout matching work.
- Added passive gold bounty import adapter for `HeadHunter` (`HeadHunterSync` / `HeadHunterSync2` `HH1:` channel + `HeadHunter` prefix; no guild required).
- Updated `World/Layer.lua` to ignore `LayerSwap` placeholders, observe creature GUIDs directly, and display `Layer <id> - <Zone>`.
- Resized the Nearby frame to compact dimensions (`188px`), wired `L` to a sortable Enemy Statistics window, and added an `X` close button synced with the `Nearby enemy frame` setting.
- Nearby tracker now shows one `TARGETING YOU: <FullName>` warning at a time, places a skull raid marker (`8`) over bounty targets in the wild, and accumulates wins/losses (`W-L`) in the sightings list.
- Documented that auto-claiming extra rewards into `WantedDeadOrDead` requires the addon installed/enabled, and `BankaiHub` requires both the addon installed/enabled and guild membership.
- Standardized ASCII naming (`Kenshokin`, `Beri`) across folders, files, and UI.
- Rebuilt `/kk` main window with dark obsidian/gold `BackdropTemplate` styling, 5 streamlined tabs (`Board`, `Leaders`, `Blacklist`, `Settings`, `Post`), and `FULLSCREEN_DIALOG` strata with top-level confirmation dialogs.
- Fixed minimap icon to use `Interface\AddOns\Kenshokin\icon` and right-click to open Settings.
- Added always-visible compact Nearby floating frame (`UI/Nearby.lua`) with skull icons on bounty targets, `[TARGETING YOU]` alerts, persistent `List` sightings toggle, and right-click to post a bounty.
- Supported adapters: `WantedDeadOrDead`, `BankaiHub`, `HeadHunter`, `LayerSwap`, and `OpenMap`.
- Fixed `LayerSwap` detection when `LayerSwapPanel` is hidden and removed duplicate `"Layer"` prefix.
- Only bounty hunters earn Beri on confirmed combat-log kills (`PARTY_KILL`); bumped schema to `4` to purge beta leaderboard history, added `Day`/`Week`/`Month`/`All` `SCORE` sync over `KenshokinNet`, and added `Purge leaderboard` in Settings.
- Updated `Claim` to require a confirmed kill and an open mailbox, added inbox auto-payout detection (`MAIL_MATCH`), added manual `Reward Claimed` close-out for the killing hunter, removed manual `Delete`, and omitted `0g`/`0s` from currency formatting.
- Added persistent all-time Beri totals to the Leaders tab; choose **All time** or run `/kk top all`. Lifetime results depend on local saved data.
- A killing blow collects all Beri on that player and sets the score to 0. Beri-only posts are removed. Reward posts stay until Paid, or for 7 days. A verified reward still unpaid after 7 days is removed and that poster is banned. An unverified reward is removed with no ban. The board expands to show each poster and an unclaimed reward.
- Posts always go out on KenshokinNet. Settings has no switch to turn that off.
- The addon list category is PvP. The player readme covers everyday use, commands, and the beta tester request. CurseForge and WoWInterface copies of the readme and changelog stay out of version control.
- Kenshokin sends its own records as `#KK ` chat lines on the `KenshokinNet` channel, the same kind of channel BankaiHub uses for `#BH `. A click or a slash command sends up to 3 queued lines. The protocol body is capped at 251 bytes so the marked line stays within 255 characters. The addon does not send whispers, guild chat, party chat, or raid chat. `SendAddonMessage` on a custom channel stays unused because Forever does not deliver those. A claim notice is the `CLAIM` line on that channel. The 3-day reminder only queues mail.
- The composer posts gold, an item (id and count), or no reward, for 7, 14, or 30 days.
- The heat tab draws the twelve strongest cells for the current window. The board can filter verified or unverified posts and a minimum payable gold amount. Expanded rows show zone, last sighting, and expiry. List clicks stay on the row that was clicked.
- Known guilds keep per-addon flags and a last-confirmed time. A guild packet updates that time and records the addon the first time it is seen. It does not add a guild that was not listed. Adapter lines include the last packet time. The leaderboard has a Copy Discord button. Settings can cycle unverified reports through grey, show, and hide.
- `Locales/enUS.lua` supplies the window title, tab names, and slash help. `Kenshokin/.pkgmeta` packages the addon as `Kenshokin`.
- Every slash command has a control in the window. Settings shows the layer read, and buttons for sync, export, diagnostics, local client check, and vault import.
- Vendored `LibStub`, `CallbackHandler-1.0`, `LibDataBroker-1.1`, and `LibDBIcon-1.0`. The minimap button is a LibDataBroker launcher. If those libraries fail to register, the native button is used.
- Nameplate and unit tooltips add a Kenshokin line with payable gold, Beri, and the layer label when that player has an open bounty. `Bindings.xml` binds a window toggle.
- Presence messages include the local ban list. A trusted peer's bans mark that poster untrusted. `/kk ban list`, `/kk spy status`, and `/kk dispute <bountyID>` are available. `/kk phase0` prints local client facts. `docs/phase0.md` records that the two-client checks are still unmeasured.
- A target's Beri is 100 for each poster who still has a live unclaimed bounty. The same poster's later bounty adds nothing, and importing the same bounty again adds nothing. A kill banks that total and sets the score to 0.
- The board filters by faction, source, state, reward, and minimum Beri. Each target row expands into one line per post. That poster's 100 shows on their earliest open bounty.
- OpenMap draws heat on the stitched canvas. A map point goes through `WorldFromMap`, then onto the current map with `MapFromWorld`. A cell that already has continent yards uses `CanvasFromWorldPos`. Blizzard pins stay off while the stitched view is up.
- Vault import keeps a report's claim state and its original duration, capped at 30 days.
- Saved variables bind `KenshokinDB` and `KenshokinCharDB`, mirrored to `KenshokinDB` and `KenshokinCharDB`. Schema 3 drops bad report rows, records whether older data loaded, and adds a `K2:` vault string.
- Wire format is `1<A|H><TYPE>:` with `~` records, `;` fields, and base36 numbers. A channel line is `#KK ` plus that body, at most 255 characters. Addon messages are not used for Kenshokin's own records.
- Bounties support gold, item, and no-reward posts, source expiry, and the states open, claimed, paid, expired, void, declined, and dispute. The same origin id updates in place and does not credit Beri twice.
- A claim pays Beri only to that claim's hunter. Other live reports on the target stay in the score. The ledger keeps 90 days.
- Transport limits: outbox 200, 30 s duplicates, presence every 10 minutes, 500 peers, 3 channel lines per click. Catch-up records wait in that same queue. Modules: `Net/Presence.lua`, `Net/Gossip.lua`, `Net/CatchUp.lua`.
- Sightings from other players require presence, an open bounty, a fresh timestamp, and a sender who is not the target.
- HeadHunter posters use reason index, copper, and base36 times. BankaiHub posts use `id, kind, author, time, target, reward, notes` and channel is joined only when BankaiHub is absent. Wanted guild chunks are not turned into bounties unless Wanted's own decoder is loaded.
- `/kk` opens Board, Targets, Heat, Leaders, Bans, Addons, and Settings. The board can search, sort, claim, and copy a Discord block. The composer takes gold and a 7/14/30 day duration.
- The bounty popup waits out combat, collapses repeat alerts for 60 seconds, and can track, copy, or open the board.
- Layer words from this client's creatures are private on build 71037 and newer. Heat pins refresh every 10 seconds and stay off instance maps.
- Payment mail is filled only at an open mailbox. Sending mail does not mark a bounty paid. A verified reward left unpaid for 7 days is deleted and the poster is banned. Dispute pauses that clock.
- Added a minimap launcher, MIT `LICENSE`, and static tests for banking, the vault, bad packets, and HeadHunter's poster line.
- Not checked inside the WoW Forever client. `docs/phase0.md` lists each in-client question as unmeasured.
- Created the user-facing README with title `Kenshokin ( Bounty / Wanted )`, support, Discord, and Ko-fi information.
- Added the initial addon tree and TOC.
- Added `/kk` with bounty, leaderboard, and settings tabs.
- Added basic bounty records, encounter tracking, transport scaffolding, and BankaiHub text heuristic.
