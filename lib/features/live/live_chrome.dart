import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import 'live_widgets.dart';

/// Host identity pill with follow action (viewer) or LIVE tag (host).
class HostChip extends StatelessWidget {
  const HostChip({
    super.key,
    required this.name,
    this.id = '102925',
    this.isHost = false,
    this.onTap,
  });

  final String name;
  final String id;
  final bool isHost;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: AppColors.gold, width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MockAvatar(name: name, size: 36, ringWidth: 1.5),
            const SizedBox(width: 7),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 70),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(Icons.verified, color: AppColors.blue, size: 13),
                  ],
                ),
                Text(
                  'ID: $id',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            if (!isHost) const FollowButton(small: true),
          ],
        ),
      ),
    );
  }
}

/// Network quality indicator that cycles states when tapped (state demo).
enum NetState { good, reconnecting, failed }

class NetIndicator extends StatelessWidget {
  const NetIndicator({super.key, required this.state, required this.onTap});

  final NetState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (IconData i, Color c) = switch (state) {
      NetState.good => (Icons.signal_cellular_alt, AppColors.emeraldBright),
      NetState.reconnecting => (
        Icons.signal_cellular_connected_no_internet_0_bar,
        AppColors.gold,
      ),
      NetState.failed => (Icons.signal_cellular_off, AppColors.live),
    };
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          shape: BoxShape.circle,
          border: Border.all(color: c),
        ),
        child: Icon(i, size: 16, color: c),
      ),
    );
  }
}

/// Banner for reconnecting / failed network states inside a room.
class NetBanner extends StatelessWidget {
  const NetBanner({super.key, required this.state, required this.onRetry});

  final NetState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state == NetState.good) return const SizedBox.shrink();
    final failed = state == NetState.failed;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: (failed ? AppColors.live : AppColors.goldDeep).withValues(
          alpha: 0.9,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          failed
              ? const Icon(Icons.wifi_off_rounded, size: 18)
              : const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              failed
                  ? 'Connection lost. Could not reconnect.'
                  : 'Reconnecting…',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          if (failed)
            GestureDetector(
              onTap: onRetry,
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}

NetState nextNet(NetState s) => switch (s) {
  NetState.good => NetState.reconnecting,
  NetState.reconnecting => NetState.failed,
  NetState.failed => NetState.good,
};

/// Shows the "live ended" summary sheet (mock numbers).
Future<void> showLiveSummary(BuildContext context, String duration) {
  return showNeonSheet<void>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.check_circle,
            color: AppColors.emeraldBright,
            size: 54,
          ),
          const SizedBox(height: 8),
          const Text(
            'Live ended',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'Duration $duration',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          Row(
            children: const [
              Expanded(child: _Sum('Viewers', '1.2K', Icons.remove_red_eye)),
              SizedBox(width: 8),
              Expanded(child: _Sum('Gifts', '340', Icons.card_giftcard)),
              SizedBox(width: 8),
              Expanded(child: _Sum('New fans', '58', Icons.favorite)),
            ],
          ),
          const SizedBox(height: 18),
          GreenButton(label: 'Done', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    ),
  );
}

class _Sum extends StatelessWidget {
  const _Sum(this.label, this.value, this.icon);

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return NeonCard(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Icon(icon, color: AppColors.gold, size: 22),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bottom action sheet with Report / Share / etc. for rooms.
void showRoomMore(
  BuildContext context, {
  bool isHost = false,
  bool audioRoom = false,
}) {
  showNeonSheet<void>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            ctx,
            Icons.share,
            'Share room',
            () => showShareSheet(context, title: 'Share room'),
          ),
          if (isHost) ...[
            _row(
              ctx,
              Icons.tune,
              'Live settings',
              () => Navigator.pushNamed(
                context,
                audioRoom ? AppRoutes.audioSettings : AppRoutes.liveSettings,
              ),
            ),
            _row(
              ctx,
              Icons.chat_outlined,
              'Manage comments',
              () => Navigator.pushNamed(
                context,
                AppRoutes.liveModeration,
                arguments: 2,
              ),
            ),
            _row(
              ctx,
              Icons.block,
              'Banned participants',
              () => Navigator.pushNamed(
                context,
                AppRoutes.liveModeration,
                arguments: 1,
              ),
            ),
          ] else ...[
            _row(
              ctx,
              Icons.flag_outlined,
              'Report this room',
              () => Navigator.pushNamed(context, AppRoutes.report),
            ),
            _row(ctx, Icons.block, 'Block host', () async {
              final ok = await confirmDialog(
                context,
                title: 'Block this host?',
                message: 'You will no longer see their rooms.',
                confirmLabel: 'Block',
                destructive: true,
              );
              if (ok && context.mounted) {
                showMock(context, 'Host blocked.');
                Navigator.maybePop(context);
              }
            }),
          ],
        ],
      ),
    ),
  );
}

Widget _row(BuildContext ctx, IconData icon, String label, VoidCallback onTap) {
  return ListTile(
    leading: Icon(icon, color: AppColors.gold),
    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    onTap: () {
      Navigator.pop(ctx);
      onTap();
    },
  );
}

/// Shared bottom bar: chat input + gift + heart.
class ViewerBar extends StatelessWidget {
  const ViewerBar({
    super.key,
    required this.onSend,
    required this.onGift,
    required this.onHeart,
    this.onShare,
  });

  final ValueChanged<String> onSend;
  final VoidCallback onGift;
  final VoidCallback onHeart;
  final VoidCallback? onShare;

  @override
  Widget build(BuildContext context) {
    return ChatInput(
      onSend: onSend,
      trailing: [
        GestureDetector(
          onTap: onGift,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: AppColors.goldButtonGradient,
              border: Border.all(color: AppColors.goldLight, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.5),
                  blurRadius: 10,
                ),
              ],
            ),
            child: const Icon(Icons.card_giftcard, color: Color(0xFF1A1200)),
          ),
        ),
        RoundAction(
          icon: Icons.favorite,
          color: AppColors.pink,
          onTap: onHeart,
          size: 42,
        ),
      ],
    );
  }
}
