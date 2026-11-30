import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/tiles.dart';

Widget _head(String t) => Padding(
  padding: const EdgeInsets.fromLTRB(2, 14, 2, 8),
  child: GoldText(t, size: 16),
);

/// Account settings: ID, sign-in methods, linked accounts, data and deletion.
class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({super.key});

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  bool _emailVerified = false;
  final _linked = <String, bool>{
    'Google': true,
    'Facebook': false,
    'Apple': false,
    'Telegram': true,
  };
  bool _requested = false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Account Settings',
      titleIcon: Icons.manage_accounts,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _head('Profile'),
          MenuRow(
            icon: Icons.person,
            title: 'Edit profile',
            subtitle: 'Name, photo, bio and details',
            onTap: () => Navigator.pushNamed(context, AppRoutes.editProfile),
          ),
          MenuRow(
            icon: Icons.tag,
            title: 'Clefgolive ID',
            subtitle: '102925',
            trailing: IconButton(
              icon: const Icon(Icons.copy, color: AppColors.gold, size: 20),
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: '102925'));
                showMock(context, 'ID copied.');
              },
            ),
          ),
          _head('Sign-in'),
          const MenuRow(
            icon: Icons.phone_android,
            title: 'Phone number',
            subtitle: '+91 98765 43210',
            trailing: StatusChip('Verified'),
          ),
          MenuRow(
            icon: Icons.email_outlined,
            title: 'Email address',
            subtitle: _emailVerified ? 'angel@example.com' : 'Not added',
            trailing: _emailVerified
                ? const StatusChip('Verified')
                : const Icon(Icons.chevron_right, color: AppColors.gold),
            onTap: _emailVerified
                ? null
                : () async {
                    final ok = await Navigator.pushNamed<bool>(
                      context,
                      AppRoutes.verifyContact,
                      arguments: 'email',
                    );
                    if (ok == true && context.mounted) {
                      setState(() => _emailVerified = true);
                    }
                  },
          ),
          MenuRow(
            icon: Icons.password,
            title: 'Password',
            subtitle: 'Last changed 3 months ago',
            onTap: () => Navigator.pushNamed(context, AppRoutes.changePassword),
          ),
          _head('Linked accounts'),
          for (final e in _linked.entries)
            SwitchRow(
              icon: switch (e.key) {
                'Google' => Icons.g_mobiledata,
                'Facebook' => Icons.facebook,
                'Apple' => Icons.apple,
                _ => Icons.send,
              },
              title: e.key,
              subtitle: e.value ? 'Linked' : 'Not linked',
              value: e.value,
              onChanged: (v) async {
                if (!v) {
                  final ok = await confirmDialog(
                    context,
                    title: 'Unlink ${e.key}?',
                    message:
                        'You will no longer be able to sign in with ${e.key}.',
                    confirmLabel: 'Unlink',
                    destructive: true,
                  );
                  if (!ok) return;
                }
                setState(() => _linked[e.key] = v);
              },
            ),
          _head('Your data'),
          MenuRow(
            icon: Icons.download,
            title: 'Download my data',
            subtitle: _requested
                ? 'Request received — we will email you a link'
                : 'Request a copy of your information',
            trailing: _requested ? const StatusChip('Pending') : null,
            onTap: _requested
                ? null
                : () {
                    setState(() => _requested = true);
                    showMock(context, 'Data export requested.');
                  },
          ),
          MenuRow(
            icon: Icons.delete_forever,
            iconColor: AppColors.live,
            title: 'Delete account',
            subtitle: 'Permanently remove your account',
            onTap: () => Navigator.pushNamed(context, AppRoutes.deleteAccount),
          ),
        ],
      ),
    );
  }
}

