import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/background.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';

/// Login / Register with validation states (mock — no backend).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  int _tab = 0; // 0 login, 1 register
  bool _remember = true;
  bool _terms = false;
  bool _busy = false;
  String _language = 'English';

  final _id = TextEditingController();
  final _pass = TextEditingController();
  final _name = TextEditingController();
  final _confirm = TextEditingController();
  final _referral = TextEditingController();
  final _errors = <String, String?>{};

  @override
  void dispose() {
    for (final c in [_id, _pass, _name, _confirm, _referral]) {
      c.dispose();
    }
    super.dispose();
  }

  bool _validId(String v) {
    final s = v.trim();
    final phone = RegExp(r'^\+?[0-9]{8,14}$');
    final email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
    return phone.hasMatch(s) || email.hasMatch(s);
  }

  /// Field checks. Skipped entirely while [kMockFreeLogin] is on.
  Map<String, String?> _validate() {
    final errs = <String, String?>{};
    if (kMockFreeLogin) return errs;
    if (_id.text.trim().isEmpty) {
      errs['id'] = 'Enter your mobile number or email';
    } else if (!_validId(_id.text)) {
      errs['id'] = 'Enter a valid mobile number or email';
    }
    if (_pass.text.isEmpty) {
      errs['pass'] = 'Enter your password';
    } else if (_pass.text.length < 6) {
      errs['pass'] = 'Password must be at least 6 characters';
    }
    if (_tab == 1) {
      if (_name.text.trim().length < 3) {
        errs['name'] = 'Display name must be at least 3 characters';
      }
      if (_confirm.text != _pass.text) {
        errs['confirm'] = 'Passwords do not match';
      }
      if (!_terms) errs['terms'] = 'Please accept the Terms & Privacy Policy';
    }
    return errs;
  }

  Future<void> _submit() async {
    final errs = _validate();
    setState(() {
      _errors
        ..clear()
        ..addAll(errs);
    });
    if (errs.isNotEmpty) return;

    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() => _busy = false);
    if (_tab == 1) {
      // Keep the login screen underneath so OTP's "Change" can go back.
      Navigator.pushNamed(context, AppRoutes.otp);
    } else {
      Navigator.pushNamedAndRemoveUntil(context, AppRoutes.main, (r) => false);
    }
  }

  /// Social sign-in buttons: signed in straight away in the mock build.
  Future<void> _socialSignIn(String provider) async {
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.pushNamedAndRemoveUntil(context, AppRoutes.main, (r) => false);
  }

  void _pickLanguage() {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GoldText('Select Language', size: 18),
            const SizedBox(height: 10),
            for (final l in ['English', 'हिन्दी', 'العربية', 'বাংলা', 'اردو'])
              ListTile(
                title: Text(l),
                trailing: l == _language
                    ? const Icon(
                        Icons.check_circle,
                        color: AppColors.emeraldBright,
                      )
                    : null,
                onTap: () {
                  setState(() => _language = l);
                  Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final login = _tab == 0;
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: AppBackground(
        intensity: 1.5,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: GestureDetector(
                    onTap: _pickLanguage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.language, size: 17),
                          const SizedBox(width: 6),
                          Text(
                            _language,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const Icon(Icons.keyboard_arrow_down, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                const BrandLogo(size: 36, stacked: true),
                const SizedBox(height: 18),
                NeonCard(
                  radius: 28,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.72),
                      Colors.black.withValues(alpha: 0.88),
                    ],
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: AppColors.gold.withValues(alpha: 0.4),
                          ),
                        ),
                        child: NeonTabs(
                          labels: const ['Login', 'Register'],
                          icons: const [
                            Icons.person,
                            Icons.person_add_alt_1_outlined,
                          ],
                          selected: _tab,
                          expand: true,
                          padding: EdgeInsets.zero,
                          height: 42,
                          fontSize: 15,
                          onChanged: (i) => setState(() {
                            _tab = i;
                            _errors.clear();
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (!login) ...[
                        NeonTextField(
                          hint: 'Display name',
                          icon: Icons.badge_outlined,
                          controller: _name,
                          errorText: _errors['name'],
                          textInputAction: TextInputAction.next,
                        ),
                        const SizedBox(height: 12),
                      ],
                      NeonTextField(
                        hint: 'Mobile Number / Email',
                        icon: Icons.phone_iphone,
                        controller: _id,
                        keyboardType: TextInputType.emailAddress,
                        errorText: _errors['id'],
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 12),
                      NeonTextField(
                        hint: 'Password',
                        icon: Icons.lock_outline,
                        controller: _pass,
                        obscure: true,
                        errorText: _errors['pass'],
                        textInputAction: login
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onSubmitted: login ? (_) => _submit() : null,
                      ),
                      if (!login) ...[
                        const SizedBox(height: 12),
                        NeonTextField(
                          hint: 'Confirm password',
                          icon: Icons.lock_reset,
                          controller: _confirm,
                          obscure: true,
                          errorText: _errors['confirm'],
                        ),
                        const SizedBox(height: 12),
                        NeonTextField(
                          hint: 'Referral / Agency code (optional)',
                          icon: Icons.card_giftcard,
                          controller: _referral,
                        ),
                      ],
                      const SizedBox(height: 10),
                      if (login)
                        Row(
                          children: [
                            _check(
                              _remember,
                              (v) => setState(() => _remember = v),
                            ),
                            const SizedBox(width: 8),
                            const Text(
                              'Remember Me',
                              style: TextStyle(fontSize: 13),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: () => Navigator.pushNamed(
                                context,
                                AppRoutes.forgotPassword,
                              ),
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  color: AppColors.gold,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppColors.gold,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _check(
                                  _terms,
                                  (v) => setState(() => _terms = v),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: GestureDetector(
                                    onTap: () => Navigator.pushNamed(
                                      context,
                                      AppRoutes.terms,
                                    ),
                                    child: const Text.rich(
                                      TextSpan(
                                        text: 'I agree to the ',
                                        children: [
                                          TextSpan(
                                            text: 'Terms of Service',
                                            style: TextStyle(
                                              color: AppColors.gold,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                          TextSpan(text: ' and '),
                                          TextSpan(
                                            text: 'Privacy Policy',
                                            style: TextStyle(
                                              color: AppColors.gold,
                                              decoration:
                                                  TextDecoration.underline,
                                            ),
                                          ),
                                        ],
                                      ),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.3,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_errors['terms'] != null)
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 32,
                                  top: 4,
                                ),
                                child: Text(
                                  _errors['terms']!,
                                  style: const TextStyle(
                                    color: Color(0xFFFF6B6B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),
                      GreenButton(
                        label: login ? 'Login' : 'Create Account',
                        trailing: Icons.arrow_forward_rounded,
                        loading: _busy,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: _line()),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'Or Login With',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                          Expanded(child: _line()),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _social(
                            'G',
                            Colors.white,
                            const Color(0xFF4285F4),
                            'Google',
                          ),
                          _social(
                            'f',
                            const Color(0xFF1877F2),
                            Colors.white,
                            'Facebook',
                          ),
                          _socialIcon(
                            Icons.apple,
                            Colors.white,
                            Colors.black,
                            'Apple',
                          ),
                          _socialIcon(
                            Icons.send_rounded,
                            const Color(0xFF2AABEE),
                            Colors.white,
                            'Telegram',
                          ),
                          _socialIcon(
                            Icons.chat_rounded,
                            const Color(0xFF25D366),
                            Colors.white,
                            'WhatsApp',
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            login
                                ? 'New to Clefgolive? '
                                : 'Already a member? ',
                            style: const TextStyle(fontSize: 14),
                          ),
                          GestureDetector(
                            onTap: () => setState(() {
                              _tab = login ? 1 : 0;
                              _errors.clear();
                            }),
                            child: Text(
                              login ? 'Register Now →' : 'Login →',
                              style: const TextStyle(
                                color: AppColors.gold,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                decoration: TextDecoration.underline,
                                decorationColor: AppColors.gold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (kMockFreeLogin)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Text(
                      'Mock build: any details (or none) will sign you in.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pushNamedAndRemoveUntil(
                        context,
                        AppRoutes.main,
                        (r) => false,
                      ),
                      child: const Text(
                        'Continue as Guest',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                    const Text(
                      '•',
                      style: TextStyle(color: AppColors.textMuted),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.directory),
                      child: const Text(
                        'Preview all screens',
                        style: TextStyle(color: AppColors.gold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Trust(Icons.verified_user_outlined, 'Secure & Safe'),
                    _Trust(Icons.bolt, 'Fast Login'),
                    _Trust(Icons.groups_2_outlined, 'Global Users'),
                    _Trust(Icons.headset_mic_outlined, '24/7 Support'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _line() => Container(
    height: 1.2,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [
          Colors.transparent,
          AppColors.emeraldBright,
          Colors.transparent,
        ],
      ),
    ),
  );

  Widget _check(bool v, ValueChanged<bool> on) {
    return GestureDetector(
      onTap: () => on(!v),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          gradient: v ? AppColors.emeraldGradient : null,
          color: v ? null : Colors.black,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.gold, width: 1.2),
        ),
        child: v ? const Icon(Icons.check, size: 17) : null,
      ),
    );
  }

  Widget _social(String glyph, Color bg, Color fg, String name) {
    return _socialShell(
      bg,
      name,
      Text(
        glyph,
        style: TextStyle(color: fg, fontSize: 24, fontWeight: FontWeight.w900),
      ),
    );
  }

  Widget _socialIcon(IconData icon, Color bg, Color fg, String name) {
    return _socialShell(bg, name, Icon(icon, color: fg, size: 24));
  }

  Widget _socialShell(Color bg, String name, Widget child) {
    return GestureDetector(
      onTap: () => _socialSignIn(name),
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.gold, width: 2),
        ),
        child: child,
      ),
    );
  }
}

class _Trust extends StatelessWidget {
  const _Trust(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: AppColors.gold, size: 24),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
