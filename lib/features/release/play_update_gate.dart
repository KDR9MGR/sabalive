import 'package:flutter/material.dart' hide Text;
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n/text.dart';
import '../../core/widgets/gradient_button.dart';
import '../../state/play_update_controller.dart';
import '../../state/remote_config_controller.dart';
import '../../theme/app_colors.dart';
import 'update_required_gate.dart' show StoreLauncher, UpdateRequiredScreen;

/// The listing used when the panel has no store link set.
const String kPlayListingUrl = 'https://play.google.com/store/apps/details?id=com.sabalive.in';

Future<bool> _openStore(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// Covers the whole app while Google Play has a newer version for this phone and the phone has not taken it ([PlayUpdateController]). Google's own full-screen update runs over this;
/// when the person backs out of it, or it fails, this stays, with an Update button. The app underneath stays mounted (see `UpdateLockWatcher`, which takes a running live down).
class PlayUpdateGate extends StatelessWidget {
  const PlayUpdateGate({
    super.key,
    required this.controller,
    required this.child,
    this.storeUrl,
    this.launcher = _openStore,
  });

  final PlayUpdateController controller;
  final Widget child;

  /// The Play listing to open when the in-app flow cannot be used; null = the panel's store link, else [kPlayListingUrl].
  final String? storeUrl;
  final StoreLauncher launcher;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Stack(
        children: [
          child,
          if (controller.locked) Positioned.fill(child: PlayUpdateScreen(controller: controller, storeUrl: storeUrl, launcher: launcher)),
        ],
      ),
    );
  }
}

class PlayUpdateScreen extends StatelessWidget {
  const PlayUpdateScreen({super.key, required this.controller, this.storeUrl, this.launcher = _openStore});

  final PlayUpdateController controller;
  final String? storeUrl;
  final StoreLauncher launcher;

  String _listing() {
    final given = storeUrl;
    if (given != null && given.isNotEmpty) return given;
    final panel = RemoteConfigController.instance.storeUrl;
    return panel.isNotEmpty ? panel : kPlayListingUrl;
  }

  /// The in-app flow when Play allows it. When Play will not run it (or it just failed) the Play listing opens instead, so the button can never be a dead end.
  Future<void> _onUpdate() async {
    if (!controller.storeFallback) {
      await controller.retry();
      if (!controller.locked || !controller.storeFallback) return;
    }
    await launcher(Uri.parse(_listing()));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Material(
        key: const Key('play-update-screen'),
        color: AppColors.bg,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.system_update_rounded, size: 64, color: AppColors.primaryBright),
                  const SizedBox(height: 20),
                  const Text(
                    'Update required',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 22, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    UpdateRequiredScreen.defaultMessage,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, height: 1.5, color: Colors.white70),
                  ),
                  const SizedBox(height: 28),
                  GradientButton(
                    key: const Key('play-update-button'),
                    label: 'Update now',
                    loading: controller.updating,
                    onPressed: _onUpdate,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
