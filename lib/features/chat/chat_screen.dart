import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';
import '../live/live_widgets.dart';

enum _Kind { text, image, voice }

class _Msg {
  _Msg(
    this.text,
    this.mine,
    this.time, {
    this.error = false,
    this.kind = _Kind.text,
    this.sender,
    this.seconds = 0,
    this.seed = '',
  });

  final String text;
  final bool mine;
  final String time;
  final bool error;
  final _Kind kind;
  final String? sender;
  final int seconds;
  final String seed;
  bool playing = false;
}

/// One-to-one or group conversation. Messages are kept locally (no backend).
/// Route argument: the contact / group name.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  late List<_Msg> _msgs;
  String _name = 'Chat';
  bool _init = false;

  bool get _group => _name.contains('Group') || _name.contains('Family');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = ModalRoute.of(context)?.settings.arguments;
    if (a is String) _name = a;
    _msgs = _group
        ? [
            _Msg(
              'Welcome everyone to the family!',
              false,
              '09:30 PM',
              sender: 'Saba Queen',
            ),
            _Msg('Glad to be here', false, '09:31 PM', sender: 'Raza King'),
            _Msg(
              '',
              false,
              '09:32 PM',
              kind: _Kind.image,
              sender: 'Zoya Khan',
              seed: 'g1',
            ),
            _Msg('Who is live tonight?', true, '09:34 PM'),
          ]
        : [
            _Msg('Hi! How are you?', false, '09:36 PM'),
            _Msg('I am good! Planning a live tonight', true, '09:37 PM'),
            _Msg("Let's go live together", false, '09:38 PM'),
            _Msg('Sounds great. See you at 10?', true, '09:39 PM'),
          ];
  }

  @override
  void dispose() {
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _add(_Msg m) {
    setState(() => _msgs.add(m));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    _add(_Msg(t, true, 'Now'));
    _c.clear();
  }

  Future<void> _sendImages() async {
    final picked = await pickMedia(context, max: 4, title: 'Send photos');
    for (final i in picked) {
      _add(_Msg('', true, 'Now', kind: _Kind.image, seed: 'photo$i'));
    }
  }

  Future<void> _recordVoice() async {
    final secs = await showNeonSheet<int>(
      context,
      builder: (ctx) => const _RecorderSheet(),
    );
    if (secs != null && secs > 0) {
      _add(_Msg('', true, 'Now', kind: _Kind.voice, seconds: secs));
    }
  }

  void _attach() {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _attachItem(ctx, Icons.image, 'Image', _sendImages),
            _attachItem(ctx, Icons.mic, 'Voice', _recordVoice),
            _attachItem(ctx, Icons.insert_drive_file, 'File', () {
              _add(
                _Msg(
                  'invoice.exe — unsupported file type. Only images, audio and PDF are allowed.',
                  true,
                  'Now',
                  error: true,
                ),
              );
            }),
            _attachItem(
              ctx,
              Icons.card_giftcard,
              'Gift',
              () => Navigator.pushNamed(context, AppRoutes.giftStore),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attachItem(
    BuildContext ctx,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: () {
        Navigator.pop(ctx);
        onTap();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black,
              border: Border.all(color: AppColors.gold, width: 1.5),
            ),
            child: Icon(icon, color: AppColors.gold),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  void _menu() {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MenuRow(
              icon: Icons.info_outline,
              title: _group ? 'Group info' : 'Chat info',
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(
                  context,
                  AppRoutes.chatInfo,
                  arguments: _name,
                );
              },
            ),
            if (!_group)
              MenuRow(
                icon: Icons.person,
                title: 'View profile',
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.pushNamed(
                    context,
                    AppRoutes.userProfile,
                    arguments: _name,
                  );
                },
              ),
            MenuRow(
              icon: Icons.flag_outlined,
              title: 'Report',
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(
                  context,
                  AppRoutes.report,
                  arguments: _name,
                );
              },
            ),
            if (!_group)
              MenuRow(
                icon: Icons.block,
                title: 'Block',
                iconColor: AppColors.live,
                onTap: () async {
                  Navigator.pop(ctx);
                  final ok = await confirmDialog(
                    context,
                    title: 'Block $_name?',
                    message: 'They will no longer be able to message you.',
                    confirmLabel: 'Block',
                    destructive: true,
                  );
                  if (ok && mounted) {
                    showMock(context, '$_name blocked.');
                    Navigator.pop(context);
                  }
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
      header: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: Row(
          children: [
            HeaderIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.pushNamed(
                  context,
                  AppRoutes.chatInfo,
                  arguments: _name,
                ),
                child: Row(
                  children: [
                    _group
                        ? Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppColors.purpleGradient,
                              border: Border.all(
                                color: AppColors.gold,
                                width: 2,
                              ),
                            ),
                            child: const Icon(
                              Icons.groups,
                              color: AppColors.gold,
                              size: 22,
                            ),
                          )
                        : MockAvatar(name: _name, size: 40, online: true),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            _group ? '128 members • 12 online' : 'Online',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.emeraldBright,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            HeaderIcon(icon: Icons.more_horiz, onTap: _menu),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              itemCount: _msgs.length + 1,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Today',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  );
                }
                return _bubble(_msgs[i - 1]);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
            child: Row(
              children: [
                RoundAction(icon: Icons.add, onTap: _attach),
                const SizedBox(width: 8),
                Expanded(
                  child: NeonTextField(
                    hint: 'Send a message…',
                    controller: _c,
                    textInputAction: TextInputAction.send,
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

  Widget _content(_Msg m) {
    switch (m.kind) {
      case _Kind.image:
        return SizedBox(
          width: 200,
          height: 150,
          child: MockPhoto(
            seed: m.seed,
            radius: 12,
            icon: Icons.landscape,
            iconAlpha: 0.3,
          ),
        );
      case _Kind.voice:
        return GestureDetector(
          onTap: () {
            setState(() => m.playing = !m.playing);
            if (m.playing) {
              Timer(Duration(seconds: m.seconds), () {
                if (mounted) setState(() => m.playing = false);
              });
            }
          },
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                m.playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                color: AppColors.gold,
                size: 34,
              ),
              const SizedBox(width: 8),
              for (var i = 0; i < 14; i++)
                Container(
                  width: 3,
                  height: 6 + ((i * 7) % 16).toDouble(),
                  margin: const EdgeInsets.symmetric(horizontal: 1),
                  decoration: BoxDecoration(
                    color: m.playing
                        ? AppColors.emeraldBright
                        : AppColors.textSecondary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              const SizedBox(width: 8),
              Text(
                '0:${m.seconds.toString().padLeft(2, '0')}',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        );
      case _Kind.text:
        return Text(
          m.text,
          style: const TextStyle(fontSize: 14.5, height: 1.3),
        );
    }
  }

  Widget _bubble(_Msg m) {
    final bg = m.error
        ? const Color(0xFF3A1010)
        : m.mine
        ? const Color(0xFF0E5A1E)
        : AppColors.surfaceHigh;
    return Align(
      alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: m.kind == _Kind.image
            ? const EdgeInsets.all(4)
            : const EdgeInsets.fromLTRB(12, 8, 12, 6),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.76,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(m.mine ? 16 : 4),
            bottomRight: Radius.circular(m.mine ? 4 : 16),
          ),
          border: Border.all(
            color: m.error
                ? AppColors.live
                : AppColors.gold.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_group && !m.mine && m.sender != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 3, left: 4),
                  child: Text(
                    m.sender!,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.goldLight,
                    ),
                  ),
                ),
              ),
            _content(m),
            const SizedBox(height: 3),
            Padding(
              padding: m.kind == _Kind.image
                  ? const EdgeInsets.only(right: 6, bottom: 2)
                  : EdgeInsets.zero,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    m.time,
                    style: const TextStyle(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (m.mine && !m.error) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.done_all,
                      size: 13,
                      color: AppColors.emeraldBright,
                    ),
                  ],
                  if (m.error) ...[
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.error_outline,
                      size: 13,
                      color: AppColors.live,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Voice-message recorder sheet. Pops with the recorded length in seconds.
class _RecorderSheet extends StatefulWidget {
  const _RecorderSheet();

  @override
  State<_RecorderSheet> createState() => _RecorderSheetState();
}

class _RecorderSheetState extends State<_RecorderSheet> {
  int _secs = 0;
  bool _rec = false;
  Timer? _t;

  void _toggle() {
    if (_rec) {
      _t?.cancel();
      setState(() => _rec = false);
    } else {
      setState(() {
        _rec = true;
        _secs = 0;
      });
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _secs++);
      });
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _rec
                ? 'Recording…'
                : (_secs > 0 ? 'Ready to send' : 'Voice message'),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: _toggle,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: _rec
                    ? AppColors.liveGradient
                    : AppColors.emeraldGradient,
                border: Border.all(color: AppColors.gold, width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: (_rec ? AppColors.live : AppColors.emeraldGlow)
                        .withValues(alpha: 0.5),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: Icon(_rec ? Icons.stop : Icons.mic, size: 40),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '0:${_secs.toString().padLeft(2, '0')}',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            _rec ? 'Tap to stop' : 'Tap the mic to start recording',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: MiniButton(
                  label: 'Cancel',
                  filled: false,
                  color: AppColors.textSecondary,
                  height: 42,
                  fontSize: 14,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GreenButton(
                  label: 'Send',
                  height: 42,
                  fontSize: 14,
                  onPressed: _secs > 0 && !_rec
                      ? () => Navigator.pop(context, _secs)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
