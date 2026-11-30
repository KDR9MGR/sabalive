import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

/// Conversation list with Chats / Friends / Requests / Groups / Official.
class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  int _tab = 0;
  String _q = '';

  List<MockConversation> get _chats {
    Iterable<MockConversation> l = mockConversations;
    switch (_tab) {
      case 2:
        return const [];
      case 3:
        l = l.where((c) => c.group);
      case 4:
        l = l.where((c) => c.name.startsWith('System') || c.group);
      default:
        l = l.where((c) => !c.group || _tab == 0);
    }
    if (_q.isNotEmpty) {
      l = l.where((c) => c.name.toLowerCase().contains(_q.toLowerCase()));
    }
    return l.toList();
  }

  @override
  Widget build(BuildContext context) {
    final chats = _chats;
    final body = Column(
      children: [
        NeonTabs(
          labels: const ['Chats', 'Friends', 'Requests', 'Groups', 'Official'],
          icons: const [
            Icons.chat_bubble_outline,
            Icons.people_outline,
            Icons.mail_outline,
            Icons.groups_outlined,
            Icons.verified_outlined,
          ],
          selected: _tab,
          onChanged: (i) => setState(() => _tab = i),
          height: 36,
          fontSize: 13,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: NeonTextField(
            hint: 'Search messages…',
            icon: Icons.search,
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
        ),
        Expanded(
          child: _tab == 1
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  children: [
                    for (final h in mockHosts)
                      NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.all(10),
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.chat,
                          arguments: h.name,
                        ),
                        child: Row(
                          children: [
                            MockAvatar(
                              name: h.name,
                              size: 46,
                              online: h.online,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    h.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    h.online ? 'Online now' : 'Offline',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: h.online
                                          ? AppColors.emeraldBright
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const FollowButton(initial: true),
                          ],
                        ),
                      ),
                  ],
                )
              : chats.isEmpty
              ? EmptyState(
                  icon: _tab == 2
                      ? Icons.mark_email_read_outlined
                      : Icons.chat_bubble_outline,
                  title: _tab == 2
                      ? 'No new requests'
                      : 'No conversations found',
                  message: _tab == 2
                      ? 'Message requests from people you do not follow appear here.'
                      : 'Try a different search.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                  itemCount: chats.length,
                  itemBuilder: (_, i) => _row(chats[i]),
                ),
        ),
      ],
    );

    if (widget.embedded) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(
              children: [
                const BrandLogo(size: 22, showTagline: false),
                const Spacer(),
                const GoldText('Messages', size: 20),
                const Spacer(),
                HeaderIcon(
                  icon: Icons.person_add_alt_1,
                  onTap: () => Navigator.pushNamed(context, AppRoutes.friends),
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    return AppScaffold(
      title: 'Messages',
      titleIcon: Icons.chat_bubble,
      body: body,
    );
  }

  Widget _row(MockConversation c) {
    return NeonCard(
      margin: const EdgeInsets.only(bottom: 8),
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      onTap: () =>
          Navigator.pushNamed(context, AppRoutes.chat, arguments: c.name),
      child: Row(
        children: [
          c.group
              ? Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.purpleGradient,
                    border: Border.all(color: AppColors.gold, width: 2),
                  ),
                  child: const Icon(Icons.groups, color: AppColors.gold),
                )
              : MockAvatar(name: c.name, size: 46, online: c.online),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (c.vip) ...[const SizedBox(width: 5), const VipChip()],
                    if (c.level != null) ...[
                      const SizedBox(width: 5),
                      LevelChip(c.level!),
                    ],
                    if (c.group) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.purple,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          'Group',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  c.message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
                c.time,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              if (c.unread > 0)
                CountBadge('${c.unread}')
              else
                const SizedBox(height: 18),
            ],
          ),
        ],
      ),
    );
  }
}
