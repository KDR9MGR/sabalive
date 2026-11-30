import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';

/// Chat info for a contact or a group. Route argument: the chat name
/// (names containing "Group" or "Family" are treated as groups).
class ChatInfoScreen extends StatefulWidget {
  const ChatInfoScreen({super.key});

  @override
  State<ChatInfoScreen> createState() => _ChatInfoScreenState();
}

class _ChatInfoScreenState extends State<ChatInfoScreen> {
  bool _mute = false;
  bool _pin = false;
  final _members = <String>[
    'Saba Queen',
    'Raza King',
    'Zoya Khan',
    'Ali Khan',
    'Dream Girl',
    'Star Boy',
  ];

  @override
  Widget build(BuildContext context) {
    final name = routeArgs<String>(context) ?? 'Saba Queen';
    final group = name.contains('Group') || name.contains('Family');
    return AppScaffold(
      title: group ? 'Group Info' : 'Chat Info',
      titleIcon: Icons.info,
      body: ListView(
        padding: kBodyPadding,
        children: [
          Center(
            child: group
                ? Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: AppColors.purpleGradient,
                      border: Border.all(color: AppColors.gold, width: 3),
                    ),
                    child: const Icon(
                      Icons.groups,
                      color: AppColors.gold,
                      size: 48,
                    ),
                  )
                : MockAvatar(name: name, size: 96, ringWidth: 3, online: true),
          ),
          const SizedBox(height: 10),
          Center(
            child: Text(
              name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
          ),
          Center(
            child: Text(
              group ? '${_members.length + 122} members' : 'ID: 103486',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: IconTile(
                  icon: Icons.chat,
                  label: 'Message',
                  onTap: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: group ? Icons.person_add : Icons.person,
                  label: group ? 'Add' : 'Profile',
                  onTap: () async {
                    if (group) {
                      final p = await showFriendPicker(
                        context,
                        title: 'Add members',
                        actionLabel: 'Add',
                      );
                      if (p != null && context.mounted) {
                        setState(
                          () => _members.addAll(
                            p.where((n) => !_members.contains(n)),
                          ),
                        );
                      }
                    } else {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.userProfile,
                        arguments: name,
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.search,
                  label: 'Search',
                  onTap: _searchSheet,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.share,
                  label: 'Share',
                  onTap: () => showShareSheet(context, title: 'Share contact'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SwitchRow(
            icon: Icons.notifications_off,
            title: 'Mute notifications',
            value: _mute,
            onChanged: (v) => setState(() => _mute = v),
          ),
          SwitchRow(
            icon: Icons.push_pin,
            title: 'Pin chat',
            value: _pin,
            onChanged: (v) => setState(() => _pin = v),
          ),
          SectionTitle(
            'Shared media',
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
            actionLabel: 'See all',
            onAction: () => pickMedia(context, title: 'Shared media'),
          ),
          SizedBox(
            height: 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 6,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) => SizedBox(
                width: 84,
                child: MockPhoto(
                  seed: 'shared$i',
                  radius: 12,
                  icon: Icons.landscape,
                  iconAlpha: 0.3,
                ),
              ),
            ),
          ),
          if (group) ...[
            SectionTitle(
              'Members (${_members.length})',
              padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
            ),
            for (var i = 0; i < _members.length; i++)
              NeonCard(
                margin: const EdgeInsets.only(bottom: 8),
                radius: 14,
                padding: const EdgeInsets.all(10),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.userProfile,
                  arguments: _members[i],
                ),
                child: Row(
                  children: [
                    MockAvatar(name: _members[i], size: 40, online: i.isEven),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _members[i],
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (i == 0)
                      const StatusChip('Admin', color: AppColors.gold),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            _danger('Leave group', Icons.exit_to_app, () async {
              final ok = await confirmDialog(
                context,
                title: 'Leave $name?',
                message: 'You will stop receiving messages from this group.',
                confirmLabel: 'Leave',
                destructive: true,
              );
              if (ok && context.mounted) {
                Navigator.popUntil(
                  context,
                  (r) => r.settings.name == AppRoutes.main || r.isFirst,
                );
              }
            }),
          ] else ...[
            const SizedBox(height: 10),
            MenuRow(
              icon: Icons.flag_outlined,
              title: 'Report',
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.report,
                arguments: name,
              ),
            ),
            _danger('Clear chat history', Icons.delete_outline, () async {
              final ok = await confirmDialog(
                context,
                title: 'Clear chat?',
                message:
                    'All messages in this chat will be removed from your device.',
                confirmLabel: 'Clear',
                destructive: true,
              );
              if (ok && context.mounted) {
                showMock(context, 'Chat history cleared.');
              }
            }),
            const SizedBox(height: 8),
            _danger('Block $name', Icons.block, () async {
              final ok = await confirmDialog(
                context,
                title: 'Block $name?',
                message: 'They will no longer be able to message you.',
                confirmLabel: 'Block',
                destructive: true,
              );
              if (ok && context.mounted) {
                showMock(context, '$name blocked.');
                Navigator.pop(context);
              }
            }),
          ],
        ],
      ),
    );
  }

  void _searchSheet() {
    var q = '';
    const all = [
      'Hi! How are you?',
      'Planning a live tonight',
      "Let's go live together",
      'See you at 10?',
      'Thanks for the gift',
    ];
    showNeonSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final hits = all
              .where(
                (m) =>
                    q.isNotEmpty && m.toLowerCase().contains(q.toLowerCase()),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              14,
              14,
              14 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NeonTextField(
                  hint: 'Search in this chat',
                  icon: Icons.search,
                  onChanged: (v) => set(() => q = v.trim()),
                ),
                const SizedBox(height: 10),
                if (q.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(
                      'Type to search messages',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  )
                else if (hits.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(18),
                    child: Text(
                      'No messages found',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                  )
                else
                  for (final h in hits)
                    MenuRow(
                      icon: Icons.chat_bubble_outline,
                      title: h,
                      onTap: () => Navigator.pop(ctx),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _danger(String label, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: AppColors.live.withValues(alpha: 0.8)),
          color: AppColors.live.withValues(alpha: 0.06),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: AppColors.live, size: 19),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                color: AppColors.live,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
