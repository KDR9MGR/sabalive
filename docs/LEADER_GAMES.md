# Leader games (a third game provider): the server API we give them

Status (2026-11-17): **the server API (2026-11-16) and the app side (2026-11-17) are built and proven on STAGING. Since 2026-11-18 the database part is ALSO on PRODUCTION (migrations 20261116100000, 20261117100000, 20261117110000 and the 9 games of their production list, switch `leader_games_enabled` OFF); the switch is ON, the `leader` function is deployed and its production key is set (2026-11-18); the vendor configured their production side on 2026-11-19 (address and key; first they were still calling our STAGING server with the test key, see sabalive/CLAUDE.md), a made-up player's login now passes the signature; a real player's login and a bet are not yet seen.** Their document: https://docs.leadercc.com/web/#/663362711/135425924
(Technical docking > Server). They asked for five things: ① query user information, ② update game currency, ③ top-up orders, ④ a domain name, ⑤ a test uid, token and key.
The app side is described in "The app" below (a plain WebView on their game address, no SDK of theirs).

## How it works
Their game servers call OUR server (never the phones): `POST` with `Content-Type: application/json`, every answer is HTTP 200 `{ "errorCode": 0, "data": {...} }` (`errorCode` 0 = success;
a problem is `{ "errorCode": n, "message": "..." }`). Edge Function `leader`, deployed with `--no-verify-jwt` because it checks everything itself.

| Their name | Route | Moves coins? | Signature (md5, lower-case hex, key appended) |
|---|---|---|---|
| ① Get user information | `POST <base>/login` | no | `gameId + uid + token + roomId + key` |
| ② Update game currency | `POST <base>/update_coin` | **yes** (type 1 consume = a bet, 2 obtain = a win) | `orderId + gameId + roundId + uid + coin + type + rewardType + token + winId + roomId + key` |
| ③ Top-up (supplementary) orders | `POST <base>/supply_order` | **no, only logged** (their own advice: "store the records ... return us the success") | `orderId + gameId + roundId + uid + coin + rewardType + winId + roomId + key` |

`<base>` is `https://<project-ref>.supabase.co/functions/v1/leader` (④ the "domain name"). Staging: project `gsloixbaktefwgxzjtps`; production would be `sfehzhtqtpuobnrvzvzp`.
A missing optional field counts as an empty string in the signature. Their text and their NodeJS sample differ by one field (the sample also signs `roomId` in update_coin / supply_order): both forms are accepted (they are the same string when `roomId` is empty).
The key never travels. Error codes are theirs: 4000 timeout / try again, 4004 not enough game coins, 4005 parameter or rule refusal, 10001 token missing or expired, 10002 account risk control (a limit, a paused game, a ghost),
10003 repeated order (answered with `data.coin` too), 10004 signature error.

## Rules (the SUD ones: `leader_apply_coin` copies `sud_apply_score`)
- A player is known to them by `game_players.game_uid` (a number from 10001, the same one Tulasi uses), never by the account's uuid. The token proves it is that player: `leader_sessions` keeps only the SHA-256 of it.
- Exactly once per `orderId` (`game_transactions.transaction_id = 'leader:<orderId>'`); a repeat is 10003 and moves nothing. The wallet row is locked while it changes.
- A bet needs the coins, obeys `game_config.max_bet` and the daily loss / win limits; a win needs a bet on the same game in the last 6 hours and may not exceed `max_payout_multiple` x those bets; a refusal is kept as `rejected` for a human and moves no coins.
- A win is still paid while games are paused (a stake must not be lost because a switch was flipped mid-round); a bet is refused (10002).
- **Only `rewardType` 2 wins are paid.** Their piggy-bank / leaderboard / newcomer rewards (3 to 6) are not agreed with them: they are refused (4005) and kept as `rejected`. A consume (type 1) ignores `rewardType` (their own example sends 1).
- `supply_order` writes to `leader_supply_orders` (status `logged`) and answers success with the CURRENT balance; nothing is credited. A person reads the table and reissues by hand if it is right (no panel page yet). An order `update_coin` already handled is a repeat.
- Ledger kinds are `game_bet` / `game_win` with the note `leader:<game id>`; the audit row's `game_id` is `leader:<game id>` (a plain number would be read by the win-notice trigger as a Tulasi game id).
- Every call is logged in `leader_events` for 14 days (never the token or the signature).
- Switch: `app_config.feature_flags.leader_games_enabled` (default OFF) AND the master `games_enabled`. There is no panel toggle yet (set it with SQL / a migration).

