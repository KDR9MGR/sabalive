import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

enum _Kyc { form, review, verified }

/// Host verification (KYC): documents, submission and review status.
/// KYC fields, document types and retention rules are Pending Confirmation.
class HostKycScreen extends StatefulWidget {
  const HostKycScreen({super.key});

  @override
  State<HostKycScreen> createState() => _HostKycScreenState();
}

class _HostKycScreenState extends State<HostKycScreen> {
  _Kyc _state = _Kyc.form;
  final _name = TextEditingController();
  final _dob = TextEditingController();
  final _uploaded = <String>{};
  int _idType = 0;
  bool _consent = false;
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _dob.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    String? e;
    if (_name.text.trim().length < 3) {
      e = 'Enter your full name as on your ID';
    } else if (_dob.text.trim().isEmpty) {
      e = 'Enter your date of birth';
    } else if (!_uploaded.containsAll(['Front', 'Back', 'Selfie'])) {
      e = 'Upload the front, back and a selfie';
    } else if (!_consent) {
      e = 'Please accept the data-processing consent';
    }
    setState(() => _err = e);
    if (e != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _state = _Kyc.review;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Host Verification',
      titleIcon: Icons.verified_user,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _timeline(),
          const SizedBox(height: 14),
          if (_state == _Kyc.form) ..._form() else _status(),
        ],
      ),
    );
  }

  Widget _timeline() {
    final idx = _state.index;
    Widget step(int i, String label, IconData icon) {
      final done = i < idx || (i == idx && _state == _Kyc.verified);
      final active = i == idx;
      final c = done
          ? AppColors.emeraldBright
          : active
          ? AppColors.gold
          : AppColors.textMuted;
      return Expanded(
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.withValues(alpha: 0.14),
                border: Border.all(color: c, width: 2),
              ),
              child: Icon(done ? Icons.check : icon, color: c),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: c,
              ),
            ),
          ],
        ),
      );
    }

    return NeonCard(
      child: Row(
        children: [
          step(0, 'Submit', Icons.upload_file),
          step(1, 'In Review', Icons.hourglass_top),
          step(2, 'Verified', Icons.verified),
        ],
      ),
    );
  }

  List<Widget> _form() {
    return [
      const MockNote(
        'KYC fields, accepted documents, reviewer roles and data retention are Pending Confirmation.',
      ),
      NeonTextField(
        hint: 'Full name (as on ID)',
        icon: Icons.badge_outlined,
        controller: _name,
      ),
      const SizedBox(height: 10),
      NeonTextField(
        hint: 'Date of birth (DD/MM/YYYY)',
        icon: Icons.cake_outlined,
        controller: _dob,
        keyboardType: TextInputType.datetime,
      ),
      const SectionTitle(
        'Document type',
        padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
      ),
      NeonTabs(
        labels: const ['Government ID', 'Passport', 'Licence'],
        selected: _idType,
        expand: true,
        padding: EdgeInsets.zero,
        height: 34,
        fontSize: 12,
        onChanged: (i) => setState(() => _idType = i),
      ),
      const SectionTitle('Upload', padding: EdgeInsets.fromLTRB(2, 14, 2, 8)),
      Row(
        children: [
          for (final k in const [
            ('Front', Icons.credit_card),
            ('Back', Icons.flip),
            ('Selfie', Icons.face),
          ])
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(
                    () => _uploaded.contains(k.$1)
                        ? _uploaded.remove(k.$1)
                        : _uploaded.add(k.$1),
                  ),
                  child: Container(
                    height: 100,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _uploaded.contains(k.$1)
                            ? AppColors.emeraldBright
                            : AppColors.gold.withValues(alpha: 0.5),
                        width: 1.4,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _uploaded.contains(k.$1) ? Icons.check_circle : k.$2,
                          color: _uploaded.contains(k.$1)
                              ? AppColors.emeraldBright
                              : AppColors.gold,
                          size: 30,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          k.$1,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                        Text(
                          _uploaded.contains(k.$1) ? 'Uploaded' : 'Tap to add',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: () => setState(() => _consent = !_consent),
            child: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                gradient: _consent ? AppColors.emeraldGradient : null,
                color: _consent ? null : Colors.black,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.gold),
              ),
              child: _consent ? const Icon(Icons.check, size: 17) : null,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'I consent to Clefgolive processing my documents for identity verification.',
              style: TextStyle(fontSize: 12.5, height: 1.35),
            ),
          ),
        ],
      ),
      if (_err != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _err!,
            style: const TextStyle(
              color: Color(0xFFFF6B6B),
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ),
      const SizedBox(height: 14),
      GreenButton(
        label: 'Submit for Review',
        loading: _busy,
        onPressed: _submit,
      ),
    ];
  }

  Widget _status() {
    final review = _state == _Kyc.review;
    return NeonCard(
      radius: 20,
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Icon(
            review ? Icons.hourglass_top : Icons.verified,
            color: review ? AppColors.gold : AppColors.emeraldBright,
            size: 70,
          ),
          const SizedBox(height: 10),
          Text(
            review ? 'Under review' : 'Verified Host',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            review
                ? 'We received your documents. An authorised reviewer will check them and update the status here.'
                : 'Congratulations! Your host account is verified.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 14),
          StatusChip(review ? 'In Review' : 'Verified'),
          const SizedBox(height: 16),
          if (review)
            Column(
              children: [
                const Text(
                  'Preview state',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    MiniButton(
                      label: 'Mark Verified',
                      onPressed: () => setState(() => _state = _Kyc.verified),
                    ),
                    const SizedBox(width: 8),
                    MiniButton(
                      label: 'Reject',
                      filled: false,
                      color: AppColors.live,
                      onPressed: () {
                        setState(() => _state = _Kyc.form);
                        showMock(
                          context,
                          'Application rejected: please re-submit clearer documents.',
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
