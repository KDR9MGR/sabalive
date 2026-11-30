import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';

/// 3-step reset: identify account → verify code → set new password.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _step = 0;
  final _id = TextEditingController();
  final _code = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  String? _err;

  @override
  void dispose() {
    for (final c in [_id, _code, _pass, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  void _continue() {
    String? e;
    switch (_step) {
      case 0:
        if (_id.text.trim().isEmpty) {
          e = 'Enter your Clefgolive ID, mobile or email';
        }
      case 1:
        if (_code.text.trim().length < 6) {
          e = 'Enter the 6-digit verification code';
        }
      case 2:
        if (_pass.text.length < 6) {
          e = 'Password must be at least 6 characters';
        } else if (_pass.text != _confirm.text) {
          e = 'Passwords do not match';
        }
    }
    if (kMockFreeLogin) e = null;
    setState(() => _err = e);
    if (e != null) return;
    if (_step < 2) {
      setState(() => _step++);
    } else {
      showMock(context, 'Password reset successful. Please log in.');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Find your account', 'Verify code', 'Create new password'];
    const buttons = ['Send Code', 'Verify Code', 'Reset Password'];
    return AppScaffold(
      title: 'Reset Password',
      titleIcon: Icons.lock_reset,
      body: ListView(
        padding: kBodyPadding,
        children: [
          // Stepper
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                _dot(i),
                if (i < 2)
                  Expanded(
                    child: Container(
                      height: 2,
                      color: i < _step
                          ? AppColors.emeraldBright
                          : AppColors.textMuted.withValues(alpha: 0.4),
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          NeonCard(
            radius: 22,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Step ${_step + 1} of 3',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  titles[_step],
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.gold,
                  ),
                ),
                const SizedBox(height: 14),
                if (_step == 0)
                  NeonTextField(
                    hint: 'Clefgolive ID / Mobile / Email',
                    icon: Icons.person_search_outlined,
                    controller: _id,
                    errorText: _err,
                  )
                else if (_step == 1) ...[
                  const Text(
                    'We sent a verification code to confirm you own this account.',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  NeonTextField(
                    hint: '6-digit code',
                    icon: Icons.pin_outlined,
                    controller: _code,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    errorText: _err,
                  ),
                ] else ...[
                  NeonTextField(
                    hint: 'New password',
                    icon: Icons.lock_outline,
                    controller: _pass,
                    obscure: true,
                  ),
                  const SizedBox(height: 12),
                  NeonTextField(
                    hint: 'Confirm new password',
                    icon: Icons.lock_reset,
                    controller: _confirm,
                    obscure: true,
                    errorText: _err,
                  ),
                ],
                const SizedBox(height: 18),
                GreenButton(label: buttons[_step], onPressed: _continue),
                if (_step > 0)
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() {
                        _step--;
                        _err = null;
                      }),
                      child: const Text(
                        'Back',
                        style: TextStyle(color: AppColors.gold),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const NeonCard(
            borderColor: AppColors.emerald,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Why reset password?',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                SizedBox(height: 8),
                _Bullet('Secure your account'),
                _Bullet('Prevent unauthorized access'),
                _Bullet('Keep your data safe'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          NeonCard(
            onTap: () => Navigator.pushNamed(context, AppRoutes.help),
            child: const Row(
              children: [
                Icon(Icons.headset_mic_outlined, color: AppColors.gold),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Need help? Contact our support team',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(Icons.chevron_right, color: AppColors.gold),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(int i) {
    final done = i < _step;
    final active = i == _step;
    return Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: done || active ? AppColors.emeraldGradient : null,
        color: done || active ? null : Colors.black,
        border: Border.all(
          color: active || done ? AppColors.gold : AppColors.textMuted,
          width: 1.4,
        ),
      ),
      child: done
          ? const Icon(Icons.check, size: 18)
          : Text(
              '${i + 1}',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle,
            color: AppColors.emeraldBright,
            size: 17,
          ),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
