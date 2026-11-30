import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';

/// Edit profile form with validation (mock save).
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _name = TextEditingController(text: 'Angel Queen');
  final _bio = TextEditingController(
    text: 'Live Life, Make Friends & Share Happiness',
  );
  String _gender = 'Female';
  String _country = 'India';
  String _language = 'English';
  String _dob = '12 Mar 1998';
  String? _nameErr;
  bool _saving = false;
  String _avatar = 'Angel Queen';

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 3) {
      setState(() => _nameErr = 'Display name must be at least 3 characters');
      return;
    }
    setState(() {
      _nameErr = null;
      _saving = true;
    });
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _saving = false);
    showMock(context, 'Profile saved (mock — not persisted).');
    Navigator.pop(context);
  }

  void _pick(
    String title,
    List<String> options,
    String current,
    ValueChanged<String> on,
  ) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GoldText(title, size: 18),
            const SizedBox(height: 6),
            for (final o in options)
              ListTile(
                title: Text(o),
                trailing: o == current
                    ? const Icon(
                        Icons.check_circle,
                        color: AppColors.emeraldBright,
                      )
                    : null,
                onTap: () {
                  on(o);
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
    return AppScaffold(
      title: 'Edit Profile',
      titleIcon: Icons.edit,
      body: ListView(
        padding: kBodyPadding,
        children: [
          Center(
            child: GestureDetector(
              onTap: () async {
                final r = await pickMedia(
                  context,
                  title: 'Choose a profile photo',
                );
                if (!context.mounted) return;
                if (r.isNotEmpty) {
                  setState(() => _avatar = 'A${r.first}');
                  showMock(context, 'Profile photo updated.');
                }
              },
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  MockAvatar(name: _avatar, size: 104, ringWidth: 3),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        gradient: AppColors.emeraldGradient,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: const Icon(Icons.photo_camera, size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Tap to change photo',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
          const SectionTitle(
            'Basic Info',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          NeonTextField(
            hint: 'Display name',
            icon: Icons.badge_outlined,
            controller: _name,
            maxLength: 24,
            errorText: _nameErr,
          ),
          const SizedBox(height: 12),
          NeonTextField(
            hint: 'Bio',
            icon: Icons.short_text,
            controller: _bio,
            maxLines: 3,
            maxLength: 120,
          ),
          const SizedBox(height: 12),
          _selectRow(
            'Gender',
            _gender,
            Icons.wc,
            () => _pick(
              'Gender',
              const ['Female', 'Male', 'Other', 'Prefer not to say'],
              _gender,
              (v) => setState(() => _gender = v),
            ),
          ),
          _selectRow('Date of birth', _dob, Icons.cake_outlined, () async {
            final d = await showDatePicker(
              context: context,
              initialDate: DateTime(1998, 3, 12),
              firstDate: DateTime(1940),
              lastDate: DateTime.now(),
            );
            if (d != null) {
              setState(() => _dob = '${d.day} ${_m[d.month - 1]} ${d.year}');
            }
          }),
          _selectRow(
            'Country',
            _country,
            Icons.public,
            () => _pick(
              'Country',
              const ['India', 'Pakistan', 'Bangladesh', 'UAE', 'Nepal'],
              _country,
              (v) => setState(() => _country = v),
            ),
          ),
          _selectRow(
            'Language',
            _language,
            Icons.translate,
            () => _pick(
              'Language',
              const ['English', 'हिन्दी', 'العربية', 'বাংলা', 'اردو'],
              _language,
              (v) => setState(() => _language = v),
            ),
          ),
          const SizedBox(height: 14),
          GreenButton(
            label: 'Save Changes',
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  static const _m = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  Widget _selectRow(
    String label,
    String value,
    IconData icon,
    VoidCallback onTap,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: NeonCard(
        onTap: onTap,
        radius: 28,
        glow: false,
        borderColor: AppColors.gold.withValues(alpha: 0.5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: AppColors.gold, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
            const Icon(Icons.chevron_right, color: AppColors.gold),
          ],
        ),
      ),
    );
  }
}
