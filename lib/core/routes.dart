/// Named routes for every screen in the Clefgolive user app.
class AppRoutes {
  AppRoutes._();

  static const splash = '/';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const otp = '/otp';
  static const forgotPassword = '/forgot-password';
  static const main = '/main';

  static const discover = '/discover';
  static const notifications = '/notifications';
  static const profile = '/profile';
  static const editProfile = '/profile/edit';
  static const userProfile = '/user';

  static const goLive = '/live/setup';
  static const liveRoom = '/live/room';
  static const multiGuest = '/live/multi-guest';
  static const pk = '/live/pk';
  static const audioRoom = '/audio-room';

  static const messages = '/messages';
  static const chat = '/chat';
  static const friends = '/friends';

  static const wallet = '/wallet';
  static const transactions = '/wallet/transactions';
  static const giftStore = '/gifts';
  static const rankings = '/rankings';
  static const games = '/games';

  static const settings = '/settings';
  static const security = '/settings/security';
  static const blocked = '/settings/blocked';
  static const help = '/help';
  static const report = '/report';

  static const vip = '/vip';
  static const levels = '/levels';
  static const hostCenter = '/host';
  static const hostKyc = '/host/kyc';
  static const agency = '/agency';

  static const events = '/events';
  static const luckyBox = '/events/lucky-box';
  static const dailyTasks = '/tasks';
  static const invite = '/invite';
  static const family = '/family';
  static const videos = '/videos';

  static const directory = '/directory';
  static const states = '/states';

  // ── Sub-screens ─────────────────────────────────────────────────────────
  static const terms = '/terms';
  static const hostList = '/discover/hosts';
  static const liveSettings = '/live/settings';
  static const liveModeration = '/live/moderation';
  static const liveSchedule = '/live/schedule';
  static const audioSettings = '/audio-room/settings';
  static const pkCenter = '/live/pk/center';
  static const chatInfo = '/chat/info';
  static const mediaPicker = '/media-picker';
  static const withdraw = '/wallet/withdraw';
  static const transfer = '/wallet/transfer';
  static const redeem = '/wallet/redeem';
  static const paymentMethods = '/wallet/payment-methods';
  static const qrProfile = '/profile/qr';
  static const myContent = '/profile/content';
  static const badges = '/profile/badges';
  static const gameLobby = '/games/lobby';
  static const gameResult = '/games/result';
  static const tournament = '/games/tournament';
  static const accountSettings = '/settings/account';
  static const notificationSettings = '/settings/notifications';
  static const privacySettings = '/settings/privacy';
  static const about = '/settings/about';
  static const verifyContact = '/settings/verify';
  static const changePassword = '/settings/change-password';
  static const loginActivity = '/settings/login-activity';
  static const deleteAccount = '/settings/delete-account';
  static const faq = '/help/faq';
  static const newTicket = '/help/ticket/new';
  static const ticketDetail = '/help/ticket';
  static const userGuide = '/help/guide';
  static const contactSupport = '/help/contact';
  static const vipLevels = '/vip/levels';
  static const levelRewards = '/levels/rewards';
  static const hostEarnings = '/host/earnings';
  static const agencyHost = '/agency/host';
  static const agencyReports = '/agency/reports';
  static const eventDetail = '/events/detail';
  static const luckyBoxRules = '/events/lucky-box/rules';
  static const referrals = '/invite/referrals';
  static const announcement = '/announcement';
  static const familyMembers = '/family/members';
  static const createFamily = '/family/create';
  static const createCp = '/family/cp/create';
  static const coupleMatch = '/family/cp/match';
  static const uploadVideo = '/videos/upload';
}