## Files
| Part | Files |
|---|---|
| Database (additive) | `supabase/migrations/20261116100000_leader_games_api.sql`, rollback `supabase/rollbacks/20261116100000_down.sql` |
| Edge Function | `supabase/functions/leader/` (`protocol.ts` pure logic, `index.ts`, `env.ts`), tests `protocol.test.ts` (27, `scripts/test_functions.sh`) |
| SQL tests | `scripts/db/tests/leader_api_test.sql`, `leader_api_rollback_test.sql` (scratch Postgres: `scripts/db/replay_migrations.sh <file>`) |
| Staging | `scripts/staging/leader_setup.sh` (key, test player, token, deploy), `scripts/staging/verify_leader_api.sh` (22 live checks) |

## Test environment for them (staging, fake data)
`scripts/staging/leader_setup.sh` makes the key and a test token (valid 90 days) for the fake account user6 and keeps them ONLY in `~/sabalive-secrets/leader-staging.env` (mode 600). The text to send them is built from that file.
The staging key is NOT the production key: production gets its own random key, set by the owner as the secret `LEADER_API_KEY` (never in chat or git).

## To go to production (each step needs the owner's word; nothing was done)
1. `scripts/prod/promote_step.sh 20261116100000` (additive: new tables and functions only; backup first as usual).
2. The owner sets the secret `LEADER_API_KEY` (a NEW random value, 16+ characters) on production, then `supabase functions deploy leader --no-verify-jwt`.
3. Give them the production base URL and a production test uid / token (a test account on production: ask first). Keep `leader_games_enabled` OFF until a game is really wired into the app.
4. Before real money flows through ANY provider: the game-safety items from the 2026-11-14 incident are still open (a per-round stake cap, holding wins past the daily limit, an automatic breaker): see `docs/` / HANDOFF.

