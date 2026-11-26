import 'core/media/gift_movie_cache.dart';
import 'core/media/performance_limits.dart';
import 'core/media/video_effect_guard.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/i18n/i18n.dart';
import 'config/app_environment.dart';
import 'config/rtc_config.dart';
import 'config/supabase_config.dart';
import 'features/live/widgets/room_effect_switch.dart';
import 'services/crash_reporting.dart';
import 'services/deep_link_service.dart';
import 'services/device_identity_service.dart';
import 'services/maintenance_http_client.dart';
import 'state/maintenance_controller.dart';
import 'state/play_update_controller.dart';
import 'state/live_warning_store.dart';
import 'state/pk_theme_store.dart';
import 'state/remote_config_controller.dart';
import 'state/theme_config_controller.dart';
import 'theme/app_colors.dart';
import 'services/push_notifications_service.dart';
import 'services/screen_protection.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // the language the user picked, so the very first frame is already in it
  await I18n.load();
  // the colours and font the panel last set, so the very first frame already wears them
  await ThemeConfigController.restore();
  configureMediaCaches();
  await PkThemeStore.instance.restore(); // the PK look the panel last set (colours, animations)
  await LiveWarningStore.instance.restore(); // the welcome warning's text and switch the panel last set
  await VideoEffectGuard.instance.init(); // did the last run end with a video player open? then MP4 effects stay off on this phone for this build
  // budget phones: light mode (smaller caches, lighter gift effects and camera); memory given back when Android asks for it (lib/core/media/device_performance.dart)
  await startPerformance();
  await RoomEffectSwitch.instance.restore(); // the person's Room Effect choice (gift sounds muted on this phone), so the first gift of a live already obeys it
  // screenshots / screen recording stay blocked from the first screen if the panel last switched that on
  await ScreenProtection.restore();
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.bg,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // Every request carries this device's id, so the server can enforce device
  // bans (see the bans migration) without the app passing it call by call.
  final device = await DeviceIdentityService.instance.load();
  // Any API request the server turns away with MAINTENANCE_MODE locks the app at
  // once (see MaintenanceController); the client just passes the news along.
  final maintenance = MaintenanceController.instance;
  // refuses a build whose name and backend disagree (a staging build writing to production, or the reverse)
  AppEnvironment.validate(newLivesProvider: RtcConfig.fixedByBuild ?? RtcProvider.agora);
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    headers: {'x-device-id': device.id},
    httpClient: MaintenanceAwareClient(http.Client(), maintenance.reportRefused),
  );
  // Know whether the app is locked before the first screen shows — but never hold
  // the launch for more than a couple of seconds if the server is slow.
  await maintenance.start().timeout(const Duration(seconds: 2), onTimeout: () {});
  // Release controls (minimum app version, server-side switches). Never awaited: the launch must not
  // wait on it, and it fails open if the server cannot be reached.
  final configRead = RemoteConfigController.instance.start();
  // the panel's switch: follows every change of the server-side settings (launch, resume)
  RemoteConfigController.instance.addListener(() {
    unawaited(ScreenProtection.set(RemoteConfigController.instance.flag('screen_protection', defaultValue: false)));
  });
  await PushNotificationsService.instance.initializeApp();
  // crash and freeze reports (Android): from here on a crash arrives with its stack; see lib/services/crash_reporting.dart
  await CrashReporting.start(firebaseReady: PushNotificationsService.instance.firebaseReady);
  runApp(const SabaLiveApp());
  // Google Play's own update check (lib/state/play_update_controller.dart): once the first frame is up and the panel's switches were read (or two seconds passed), ask Play whether it has a
  // newer version for this phone; if so the app is covered until the phone has it. It also asks again each time the app comes back to the front.
  unawaited(configRead
      .timeout(const Duration(seconds: 2), onTimeout: () {})
      .then((_) => WidgetsBinding.instance.endOfFrame)
      .then((_) => PlayUpdateController.instance.start()));
  unawaited(CrashReporting.reportPreviousExits());
  CrashReporting.startMemoryTrail();
  DeepLinkService(rootNavigatorKey).start();
  PushNotificationsService.instance.setupMessaging();
}
