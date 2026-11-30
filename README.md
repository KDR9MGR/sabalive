# Clefgolive — mock user app

Flutter mock UI for the **Clefgolive** live-streaming / social-entertainment
app (Android first). Every screen runs on **placeholder data with no backend**;
controls that would call a server show a "mock" message instead.

Visual language follows the client UI reference: **Royal Black** surfaces,
**Emerald Green** highlights and **Metallic Gold** accents (see
`lib/core/theme/app_colors.dart`).

## Run

```powershell
flutter pub get
flutter run                 # Android device / emulator
flutter run -d chrome       # quick preview (renders in a phone-width column)
flutter test                # renders every screen at 360 / 390 / 412 px wide
```

## Screens (88 routes — `lib/core/routes.dart`)

Every main screen has its own sub-screens; no control is left as a dead end
(the only disabled button is "Claim Now" in Lucky Box until a box opens).

| Module | Main screens | Sub-screens |
| --- | --- | --- |
| Start & auth | Splash, Onboarding, Login / Register, OTP, Forgot password | Terms / Privacy / Guidelines |
| Home & discovery | Home, Search & Explore, Notifications, Short videos | Nearby / New / Popular / Top users / Creators / Live lists, Announcement detail, Upload video |
| Live | Go Live setup, Live room (viewer + host), Multi-guest, PK battle, Audio party room, Gift sheet | Live settings, Moderation (audience, bans, chat filters), Live schedule, Audio room settings, PK Center (rules / records / ranking / rewards), Audience & top gifters, Effects, Share sheet, Friend picker |
| Social | Messages, Chat, Friends, Family & CP, User profile | Chat info / group info (images, voice notes), Family members, Create family, Create CP room, Couple match |
| Account | My profile, Edit profile, Levels, VIP | QR code & scan, My content, Badges, Level rewards, VIP levels / benefits / history, Media picker |
| Wallet | Wallet & coins, Transactions, Gift store, Rankings | Withdraw, Transfer, Redeem code, Payment methods |
| Play & rewards | Gaming zone, Events, Lucky Box, Daily tasks, Invite & earn | Game lobby → mini game → result, Tournament, Event detail, Lucky Box rules, Referrals |
| Host | Host center, Host verification (KYC), Agency center | Host earnings / records / targets, Agency host details, Agency reports |
| Settings & support | Settings, Security, Blocked users, Help & support, Report & feedback | Account, Notifications, Privacy, About, Verify email, Change password, Login activity, Delete account, FAQs, New ticket, Ticket detail, User guide, Contact us |
| Design review | **All screens** directory, **UI states** | — |

Open **All screens** from the login page ("Preview all screens") or from
Settings to jump to any screen, including every sub-screen.

## Mock sign-in

While this is a mock build, **login, register, OTP and password reset accept
anything — even empty fields** (`kMockFreeLogin` in `lib/core/config.dart`).
The social sign-in buttons and "Continue as Guest" also go straight in. Set the
flag to `false` to bring the field validation back.

## What works in the mock

Navigation, tabs, toggles, follow / like, chat send, form validation, the
permission flow, seat requests in the audio room, PK timer, Lucky Box
countdown, payment / KYC / upload result states, empty states, and
confirmation dialogs. Nothing is persisted.

## Not built / still to confirm

The requirements document marks several items **Pending Confirmation**. The
mock shows them with placeholder values and an on-screen note — they are not
final rules:

- PK scoring, timer and winner / tie rules
- Leaderboard categories, periods, score metric, reset time, tie-breaker
- Charm / wealth level formulas and thresholds
- Lucky Box cadence (3 min / 5 min), prize pool, odds, claim limits, board contents
- Free vs paid emoji reactions; wallet model; withdrawals / payouts
- KYC fields and retention; host / agency commission and payouts
- 2FA and scheduled live (roadmap, shown as such)

Admin / Super Admin panels are separate deliverables and are not part of this
user app. Games listed are neutral casual placeholders (no real-money games).

## Branding & Android identity

- Application ID: `com.kdrtech.clefgolive` (`android/app/build.gradle.kts`; the
  Kotlin package is `com.kdrtech.clefgolive`). iOS / macOS bundle IDs are
  unchanged (`com.example.elf`) because the baseline is Android-only.
- Launcher icon: adaptive icon (royal-black background + crown / play
  medallion mark) in `android/app/src/main/res/mipmap-*`, drawn from the same
  mark as `lib/core/widgets/brand.dart`. A 1024 px master and a 512 px Play
  Store icon are in `assets/brand/`. **These are placeholders — replace them
  with the client's approved logo files when supplied.**
- Native launch screen is Royal Black (`res/values/colors.xml`).

## Structure

```
lib/
  core/        theme, routes, mock data, shared widgets (neon cards, buttons, nav…)
  features/    one folder per module (auth, home, live, chat, wallet, …)
test/          boot test + per-screen render test at three phone sizes
```