## The app (2026-11-17, staging only; migration `20261117110000_leader_app_launch`, rollback `supabase/rollbacks/20261117110000_down.sql`)
How a game is opened (their "Interface Definition" and "Appendix 3: Flutter WebView" pages; their own Flutter SDK `quantum_nexus_sdk` needs an appId / appKey they have not given us and is NOT used): a WebView on the game's address from their list
(`hd_url`, else `half_url`, else `full_url`; HD is a 750 x 1044 panel, half a square, full the biggest panel) plus `uid` (the player's game uid), `token` (made for this launch), `lang` (their code, see below) and `roomid` ("0": no room).
The page calls the app through three JavaScript channels: **`pay`** (too few coins: the coin shop opens ABOVE the game and, when it closes, the app calls the page's `updateCoin()`), **`closeGame`** (closes the panel) and **`loadComplete`** (ends the slow-load watch).
- **The list**: table `leader_games` (id from 2,000,000, one row per game of their list, `hidden` / `status` / `sort_order` / `image_url` / `uses_coins` are ours). Filled by `scripts/staging/leader_sync_games.sh [list address]` (refuses an address that is not https on leadercc.com / quantum-nexus.net / cloudfront.net;
  refreshes names and addresses, never touches what is ours, prints a game that is no longer in their list). Their list has NO pictures: a tile shows the controller icon and the name until the panel can set `image_url` (no panel page for Leader yet).
- **The launch**: RPC `leader_start_game()` (signed-in players only) = `leader_issue_token` for `auth.uid()` (not a ghost, 18+, `games_enabled` AND `leader_games_enabled` on), keeps only the player's newest 6 tokens, answers `{ok, token, uid}` or `{ok: false, msg}`.
- **The app**: `MerchantGame` with `provider: leader` (`isLeader`, `LeaderUrls`), `GamesRepository._leaderGames()` / `start()`, `GamesStore` shows them only while `leader_games_enabled` is on (the panel's flag, default OFF), they are in the **New** tab with SUD's; `lib/features/games/leader_launch.dart` (pure rules: domains, address, language, modes, `LeaderBridge`),
  `leader_game_screen.dart` (the WebView panel). The first-time notice is the same one, without the sentence about adjusted outcomes (that is Tulasi's own). No provider is named in the app. `recordPlay` skips them (the play log does not know their ids).
- **Language**: the app's language is sent as their code (hi -> hi-IN, en -> en-US, bn -> bn-BD, ne -> ne-NP, ur -> ur-PK, ar -> ar-EG, fil -> tl-PH, Brazilian Portuguese -> pt-PT, the nearest they have; anything unlisted -> en-US). The page reads `lang` from its address, so when the app's language
  changes while a game is open the game is opened again (`didChangeDependencies`).
- **Safety**: the top page may only be a company https domain (a frame inside it any https address); the address must be https on a company domain or the game is refused before a panel opens; the token never goes anywhere else and is never logged.
- **Not done**: a panel page (hide / order / pictures), the iOS rules, a per-round stake cap and the other 2026-11-14 game-safety items (still open for EVERY provider), their "Hosting Mode".
- **Their test games (2026-11-17, see HANDOFF)**: our login answers success for every game that calls it, but 6 of the 8 test games show "[4000] Internet connection error" inside THEIR stack (`proxy joinRoom error 4000`), Dragon Tiger II never calls us, and Teen Patti loads but fetches `http://111.230.9.55:8080/...` over plain HTTP (mixed content, blocked in a WebView too). The games also send `gameId` = their list id + 1.
- **Tests**: `test/leader_games_test.dart` (24), `test/leader_game_screen_test.dart` (9, the screen with a stand-in WebView: the address, deposit -> shop -> `updateCoin()`, exit, language change, foreign pages refused, retry / slow load), `scripts/db/tests/leader_app_launch_test.sql` + `_rollback_test.sql`,
  `scripts/staging/verify_leader_app.sh` (the real REST calls as the fake player user6, 12 checks). Staging APK: `scripts/staging/build_apk.sh`.

## The panel and "coming soon" in Play builds (owner, 2026-11-20; BUILT, NOT ON PRODUCTION YET, nothing committed)
- **Panel** (`sabaliveadmin`): Application Config -> Release controls has the switch **"Leader games"** (`leader_games_enabled`, default off; needs Games on as well), and the Games page has a **"Leader games"** card
  (badges for the two switches, a table of `leader_games`, row action Hide / Show in the app; no add / edit / delete: the list comes from the company's list through the sync script). Migration
  `20261120100000_leader_games_panel` (function `admin_set_leader_games_hidden(ids, hidden)`, Master and above, audit-logged), rollback `supabase/rollbacks/20261120100000_down.sql`, SQL test
  `scripts/db/tests/leader_games_panel_test.sql` (replay ALL_OK). Until the migration is on production, the card's Hide / Show says "needs the database update" (the panel deploys on push, the database does not).
- **App**: like VIP, a build define decides, NOT the server switch: `FeatureFlags.leaderComingSoon` = `LEADER_COMING_SOON` (`scripts/release/build_play_bundle.sh` passes `true` for the Play bundle and `false` for `--apk`; no define = the switch
  decides). A "coming soon" build lists and opens NO Leader game (`GamesStore.games`, and `GamesRepository._leaderGames()` does not even read the table) whatever `leader_games_enabled` says, and the Games tab shows a
  "More games are coming soon" note (translated into the 7 languages). So the server switch can stay ON for the testers' APKs while Play users wait. A Play bundle built before this (the 2026-11-14 one) has no Leader code at all.
  **Changed the same day (owner: "games are working in this build and can be taken care of via panel and backend"): the +25 Play bundle is built with `LEADER_COMING_SOON=false`, so the games are OPEN in Play and the panel's switch / Hide-Show and the server are the only controls.** The define and the note stay in the code for a later bundle that should hold them back.

## Not done / open
- The panel can still not set a Leader game's order or picture (hide / show and the ON / OFF switch are done, see below), the iOS rules.
- Their optional IP whitelist (we accept any caller that has the key) and their "Hosting Mode" (we implement the real-time mode only).
- A panel page for `leader_supply_orders` and a way to reissue one.
- A custom domain (a Supabase paid add-on): the supabase.co address is what exists today.
