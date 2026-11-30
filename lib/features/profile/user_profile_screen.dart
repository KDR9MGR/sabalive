import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import '../live/live_widgets.dart';
import '../../core/widgets/share_sheet.dart';

/// Another user's public profile. Argument: the user's display name.
class UserProfileScreen extends StatelessWidget {
  const UserProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final name = routeArgs<String>(context) ?? 'Zara Khan';
    return AppScaffold(
      title: 'Profile',
      titleIcon: Icons.person,
      actions: [
        HeaderIcon(
          icon: Icons.more_horiz,
          onTap: () => showNeonSheet<void>(
            context,
            builder: (ctx) => Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MenuRow(
                    icon: Icons.share,
                    title: 'Share profile',
                    onTap: () {
                      Navigator.pop(ctx);
                      showShareSheet(context, title: 'Share $name');
                    },
                  ),
                  MenuRow(
                    icon: Icons.flag_outlined,
                    title: 'Report $name',
                    onTap: () {
                      Navigator.pop(ctx);
                      Navigator.pushNamed(
                        context,
                        AppRoutes.report,
                        arguments: name,
                      );
                    },
                  ),
                  MenuRow(
                    icon: Icons.block,
                    title: 'Block $name',
                    iconColor: AppColors.live,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final ok = await confirmDialog(
                        context,
                        title: 'Block $name?',
                        message:
                            'They will not be able to follow or message you.',
                        confirmLabel: 'Block',
                        destructive: true,
                      );
                      if (ok && context.mounted) {
                        showMock(context, '$name blocked (mock).');
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
      body: ListView(
        padding: kBodyPadding,
        children: [
          Center(
            child: MockAvatar(name: name, size: 100, ringWidth: 3, crown: true),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.verified, color: AppColors.blue, size: 18),
            ],
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'ID: 103486',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 8),
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LevelChip(72),
              SizedBox(width: 6),
              VipChip(label: 'VIP 4'),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: StatTile(
                  value: '1.2M',
                  label: 'Followers',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '320',
                  label: 'Following',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatTile(
                  value: '98',
                  label: 'Lives',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.myContent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(child: FollowButton()),
              const SizedBox(width: 10),
              Expanded(
                child: GreenButton(
                  label: 'Message',
                  icon: Icons.chat_bubble_outline,
                  height: 42,
                  fontSize: 14,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.chat,
                    arguments: name,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GoldButton(
                  label: 'Gift',
                  icon: Icons.card_giftcard,
                  height: 42,
                  fontSize: 14,
                  onPressed: () => showGiftSheet(
                    context,
                    onSent: (g) =>
                        showMock(context, '${g.name} sent to $name (mock).'),
                  ),
                ),
              ),
            ],
          ),
          SectionTitle(
            'Badges',
            padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
            actionLabel: 'View all',
            onAction: () => Navigator.pushNamed(context, AppRoutes.badges),
          ),
          SizedBox(
            height: 74,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: const [
                _Badge(Icons.workspace_premium, 'VIP'),
                _Badge(Icons.emoji_events, 'Top Host'),
                _Badge(Icons.star, 'Super Star'),
                _Badge(Icons.favorite, 'Love Star'),
                _Badge(Icons.sports_esports, 'Gamer'),
              ],
            ),
          ),
          const SectionTitle(
            'Recent Lives',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 4),
          ),
          const EmptyState(
            icon: Icons.videocam_off_outlined,
            title: 'No recent lives',
            message: 'Past live sessions will appear here.',
            compact: true,
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Column(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black,
              border: Border.all(color: AppColors.gold, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.3),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Icon(icon, color: AppColors.gold),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
