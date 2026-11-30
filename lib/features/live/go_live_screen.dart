import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import 'live_extras_screens.dart';

enum _Perm { unknown, granted, denied }

/// Pre-live setup: permission flow, mode, title, category and quality.
class GoLiveScreen extends StatefulWidget {
  const GoLiveScreen({super.key});

  @override
  State<GoLiveScreen> createState() => _GoLiveScreenState();
}

class _GoLiveScreenState extends State<GoLiveScreen> {
  _Perm _perm = _Perm.unknown;
  int _mode = 0;
  int _category = 0;
  int _quality = 1;
  int _audience = 0;
  bool _beauty = true;
  bool _front = true;
  final _title = TextEditingController(text: 'My live room');
  String? _titleErr;

  static const _cats = [
    'Chat',
    'Music',
    'Gaming',
    'Talent',
    'Dance',
    'Talk Show',
  ];

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _askPermission() async {
    final allow = await confirmDialog(
      context,
      title: 'Allow camera & microphone?',
      message:
          'Clefgolive needs access to your camera and microphone to start a live session.',
      confirmLabel: 'Allow',
      cancelLabel: "Don't Allow",
    );
    if (!mounted) return;
    setState(() => _perm = allow ? _Perm.granted : _Perm.denied);
  }

  void _start() {
    if (_title.text.trim().isEmpty) {
      setState(() => _titleErr = 'Give your live a title');
      return;
    }
    if (_perm != _Perm.granted) {
      showMock(context, 'Allow camera & microphone first.');
      return;
    }
    final route = switch (_mode) {
      1 => AppRoutes.audioRoom,
      2 => AppRoutes.multiGuest,
      _ => AppRoutes.liveRoom,
    };
    Navigator.pushReplacementNamed(context, route, arguments: 'HOST');
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Go Live',
      titleIcon: Icons.videocam,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _preview(),
          const SizedBox(height: 14),
          NeonTabs(
            labels: const ['Video Live', 'Audio Room', 'Multi-Guest'],
            icons: const [Icons.videocam, Icons.mic, Icons.groups],
            selected: _mode,
            expand: true,
            padding: EdgeInsets.zero,
            fontSize: 12.5,
            onChanged: (i) => setState(() => _mode = i),
          ),
          const SizedBox(height: 14),
          NeonTextField(
            hint: 'Live title',
            icon: Icons.edit_outlined,
            controller: _title,
            maxLength: 40,
            errorText: _titleErr,
            onChanged: (_) => setState(() => _titleErr = null),
          ),
          const SectionTitle(
            'Category',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _cats.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _category = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: i == _category
                          ? AppColors.emeraldGradient
                          : null,
                      color: i == _category
                          ? null
                          : Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: i == _category
                            ? AppColors.gold
                            : AppColors.gold.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      _cats[i],
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SectionTitle(
            'Stream Settings',
            padding: const EdgeInsets.fromLTRB(2, 16, 2, 8),
            actionLabel: 'All settings',
            onAction: () =>
                Navigator.pushNamed(context, AppRoutes.liveSettings),
          ),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                _switchRow(
                  Icons.face_retouching_natural,
                  'Beauty filter',
                  _beauty,
                  (v) => setState(() => _beauty = v),
                ),
                const Divider(height: 14),
                _switchRow(
                  Icons.cameraswitch_outlined,
                  'Front camera',
                  _front,
                  (v) => setState(() => _front = v),
                ),
                const Divider(height: 14),
                _chipRow(
                  'Stream quality',
                  const ['480p', '720p', '1080p'],
                  _quality,
                  (i) => setState(() => _quality = i),
                ),
                const Divider(height: 14),
                _chipRow(
                  'Who can watch',
                  const ['Public', 'Friends', 'Private'],
                  _audience,
                  (i) => setState(() => _audience = i),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          GreenButton(
            label: 'Start Live Now',
            icon: Icons.sensors,
            height: 54,
            onPressed: _start,
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'By going live you agree to the Community Guidelines.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview() {
    final granted = _perm == _Perm.granted;
    return AspectRatio(
      aspectRatio: 4 / 4.3,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.gold, width: 1.4),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF123D1E), Color(0xFF020804)],
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.gold.withValues(alpha: 0.2),
              blurRadius: 14,
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (granted) ...[
              Icon(
                Icons.person,
                size: 190,
                color: Colors.white.withValues(alpha: 0.12),
              ),
              const Positioned(
                top: 12,
                left: 12,
                child: _Tag('Camera preview (mock)', Icons.videocam),
              ),
              Positioned(
                bottom: 12,
                right: 12,
                child: Row(
                  children: [
                    const _Tag('Mic ready', Icons.mic),
                    const SizedBox(width: 6),
                    GestureDetector(
                      onTap: () => setState(() => _front = !_front),
                      child: const _Tag('Flip', Icons.cameraswitch),
                    ),
                  ],
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _perm == _Perm.denied
                          ? Icons.videocam_off_outlined
                          : Icons.videocam_outlined,
                      size: 60,
                      color: _perm == _Perm.denied
                          ? AppColors.live
                          : AppColors.gold,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _perm == _Perm.denied
                          ? 'Permission denied'
                          : 'Camera & microphone needed',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _perm == _Perm.denied
                          ? 'Enable camera and microphone for Clefgolive in your device settings to go live.'
                          : 'Allow access so viewers can see and hear you.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_perm == _Perm.denied) ...[
                      GoldButton(
                        label: 'Open Settings',
                        icon: Icons.settings,
                        expand: false,
                        height: 42,
                        fontSize: 14,
                        onPressed: () => showPermissionHelp(context),
                      ),
                      TextButton(
                        onPressed: _askPermission,
                        child: const Text(
                          'Try again',
                          style: TextStyle(color: AppColors.gold),
                        ),
                      ),
                    ] else
                      GreenButton(
                        label: 'Allow Access',
                        expand: false,
                        height: 44,
                        fontSize: 15,
                        onPressed: _askPermission,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _switchRow(
    IconData icon,
    String label,
    bool v,
    ValueChanged<bool> on,
  ) {
    return Row(
      children: [
        Icon(icon, color: AppColors.gold, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        NeonSwitch(value: v, onChanged: on),
      ],
    );
  }

  Widget _chipRow(
    String label,
    List<String> opts,
    int sel,
    ValueChanged<int> on,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        for (var i = 0; i < opts.length; i++)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: GestureDetector(
              onTap: () => on(i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: i == sel ? AppColors.emeraldGradient : null,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: i == sel ? AppColors.gold : AppColors.textMuted,
                  ),
                ),
                child: Text(
                  opts[i],
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, this.icon);

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.emeraldBright),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
