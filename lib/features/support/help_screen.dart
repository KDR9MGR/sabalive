import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import 'support_extras.dart';

/// Help centre: FAQs, tickets and contact channels (mock content).
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String _q = '';
  final _tickets = <(String, String, String)>[
    ('TCK-458722', 'Payment not reflected', 'Resolved'),
    ('TCK-458801', 'KYC verification status', 'In Review'),
  ];

  static const _faqs = [
    (
      'How do I recharge coins?',
      'Open Wallet → Buy Coins, choose a package and pay with a supported method. Coins are added once the payment is confirmed.',
    ),
    (
      'How do I become a verified host?',
      'Go to Profile → Become a Verified Host and submit your details. Our team reviews applications and shows the status in the app.',
    ),
    (
      'Why was my gift not delivered?',
      'Gifts are delivered after the server confirms your coin balance. Check Transactions for the status and contact support if it stays pending.',
    ),
    (
      'How do I report a user or room?',
      'Open the profile or room menu and tap Report. Choose a reason and add details so moderators can review.',
    ),
    (
      'How do I change my password?',
      'Settings → Security Center → Change password. We verify account ownership before updating it.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final faqs = _faqs
        .where(
          (f) => _q.isEmpty || f.$1.toLowerCase().contains(_q.toLowerCase()),
        )
        .toList();
    return AppScaffold(
      title: 'Help & Support',
      titleIcon: Icons.headset_mic,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonTextField(
            hint: 'Search help articles…',
            icon: Icons.search,
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: IconTile(
                  icon: Icons.help_outline,
                  label: 'FAQs',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.faq),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.confirmation_number_outlined,
                  label: 'Submit Ticket',
                  onTap: _newTicket,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.flag_outlined,
                  label: 'Report Issue',
                  onTap: () => Navigator.pushNamed(context, AppRoutes.report),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.menu_book_outlined,
                  label: 'User Guide',
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.userGuide),
                ),
              ),
            ],
          ),
          SectionTitle(
            'Frequently Asked Questions',
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
            actionLabel: 'View all',
            onAction: () => Navigator.pushNamed(context, AppRoutes.faq),
          ),
          if (faqs.isEmpty)
            const EmptyState(
              icon: Icons.search_off,
              title: 'No articles found',
              message: 'Try different keywords or submit a ticket.',
              compact: true,
            )
          else
            for (final f in faqs)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  gradient: AppColors.cardGradient,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.8),
                  ),
                ),
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    iconColor: AppColors.gold,
                    collapsedIconColor: AppColors.gold,
                    tilePadding: const EdgeInsets.symmetric(horizontal: 14),
                    childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    title: Text(
                      f.$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          f.$2,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          const SectionTitle(
            'My Tickets',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          if (_tickets.isEmpty)
            const EmptyState(
              icon: Icons.inbox_outlined,
              title: 'No tickets yet',
              compact: true,
            )
          else
            for (final t in _tickets)
              MenuRow(
                icon: Icons.confirmation_number_outlined,
                title: t.$2,
                subtitle: t.$1,
                trailing: StatusChip(t.$3),
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.ticketDetail,
                  arguments: TicketArgs(t.$1, t.$2, t.$3),
                ),
              ),
          const SectionTitle(
            'Contact us',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          Row(
            children: [
              Expanded(
                child: IconTile(
                  icon: Icons.chat,
                  label: 'WhatsApp\n24/7',
                  accent: AppColors.emerald,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.contactSupport),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.send,
                  label: 'Telegram\nSupport',
                  accent: AppColors.cyan,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.contactSupport),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: IconTile(
                  icon: Icons.email_outlined,
                  label: 'Email\nSupport',
                  accent: AppColors.purple,
                  onTap: () =>
                      Navigator.pushNamed(context, AppRoutes.contactSupport),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Center(
            child: GoldText(
              'Together We Grow Clefgolive',
              size: 14,
              italic: true,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _newTicket() async {
    final subject = await Navigator.pushNamed<String>(
      context,
      AppRoutes.newTicket,
    );
    if (!mounted) return;
    if (subject != null) {
      setState(
        () => _tickets.insert(0, (
          'TCK-${458900 + _tickets.length}',
          subject,
          'Pending',
        )),
      );
      showMock(context, 'Ticket submitted.');
    }
  }
}
