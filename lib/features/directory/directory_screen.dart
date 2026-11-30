import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';
import '../games/game_screens.dart';
import '../home/host_list_screen.dart';
import '../support/support_extras.dart';

class _Entry {
  const _Entry(this.title, this.route, this.icon, {this.args});

  final String title;
  final String route;
  final IconData icon;
  final Object? args;
}

/// Index of every mock screen, grouped by module — for design review.
class ScreenDirectoryScreen extends StatefulWidget {
  const ScreenDirectoryScreen({super.key});

  @override
  State<ScreenDirectoryScreen> createState() => _ScreenDirectoryScreenState();
}

class _ScreenDirectoryScreenState extends State<ScreenDirectoryScreen> {
  String _q = '';

  static const _groups = <(String, List<_Entry>)>[
    (
      'Start & Authentication',
      [
        _Entry('Splash', AppRoutes.splash, Icons.hourglass_top),
        _Entry('Onboarding', AppRoutes.onboarding, Icons.slideshow),
        _Entry('Login / Register', AppRoutes.login, Icons.login),
        _Entry('OTP Verification', AppRoutes.otp, Icons.sms_outlined),
        _Entry(
          'Forgot / Reset Password',
          AppRoutes.forgotPassword,
          Icons.lock_reset,
        ),
      ],
    ),
    (
      'Home & Discovery',
      [
        _Entry('Home (main shell)', AppRoutes.main, Icons.home),
        _Entry('Search & Explore', AppRoutes.discover, Icons.search),
        _Entry('Notifications', AppRoutes.notifications, Icons.notifications),
        _Entry('Short Videos', AppRoutes.videos, Icons.play_circle),
      ],
    ),
    (
      'Live, PK & Audio',
      [
        _Entry('Go Live setup', AppRoutes.goLive, Icons.videocam),
        _Entry(
          'Live Room (viewer)',
          AppRoutes.liveRoom,
          Icons.sensors,
          args: 'Angel Queen',
        ),
        _Entry(
          'Live Room (host)',
          AppRoutes.liveRoom,
          Icons.mic_external_on,
          args: 'HOST',
        ),
        _Entry(
          'Multi-Guest Live',
          AppRoutes.multiGuest,
          Icons.groups,
          args: 'HOST',
        ),
        _Entry('PK Battle', AppRoutes.pk, Icons.flash_on),
        _Entry('Audio Party Room', AppRoutes.audioRoom, Icons.mic),
      ],
    ),
    (
      'Chat & Social',
      [
        _Entry('Messages', AppRoutes.messages, Icons.chat_bubble),
        _Entry('Chat', AppRoutes.chat, Icons.forum, args: 'Saba Queen'),
        _Entry('Friends', AppRoutes.friends, Icons.people),
        _Entry('Family & CP', AppRoutes.family, Icons.family_restroom),
        _Entry(
          'User Profile',
          AppRoutes.userProfile,
          Icons.person_search,
          args: 'Zara Khan',
        ),
      ],
    ),
    (
      'Profile & Account',
      [
        _Entry('My Profile', AppRoutes.profile, Icons.person),
        _Entry('Edit Profile', AppRoutes.editProfile, Icons.edit),
        _Entry(
          'Levels (Charm / Wealth)',
          AppRoutes.levels,
          Icons.stacked_line_chart,
        ),
        _Entry('VIP Membership', AppRoutes.vip, Icons.workspace_premium),
      ],
    ),
    (
      'Wallet & Gifts',
      [
        _Entry(
          'Wallet & Coins',
          AppRoutes.wallet,
          Icons.account_balance_wallet,
        ),
        _Entry('Transactions', AppRoutes.transactions, Icons.receipt_long),
        _Entry('Gift Store', AppRoutes.giftStore, Icons.card_giftcard),
        _Entry('Rankings', AppRoutes.rankings, Icons.leaderboard),
      ],
    ),
    (
      'Games, Events & Rewards',
      [
        _Entry('Gaming Zone', AppRoutes.games, Icons.sports_esports),
        _Entry('Events & Rewards', AppRoutes.events, Icons.emoji_events),
        _Entry('Lucky Box', AppRoutes.luckyBox, Icons.inventory_2),
        _Entry('Daily Tasks', AppRoutes.dailyTasks, Icons.task_alt),
        _Entry('Invite & Earn', AppRoutes.invite, Icons.group_add),
      ],
    ),
    (
      'Host & Agency',
      [
        _Entry('Host Center', AppRoutes.hostCenter, Icons.mic_external_on),
        _Entry(
          'Host Verification (KYC)',
          AppRoutes.hostKyc,
          Icons.verified_user,
        ),
        _Entry('Agency Center', AppRoutes.agency, Icons.business_center),
      ],
    ),
    (
      'Settings & Support',
      [
        _Entry('Settings & Privacy', AppRoutes.settings, Icons.settings),
        _Entry('Security Center', AppRoutes.security, Icons.shield),
        _Entry('Blocked Users', AppRoutes.blocked, Icons.block),
        _Entry('Help & Support', AppRoutes.help, Icons.headset_mic),
        _Entry('Report & Feedback', AppRoutes.report, Icons.feedback),
        _Entry(
          'UI States (loading / empty / error)',
          AppRoutes.states,
          Icons.layers,
        ),
      ],
    ),
    (
      'Sub-screens: Auth & Discover',
      [
        _Entry(
          'Terms, Privacy & Guidelines',
          AppRoutes.terms,
          Icons.description,
        ),
        _Entry(
          'Nearby Hosts',
          AppRoutes.hostList,
          Icons.near_me,
          args: HostListKind.nearby,
        ),
        _Entry(
          'New Arrivals',
          AppRoutes.hostList,
          Icons.fiber_new,
          args: HostListKind.newArrivals,
        ),
        _Entry(
          'Popular Hosts',
          AppRoutes.hostList,
          Icons.workspace_premium,
          args: HostListKind.popular,
        ),
        _Entry(
          'Top Users',
          AppRoutes.hostList,
          Icons.groups,
          args: HostListKind.topUsers,
        ),
        _Entry(
          'Discover Creators',
          AppRoutes.hostList,
          Icons.auto_awesome,
          args: HostListKind.creators,
        ),
        _Entry(
          'Live Streams list',
          AppRoutes.hostList,
          Icons.videocam,
          args: HostListKind.live,
        ),
        _Entry(
          'Media Picker',
          AppRoutes.mediaPicker,
          Icons.photo_library,
          args: MediaPickerArgs(max: 3, title: 'Select photos'),
        ),
      ],
    ),
    (
      'Sub-screens: Live & PK',
      [
        _Entry('Live Settings', AppRoutes.liveSettings, Icons.tune),
        _Entry('Live Moderation', AppRoutes.liveModeration, Icons.shield),
        _Entry('Live Schedule', AppRoutes.liveSchedule, Icons.event),
        _Entry(
          'Audio Room Settings',
          AppRoutes.audioSettings,
          Icons.settings_voice,
        ),
        _Entry(
          'PK Center — Rules',
          AppRoutes.pkCenter,
          Icons.menu_book,
          args: 0,
        ),
        _Entry(
          'PK Center — Records',
          AppRoutes.pkCenter,
          Icons.bar_chart,
          args: 1,
        ),
        _Entry(
          'PK Center — Ranking',
          AppRoutes.pkCenter,
          Icons.emoji_events,
          args: 2,
        ),
        _Entry(
          'PK Center — Rewards',
          AppRoutes.pkCenter,
          Icons.card_giftcard,
          args: 3,
        ),
      ],
    ),
    (
      'Sub-screens: Chat & Profile',
      [
        _Entry(
          'Chat Info (contact)',
          AppRoutes.chatInfo,
          Icons.info,
          args: 'Saba Queen',
        ),
        _Entry(
          'Group Info',
          AppRoutes.chatInfo,
          Icons.groups,
          args: 'Clefgolive Group',
        ),
        _Entry(
          'Group Chat',
          AppRoutes.chat,
          Icons.forum,
          args: 'Clefgolive Group',
        ),
        _Entry('QR Code', AppRoutes.qrProfile, Icons.qr_code_2),
        _Entry('My Content', AppRoutes.myContent, Icons.perm_media),
        _Entry('Badges', AppRoutes.badges, Icons.military_tech),
      ],
    ),
    (
      'Sub-screens: Wallet & Games',
      [
        _Entry('Withdraw', AppRoutes.withdraw, Icons.atm),
        _Entry('Transfer Coins', AppRoutes.transfer, Icons.swap_horiz),
        _Entry('Redeem Code', AppRoutes.redeem, Icons.confirmation_number),
        _Entry('Payment Methods', AppRoutes.paymentMethods, Icons.payment),
        _Entry(
          'Game Lobby',
          AppRoutes.gameLobby,
          Icons.casino,
          args: GameArgs('Ludo', Icons.casino),
        ),
        _Entry('Game Result', AppRoutes.gameResult, Icons.emoji_events),
        _Entry('Tournament', AppRoutes.tournament, Icons.emoji_events),
      ],
    ),
    (
      'Sub-screens: Settings & Support',
      [
        _Entry(
          'Account Settings',
          AppRoutes.accountSettings,
          Icons.manage_accounts,
        ),
        _Entry(
          'Notification Settings',
          AppRoutes.notificationSettings,
          Icons.notifications_active,
        ),
        _Entry(
          'Privacy Settings',
          AppRoutes.privacySettings,
          Icons.privacy_tip,
        ),
        _Entry('About', AppRoutes.about, Icons.info),
        _Entry(
          'Verify Email',
          AppRoutes.verifyContact,
          Icons.email,
          args: 'email',
        ),
        _Entry('Change Password', AppRoutes.changePassword, Icons.password),
        _Entry('Login Activity', AppRoutes.loginActivity, Icons.devices),
        _Entry('Delete Account', AppRoutes.deleteAccount, Icons.delete_forever),
        _Entry('FAQs', AppRoutes.faq, Icons.help),
        _Entry('New Ticket', AppRoutes.newTicket, Icons.confirmation_number),
        _Entry(
          'Ticket Detail',
          AppRoutes.ticketDetail,
          Icons.chat,
          args: TicketArgs(
            'TCK-458801',
            'KYC verification status',
            'In Review',
          ),
        ),
        _Entry('User Guide', AppRoutes.userGuide, Icons.menu_book),
        _Entry('Contact Us', AppRoutes.contactSupport, Icons.headset_mic),
      ],
    ),
    (
      'Sub-screens: VIP, Host & Events',
      [
        _Entry('VIP Levels', AppRoutes.vipLevels, Icons.workspace_premium),
        _Entry('Level Rewards', AppRoutes.levelRewards, Icons.card_giftcard),
        _Entry('Host Earnings', AppRoutes.hostEarnings, Icons.paid),
        _Entry(
          'Agency Host Details',
          AppRoutes.agencyHost,
          Icons.person,
          args: 'Angel Queen',
        ),
        _Entry('Agency Reports', AppRoutes.agencyReports, Icons.insights),
        _Entry(
          'Event Detail',
          AppRoutes.eventDetail,
          Icons.emoji_events,
          args: 'Event of the Month',
        ),
        _Entry('Lucky Box Rules', AppRoutes.luckyBoxRules, Icons.gavel),
        _Entry('Referrals', AppRoutes.referrals, Icons.group_add),
        _Entry(
          'Announcement Detail',
          AppRoutes.announcement,
          Icons.campaign,
          args: MockNotification(
            'System',
            'System Notice',
            'New update is available. Enjoy new features!',
            '10 min ago',
          ),
        ),
      ],
    ),
    (
      'Sub-screens: Family & Videos',
      [
        _Entry('Family Members', AppRoutes.familyMembers, Icons.groups),
        _Entry('Create Family', AppRoutes.createFamily, Icons.family_restroom),
        _Entry('Create CP Room', AppRoutes.createCp, Icons.favorite),
        _Entry('Couple Match', AppRoutes.coupleMatch, Icons.favorite_border),
        _Entry('Upload Video', AppRoutes.uploadVideo, Icons.upload),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final total = _groups.fold<int>(0, (a, g) => a + g.$2.length);
    return AppScaffold(
      title: 'All Screens',
      titleIcon: Icons.grid_view,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonTextField(
            hint: 'Filter $total screens…',
            icon: Icons.search,
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 6),
          for (final g in _groups) ...[
            if (g.$2.any(
              (e) => _q.isEmpty || e.title.toLowerCase().contains(_q),
            )) ...[
              SectionTitle(
                g.$1,
                padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
              ),
              for (final e in g.$2.where(
                (e) => _q.isEmpty || e.title.toLowerCase().contains(_q),
              ))
                MenuRow(
                  icon: e.icon,
                  title: e.title,
                  onTap: () {
                    final auth =
                        e.route == AppRoutes.splash ||
                        e.route == AppRoutes.login ||
                        e.route == AppRoutes.onboarding;
                    if (auth) {
                      Navigator.pushNamedAndRemoveUntil(
                        context,
                        e.route,
                        (r) => false,
                      );
                    } else {
                      Navigator.pushNamed(context, e.route, arguments: e.args);
                    }
                  },
                ),
            ],
          ],
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Mock UI — placeholder data, no backend.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}
