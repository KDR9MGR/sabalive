# iPhone core-only build (owner, 2026-11-08)

> **STATUS: ROLLED BACK on 2026-11-08 (the owner's decision).** `iosCoreOnlySwitch` is `false`, so the iPhone app is the full app as before; everything below is dormant code. To use it again: `scripts/release/ios_core_only.sh on`, then build iOS. (Because the switch is off, the one visible difference from the Nov 7 iPhone app is the VIP strip, which is open on every platform since the owner took "coming soon" off it.)

Apple's review had the iPhone app for 50+ days. The owner's decision: **on iOS the app is only audio lives, video lives and PK battles, with what they need. Everything else is hidden, and nothing says "coming soon".** Android is not touched (the Play app is the same with the switch on or off).

## The switch and the quick rollback

One line in `lib/config/feature_flags.dart`:

```dart
static const bool iosCoreOnlySwitch = true;
```

* `true`  = the iPhone app is core-only.
* `false` = the iPhone app is **exactly what it was before this change**. Every gate is `... && !iosCoreOnly` (or `FeatureFlags.iosCoreOnly` in an `if`), nothing else was changed; `test/ios_core_only_test.dart` ("QUICK ROLLBACK") holds that.

Roll back in one command, then build iOS again (raise the iOS build number in Xcode first: `CURRENT_PROJECT_VERSION` of the Runner target; the iOS version is its own number, see `CLAUDE.md`):

```bash
scripts/release/ios_core_only.sh off      # rollback
scripts/release/ios_core_only.sh status   # what is it now?
scripts/release/ios_core_only.sh on       # core-only again
```

The script edits that one line and nothing else (no build, no commit, no server). Once the change is committed, `git revert <that commit>` is the other way back.

It is a **build-time** switch on purpose: what Apple reviews is what the phone does, with no hidden server toggle that changes the app after review.

## What an iPhone user has

* Sign in (email), profile completion (date of birth + country), permissions.
* Bottom bar: **Home, Live, Profile** (Messages and Rankings are gone).
* Home and Live lists: audio, video and PK lives, search, notifications, banners.
* Go Live: Video and Audio, and the **PK tab only when the server has PK on** (`pk_battles`; production has it ON, and `pk_video` ON). With PK off the tab and the "Video PK (soon)" chip are not drawn.
* In a room: watch / listen, seats, chat, hearts, gifts (the gift sheet shows the balance; no top-up), follow, share, notifications, music (host), Invite PK / Random PK (when PK is on), report / block.
* Profile: photo, name, followers / following / fans, Edit Profile, and the menu: **Blocked Users, Feedback, Notifications, Language, Privacy & Safety, Help & Support, Settings**.
* Settings: account and security, linked accounts, blocked users, preferences, support chat, feedback, help, terms, privacy, about, **delete account**.
* Big-gift strips (a gift of 5,000 coins or more) still show on Home and in rooms.

## What is hidden on the iPhone

| Hidden | How |
|---|---|
| Messages tab, "Message" button on a profile, Inbox tile in rooms, new group | `directMessagesVisible` + `AppNav.chat / chatWith / newGroup` |
| Rankings tab and the two trophy buttons (Home, Live) | `rankingsVisible`, `visibleTabs()` |
| Wallet strip on Profile, "Wallet & Earnings", "Coin Bag" tiles in rooms, Identity Verification and Wallet rows in Settings | `walletEntriesVisible` |
| Creator Dashboard, Store, My Level, My Bag, Frames, Apply for Agency, Badges, Invite a Friend, Profile Visitors | Profile menu + `AppNav` second lock |
| VIP strip and VIP screens | `vipStripVisible` |
| Room Effects, Family (were "coming soon"), Funny voice, Invite someone on a seat, Games tab / tools / strip, Buy Coins, coin sellers | already hidden on iOS since the Oct 27 review rules |
| Room skin tool (skins come from the Store) | `!iosCoreOnly` in the host tools |
| Game-win strips (no games on iPhone) | `gameWinStripsVisible`: the feed does not even listen |
| "PK Battles are coming soon" / "Video PK (soon)" | `pkTabVisible`, `pkVideoChipVisible` |

**Second lock:** `AppNav` itself refuses to open the wallet, store, bag, frames, VIP, games, levels, badges, agency, invites, visitors, coin sellers, dashboard, identity check and private chat on a core-only iPhone. A tap that was missed above, a notification or an old link opens nothing instead of a hidden screen.

The tab indexes (Home 0, Messages 1, Live 2, Rankings 3, Profile 4) never change, the hidden tabs are simply not built (no reads, no Realtime) and not drawn.

## Bring one thing back alone

Everything is in `FeatureFlags` (`lib/config/feature_flags.dart`): change the getter you want (for example `directMessagesVisible => true`) and, if it is a screen, the matching `AppNav` line. Keep "no coming soon" in mind: only bring back something that is really built.

## Open points (not done here)

* The public site's invite page (`sabaliveadmin/landing`, `/invite/<code>`) tells an iPhone that "the iPhone app is coming soon" until `STORE_LINKS.ios` in `landing/src/lib/site.js` is set. That is the site, not the app, and the panel repo deploys to production on a push: set the App Store link there when the app is live.
* Promo banners on Home are admin content (the panel): keep them free of "coming soon" images while the iPhone app is in review.
* MS cloud (LiveKit) is on for new lives on production; an iPhone joins those rooms through `livekit_client`, which has **not been run on a real iPhone**. PK battles are Agora-only.
* The iOS build itself (version bump in Xcode, archive, upload, App Store Connect notes) is the owner's step.
