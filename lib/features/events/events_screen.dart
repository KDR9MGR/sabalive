import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

class _Event {
  _Event(this.title, this.sub, this.icon, this.when, this.group);

  final String title;
  final String sub;
  final IconData icon;
  final String when;
  final String group; // Ongoing | Upcoming | Completed
  bool joined = false;
}

/// Events & rewards hub. Event rules / prize pools are placeholders.
class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  static const _groups = ['Ongoing', 'Upcoming', 'Completed'];
  int _tab = 0;
  final _events = [
    _Event(
      'Live Streaming Event',
      'Go live 5 days, earn bonus coins',
      Icons.videocam,
      'Ends in 2 days',
      'Ongoing',
    ),
    _Event(
      'Top Gift Contest',
      'Top supporter wins rewards',
      Icons.card_giftcard,
      'Ends in 5 days',
      'Ongoing',
    ),
    _Event(
      'Agency Ranking Event',
      'Climb the agency leaderboard',
      Icons.business_center,
      'Ends in 1 day',
      'Ongoing',
    ),
    _Event(
      'Luxury Gift Carnival',
      'Special luxury gift weekend',
      Icons.celebration,
      'Starts 30 Nov',
      'Upcoming',
    ),
    _Event(
      'Weekly PK Cup',
      'Join the weekly PK championship',
      Icons.flash_on,
      'Starts 1 Dec',
      'Upcoming',
    ),
    _Event(
      'Mega Gifting Week',
      'Concluded last week',
      Icons.emoji_events,
      'Ended 20 Nov',
      'Completed',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final list = _events.where((e) => e.group == _groups[_tab]).toList();
    return AppScaffold(
      title: 'Events & Rewards',
      titleIcon: Icons.emoji_events,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            radius: 20,
            padding: const EdgeInsets.all(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF3A1670), Color(0xFF0F3A1C)],
            ),
            child: Row(
              children: [
                const Icon(Icons.emoji_events, color: AppColors.gold, size: 60),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const GoldText(
                        'Event of the Month',
                        size: 20,
                        italic: true,
                      ),
                      const Text(
                        'Monthly top host festival',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      GoldButton(
                        label: 'Join Now',
                        expand: false,
                        height: 34,
                        fontSize: 13,
                        onPressed: () => Navigator.pushNamed(
                          context,
                          AppRoutes.eventDetail,
                          arguments: 'Event of the Month',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: IconTile(
                  icon: Icons.inventory_2,
                  label: 'Lucky Box',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.luckyBox),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.task_alt,
                  label: 'Daily Tasks',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.dailyTasks),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.leaderboard,
                  label: 'Ranking',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.rankings),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.group_add,
                  label: 'Invite',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.invite),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          NeonTabs(
            labels: _groups,
            selected: _tab,
            expand: true,
            padding: EdgeInsets.zero,
            height: 34,
            fontSize: 13,
            onChanged: (i) => setState(() => _tab = i),
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            const EmptyState(
              icon: Icons.event_busy,
              title: 'No events here',
              compact: true,
            )
          else
            for (final e in list)
              NeonCard(
                margin: const EdgeInsets.only(bottom: 8),
                radius: 14,
                padding: const EdgeInsets.all(12),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.eventDetail,
                  arguments: e.title,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.gold.withValues(alpha: 0.1),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: Icon(e.icon, color: AppColors.gold),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            e.sub,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            e.when,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.gold,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (e.group == 'Completed')
                      const StatusChip('Ended', color: AppColors.textSecondary)
                    else if (e.group == 'Upcoming')
                      MiniButton(
                        label: e.joined ? 'Reminder on' : 'Remind me',
                        filled: false,
                        color: e.joined
                            ? AppColors.emeraldBright
                            : AppColors.gold,
                        onPressed: () => setState(() => e.joined = !e.joined),
                      )
                    else
                      MiniButton(
                        label: e.joined ? 'Joined' : 'Join',
                        icon: e.joined ? Icons.check : null,
                        onPressed: () => setState(() => e.joined = !e.joined),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
