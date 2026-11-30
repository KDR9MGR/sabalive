import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';

/// Argument for [TicketDetailScreen].
class TicketArgs {
  const TicketArgs(this.id, this.subject, this.status);

  final String id;
  final String subject;
  final String status;
}

/// FAQs grouped by topic with search and "was this helpful".
class FaqScreen extends StatefulWidget {
  const FaqScreen({super.key});

  @override
  State<FaqScreen> createState() => _FaqScreenState();
}

class _FaqScreenState extends State<FaqScreen> {
  int _cat = 0;
  String _q = '';
  final _helpful = <String, bool>{};

  static const _cats = [
    'General',
    'Account',
    'Coins & Gifts',
    'Live',
    'Payments',
    'Safety',
  ];
  static const _faqs = <int, List<(String, String)>>{
    0: [
      (
        'What is Clefgolive?',
        'Clefgolive is a live streaming and social entertainment app with live rooms, audio parties, PK battles, gifts and games.',
      ),
      (
        'Is Clefgolive free?',
        'Yes. Optional purchases such as coins and VIP are paid.',
      ),
    ],
    1: [
      (
        'How do I change my profile photo?',
        'Profile → Edit profile → tap your photo and choose a new one.',
      ),
      (
        'I forgot my password',
        'On the login screen tap "Forgot Password?" and verify your account to set a new one.',
      ),
      (
        'How do I delete my account?',
        'Settings → Account Settings → Delete account.',
      ),
    ],
    2: [
      (
        'How do I buy coins?',
        'Wallet → Buy Coins. Coins are added after the payment is confirmed.',
      ),
      (
        'Why was my gift not delivered?',
        'Check Transactions for the status. Pending gifts finish once the server confirms them.',
      ),
      (
        'Do coins expire?',
        'Coin rules are pending confirmation; the current build does not expire coins.',
      ),
    ],
    3: [
      (
        'How do I go live?',
        'Tap the green Go Live button, allow camera and microphone access, add a title and start.',
      ),
      (
        'How do I join an audio room seat?',
        'Open an audio room and tap an empty seat. The host approves your request.',
      ),
    ],
    4: [
      (
        'Which payment methods are supported?',
        'UPI, cards and net banking in the mock. Final methods depend on the payment gateway.',
      ),
      (
        'How long do withdrawals take?',
        'Withdrawals and payouts are pending confirmation of the business rules.',
      ),
    ],
    5: [
      (
        'How do I report someone?',
        'Open their profile or the room menu and tap Report.',
      ),
      (
        'How do I block a user?',
        'Open their profile → ⋯ → Block. You can unblock in Settings → Blocked Users.',
      ),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty
        ? (_faqs[_cat] ?? const [])
        : [for (final e in _faqs.values) ...e]
              .where((f) => f.$1.toLowerCase().contains(_q.toLowerCase()))
              .toList();
    return AppScaffold(
      title: 'FAQs',
      titleIcon: Icons.help,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: NeonTextField(
              hint: 'Search questions…',
              icon: Icons.search,
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          if (_q.isEmpty)
            NeonTabs(
              labels: _cats,
              selected: _cat,
              onChanged: (i) => setState(() => _cat = i),
              height: 34,
              fontSize: 13,
            ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.search_off,
                    title: 'No answers found',
                    message: 'Try other words or contact support.',
                    actionLabel: 'Contact support',
                    onAction: () =>
                        Navigator.pushNamed(context, AppRoutes.contactSupport),
                  )
                : ListView(
                    padding: kBodyPadding,
                    children: [
                      for (final f in list)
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
                              tilePadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              childrenPadding: const EdgeInsets.fromLTRB(
                                14,
                                0,
                                14,
                                12,
                              ),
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
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    const Text(
                                      'Was this helpful?',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const Spacer(),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.thumb_up,
                                        size: 20,
                                        color: _helpful[f.$1] == true
                                            ? AppColors.emeraldBright
                                            : AppColors.textMuted,
                                      ),
                                      onPressed: () =>
                                          setState(() => _helpful[f.$1] = true),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.thumb_down,
                                        size: 20,
                                        color: _helpful[f.$1] == false
                                            ? AppColors.live
                                            : AppColors.textMuted,
                                      ),
                                      onPressed: () => setState(
                                        () => _helpful[f.$1] = false,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      NeonCard(
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.contactSupport,
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.headset_mic, color: AppColors.gold),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Still need help? Contact support',
                                style: TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Icon(Icons.chevron_right, color: AppColors.gold),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Create a support ticket. Pops with the subject string when submitted.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key});

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  final _subject = TextEditingController();
  final _body = TextEditingController();
  int _cat = 0;
  int _attached = 0;
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String? e;
    if (_subject.text.trim().isEmpty) {
      e = 'Add a subject';
    } else if (_body.text.trim().length < 10) {
      e = 'Describe the issue in at least 10 characters';
    }
    setState(() => _err = e);
    if (e != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    Navigator.pop(context, _subject.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'New Ticket',
      titleIcon: Icons.confirmation_number,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const SectionTitle('Topic', padding: EdgeInsets.fromLTRB(2, 4, 2, 8)),
          ChoiceChips(
            options: const [
              'Account',
              'Payments',
              'Live',
              'Gifts & coins',
              'Technical',
              'Other',
            ],
            selected: _cat,
            onChanged: (i) => setState(() => _cat = i),
          ),
          const SizedBox(height: 14),
          NeonTextField(
            hint: 'Subject',
            icon: Icons.title,
            controller: _subject,
            maxLength: 80,
          ),
          const SizedBox(height: 10),
          NeonTextField(
            hint: 'Describe your issue…',
            controller: _body,
            maxLines: 6,
            maxLength: 800,
            errorText: _err,
          ),
          const SizedBox(height: 10),
          NeonCard(
            onTap: () async {
              final r = await pickMedia(
                context,
                max: 3,
                title: 'Attach screenshots',
              );
              if (r.isNotEmpty) setState(() => _attached = r.length);
            },
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                const Icon(Icons.attach_file, color: AppColors.gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _attached == 0
                        ? 'Attach screenshots (optional)'
                        : '$_attached screenshot(s) attached',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.gold),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GreenButton(
            label: 'Submit Ticket',
            loading: _busy,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class _TMsg {
  const _TMsg(this.text, this.mine, this.time);

  final String text;
  final bool mine;
  final String time;
}

/// Ticket conversation with status timeline and reply box.
class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key});

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  final _reply = TextEditingController();
  late final List<_TMsg> _msgs = [
    const _TMsg(
      'Hi, my recharge of ₹500 is not showing in my wallet.',
      true,
      '20 Nov, 6:02 PM',
    ),
    const _TMsg(
      'Thanks for reaching out. Could you share the transaction ID?',
      false,
      '20 Nov, 6:30 PM',
    ),
    const _TMsg('TX-90144', true, '20 Nov, 6:41 PM'),
  ];

  @override
  void dispose() {
    _reply.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t =
        routeArgs<TicketArgs>(context) ??
        const TicketArgs('TCK-458722', 'Payment not reflected', 'In Review');
    final idx = t.status == 'Resolved' ? 2 : 1;
    return AppScaffold(
      title: t.id,
      titleIcon: Icons.confirmation_number,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: NeonCard(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          t.subject,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      StatusChip(t.status),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        Icon(
                          i <= idx
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 18,
                          color: i <= idx
                              ? AppColors.emeraldBright
                              : AppColors.textMuted,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          ['Submitted', 'In review', 'Resolved'][i],
                          style: TextStyle(
                            fontSize: 11.5,
                            color: i <= idx
                                ? Colors.white
                                : AppColors.textMuted,
                          ),
                        ),
                        if (i < 2)
                          Expanded(
                            child: Container(
                              height: 1.5,
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              color: i < idx
                                  ? AppColors.emeraldBright
                                  : AppColors.textMuted.withValues(alpha: 0.4),
                            ),
                          ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
              children: [
                for (final m in _msgs)
                  Align(
                    alignment: m.mine
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.sizeOf(context).width * 0.76,
                      ),
                      decoration: BoxDecoration(
                        color: m.mine
                            ? const Color(0xFF0E5A1E)
                            : AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.gold.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!m.mine)
                            const Text(
                              'Support',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: AppColors.goldLight,
                              ),
                            ),
                          Text(m.text, style: const TextStyle(height: 1.3)),
                          const SizedBox(height: 3),
                          Text(
                            m.time,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (t.status == 'Resolved')
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'This ticket is resolved.',
                style: TextStyle(color: AppColors.textMuted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: NeonTextField(
                      hint: 'Write a reply…',
                      controller: _reply,
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _send,
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: AppColors.emeraldGradient,
                        border: Border.all(color: AppColors.gold, width: 1.4),
                      ),
                      child: const Icon(Icons.send_rounded, size: 22),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _send() {
    final t = _reply.text.trim();
    if (t.isEmpty) return;
    setState(() => _msgs.add(_TMsg(t, true, 'Now')));
    _reply.clear();
  }
}

/// Step-by-step user guides.
class UserGuideScreen extends StatelessWidget {
  const UserGuideScreen({super.key});

  static const _guides = <(IconData, String, List<String>)>[
    (
      Icons.rocket_launch,
      'Getting started',
      [
        'Create an account or sign in',
        'Complete your profile',
        'Follow a few hosts',
        'Explore live rooms from Home',
      ],
    ),
    (
      Icons.videocam,
      'Going live',
      [
        'Tap the green Go Live button',
        'Allow camera and microphone',
        'Add a title and category',
        'Press Start Live Now',
      ],
    ),
    (
      Icons.card_giftcard,
      'Sending gifts',
      [
        'Open a live room',
        'Tap the gift button',
        'Choose a gift and tap Send',
        'Recharge if you need more coins',
      ],
    ),
    (
      Icons.account_balance_wallet,
      'Wallet & recharge',
      [
        'Open Wallet',
        'Pick a coin package',
        'Choose a payment method',
        'Coins are added after confirmation',
      ],
    ),
    (
      Icons.verified_user,
      'Becoming a host',
      [
        'Profile → Become a Verified Host',
        'Upload your ID documents',
        'Wait for review',
        'Start earning from gifts',
      ],
    ),
    (
      Icons.shield,
      'Staying safe',
      [
        'Never share your password or OTP',
        'Report suspicious users',
        'Use Block for unwanted contact',
        'Contact support if unsure',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'User Guide',
      titleIcon: Icons.menu_book,
      body: ListView(
        padding: kBodyPadding,
        children: [
          for (final g in _guides)
            MenuRow(
              icon: g.$1,
              title: g.$2,
              subtitle: '${g.$3.length} steps',
              onTap: () => showNeonSheet<void>(
                context,
                builder: (ctx) => Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(child: GoldText(g.$2, size: 21)),
                      const SizedBox(height: 12),
                      for (var i = 0; i < g.$3.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: AppColors.emeraldGradient,
                                  border: Border.all(color: AppColors.gold),
                                ),
                                child: Text(
                                  '${i + 1}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  g.$3[i],
                                  style: const TextStyle(height: 1.3),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                      GreenButton(
                        label: 'Got it',
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Contact support: channels, hours and live chat with the support team.
class ContactSupportScreen extends StatelessWidget {
  const ContactSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    void channel(IconData icon, String name, String handle, Color color) {
      showNeonSheet<void>(
        context,
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 56),
              const SizedBox(height: 6),
              Text(
                name,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                handle,
                style: const TextStyle(
                  color: AppColors.gold,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Usual reply time: within a few hours',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              GreenButton(
                label: 'Copy',
                icon: Icons.copy,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: handle));
                  Navigator.pop(ctx);
                  showMock(context, '$name contact copied.');
                },
              ),
            ],
          ),
        ),
      );
    }

    return AppScaffold(
      title: 'Contact Us',
      titleIcon: Icons.headset_mic,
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
                const MockAvatar(name: 'Support', size: 56),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Clefgolive Support',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        'Online • 24/7 for urgent issues',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.emeraldBright,
                        ),
                      ),
                    ],
                  ),
                ),
                GreenButton(
                  label: 'Chat',
                  icon: Icons.chat,
                  expand: false,
                  height: 40,
                  fontSize: 14,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.chat,
                    arguments: 'Clefgolive Support',
                  ),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Channels',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          MenuRow(
            icon: Icons.chat,
            iconColor: const Color(0xFF25D366),
            title: 'WhatsApp',
            subtitle: '24/7 support',
            onTap: () => channel(
              Icons.chat,
              'WhatsApp',
              '+91 98765 43210',
              const Color(0xFF25D366),
            ),
          ),
          MenuRow(
            icon: Icons.send,
            iconColor: const Color(0xFF2AABEE),
            title: 'Telegram',
            subtitle: 't.me/Clefgolive',
            onTap: () => channel(
              Icons.send,
              'Telegram',
              't.me/Clefgolive',
              const Color(0xFF2AABEE),
            ),
          ),
          MenuRow(
            icon: Icons.email,
            iconColor: AppColors.purple,
            title: 'Email',
            subtitle: 'support@clefgolive.com',
            onTap: () => channel(
              Icons.email,
              'Email',
              'support@clefgolive.com',
              AppColors.purple,
            ),
          ),
          MenuRow(
            icon: Icons.phone,
            title: 'Phone',
            subtitle: '9 AM – 9 PM IST',
            onTap: () => channel(
              Icons.phone,
              'Phone',
              '+91 98765 00000',
              AppColors.gold,
            ),
          ),
          const SectionTitle(
            'More help',
            padding: EdgeInsets.fromLTRB(2, 10, 2, 8),
          ),
          MenuRow(
            icon: Icons.help,
            title: 'Browse FAQs',
            onTap: () => Navigator.pushNamed(context, AppRoutes.faq),
          ),
          MenuRow(
            icon: Icons.flag,
            title: 'Report a problem',
            onTap: () => Navigator.pushNamed(context, AppRoutes.report),
          ),
        ],
      ),
    );
  }
}
