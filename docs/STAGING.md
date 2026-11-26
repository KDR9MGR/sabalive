# Staging: a safe copy to test on before production

Production is shared with the live Play app, so nothing risky is tried there first. Staging is a **second
Supabase project** (`sabalive-staging`, ref `gsloixbaktefwgxzjtps`, Sydney, in the same organisation) built
from the same migrations, with **fake data only**: no real users, chats or wallets.

## What exists today (built and tested)
- The whole schema (all migrations), the 7 background jobs, 3 storage buckets, realtime tables and the 6 Edge
  Functions are on staging.
- Catalog data from `supabase/seed.sql` (gifts, coin packages, badges, frames, legal pages). The alpha demo
  codes are removed.
- **Fake accounts**, all with `@staging.sabalive.test` and one shared password (`STAGING_TEST_PASSWORD` in
  `~/sabalive-secrets/staging.env`): `superadmin`, `master` (panel); `host1`-`host3`, `user1`-`user10` (app). Hosts can
  go live; hosts and users start with 50,000 coins.
- The push trigger is told to call **staging's** `send-push` (Vault secret `functions_base_url`), never production's.
- Both the production health check and the 12-step Play-app smoke test pass on it.
- Production is not touched by any of this: staging commands use their own link folder
  (`~/.sabalive-staging-workdir`), never `supabase/.temp` (which stays linked to production).

## Daily use
| To do | Command (from `sabalive/`) |
|---|---|
| See which migrations staging lacks | `scripts/staging/db_push.sh` |
| Apply them to staging | `scripts/staging/db_push.sh --apply` |
| Re-run setup (functions, secrets, fake accounts): safe to repeat | `scripts/staging/bootstrap.sh` |
| Check staging (health + 12-step smoke) | `scripts/staging/check.sh` |
| Check the newest features as real roles (send to All, instant leave, Lucky Box pull back, grants; all rolled back) | `scripts/staging/verify_new_features.sh` |
| Check the SUD games database side as real roles (switches, panel list, launch rules, coin rules; all rolled back) | `scripts/staging/verify_sud_games.sh` |
| Check the monthly diamond reset as real roles (who may press, amounts per wallet, once-only, undo; all rolled back) | `scripts/staging/verify_diamond_reset.sh` |
| Check Send to All with the sender (v3) and the reset_diamonds permission as real roles (all rolled back) | `scripts/staging/verify_quick_fixes.sh` |
| Check the CP (couple) seats of an audio room as real roles (all rolled back) | `scripts/staging/verify_cp_seats.sh` |
| Check the VIP products through the panel's and the app's real REST calls as the fake Master and a fake user (creates one 1-coin test product, buys it, deletes it) | `scripts/staging/verify_vip_products.sh` |
| Check "a VIP benefit uses its own picture" (Store item status vip_only) through the panel's and the app's real REST calls as the fake Master / host / user (creates a 1-coin test product, buys it, joins a throw-away live, removes everything) | `scripts/staging/verify_vip_picture.sh` |
| Deploy the LiveKit token function to staging / set its secrets from `~/sabalive-secrets/livekit-staging.env` / ask it what it needs | `scripts/staging/livekit_setup.sh --deploy` / `--secrets` / `--check` |
| Check MS cloud rooms with real requests (a livekit room, the host's / a viewer's / a seat holder's token, the MS cloud server accepting them; creates and removes one test room) | `scripts/staging/verify_livekit_rooms.sh` |
| Build a staging APK (orange STAGING ribbon) | `scripts/staging/build_apk.sh` |
| Run the app on a connected phone against staging, with hot reload (a plain `flutter run` is PRODUCTION) | `scripts/staging/run_app.sh` |
| Fire one real big game win on staging so the notification strip shows on a phone inside a live room (default 5,000 coins; 4999 = nothing) | `scripts/staging/fire_game_win_notice.sh [coins]` |
| Fire one real big gift on staging (a throw-away room, the real `send_gift_v2`) so the strip shows on Home / in a room (default 5,000 coins; below = nothing) | `scripts/staging/fire_gift_notice.sh [coins]` |
| Check the shared live hearts as real roles (a throw-away room: two people's hearts add up, the cap, an ended live) | `scripts/staging/verify_live_hearts.sh` |
| Run the panel against staging | `cd ../sabaliveadmin && npm run dev:staging` (uses `.env.staging.local`, git-ignored) |
| Back up staging | `SUPABASE_WORKDIR=~/.sabalive-staging-workdir SABALIVE_BACKUP_DIR=~/sabalive-backups/staging scripts/prod/backup.sh` |

The app refuses to start if a staging build points at production, and the panel does the same in staging mode.
A Play build never uses any of this: `scripts/release/build_play_bundle.sh` refuses staging flags and checks that the
finished bundle only contains the production address.

## Still to do by you (your accounts)
1. **Agora (for live video on staging).** Create a SEPARATE project in the Agora console (free 10,000 minutes) so testing
   never spends production's. Then
   `supabase secrets set AGORA_APP_ID=... AGORA_APP_CERTIFICATE=... --project-ref gsloixbaktefwgxzjtps`
   and add `STAGING_AGORA_APP_ID=...` to `~/sabalive-secrets/staging.env`. Until then staging's `agora-token` answers
   "Agora credentials are not configured" and no live video can start.
2. **Push notifications (optional).** Staging's `send-push` is deployed and safe; without `FCM_SERVICE_ACCOUNT_JSON` it
   skips sending. To test pushes, add a service account for a Firebase project and an Android app for the staging build.
3. **Auth settings** (Supabase dashboard, staging project > Authentication): turn "Confirm email" OFF if you want to test
   sign-up in the app (the fake accounts are already confirmed), and add the redirect URL `com.sabalive.in://login-callback/`.
   Google/Apple sign-in on staging needs its own provider setup; email login works without it.
4. **Panel on Vercel (optional).** A Preview deployment of a short-lived branch (there is no long-lived `develop` any more) can use staging if you set the
   `VITE_SUPABASE_URL` / `VITE_SUPABASE_ANON_KEY` values for the **Preview** environment only (never Production) in the Vercel
   project. `vercel.json` routes deep links only on `admin.sabalive.in`, so previews need a host rule first.

## Rules
- Staging has no real users or traffic. It proves a change WORKS; it cannot prove how it behaves under load or with old
  Play builds. Keep the additive-only rule (see `DEPLOY_CHECKLIST.md`) and run `scripts/prod/smoke_play_app.sh` after
  every production push.
- Never copy a production backup into staging: it contains real people's data.
- A free project **pauses after 7 days without activity**; unpause it in the dashboard before testing.
- Staging shares the organisation's quotas (egress, etc.) with production. Staging traffic is small, but the organisation
  is already over its free egress quota, so keep media-heavy testing short.
- The staging APK has the same package name as the Play app: install it on a phone without the Play version (or uninstall
  that first). A separate package id (an Android flavor) is a planned follow-up.
