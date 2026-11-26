# SABALIVE 1.0.0 (26), release notes

Built 2026-11-20 from the working tree (nothing committed yet). Version code **26**: Google Play refused 25 ("already used": the bundle built on 2026-11-12 is the one live on Play), so the baseline of these notes is **Play's live 1.0.0+25 (built 2026-11-12)**. The 1.0.0+24 APK / bundle of 2026-11-14 was only ever a test build, so what it added is listed too ("Since Play's +25, from the 14 Nov test build").

## Play Store "What's new" (English, under 500 characters)

> New: games! Play new coin games from the Games tab (Android).
> Smoother on budget phones: lighter gift effects and fewer crashes when a big gift is sent (Settings > Performance).
> Audio rooms: bigger seats, reaction emojis show in chat with your name, and the keyboard Send button works every time.
> Clearer messages and a Retry button when your internet is weak.
> Fixes for muting when you change seat, music in audio rooms, and a wrong "host removed you" message.

(7 other languages: the strings inside the app are translated; the store text needs translating by whoever owns the listing.)

## What changed since Play's +25, for players

**Games**
- New games from a new partner appear in the Games tab (New tab) with their own pictures; a first-time notice, then the game opens in a full panel. Bets are paid with your coins and winnings come back as coins. 18+ only, Android only (the iPhone has no games yet).
- The panel decides what is shown: a "Leader games" switch in Release controls and Hide / Show per game on the Games page (no new build needed to turn games on, off or hide one).

**Audio rooms**
- Seats are bigger: 52 px pictures (they were 44 px; the video column stays 36 px).
- A reaction emoji (the app's own picker) is drawn at about the size of the seat, with no dark circle behind it, and also shows in chat as "Name 😀", like a gift line. An emoji typed from the phone's keyboard stays a chat message only.
- Stepping down from your own seat no longer shows "The host removed you from your seat".
- Muting: if you mute yourself and then change seat, you stay muted (before, the microphone could come back on while the screen still said muted) and the seat grid agrees with your phone.
- CP (couple) seats: with CP seats on, a room has 10 seats in all (8 ordinary + the 2 CP seats). Add 4 stops at 8, and switching CP seats on in a bigger room lowers it to 8 (anyone on a removed seat is taken off it, like Remove 4).
- Music: the song the host plays is mixed into the microphone again on phones that use the common 48 kHz audio (it was silently dropped, so others heard nothing). The microphone must be ON; a muted microphone plays no music.

**Chat**
- In a live, the host's Send button now works while the keyboard is open (it ignored taps before; the emoji keyboard on iPhone has no send key, so it was the only way to send), and the keyboard closes after sending.
- Weak or no internet is explained in plain words (an amber bar in the live: weak / very weak / the host's internet is weak / no internet), a message that did not send shows Retry, and a gift that died on the internet is checked against your balance instead of being sent twice.

**Budget phones and crashes**
- Gift effects no longer crash many cheap phones: Android now draws with the older, steadier engine, video gift effects are released one at a time, and a phone that crashed on a video effect switches video effects off for that version (the gift still sends, with its picture / sound).
- Light mode for budget phones (automatic; Settings > Performance lets you pick Automatic / Lighter / Full quality): the heaviest gift animations show as a picture, fewer effects queue, the host camera is 540 x 960, and big gifts are not preloaded.

**VIP**
- VIP stays "coming soon" in this build, as in Play's +25 (the profile strip says so; the VIP screens cannot be reached), whatever the server says. The VIP / SVIP tabs and the new "picture is the item" benefits are inside the app and wake up when VIP is opened in a later build.

**Smaller**
- Games page icons: the nine new games have their own pictures in the app.

## Since Play's +25, from the 14 Nov test build (+24)
- **Room Effect** switch (Tools in a live): your phone stops playing the sound of gift effects (the animation still shows), useful when a microphone near the speaker re-sends the sound. Works for MP4 and SVGA gifts.
- Echo fix B (a call-style audio mode) is in the app but OFF until the server switch `rtc_call_audio_mode` turns it on.
- (VIP was opened in that test build; it is "coming soon" again in this one, exactly as in Play's +25.)
- Already in Play's +25 and not new: the forced Google Play update check (emergency off switch in the panel: Release controls, "Force Google Play updates"), MS cloud for lives, echo fix A.

## Backend and panel (already live unless said; none of it needs the new app)
- **Database (production):** `20261114120000` (VIP-only items), `20261116110000` (VIP / SVIP tier, items given to owners when added), `20261116100000`, `20261117100000`, `20261117110000` (the Leader games server API, the games list and the launch function), `20261118120000` (Leader switch ON), `20261120100000` (panel Hide / Show for Leader games, applied 2026-11-20 08:24 UTC). `20261111110000` (Stream Test) is deliberately NOT on production.
- **Edge Function:** `leader` deployed (the company's game servers call it for login, bets and missed orders; the vendor's production side was fixed on 2026-11-19 and real plays have passed).
- **Panel:** VIP products (the uploaded picture is the item, no Store picker, Create SVIP Product, Entry Effect only), Leader games switch and Games-page card (pushed 2026-11-20, commit `e459a74`).

## Things to know before this goes to Play
1. **Games are open to every Play user of this build** (Play's +25 has no code for the new partner's games, only the older ones; the server switch is ON). The 2026-11-14 game-safety items are still NOT built (a per-round stake cap, holding wins past the daily limit, a breaker), and the production game limits are loose (largest bet 10,000,000, payout multiple 100,000). The panel's Games page can tighten the limits and the "Leader games" switch turns the games off at once.
2. **Not seen on a real phone yet:** the Send-button fix, the 52 px seats, the reaction chat line, the CP seat limit, light mode, the music fix, the MP4 gift-audio fix (the corrected gift files are not uploaded). Test on a phone before the Play rollout.
3. **Built from uncommitted code** (the app repo is about 1,100 paths ahead of git): no commit, no `play-25` tag.
4. **Sideloaded APKs:** a phone that has an APK installed (any version) must uninstall it before it can take the Play version (an APK is signed with the upload key, Play re-signs with Google's key). A phone with Play's +23 is upgraded by Play.
