# Moving every live to MS cloud (LiveKit), then forcing the update (owner, 2026-11-09)

Decision: "fix everything and bring it to MS cloud, get me an app bundle, shift completely from Agora to MS cloud, and force users to this update once it is reviewed."

## Why it is needed (measured on production, 2026-11-09)
* The server switch `rtc_livekit_new_lives` has been ON since 2026-11-07 20:58 UTC: 911 of 977 new video lives and 456 of 485 new audio lives (93 to 94 percent) started on MS cloud.
* On an MS cloud live the Play +18 app says "not available in this live yet" for **beauty**, **playing music** and **PK**. PK battles started per day: 33, 22, 12, 48, 36 (3 to 7 Nov) then 0 on 8 Nov.

## What an MS cloud live still lacks (Agora-only code), and the plan for each
| Feature | Where it lives today | What MS cloud needs | Status |
|---|---|---|---|
| Beauty filter | Agora `clear_vision` | the phone's own GPU filter (Android) | **BUILT** (`android/.../beauty`, `lib/services/beauty_filter.dart`); never seen on a phone |
| PK battles (audio PK and video PK) | `PkChannelSwitcher` moves everybody between Agora channels; `PkVideoStage` takes two video widgets | the same move between LiveKit ROOMS (`pk-<battleId>`); the server rule already exists in `livekit-token` (it uses `battle_access.ts`) | **BUILT 2026-11-09** (`LiveKitSession.switchRoom`, `PkChannelSwitcher.room`, host + both viewers, Go Live PK tab); unit-tested; **never tried on a phone** |
| Playing music | `LocalMusicController` uses Agora audio mixing | mix the song into the microphone track on the phone (flutter_webrtc `capturePostProcessing` hook, native Android code) | **BUILT 2026-11-09** (`MusicMixer.kt`, `LiveKitMusicEngine`); the sound maths has 13 JVM tests; **never heard on a phone** (the sheet shows the facts the mixer found) |
| Panel Live Monitor | Agora web SDK in the panel | LiveKit web client + a staff token | panel repo (a push deploys production), phase 3 |
| Funny voice, seat invites, Room Effects, Family | already "coming soon" for every live, not tied to the server | nothing | not part of this move |
| iPhone | `livekit_client` pods exist, never run on an iPhone | the iPhone app is its own track (in review) | later |

## Order of work
1. **PK on MS cloud** (app, DONE in code, needs two phones to try): `LiveKitSession.switchRoom`, a room-switching version of `PkChannelSwitcher`, the three live screens start the PK layer on MS cloud, the Go Live PK tab follows the server switch, video PK stage uses the two hosts' LiveKit pictures. No server change expected: `livekit-token` already grants a battle room to the two hosts (and to seat guests of an audio PK).
2. **Music on MS cloud** (app, Android native): a mixer that decodes the song and adds it to the outgoing microphone audio; the same sheet and controls as today.
3. **Phone test** on two Android phones (PK needs two hosts live at the same time) with the staging build, then the production-pointing APK.
4. **Bundle** (+N higher than every build so far; the last built are +22 AAB and +22 test APK).
5. **Play review, rollout to 100 percent.**
6. **Force the update**: panel -> Application Config -> Release Settings: Android "latest released" and "minimum" = the new version code (the panel refuses a minimum above the latest). Everybody below sees "Update required" over the whole app. Owner's go, only after the new build is live at 100 percent.
7. **Retire Agora**: keep the `agora-token` function and the Agora code in the app as the instant fallback (flip `rtc_livekit_new_lives` off) until MS cloud has run a few weeks; remove them later in a separate, deliberate step. Do not delete anything in the same release.

## Until the new build is out
Every phone on Play +18 (and older) still hits the three gaps above on MS cloud lives. The only quick relief is the panel switch `rtc_livekit_new_lives` OFF (new lives go back to Agora); the owner chose to wait for the new build instead.

## Risks, said plainly
* Nothing here can be heard or seen without a real Android phone: the picture filter, the music mix level (a wrong level is loud noise in a live) and the PK hand-over must be tried on phones before any upload.
* Each live is on ONE server for its whole life, so a live that is on Agora when the switch is flipped stays there.
* A forced update locks out everybody who has not updated: do it only when Play shows the new build at 100 percent.