/// Notification settings: delivery, categories and quiet hours.
class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  bool _push = true;
  bool _inApp = true;
  bool _email = false;
  final _cats = <String, bool>{
    'New followers': true,
    'Messages': true,
    'Gifts received': true,
    'Hosts I follow go live': true,
    'Events & rewards': true,
    'System announcements': true,
    'Promotions': false,
  };
  bool _quiet = false;
  TimeOfDay _from = const TimeOfDay(hour: 23, minute: 0);
  TimeOfDay _to = const TimeOfDay(hour: 7, minute: 0);
  int _sound = 0;

  Future<void> _pick(bool from) async {
    final t = await showTimePicker(
      context: context,
      initialTime: from ? _from : _to,
    );
    if (t != null) setState(() => from ? _from = t : _to = t);
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Notifications',
      titleIcon: Icons.notifications_active,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const MockNote(
            'Push delivery needs provider credentials and device permission; it can also be limited by the OS.',
          ),
          _head('Delivery'),
          SwitchRow(
            icon: Icons.notifications,
            title: 'Push notifications',
            value: _push,
            onChanged: (v) => setState(() => _push = v),
          ),
          SwitchRow(
            icon: Icons.phone_android,
            title: 'In-app banners',
            value: _inApp,
            onChanged: (v) => setState(() => _inApp = v),
          ),
          SwitchRow(
            icon: Icons.email,
            title: 'Email updates',
            value: _email,
            onChanged: (v) => setState(() => _email = v),
          ),
          _head('What to notify me about'),
          for (final e in _cats.entries)
            SwitchRow(
              icon: Icons.circle_notifications,
              title: e.key,
              value: e.value && _push,
              onChanged: _push
                  ? (v) => setState(() => _cats[e.key] = v)
                  : (_) {},
            ),
          _head('Quiet hours'),
          SwitchRow(
            icon: Icons.bedtime,
            title: 'Do not disturb',
            subtitle: 'Mute push notifications on a schedule',
            value: _quiet,
            onChanged: (v) => setState(() => _quiet = v),
          ),
          if (_quiet)
            Row(
              children: [
                Expanded(
                  child: MenuRow(
                    icon: Icons.nightlight,
                    title: _from.format(context),
                    subtitle: 'From',
                    onTap: () => _pick(true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MenuRow(
                    icon: Icons.wb_sunny,
                    title: _to.format(context),
                    subtitle: 'To',
                    onTap: () => _pick(false),
                  ),
                ),
              ],
            ),
          _head('Sound'),
          ChoiceChips(
            options: const ['Default', 'Chime', 'Bell', 'Silent'],
            selected: _sound,
            onChanged: (i) => setState(() => _sound = i),
          ),
        ],
      ),
    );
  }
}

/// Privacy settings: visibility, who can contact me, and discoverability.
class PrivacySettingsScreen extends StatefulWidget {
  const PrivacySettingsScreen({super.key});

  @override
  State<PrivacySettingsScreen> createState() => _PrivacySettingsScreenState();
}

class _PrivacySettingsScreenState extends State<PrivacySettingsScreen> {
  int _profile = 0;
  int _follow = 0;
  int _message = 0;
  bool _online = true;
  bool _location = false;
  bool _gifts = false;
  bool _nearby = true;
  bool _searchById = true;
  bool _ads = false;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Privacy',
      titleIcon: Icons.privacy_tip,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _head('Profile visibility'),
          ChoiceChips(
            options: const ['Public', 'Friends only', 'Private'],
            selected: _profile,
            onChanged: (i) => setState(() => _profile = i),
          ),
          _head('Who can follow me'),
          ChoiceChips(
            options: const ['Everyone', 'Needs my approval'],
            selected: _follow,
            onChanged: (i) => setState(() => _follow = i),
          ),
          _head('Who can message me'),
          ChoiceChips(
            options: const ['Everyone', 'Friends only', 'No one'],
            selected: _message,
            onChanged: (i) => setState(() => _message = i),
          ),
          _head('Activity'),
          SwitchRow(
            icon: Icons.circle,
            title: 'Show online status',
            value: _online,
            onChanged: (v) => setState(() => _online = v),
          ),
          SwitchRow(
            icon: Icons.place,
            title: 'Share approximate location',
            value: _location,
            onChanged: (v) => setState(() => _location = v),
          ),
          SwitchRow(
            icon: Icons.card_giftcard,
            title: 'Show gifts on my profile',
            value: _gifts,
            onChanged: (v) => setState(() => _gifts = v),
          ),
          _head('Discoverability'),
          SwitchRow(
            icon: Icons.near_me,
            title: 'Appear in Nearby',
            value: _nearby,
            onChanged: (v) => setState(() => _nearby = v),
          ),
          SwitchRow(
            icon: Icons.search,
            title: 'Find me by ID or phone',
            value: _searchById,
            onChanged: (v) => setState(() => _searchById = v),
          ),
          SwitchRow(
            icon: Icons.ads_click,
            title: 'Personalised recommendations',
            value: _ads,
            onChanged: (v) => setState(() => _ads = v),
          ),
          _head('Safety'),
          MenuRow(
            icon: Icons.block,
            title: 'Blocked users',
            onTap: () => Navigator.pushNamed(context, AppRoutes.blocked),
          ),
          MenuRow(
            icon: Icons.description,
            title: 'Privacy policy',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.terms, arguments: 1),
          ),
        ],
      ),
    );
  }
}

