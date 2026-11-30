import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/neon.dart';

/// Terms of Service, Privacy Policy and Community Guidelines.
/// The copy is draft placeholder text — final legal wording must be supplied
/// by the client.
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  int _tab = 0;
  bool _init = false;

  static const _docs = <(String, List<(String, String)>)>[
    (
      'Terms',
      [
        (
          '1. Using Clefgolive',
          'You must be of legal age in your region to create an account. You are responsible for the activity on your account and for keeping your login details private.',
        ),
        (
          '2. Virtual items & coins',
          'Coins, diamonds and gifts are virtual items with no cash value unless the app explicitly says otherwise. Purchases are processed by the payment provider and credited after confirmation.',
        ),
        (
          '3. Live content',
          'Hosts are responsible for what they broadcast. Content that breaks the Community Guidelines may be removed and accounts may be restricted.',
        ),
        (
          '4. Hosts, agencies & payouts',
          'Host earnings, agency commission and withdrawals follow the written business rules agreed with Clefgolive. Rules that are not yet confirmed are not in effect.',
        ),
        (
          '5. Termination',
          'You can delete your account at any time from Settings. We may suspend accounts that violate these terms.',
        ),
      ],
    ),
    (
      'Privacy',
      [
        (
          'Information we collect',
          'Profile details you provide, activity in rooms and chats, device information, and payment references supplied by the payment provider.',
        ),
        (
          'How we use it',
          'To run the service, show relevant rooms, prevent fraud, support you and keep the community safe.',
        ),
        (
          'Sharing',
          'We share data only with service providers working for Clefgolive (streaming, notifications, payments) and where required by law.',
        ),
        (
          'Your choices',
          'You can edit your profile, manage notification and privacy settings, download or delete your data from Settings.',
        ),
        (
          'Retention',
          'Retention periods and KYC document handling are pending confirmation with the client.',
        ),
      ],
    ),
    (
      'Guidelines',
      [
        ('Be respectful', 'No harassment, hate speech, bullying or threats.'),
        (
          'Keep it safe',
          'No nudity, sexual content, violence, dangerous acts or content involving minors.',
        ),
        (
          'No scams',
          'Do not ask for money outside the app, impersonate others or manipulate gifts and rankings.',
        ),
        (
          'Report problems',
          'Use Report on any user, room or message. Moderators review reports and may take action.',
        ),
      ],
    ),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = routeArgs<int>(context);
    if (a != null && a >= 0 && a < _docs.length) _tab = a;
  }

  @override
  Widget build(BuildContext context) {
    final doc = _docs[_tab];
    return AppScaffold(
      title: 'Terms & Policies',
      titleIcon: Icons.description,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Terms', 'Privacy', 'Guidelines'],
            selected: _tab,
            expand: true,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13.5,
          ),
          Expanded(
            child: ListView(
              padding: kBodyPadding,
              children: [
                const SizedBox(height: 8),
                const MockNote(
                  'Draft placeholder text. Final legal wording will be supplied by the client.',
                ),
                for (final s in doc.$2)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.$1,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: AppColors.gold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.$2,
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Center(
                    child: Text(
                      'Last updated 29 Nov 2026 • Version 1.0',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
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
