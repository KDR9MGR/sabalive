import 'package:flutter/material.dart' hide Text;

import '../../theme/app_colors.dart';
import '../i18n/text.dart';

/// Thin strip shown while the connection is reconnecting after a
/// network drop, so a host/viewer isn't left staring at a frozen stream
/// with no explanation. [failure] is shown instead when the connection has
/// been given up on (Agora refused it, or the token expired) — it stays until
/// the connection comes back. [notice] is the softer line from `RoomLink` ("Your internet is weak ...", "No internet connection ..."): amber, not red, shown only when
/// nothing worse is being said (owner, 2026-11-16: a person with a bad connection should read that it is the INTERNET, not the app).
class ConnectionBanner extends StatelessWidget {
  const ConnectionBanner({super.key, required this.reconnecting, this.failure, this.notice});
  final bool reconnecting;
  final String? failure;
  final String? notice;

  /// Dark amber: a warning that is not an error, readable with white text.
  static const Color warning = Color(0xFFB45309);

  @override
  Widget build(BuildContext context) {
    final alarm = failure ?? (reconnecting ? 'Reconnecting…' : null);
    final message = alarm ?? notice;
    if (message == null) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: alarm != null ? AppColors.danger : warning,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (alarm == null) ...[
            const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 14),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
