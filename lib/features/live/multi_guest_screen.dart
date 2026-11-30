import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import 'live_chrome.dart';
import 'live_widgets.dart';
import '../../core/widgets/share_sheet.dart';

enum _Guest { guest, empty, locked }

/// Multi-guest live: host + up to 5 guest seats (seat limit is a placeholder).
class MultiGuestScreen extends StatefulWidget {
  const MultiGuestScreen({super.key});

  @override
  State<MultiGuestScreen> createState() => _MultiGuestScreenState();
}

class _MultiGuestScreenState extends State<MultiGuestScreen> {
  static const _names = ['Saba Queen', 'Zoya Khan', 'Ali Khan', '', ''];
  final _seats = <_Guest>[
    _Guest.guest,
    _Guest.guest,
    _Guest.guest,
    _Guest.empty,
    _Guest.empty,
  ];
  final _muted = <int>{};
  final _lines = List<MockChatLine>.of(mockLiveChat.take(4));
  final _hearts = FloatingHeartsController();
  bool _isHost = false;
  bool _init = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    _isHost = ModalRoute.of(context)?.settings.arguments == 'HOST';
  }

  void _seatSheet(int i) {
    final s = _seats[i];
    if (!_isHost) {
      if (s == _Guest.empty) {
        showMock(context, 'Join request sent to the host.');
      }
      return;
    }
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s == _Guest.guest) ...[
              MenuRow(
                icon: _muted.contains(i) ? Icons.mic : Icons.mic_off,
                title: _muted.contains(i) ? 'Unmute guest' : 'Mute guest',
                onTap: () {
                  Navigator.pop(ctx);
                  setState(
                    () => _muted.contains(i) ? _muted.remove(i) : _muted.add(i),
                  );
                },
              ),
              MenuRow(
                icon: Icons.person_remove,
                title: 'Remove guest',
                iconColor: AppColors.live,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _seats[i] = _Guest.empty);
                },
              ),
            ],
            if (s == _Guest.empty)
              MenuRow(
                icon: Icons.person_add,
                title: 'Invite a guest',
                onTap: () async {
                  Navigator.pop(ctx);
                  final picked = await showFriendPicker(
                    context,
                    title: 'Invite a guest',
                    actionLabel: 'Invite',
                    max: 1,
                  );
                  if (!mounted) return;
                  if (picked != null && picked.isNotEmpty) {
                    showMock(context, 'Invitation sent to ${picked.first}.');
                  }
                },
              ),
            MenuRow(
              icon: s == _Guest.locked ? Icons.lock_open : Icons.lock,
              title: s == _Guest.locked ? 'Open seat' : 'Close seat',
              onTap: () {
                Navigator.pop(ctx);
                setState(
                  () => _seats[i] = s == _Guest.locked
                      ? _Guest.empty
                      : _Guest.locked,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
              child: Row(
                children: [
                  const HostChip(name: 'Angel Queen', isHost: true),
                  const Spacer(),
                  const LiveBadge(),
                  const SizedBox(width: 6),
                  const ViewerBadge(count: '12.8K', icon: Icons.groups),
                  const SizedBox(width: 6),
                  RoundAction(
                    icon: Icons.close,
                    size: 34,
                    onTap: () => Navigator.maybePop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    Expanded(
                      flex: 3,
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: _tile(
                              label: 'Host',
                              seed: 'Angel Queen',
                              host: true,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              children: [
                                Expanded(child: _seatTile(0)),
                                const SizedBox(height: 6),
                                Expanded(child: _seatTile(1)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Expanded(
                      flex: 2,
                      child: Row(
                        children: [
                          for (var i = 2; i < 5; i++) ...[
                            Expanded(child: _seatTile(i)),
                            if (i < 4) const SizedBox(width: 6),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 14,
                    color: AppColors.textMuted,
                  ),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Seat limit and guest modes are placeholders pending confirmation.',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 64, 0),
                    child: ChatList(lines: _lines),
                  ),
                  Positioned.fill(child: FloatingHearts(controller: _hearts)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              child: ViewerBar(
                onSend: (t) => setState(
                  () => _lines.add(MockChatLine('You', t, level: 30)),
                ),
                onGift: () => showGiftSheet(
                  context,
                  onSent: (g) {
                    setState(
                      () => _lines.add(
                        MockChatLine('You', 'Sent ${g.name} x1', level: 30),
                      ),
                    );
                    showMock(context, '${g.name} sent! (mock)');
                  },
                ),
                onHeart: _hearts.burst,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _seatTile(int i) {
    final s = _seats[i];
    switch (s) {
      case _Guest.guest:
        return GestureDetector(
          onTap: () => _seatSheet(i),
          child: _tile(
            label: _names[i],
            seed: _names[i],
            muted: _muted.contains(i),
            guestNo: i + 1,
          ),
        );
      case _Guest.empty:
        return GestureDetector(
          onTap: () => _seatSheet(i),
          child: _emptyTile(
            Icons.add_circle_outline,
            'Invite',
            'Seat ${i + 1}',
          ),
        );
      case _Guest.locked:
        return GestureDetector(
          onTap: () => _seatSheet(i),
          child: _emptyTile(Icons.lock_outline, 'Closed', 'Seat ${i + 1}'),
        );
    }
  }

  Widget _tile({
    required String label,
    required String seed,
    bool host = false,
    bool muted = false,
    int? guestNo,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: host ? AppColors.gold : AppColors.emerald,
          width: 1.4,
        ),
      ),
      child: MockPhoto(
        seed: seed,
        radius: 12,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (host)
                    const VipChip(label: 'Host')
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Guest ${guestNo ?? ''}',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  const Spacer(),
                  Icon(
                    muted ? Icons.mic_off : Icons.mic,
                    size: 14,
                    color: muted ? AppColors.live : AppColors.emeraldBright,
                  ),
                ],
              ),
              const Spacer(),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyTile(IconData icon, String label, String sub) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.5)),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.gold, size: 30),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
            Text(
              sub,
              style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
