import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';

class _N {
  _N(this.src) : unread = src.unread;

  final MockNotification src;
  bool unread;
}

/// Notification centre with type filters, mark-all-read and clear-all.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const _tabs = ['All', 'Likes', 'Gifts', 'Follows', 'System'];
  final _items = [for (final n in mockNotifications) _N(n)];
  int _tab = 0;
  bool _muted = false;

  List<_N> get _shown =>
      _items.where((n) => _tab == 0 || n.src.type == _tabs[_tab]).toList();

  IconData _icon(String t) => switch (t) {
    'Likes' => Icons.favorite,
    'Gifts' => Icons.card_giftcard,
    'Follows' => Icons.person_add,
    _ => Icons.campaign,
  };

  Color _color(String t) => switch (t) {
    'Likes' => AppColors.pink,
    'Gifts' => AppColors.gold,
    'Follows' => AppColors.cyan,
    _ => AppColors.emeraldBright,
  };

  @override
  Widget build(BuildContext context) {
    final list = _shown;
    final unread = _items.where((n) => n.unread).length;
    return AppScaffold(
      title: 'Notifications',
      titleIcon: Icons.notifications,
      actions: [
        HeaderIcon(
          icon: Icons.settings_outlined,
          onTap: () =>
              Navigator.pushNamed(context, AppRoutes.notificationSettings),
        ),
      ],
      body: Column(
        children: [
          NeonTabs(
            labels: _tabs,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.notifications_off_outlined,
                    title: "You're all caught up",
                    message:
                        'New follows, gifts and announcements will show up here.',
                    actionLabel: 'Notification Settings',
                    onAction: () => Navigator.pushNamed(
                      context,
                      AppRoutes.notificationSettings,
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final n = list[i];
                      final c = _color(n.src.type);
                      return NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        borderColor: n.unread
                            ? AppColors.gold
                            : AppColors.gold.withValues(alpha: 0.3),
                        onTap: () {
                          setState(() => n.unread = false);
                          Navigator.pushNamed(
                            context,
                            AppRoutes.announcement,
                            arguments: n.src,
                          );
                        },
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.withValues(alpha: 0.14),
                                border: Border.all(color: c),
                              ),
                              child: Icon(
                                _icon(n.src.type),
                                color: c,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    n.src.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    n.src.body,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  n.src.time,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                if (n.unread)
                                  Container(
                                    width: 9,
                                    height: 9,
                                    decoration: const BoxDecoration(
                                      color: AppColors.live,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Row(
              children: [
                Expanded(
                  child: _quick(
                    Icons.delete_outline,
                    'Clear all',
                    AppColors.purple,
                    () async {
                      final ok = await confirmDialog(
                        context,
                        title: 'Clear all notifications?',
                        message:
                            'This removes every notification from the list.',
                        confirmLabel: 'Clear',
                        destructive: true,
                      );
                      if (ok) setState(_items.clear);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _quick(
                    Icons.done_all,
                    unread == 0 ? 'All read' : 'Mark read ($unread)',
                    AppColors.blue,
                    () {
                      setState(() {
                        for (final n in _items) {
                          n.unread = false;
                        }
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _quick(
                    _muted
                        ? Icons.notifications_off
                        : Icons.notifications_active,
                    _muted ? 'Unmute' : 'Mute',
                    AppColors.orange,
                    () {
                      setState(() => _muted = !_muted);
                      showMock(
                        context,
                        _muted
                            ? 'Notifications muted (mock).'
                            : 'Notifications on.',
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _quick(IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color, color.withValues(alpha: 0.6)],
          ),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.gold, width: 1.2),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
