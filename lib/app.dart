import 'package:flutter/material.dart';

import 'core/routes.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_scaffold.dart';
import 'core/widgets/states.dart';
import 'features/auth/forgot_password_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auth/onboarding_screen.dart';
import 'features/auth/otp_screen.dart';
import 'features/auth/splash_screen.dart';
import 'features/chat/chat_screen.dart';
import 'features/chat/friends_screen.dart';
import 'features/chat/messages_screen.dart';
import 'features/home/discover_screen.dart';
import 'features/directory/directory_screen.dart';
import 'features/directory/states_screen.dart';
import 'features/events/events_screen.dart';
import 'features/events/lucky_box_screen.dart';
import 'features/events/tasks_invite_screens.dart';
import 'features/games/games_screen.dart';
import 'features/host/agency_screen.dart';
import 'features/host/host_center_screen.dart';
import 'features/host/host_kyc_screen.dart';
import 'features/live/audio_room_screen.dart';
import 'features/live/go_live_screen.dart';
import 'features/live/live_room_screen.dart';
import 'features/live/multi_guest_screen.dart';
import 'features/live/pk_screen.dart';
import 'features/profile/edit_profile_screen.dart';
import 'features/profile/profile_screen.dart';
import 'features/profile/user_profile_screen.dart';
import 'features/notifications/notifications_screen.dart';
import 'features/settings/security_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/social/family_screen.dart';
import 'features/support/help_screen.dart';
import 'features/support/report_screen.dart';
import 'features/videos/videos_screen.dart';
import 'features/vip/levels_screen.dart';
import 'features/vip/vip_screen.dart';
import 'features/wallet/gift_store_screen.dart';
import 'features/wallet/rankings_screen.dart';
import 'features/wallet/transactions_screen.dart';
import 'features/wallet/wallet_screen.dart';
import 'features/auth/terms_screen.dart';
import 'features/chat/chat_info_screen.dart';
import 'features/common/media_picker_screen.dart';
import 'features/events/events_extras.dart';
import 'features/games/game_screens.dart';
import 'features/home/host_list_screen.dart';
import 'features/host/host_extras.dart';
import 'features/live/live_extras_screens.dart';
import 'features/live/pk_center_screen.dart';
import 'features/profile/profile_extras.dart';
import 'features/settings/settings_extras.dart';
import 'features/social/family_extras.dart';
import 'features/support/support_extras.dart';
import 'features/videos/upload_video_screen.dart';
import 'features/vip/vip_extras.dart';
import 'features/wallet/wallet_extras.dart';
import 'features/shell/main_shell.dart';

