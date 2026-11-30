import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';

/// Placeholder QR-style pattern (not a scannable code).
class _QrPainter extends CustomPainter {
  _QrPainter(this.seed);

  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    const n = 25;
    final cell = size.width / n;
    final paint = Paint()..color = Colors.black;
    final rnd = math.Random(seed);
    bool finder(int x, int y) =>
        (x < 8 && y < 8) || (x > n - 9 && y < 8) || (x < 8 && y > n - 9);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (finder(x, y)) continue;
        if (rnd.nextBool()) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), paint);
        }
      }
    }
    void eye(int ox, int oy) {
      canvas.drawRect(
        Rect.fromLTWH(ox * cell, oy * cell, 7 * cell, 7 * cell),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH((ox + 1) * cell, (oy + 1) * cell, 5 * cell, 5 * cell),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        Rect.fromLTWH((ox + 2) * cell, (oy + 2) * cell, 3 * cell, 3 * cell),
        paint,
      );
    }

    eye(0, 0);
    eye(n - 7, 0);
    eye(0, n - 7);
  }

  @override
  bool shouldRepaint(covariant _QrPainter old) => old.seed != seed;
}

/// My QR code + scanner. The QR is a visual placeholder only.
class QrProfileScreen extends StatefulWidget {
  const QrProfileScreen({super.key});

  @override
  State<QrProfileScreen> createState() => _QrProfileScreenState();
}

