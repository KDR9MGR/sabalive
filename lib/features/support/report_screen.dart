import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Report / feedback flow: choose type → target + reason → confirmation.
/// Captures the reported target and reason as the requirements describe.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const _types = [
    (
      'Report User',
      'Report inappropriate behavior',
      Icons.person_off_outlined,
      AppColors.live,
    ),
    (
      'Report Content',
      'Report harmful content',
      Icons.report_gmailerrorred,
      AppColors.orange,
    ),
    (
      'Give Feedback',
      'Share your suggestions',
      Icons.chat_bubble_outline,
      AppColors.cyan,
    ),
    (
      'Report Bug',
      'Help us fix issues',
      Icons.bug_report_outlined,
      AppColors.emeraldBright,
    ),
    (
      'Feature Request',
      'Suggest new features',
      Icons.lightbulb_outline,
      AppColors.gold,
    ),
    ('Policy Violation', 'Report policy breach', Icons.gavel, AppColors.purple),
  ];
  static const _reasons = [
    'Spam',
    'Harassment',
    'Inappropriate content',
    'Scam / fraud',
    'Underage user',
    'Other',
  ];

  int? _type;
  int? _reason;
  bool _done = false;
  bool _busy = false;
  String? _err;
  final _target = TextEditingController();
  final _details = TextEditingController();
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = ModalRoute.of(context)?.settings.arguments;
    if (a is String) {
      _target.text = a;
      _type = 0;
    }
  }

  @override
  void dispose() {
    _target.dispose();
    _details.dispose();
    super.dispose();
  }

  bool get _isReport => _type != null && _type! <= 1 || _type == 5;

  Future<void> _submit() async {
    String? e;
    if (_isReport && _target.text.trim().isEmpty) {
      e = 'Enter the user ID, room ID or name you are reporting';
    } else if (_isReport && _reason == null) {
      e = 'Select a reason';
    } else if (_details.text.trim().length < 10) {
      e = 'Please add at least 10 characters of detail';
    }
    setState(() => _err = e);
    if (e != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Report & Feedback',
      titleIcon: Icons.feedback,
      body: _done ? _success() : (_type == null ? _chooser() : _form()),
    );
  }

  Widget _chooser() {
    return ListView(
      padding: kBodyPadding,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(2, 4, 2, 12),
          child: Text(
            'Your voice matters!\nHelp us make Clefgolive even better.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
        ),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: 112,
          children: [
            for (var i = 0; i < _types.length; i++)
              NeonCard(
                onTap: () => setState(() => _type = i),
                borderColor: _types[i].$4,
                padding: const EdgeInsets.all(10),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_types[i].$3, color: _types[i].$4, size: 30),
                    const SizedBox(height: 4),
                    Text(
                      _types[i].$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(
                      _types[i].$2,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _form() {
    final t = _types[_type!];
    return ListView(
      padding: kBodyPadding,
      children: [
        NeonCard(
          borderColor: t.$4,
          child: Row(
            children: [
              Icon(t.$3, color: t.$4, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      t.$2,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _type = null;
                  _err = null;
                }),
                child: const Text(
                  'Change',
                  style: TextStyle(color: AppColors.gold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_isReport) ...[
          NeonTextField(
            hint: 'User ID / Room ID / Name',
            icon: Icons.tag,
            controller: _target,
          ),
          const SectionTitle(
            'Reason',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _reasons.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _reason = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: _reason == i ? AppColors.emeraldGradient : null,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _reason == i
                            ? AppColors.gold
                            : AppColors.textMuted,
                      ),
                    ),
                    child: Text(
                      _reasons[i],
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        NeonTextField(
          hint: 'Describe what happened…',
          controller: _details,
          maxLines: 5,
          maxLength: 500,
          errorText: _err,
        ),
        const SizedBox(height: 14),
        GreenButton(label: 'Submit', loading: _busy, onPressed: _submit),
      ],
    );
  }

  Widget _success() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle,
              color: AppColors.emeraldBright,
              size: 84,
            ),
            const SizedBox(height: 12),
            const GoldText('Thank you!', size: 26),
            const SizedBox(height: 8),
            const Text(
              'Your submission was sent to our team. Reports are reviewed by authorised moderators.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 8),
            const Text(
              'Reference RPT-20481',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 20),
            GreenButton(
              label: 'Done',
              expand: false,
              onPressed: () => Navigator.maybePop(context),
            ),
          ],
        ),
      ),
    );
  }
}