/// Route table for every screen. Names live in [AppRoutes].
final Map<String, WidgetBuilder> appRoutes = {
  AppRoutes.splash: (_) => const SplashScreen(),
  AppRoutes.onboarding: (_) => const OnboardingScreen(),
  AppRoutes.login: (_) => const LoginScreen(),
  AppRoutes.otp: (_) => const OtpScreen(),
  AppRoutes.forgotPassword: (_) => const ForgotPasswordScreen(),
  AppRoutes.main: (_) => const MainShell(),
  AppRoutes.discover: (_) => const DiscoverScreen(),
  AppRoutes.profile: (_) => const ProfileScreen(),
  AppRoutes.editProfile: (_) => const EditProfileScreen(),
  AppRoutes.userProfile: (_) => const UserProfileScreen(),
  AppRoutes.goLive: (_) => const GoLiveScreen(),
  AppRoutes.liveRoom: (_) => const LiveRoomScreen(),
  AppRoutes.multiGuest: (_) => const MultiGuestScreen(),
  AppRoutes.pk: (_) => const PkScreen(),
  AppRoutes.audioRoom: (_) => const AudioRoomScreen(),
  AppRoutes.messages: (_) => const MessagesScreen(),
  AppRoutes.chat: (_) => const ChatScreen(),
  AppRoutes.friends: (_) => const FriendsScreen(),
  AppRoutes.notifications: (_) => const NotificationsScreen(),
  AppRoutes.wallet: (_) => const WalletScreen(),
  AppRoutes.transactions: (_) => const TransactionsScreen(),
  AppRoutes.giftStore: (_) => const GiftStoreScreen(),
  AppRoutes.rankings: (_) => const RankingsScreen(),
  AppRoutes.games: (_) => const GamesScreen(),
  AppRoutes.settings: (_) => const SettingsScreen(),
  AppRoutes.security: (_) => const SecurityScreen(),
  AppRoutes.blocked: (_) => const BlockedUsersScreen(),
  AppRoutes.help: (_) => const HelpScreen(),
  AppRoutes.report: (_) => const ReportScreen(),
  AppRoutes.vip: (_) => const VipScreen(),
  AppRoutes.levels: (_) => const LevelsScreen(),
  AppRoutes.hostCenter: (_) => const HostCenterScreen(),
  AppRoutes.hostKyc: (_) => const HostKycScreen(),
  AppRoutes.agency: (_) => const AgencyScreen(),
  AppRoutes.events: (_) => const EventsScreen(),
  AppRoutes.luckyBox: (_) => const LuckyBoxScreen(),
  AppRoutes.dailyTasks: (_) => const DailyTasksScreen(),
  AppRoutes.invite: (_) => const InviteScreen(),
  AppRoutes.family: (_) => const FamilyScreen(),
  AppRoutes.videos: (_) => const VideosScreen(),
  AppRoutes.directory: (_) => const ScreenDirectoryScreen(),
  AppRoutes.states: (_) => const StatesScreen(),
  // Sub-screens
  AppRoutes.terms: (_) => const TermsScreen(),
  AppRoutes.hostList: (_) => const HostListScreen(),
  AppRoutes.liveSettings: (_) => const LiveSettingsScreen(),
  AppRoutes.liveModeration: (_) => const LiveModerationScreen(),
  AppRoutes.liveSchedule: (_) => const LiveScheduleScreen(),
  AppRoutes.audioSettings: (_) => const AudioRoomSettingsScreen(),
  AppRoutes.pkCenter: (_) => const PkCenterScreen(),
  AppRoutes.chatInfo: (_) => const ChatInfoScreen(),
  AppRoutes.mediaPicker: (_) => const MediaPickerScreen(),
  AppRoutes.withdraw: (_) => const WithdrawScreen(),
  AppRoutes.transfer: (_) => const TransferScreen(),
  AppRoutes.redeem: (_) => const RedeemScreen(),
  AppRoutes.paymentMethods: (_) => const PaymentMethodsScreen(),
  AppRoutes.qrProfile: (_) => const QrProfileScreen(),
  AppRoutes.myContent: (_) => const MyContentScreen(),
  AppRoutes.badges: (_) => const BadgesScreen(),
  AppRoutes.gameLobby: (_) => const GameLobbyScreen(),
  AppRoutes.gameResult: (_) => const GameResultScreen(),
  AppRoutes.tournament: (_) => const TournamentScreen(),
  AppRoutes.accountSettings: (_) => const AccountSettingsScreen(),
  AppRoutes.notificationSettings: (_) => const NotificationSettingsScreen(),
  AppRoutes.privacySettings: (_) => const PrivacySettingsScreen(),
  AppRoutes.about: (_) => const AboutScreen(),
  AppRoutes.verifyContact: (_) => const VerifyContactScreen(),
  AppRoutes.changePassword: (_) => const ChangePasswordScreen(),
  AppRoutes.loginActivity: (_) => const LoginActivityScreen(),
  AppRoutes.deleteAccount: (_) => const DeleteAccountScreen(),
  AppRoutes.faq: (_) => const FaqScreen(),
  AppRoutes.newTicket: (_) => const NewTicketScreen(),
  AppRoutes.ticketDetail: (_) => const TicketDetailScreen(),
  AppRoutes.userGuide: (_) => const UserGuideScreen(),
  AppRoutes.contactSupport: (_) => const ContactSupportScreen(),
  AppRoutes.vipLevels: (_) => const VipLevelsScreen(),
  AppRoutes.levelRewards: (_) => const LevelRewardsScreen(),
  AppRoutes.hostEarnings: (_) => const HostEarningsScreen(),
  AppRoutes.agencyHost: (_) => const AgencyHostDetailScreen(),
  AppRoutes.agencyReports: (_) => const AgencyReportsScreen(),
  AppRoutes.eventDetail: (_) => const EventDetailScreen(),
  AppRoutes.luckyBoxRules: (_) => const LuckyBoxRulesScreen(),
  AppRoutes.referrals: (_) => const ReferralsScreen(),
  AppRoutes.announcement: (_) => const AnnouncementScreen(),
  AppRoutes.familyMembers: (_) => const FamilyMembersScreen(),
  AppRoutes.createFamily: (_) => const CreateFamilyScreen(),
  AppRoutes.createCp: (_) => const CreateCpRoomScreen(),
  AppRoutes.coupleMatch: (_) => const CoupleMatchScreen(),
  AppRoutes.uploadVideo: (_) => const UploadVideoScreen(),
};

class ClefgoliveApp extends StatelessWidget {
  const ClefgoliveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Clefgolive',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(),
      themeMode: ThemeMode.dark,
      initialRoute: AppRoutes.splash,
      onGenerateRoute: (settings) {
        final builder = appRoutes[settings.name];
        if (builder == null) return null;
        return MaterialPageRoute<void>(builder: builder, settings: settings);
      },
      onUnknownRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => AppScaffold(
          title: 'Coming soon',
          body: EmptyState(
            icon: Icons.construction,
            title: 'Screen not available yet',
            message: settings.name ?? '',
          ),
        ),
      ),
      builder: (context, child) =>
          _PhoneFrame(child: child ?? const SizedBox()),
    );
  }
}

/// On wide screens (desktop / web preview) show the app in a phone-width
/// column so layouts match the Android design. No effect on phones.
class _PhoneFrame extends StatelessWidget {
  const _PhoneFrame({required this.child});

  final Widget child;

  static const double _width = 430;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width <= 560) return child;
    return ColoredBox(
      color: const Color(0xFF000000),
      child: Center(
        child: Container(
          width: _width,
          decoration: BoxDecoration(
            border: Border.symmetric(
              vertical: BorderSide(
                color: AppColors.gold.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.emerald.withValues(alpha: 0.25),
                blurRadius: 40,
              ),
            ],
          ),
          child: MediaQuery(
            data: mq.copyWith(size: Size(_width, mq.size.height)),
            child: ClipRect(child: child),
          ),
        ),
      ),
    );
  }
}