class _QrProfileScreenState extends State<QrProfileScreen>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  late final AnimationController _scan;

  @override
  void initState() {
    super.initState();
    // Created up front: a lazy initializer would first run during dispose
    // when the Scan tab was never opened.
    _scan = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'QR Code',
      titleIcon: Icons.qr_code_2,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['My QR', 'Scan'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13.5,
          ),
          Expanded(child: _tab == 0 ? _mine() : _scanner()),
        ],
      ),
    );
  }

  Widget _mine() {
    return ListView(
      padding: kBodyPadding,
      children: [
        const SizedBox(height: 10),
        NeonCard(
          radius: 22,
          padding: const EdgeInsets.all(18),
          gradient: const LinearGradient(
            colors: [Color(0xFF0F3A1C), Color(0xFF031008)],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const MockAvatar(
                    name: 'Angel Queen',
                    size: 54,
                    ringWidth: 2.5,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Angel Queen',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'ID: 102925',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const BrandMark(size: 38),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: CustomPaint(painter: _QrPainter(102925)),
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Scan to follow me on Clefgolive',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GreenButton(
                label: 'Save',
                icon: Icons.download,
                height: 46,
                fontSize: 15,
                onPressed: () => showMock(context, 'QR card saved to gallery.'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GoldButton(
                label: 'Share',
                icon: Icons.share,
                height: 46,
                fontSize: 15,
                onPressed: () =>
                    showShareSheet(context, title: 'Share my profile'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _scanner() {
    return Column(
      children: [
        Expanded(
          child: Center(
            child: Container(
              width: 270,
              height: 270,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppColors.emeraldBright, width: 2.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AnimatedBuilder(
                  animation: _scan,
                  builder: (_, _) => Stack(
                    children: [
                      Center(
                        child: Icon(
                          Icons.qr_code_scanner,
                          size: 120,
                          color: Colors.white.withValues(alpha: 0.12),
                        ),
                      ),
                      Positioned(
                        top: 10 + 240 * _scan.value,
                        left: 10,
                        right: 10,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: AppColors.emeraldBright,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.emeraldGlow.withValues(
                                  alpha: 0.8,
                                ),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const Text(
          'Point the camera at a Clefgolive QR code',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Row(
            children: [
              Expanded(
                child: GreenButton(
                  label: 'From gallery',
                  icon: Icons.photo_library,
                  height: 46,
                  fontSize: 14,
                  onPressed: () async {
                    final r = await pickMedia(
                      context,
                      title: 'Choose a QR image',
                    );
                    if (!mounted) return;
                    if (r.isNotEmpty) {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.userProfile,
                        arguments: 'Zara Khan',
                      );
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GoldButton(
                  label: 'Simulate scan',
                  icon: Icons.bolt,
                  height: 46,
                  fontSize: 14,
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.userProfile,
                    arguments: 'Zara Khan',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Item {
  _Item(this.seed, {this.views = '1.2K', this.duration = '0:24'});

  final String seed;
  final String views;
  final String duration;
}

/// My content: videos, photos and replays with upload / delete.
class MyContentScreen extends StatefulWidget {
  const MyContentScreen({super.key});

  @override
  State<MyContentScreen> createState() => _MyContentScreenState();
}

class _MyContentScreenState extends State<MyContentScreen> {
  int _tab = 0;
  final _videos = [
    for (var i = 0; i < 6; i++) _Item('v$i', views: '${(i + 1) * 2}.${i}K'),
  ];
  final _photos = [for (var i = 0; i < 9; i++) _Item('p$i')];
  final _replays = [
    for (var i = 0; i < 3; i++) _Item('r$i', duration: '${40 + i * 12}:00'),
  ];

  List<_Item> get _list => [_videos, _photos, _replays][_tab];

  Future<void> _add() async {
    if (_tab == 0) {
      Navigator.pushNamed(context, AppRoutes.uploadVideo);
    } else if (_tab == 1) {
      final r = await pickMedia(context, max: 5, title: 'Add photos');
      if (!mounted) return;
      if (r.isNotEmpty) {
        setState(
          () => _photos.insertAll(0, [for (final i in r) _Item('new$i')]),
        );
        showMock(context, '${r.length} photo(s) added.');
      }
    }
  }

  void _open(_Item item) {
    if (_tab == 0) {
      Navigator.pushNamed(context, AppRoutes.videos);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 3 / 4,
              child: MockPhoto(
                seed: item.seed,
                radius: 18,
                icon: _tab == 2 ? Icons.play_circle_fill : Icons.landscape,
                iconAlpha: 0.35,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                MiniButton(
                  label: 'Share',
                  icon: Icons.share,
                  onPressed: () {
                    Navigator.pop(ctx);
                    showShareSheet(context);
                  },
                ),
                const SizedBox(width: 10),
                MiniButton(
                  label: 'Delete',
                  icon: Icons.delete_outline,
                  color: AppColors.live,
                  onPressed: () {
                    Navigator.pop(ctx);
                    setState(() => _list.remove(item));
                  },
                ),
                const SizedBox(width: 10),
                MiniButton(
                  label: 'Close',
                  filled: false,
                  color: AppColors.textSecondary,
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return AppScaffold(
      title: 'My Content',
      titleIcon: Icons.perm_media,
      floating: _tab == 2
          ? null
          : FloatingActionButton.extended(
              backgroundColor: AppColors.emerald,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(
                _tab == 0 ? 'Upload video' : 'Add photos',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              onPressed: _add,
            ),
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Videos', 'Photos', 'Replays'],
            icons: const [Icons.play_circle, Icons.photo, Icons.replay],
            selected: _tab,
            expand: true,
            onChanged: (i) => setState(() => _tab = i),
            height: 36,
            fontSize: 13,
          ),
          if (_tab == 2)
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: MockNote(
                'Live recording and replay need separate confirmation and infrastructure planning.',
              ),
            ),
          Expanded(
            child: list.isEmpty
                ? EmptyState(
                    icon: Icons.perm_media_outlined,
                    title: 'Nothing here yet',
                    message: _tab == 2
                        ? 'Past lives will show here.'
                        : 'Add your first item.',
                    actionLabel: _tab == 2 ? null : 'Add now',
                    onAction: _add,
                  )
                : GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                          childAspectRatio: 0.8,
                        ),
                    itemCount: list.length,
                    itemBuilder: (_, i) => GestureDetector(
                      onTap: () => _open(list[i]),
                      child: MockPhoto(
                        seed: list[i].seed,
                        radius: 12,
                        icon: _tab == 1
                            ? Icons.landscape
                            : Icons.play_circle_outline,
                        iconAlpha: 0.3,
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _tab == 1 ? Icons.favorite : Icons.play_arrow,
                                  size: 14,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  _tab == 2 ? list[i].duration : list[i].views,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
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

class _Badge {
  const _Badge(this.icon, this.name, this.how, this.progress, this.color);

  final IconData icon;
  final String name;
  final String how;
  final double progress; // 1 = unlocked
  final Color color;
}

/// Profile badges: unlocked and locked, with requirements and progress.
class BadgesScreen extends StatefulWidget {
  const BadgesScreen({super.key});

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  int _tab = 0;
  String _worn = 'VIP';

  static const _all = [
    _Badge(
      Icons.workspace_premium,
      'VIP',
      'Join VIP membership',
      1,
      AppColors.gold,
    ),
    _Badge(
      Icons.emoji_events,
      'Top Host',
      'Reach the weekly top 10 hosts',
      1,
      AppColors.gold,
    ),
    _Badge(
      Icons.star,
      'Super Star',
      'Receive 1M gift points',
      1,
      AppColors.orange,
    ),
    _Badge(
      Icons.favorite,
      'Love Star',
      'Get 10K likes on lives',
      0.72,
      AppColors.pink,
    ),
    _Badge(
      Icons.sports_esports,
      'Gamer',
      'Win 20 games',
      0.45,
      AppColors.purple,
    ),
    _Badge(
      Icons.local_fire_department,
      '7-Day Streak',
      'Go live 7 days in a row',
      0.86,
      AppColors.orange,
    ),
    _Badge(
      Icons.card_giftcard,
      'Gift Master',
      'Send 100 gifts',
      0.3,
      AppColors.cyan,
    ),
    _Badge(
      Icons.verified,
      'Verified',
      'Complete host verification',
      0,
      AppColors.blue,
    ),
    _Badge(
      Icons.groups,
      'Community Star',
      'Invite 10 friends',
      0.6,
      AppColors.emeraldBright,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final list = _all
        .where(
          (b) => _tab == 0 || (_tab == 1 ? b.progress >= 1 : b.progress < 1),
        )
        .toList();
    return AppScaffold(
      title: 'Badges',
      titleIcon: Icons.military_tech,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['All', 'Unlocked', 'Locked'],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyState(
                    icon: Icons.military_tech_outlined,
                    title: 'No badges here',
                  )
                : GridView.count(
                    padding: kBodyPadding,
                    crossAxisCount: 3,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 0.82,
                    children: [
                      for (final b in list)
                        NeonCard(
                          onTap: () => _detail(b),
                          borderColor: b.progress >= 1
                              ? b.color
                              : AppColors.textMuted,
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Opacity(
                                opacity: b.progress >= 1 ? 1 : 0.4,
                                child: Icon(b.icon, color: b.color, size: 40),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                b.name,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 5),
                              if (b.progress >= 1)
                                Text(
                                  _worn == b.name ? 'Wearing' : 'Unlocked',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: _worn == b.name
                                        ? AppColors.gold
                                        : AppColors.emeraldBright,
                                    fontWeight: FontWeight.w800,
                                  ),
                                )
                              else
                                NeonProgress(
                                  value: b.progress,
                                  height: 6,
                                  color: b.color,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  void _detail(_Badge b) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(b.icon, color: b.color, size: 64),
            const SizedBox(height: 6),
            Text(
              b.name,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              b.how,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            if (b.progress < 1) ...[
              NeonProgress(value: b.progress, color: b.color, height: 10),
              const SizedBox(height: 4),
              Text(
                '${(b.progress * 100).round()}% complete',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (b.progress >= 1)
              GreenButton(
                label: _worn == b.name ? 'Currently worn' : 'Wear this badge',
                onPressed: _worn == b.name
                    ? null
                    : () {
                        setState(() => _worn = b.name);
                        Navigator.pop(ctx);
                      },
              )
            else
              GreenButton(label: 'Close', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    );
  }
}