/// About Clefgolive: version, links, rate, share and update check.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  bool _checking = false;
  String? _updateMsg;

  Future<void> _check() async {
    setState(() {
      _checking = true;
      _updateMsg = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 1400));
    if (mounted) {
      setState(() {
        _checking = false;
        _updateMsg = 'You are on the latest version.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'About',
      titleIcon: Icons.info,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const SizedBox(height: 10),
          const Center(child: BrandLogo(size: 34, stacked: true)),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Version 1.0.0 (build 1)',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Mock UI build — no backend connected',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 16),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                _checking
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: AppColors.gold,
                        ),
                      )
                    : Icon(
                        _updateMsg == null
                            ? Icons.system_update
                            : Icons.check_circle,
                        color: _updateMsg == null
                            ? AppColors.gold
                            : AppColors.emeraldBright,
                      ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _updateMsg ?? 'Check for updates',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                MiniButton(
                  label: 'Check',
                  onPressed: _checking ? null : _check,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          MenuRow(
            icon: Icons.star,
            title: 'Rate Clefgolive',
            onTap: () => showRateDialog(context),
          ),
          MenuRow(
            icon: Icons.share,
            title: 'Share the app',
            onTap: () => showShareSheet(
              context,
              title: 'Share Clefgolive',
              link: 'https://clefgolive.app',
            ),
          ),
          MenuRow(
            icon: Icons.description,
            title: 'Terms of Service',
            onTap: () => Navigator.pushNamed(context, AppRoutes.terms),
          ),
          MenuRow(
            icon: Icons.privacy_tip,
            title: 'Privacy Policy',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.terms, arguments: 1),
          ),
          MenuRow(
            icon: Icons.groups,
            title: 'Community Guidelines',
            onTap: () =>
                Navigator.pushNamed(context, AppRoutes.terms, arguments: 2),
          ),
          MenuRow(
            icon: Icons.code,
            title: 'Open-source licences',
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Clefgolive',
              applicationVersion: '1.0.0',
            ),
          ),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              '© 2026 Clefgolive. All rights reserved.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Verify an email address or phone number (code step is a mock).
/// Route argument: `'email'` or `'phone'`. Pops `true` once verified.
class VerifyContactScreen extends StatefulWidget {
  const VerifyContactScreen({super.key});

  @override
  State<VerifyContactScreen> createState() => _VerifyContactScreenState();
}

class _VerifyContactScreenState extends State<VerifyContactScreen> {
  final _value = TextEditingController();
  final _code = TextEditingController();
  int _step = 0;
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _value.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _next(bool email) async {
    String? e;
    if (_step == 0 && !kMockFreeLogin) {
      final v = _value.text.trim();
      if (email
          ? !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
          : v.length < 8) {
        e = email
            ? 'Enter a valid email address'
            : 'Enter a valid phone number';
      }
    } else if (_step == 1 && !kMockFreeLogin && _code.text.trim().length < 6) {
      e = 'Enter the 6-digit code';
    }
    setState(() => _err = e);
    if (e != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _step++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final email = (routeArgs<String>(context) ?? 'email') == 'email';
    return AppScaffold(
      title: email ? 'Verify Email' : 'Verify Phone',
      titleIcon: email ? Icons.email : Icons.phone_android,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const SizedBox(height: 12),
          if (_step < 2)
            NeonCard(
              radius: 22,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _step == 0 ? 'Step 1 of 2' : 'Step 2 of 2',
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _step == 0
                        ? (email ? 'Add your email' : 'Add your phone')
                        : 'Enter the code',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: AppColors.gold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_step == 0)
                    NeonTextField(
                      hint: email ? 'name@example.com' : 'Phone number',
                      icon: email ? Icons.email_outlined : Icons.phone,
                      controller: _value,
                      keyboardType: email
                          ? TextInputType.emailAddress
                          : TextInputType.phone,
                      errorText: _err,
                    )
                  else ...[
                    Text(
                      'We sent a 6-digit code to ${_value.text.isEmpty ? 'you' : _value.text}.',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    NeonTextField(
                      hint: '6-digit code',
                      icon: Icons.pin,
                      controller: _code,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      errorText: _err,
                    ),
                  ],
                  const SizedBox(height: 16),
                  GreenButton(
                    label: _step == 0 ? 'Send Code' : 'Verify',
                    loading: _busy,
                    onPressed: () => _next(email),
                  ),
                ],
              ),
            )
          else
            NeonCard(
              radius: 22,
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  const Icon(
                    Icons.verified,
                    color: AppColors.emeraldBright,
                    size: 80,
                  ),
                  const SizedBox(height: 8),
                  const GoldText('Verified', size: 26),
                  const SizedBox(height: 4),
                  Text(
                    email
                        ? 'Your email is now verified.'
                        : 'Your phone number is now verified.',
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 18),
                  GreenButton(
                    label: 'Done',
                    onPressed: () => Navigator.pop(context, true),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Change password with a strength meter. Current password is accepted as-is
/// in the mock.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _cur = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  String? _err;
  bool _busy = false;

  @override
  void dispose() {
    _cur.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  double get _strength {
    final p = _new.text;
    var s = 0.0;
    if (p.length >= 6) s += .25;
    if (p.length >= 10) s += .25;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) s += .25;
    if (RegExp(r'[0-9]').hasMatch(p) && RegExp(r'[^A-Za-z0-9]').hasMatch(p)) {
      s += .25;
    }
    return s;
  }

  Future<void> _save() async {
    String? e;
    if (_new.text.length < 6) {
      e = 'New password must be at least 6 characters';
    } else if (_new.text != _confirm.text) {
      e = 'Passwords do not match';
    }
    setState(() => _err = e);
    if (e != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    showMock(context, 'Password changed. Other devices were signed out.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = _strength;
    final (label, color) = s < .3
        ? ('Weak', AppColors.live)
        : s < .6
        ? ('Fair', AppColors.orange)
        : s < .9
        ? ('Good', AppColors.gold)
        : ('Strong', AppColors.emeraldBright);
    return AppScaffold(
      title: 'Change Password',
      titleIcon: Icons.password,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const SizedBox(height: 8),
          NeonTextField(
            hint: 'Current password',
            icon: Icons.lock_outline,
            controller: _cur,
            obscure: true,
          ),
          const SizedBox(height: 12),
          NeonTextField(
            hint: 'New password',
            icon: Icons.lock,
            controller: _new,
            obscure: true,
            onChanged: (_) => setState(() => _err = null),
          ),
          if (_new.text.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: NeonProgress(value: s, color: color, height: 8),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          NeonTextField(
            hint: 'Confirm new password',
            icon: Icons.lock_reset,
            controller: _confirm,
            obscure: true,
            errorText: _err,
          ),
          const SizedBox(height: 10),
          const Text(
            'Use 10+ characters with upper and lower case letters, numbers and symbols.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.textMuted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          GreenButton(
            label: 'Update Password',
            loading: _busy,
            onPressed: _save,
          ),
          Center(
            child: TextButton(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.forgotPassword),
              child: const Text(
                'Forgot current password?',
                style: TextStyle(color: AppColors.gold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Login activity: devices and recent sign-ins with "not me" handling.
class LoginActivityScreen extends StatefulWidget {
  const LoginActivityScreen({super.key});

  @override
  State<LoginActivityScreen> createState() => _LoginActivityScreenState();
}

class _LoginActivityScreenState extends State<LoginActivityScreen> {
  final _items = <(String, String, String, bool)>[
    ('This device — Android', 'Mumbai, IN', 'Active now', true),
    ('Chrome on Windows', 'Pune, IN', 'Yesterday, 9:12 PM', false),
    ('Samsung Galaxy A52', 'Delhi, IN', '12 Nov 2026', false),
    ('Unknown device', 'Lagos, NG', '09 Nov 2026', false),
  ];

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Login Activity',
      titleIcon: Icons.devices,
      body: ListView(
        padding: kBodyPadding,
        children: [
          for (final d in _items)
            NeonCard(
              margin: const EdgeInsets.only(bottom: 8),
              radius: 14,
              borderColor: d.$1.startsWith('Unknown')
                  ? AppColors.live
                  : AppColors.gold,
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    d.$1.contains('Windows') ? Icons.laptop : Icons.smartphone,
                    color: AppColors.gold,
                    size: 30,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.$1,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${d.$2} • ${d.$3}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (d.$4)
                    const StatusChip('Current', color: AppColors.emeraldBright)
                  else
                    MiniButton(
                      label: d.$1.startsWith('Unknown') ? 'Not me' : 'Log out',
                      filled: false,
                      color: AppColors.live,
                      onPressed: () async {
                        if (d.$1.startsWith('Unknown')) {
                          final ok = await confirmDialog(
                            context,
                            title: 'Secure your account?',
                            message:
                                'We will sign this device out. Change your password next.',
                            confirmLabel: 'Sign out & change password',
                          );
                          if (ok && context.mounted) {
                            setState(() => _items.remove(d));
                            Navigator.pushNamed(
                              context,
                              AppRoutes.changePassword,
                            );
                          }
                        } else {
                          setState(() => _items.remove(d));
                        }
                      },
                    ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          MiniButton(
            label: 'Log out of all other devices',
            filled: false,
            color: AppColors.live,
            height: 44,
            fontSize: 14,
            onPressed: () async {
              final ok = await confirmDialog(
                context,
                title: 'Log out other devices?',
                message: 'Every device except this one will be signed out.',
                confirmLabel: 'Log out',
                destructive: true,
              );
              if (ok && context.mounted) {
                setState(() => _items.removeWhere((d) => !d.$4));
              }
            },
          ),
        ],
      ),
    );
  }
}

/// Delete-account flow with consequences, reason and typed confirmation.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _confirm = TextEditingController();
  int _reason = 0;
  bool _busy = false;

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _confirm.text.trim().toUpperCase() == 'DELETE';
    return AppScaffold(
      title: 'Delete Account',
      titleIcon: Icons.delete_forever,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            borderColor: AppColors.live,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.warning_amber, color: AppColors.live),
                    SizedBox(width: 8),
                    Text(
                      'This cannot be undone',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final t in const [
                  'Your profile, followers and content are removed.',
                  'Coins, diamonds and gifts are lost.',
                  'Pending withdrawals may be cancelled.',
                  'You can create a new account later with a different ID.',
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '•  $t',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _head('Why are you leaving?'),
          ChoiceChips(
            options: const [
              'Too many notifications',
              'Privacy concerns',
              'Not using the app',
              'Found another app',
              'Other',
            ],
            selected: _reason,
            onChanged: (i) => setState(() => _reason = i),
          ),
          _head('Type DELETE to confirm'),
          NeonTextField(
            hint: 'DELETE',
            icon: Icons.keyboard,
            controller: _confirm,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: ready && !_busy
                ? () async {
                    setState(() => _busy = true);
                    await Future<void>.delayed(
                      const Duration(milliseconds: 900),
                    );
                    if (!context.mounted) return;
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      AppRoutes.login,
                      (r) => false,
                    );
                  }
                : null,
            child: Opacity(
              opacity: ready ? 1 : 0.4,
              child: Container(
                height: 50,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: AppColors.liveGradient,
                  borderRadius: BorderRadius.circular(25),
                ),
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Delete My Account',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
              ),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Keep my account',
                style: TextStyle(color: AppColors.gold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
