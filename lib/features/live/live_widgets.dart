import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';

/// Scrolling room chat. Lines are plain mock data; sending is local only.
class ChatList extends StatelessWidget {
  const ChatList({super.key, required this.lines, this.controller});

  final List<MockChatLine> lines;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black, Colors.black],
        stops: [0, 0.25, 1],
      ).createShader(r),
      child: ListView.builder(
        controller: controller,
        padding: EdgeInsets.zero,
        itemCount: lines.length,
        itemBuilder: (_, i) {
          final l = lines[i];
          return Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: l.system
                    ? Text(
                        '${l.user} ${l.text}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.emeraldBright,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          LevelChip(l.level),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: '${l.user}  ',
                                    style: const TextStyle(
                                      color: AppColors.goldLight,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  TextSpan(text: l.text),
                                ],
                              ),
                              style: const TextStyle(fontSize: 12.5),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// "Say something…" input with emoji + send. Calls [onSend] with the text.
class ChatInput extends StatefulWidget {
  const ChatInput({super.key, required this.onSend, this.trailing = const []});

  final ValueChanged<String> onSend;
  final List<Widget> trailing;

  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _send() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    widget.onSend(t);
    _c.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 42,
            padding: const EdgeInsets.only(left: 14, right: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(21),
              border: Border.all(color: AppColors.gold.withValues(alpha: 0.8)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _c,
                    onSubmitted: (_) => _send(),
                    cursorColor: AppColors.gold,
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isCollapsed: true,
                      hintText: 'Say something…',
                      hintStyle: TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ),
                const Icon(Icons.emoji_emotions_outlined, size: 22),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.send_rounded, size: 21),
                  color: AppColors.emeraldBright,
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ),
        for (final w in widget.trailing) ...[const SizedBox(width: 8), w],
      ],
    );
  }
}

/// Round gold-edged action button for live bars.
class RoundAction extends StatelessWidget {
  const RoundAction({
    super.key,
    required this.icon,
    required this.onTap,
    this.color = AppColors.gold,
    this.label,
    this.size = 42,
    this.active = false,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  final String? label;
  final double size;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: active ? AppColors.emeraldGradient : null,
              color: active ? null : Colors.black.withValues(alpha: 0.6),
              border: Border.all(color: color, width: 1.4),
            ),
            child: Icon(
              icon,
              color: active ? Colors.white : color,
              size: size * 0.5,
            ),
          ),
          if (label != null) ...[
            const SizedBox(height: 3),
            Text(
              label!,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
    );
  }
}

/// Floating hearts spawned by [FloatingHeartsController.burst].
class FloatingHeartsController {
  void Function()? _burst;

  void burst() => _burst?.call();
}

class FloatingHearts extends StatefulWidget {
  const FloatingHearts({super.key, required this.controller});

  final FloatingHeartsController controller;

  @override
  State<FloatingHearts> createState() => _FloatingHeartsState();
}

class _Heart {
  _Heart(this.id, this.dx, this.color);

  final int id;
  final double dx;
  final Color color;
}

class _FloatingHeartsState extends State<FloatingHearts> {
  final _hearts = <_Heart>[];
  final _rnd = math.Random();
  int _next = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._burst = () {
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < 3; i++) {
          _hearts.add(
            _Heart(
              _next++,
              _rnd.nextDouble() * 50,
              [
                AppColors.pink,
                AppColors.live,
                AppColors.goldLight,
                const Color(0xFFFF7AB6),
              ][_rnd.nextInt(4)],
            ),
          );
        }
      });
    };
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          for (final h in _hearts)
            Positioned(
              right: 12 + h.dx,
              bottom: 8,
              child: TweenAnimationBuilder<double>(
                key: ValueKey(h.id),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1900),
                onEnd: () {
                  if (mounted) setState(() => _hearts.remove(h));
                },
                builder: (_, t, _) => Opacity(
                  opacity: (1 - t).clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset(math.sin(t * 6 + h.id) * 14, -300 * t),
                    child: Icon(
                      Icons.favorite,
                      color: h.color,
                      size: 24 + 12 * t,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet gift picker. Coins are placeholder values; sending is local.
Future<void> showGiftSheet(
  BuildContext context, {
  required void Function(MockGift gift) onSent,
}) {
  return showNeonSheet<void>(
    context,
    builder: (ctx) => _GiftSheet(onSent: onSent),
  );
}

class _GiftSheet extends StatefulWidget {
  const _GiftSheet({required this.onSent});

  final void Function(MockGift gift) onSent;

  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> {
  static const _cats = ['Popular', 'Luxury', 'Lucky', 'Vehicles', 'Effects'];
  int _cat = 0;
  int _sel = 0;
  int _coins = kMockCoins;
  bool _sending = false;

  List<MockGift> get _gifts => _cat == 0
      ? mockGifts.take(8).toList()
      : mockGifts.where((g) => g.category == _cats[_cat]).toList();

  Future<void> _send() async {
    final g = _gifts[_sel.clamp(0, _gifts.length - 1)];
    if (g.price > _coins) {
      showMock(
        context,
        'Not enough coins for ${g.name}. Recharge to continue.',
      );
      return;
    }
    setState(() => _sending = true);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!mounted) return;
    setState(() {
      _coins -= g.price;
      _sending = false;
    });
    widget.onSent(g);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final gifts = _gifts;
    final sel = gifts.isEmpty ? null : gifts[_sel.clamp(0, gifts.length - 1)];
    final short = sel != null && sel.price > _coins;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NeonTabs(
            labels: _cats,
            selected: _cat,
            padding: EdgeInsets.zero,
            height: 34,
            fontSize: 13,
            onChanged: (i) => setState(() {
              _cat = i;
              _sel = 0;
            }),
          ),
          const SizedBox(height: 10),
          if (gifts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Text('No gifts in this category'),
            )
          else
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 4,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 0.82,
              children: [
                for (var i = 0; i < gifts.length; i++)
                  GestureDetector(
                    onTap: () => setState(() => _sel = i),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: i == _sel
                              ? AppColors.emeraldBright
                              : AppColors.gold.withValues(alpha: 0.4),
                          width: i == _sel ? 2 : 1,
                        ),
                        boxShadow: i == _sel
                            ? [
                                BoxShadow(
                                  color: AppColors.emeraldGlow.withValues(
                                    alpha: 0.4,
                                  ),
                                  blurRadius: 10,
                                ),
                              ]
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          GiftArt(gift: gifts[i], size: 40),
                          const SizedBox(height: 4),
                          Text(
                            gifts[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const CoinIcon(size: 12),
                              const SizedBox(width: 3),
                              Text(
                                formatNum(gifts[i].price),
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: AppColors.gold,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  Navigator.pushNamed(context, AppRoutes.wallet);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.gold.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    children: [
                      const CoinIcon(size: 18),
                      const SizedBox(width: 6),
                      Text(
                        formatNum(_coins),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.gold,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              SizedBox(
                width: 150,
                child: short
                    ? GoldButton(
                        label: 'Recharge',
                        height: 42,
                        fontSize: 15,
                        onPressed: () {
                          Navigator.pop(context);
                          Navigator.pushNamed(context, AppRoutes.wallet);
                        },
                      )
                    : GreenButton(
                        label: 'Send',
                        icon: Icons.card_giftcard,
                        height: 42,
                        fontSize: 15,
                        loading: _sending,
                        onPressed: sel == null ? null : _send,
                      ),
              ),
            ],
          ),
          if (short)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Not enough coins for this gift.',
                style: TextStyle(
                  color: Color(0xFFFF6B6B),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
