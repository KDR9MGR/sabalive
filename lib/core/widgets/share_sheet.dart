import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../mock_data.dart';
import '../theme/app_colors.dart';
import 'avatars.dart';
import 'brand.dart';
import 'feedback.dart';
import 'neon.dart';

/// Share sheet: copy link, pick an app or send to friends (all mock).
Future<void> showShareSheet(
  BuildContext context, {
  String title = 'Share',
  String link = 'https://clefgolive.app/r/102925',
}) {
  return showNeonSheet<void>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GoldText(title, size: 20),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.6)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ),
                MiniButton(
                  label: 'Copy',
                  icon: Icons.copy,
                  height: 34,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link));
                    Navigator.pop(ctx);
                    showMock(context, 'Link copied.');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 4,
            mainAxisSpacing: 12,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            children: [
              _target(
                ctx,
                context,
                Icons.chat,
                'WhatsApp',
                const Color(0xFF25D366),
              ),
              _target(
                ctx,
                context,
                Icons.send,
                'Telegram',
                const Color(0xFF2AABEE),
              ),
              _target(
                ctx,
                context,
                Icons.facebook,
                'Facebook',
                const Color(0xFF1877F2),
              ),
              _target(
                ctx,
                context,
                Icons.sms,
                'Messages',
                AppColors.emeraldBright,
              ),
              _target(ctx, context, Icons.email, 'Email', AppColors.orange),
              _target(ctx, context, Icons.qr_code_2, 'QR code', AppColors.gold),
              _target(
                ctx,
                context,
                Icons.people,
                'Friends',
                AppColors.pink,
                friends: true,
              ),
              _target(
                ctx,
                context,
                Icons.more_horiz,
                'More',
                AppColors.textSecondary,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Widget _target(
  BuildContext sheetCtx,
  BuildContext pageCtx,
  IconData icon,
  String label,
  Color color, {
  bool friends = false,
}) {
  return GestureDetector(
    onTap: () async {
      Navigator.pop(sheetCtx);
      if (friends) {
        final picked = await showFriendPicker(pageCtx, actionLabel: 'Send');
        if (picked != null && picked.isNotEmpty && pageCtx.mounted) {
          showMock(pageCtx, 'Sent to ${picked.length} friend(s).');
        }
        return;
      }
      if (pageCtx.mounted) showMock(pageCtx, 'Shared via $label.');
    },
    child: Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withValues(alpha: 0.16),
            border: Border.all(color: color, width: 1.5),
          ),
          child: Icon(icon, color: color, size: 26),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

/// Multi-select friend list. Returns the chosen names, or null if dismissed.
Future<List<String>?> showFriendPicker(
  BuildContext context, {
  String title = 'Select friends',
  String actionLabel = 'Done',
  int? max,
}) {
  final selected = <String>{};
  var q = '';
  return showNeonSheet<List<String>>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final list = mockHosts
            .where((u) => q.isEmpty || u.name.toLowerCase().contains(q))
            .toList();
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.62,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              12,
              14,
              12 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              children: [
                GoldText(title, size: 19),
                const SizedBox(height: 10),
                NeonTextField(
                  hint: 'Search friends',
                  icon: Icons.search,
                  onChanged: (v) => set(() => q = v.trim().toLowerCase()),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    children: [
                      for (final u in list)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: MockAvatar(
                            name: u.name,
                            size: 42,
                            online: u.online,
                          ),
                          title: Text(
                            u.name,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          subtitle: Text(
                            'ID ${u.id}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textMuted,
                            ),
                          ),
                          trailing: Icon(
                            selected.contains(u.name)
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked,
                            color: selected.contains(u.name)
                                ? AppColors.emeraldBright
                                : AppColors.textMuted,
                          ),
                          onTap: () => set(() {
                            if (selected.contains(u.name)) {
                              selected.remove(u.name);
                            } else if (max == null || selected.length < max) {
                              selected.add(u.name);
                            }
                          }),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                GreenButton(
                  label: selected.isEmpty
                      ? actionLabel
                      : '$actionLabel (${selected.length})',
                  height: 46,
                  fontSize: 15,
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, selected.toList()),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Star-rating dialog used by "Rate us".
Future<void> showRateDialog(BuildContext context) async {
  var stars = 5;
  final sent = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: NeonCard(
          radius: 22,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GoldText('Rate Clefgolive', size: 20),
              const SizedBox(height: 4),
              const Text(
                'How is your experience so far?',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    GestureDetector(
                      onTap: () => set(() => stars = i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Icon(
                          i <= stars
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 40,
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              GreenButton(
                label: 'Submit',
                height: 44,
                fontSize: 15,
                onPressed: () => Navigator.pop(ctx, true),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text(
                  'Maybe later',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  if (sent == true && context.mounted) {
    showMock(context, 'Thanks for rating us $stars star(s)!');
  }
}
