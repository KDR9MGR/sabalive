import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/follow_button.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/share_sheet.dart';
import '../live/live_widgets.dart';

class _Clip {
  _Clip(this.user, this.caption, this.likes, this.comments);

  final String user;
  final String caption;
  int likes;
  final String comments;
  bool liked = false;
}

/// Short videos / stories feed with like, comment, share, gift and upload.
class VideosScreen extends StatefulWidget {
  const VideosScreen({super.key});

  @override
  State<VideosScreen> createState() => _VideosScreenState();
}

class _VideosScreenState extends State<VideosScreen> {
  final _clips = [
    _Clip('Queen Zoya', '#Live #StayHappy #FriendsForever', 186500, '12.8K'),
    _Clip('Star Boy', 'Late night jam session', 94200, '4.1K'),
    _Clip('Dream Girl', 'Behind the scenes of today\'s PK', 58700, '2.2K'),
    _Clip('Ali Khan', 'Gaming highlights of the week', 33100, '1.4K'),
  ];
  int _tab = 0;

  String _fmt(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(1)}K' : '$n';

  void _comments() {
    showNeonSheet<void>(
      context,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.55,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Comments',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                children: [
                  for (final c in const [
                    ('Cute Rose', 'So beautiful!'),
                    ('Ali Khan', 'Amazing video'),
                    ('Zara Malik', 'Love this song'),
                    ('Hamza', 'Nice one'),
                  ])
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: MockAvatar(name: c.$1, size: 38),
                      title: Text(
                        c.$1,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(c.$2),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                4,
                12,
                12 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: ChatInput(
                onSend: (_) => showMock(context, 'Comment posted (mock).'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _upload() => Navigator.pushNamed(context, AppRoutes.uploadVideo);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            scrollDirection: Axis.vertical,
            itemCount: _clips.length,
            itemBuilder: (_, i) {
              final c = _clips[i];
              return Stack(
                fit: StackFit.expand,
                children: [
                  MockPhoto(seed: c.user, radius: 0, iconAlpha: 0.14),
                  const Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      size: 76,
                      color: Colors.white38,
                    ),
                  ),
                  Positioned(
                    right: 10,
                    bottom: 110,
                    child: Column(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            GestureDetector(
                              onTap: () => Navigator.pushNamed(
                                context,
                                AppRoutes.userProfile,
                                arguments: c.user,
                              ),
                              child: MockAvatar(name: c.user, size: 50),
                            ),
                            Positioned(
                              bottom: -8,
                              left: 15,
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: AppColors.live,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.add, size: 14),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        _action(
                          c.liked ? Icons.favorite : Icons.favorite_border,
                          _fmt(c.likes),
                          c.liked ? AppColors.live : Colors.white,
                          () => setState(() {
                            c.liked = !c.liked;
                            c.likes += c.liked ? 1 : -1;
                          }),
                        ),
                        _action(
                          Icons.chat_bubble_outline,
                          c.comments,
                          Colors.white,
                          _comments,
                        ),
                        _action(
                          Icons.share,
                          'Share',
                          Colors.white,
                          () => showShareSheet(context, title: 'Share video'),
                        ),
                        _action(
                          Icons.card_giftcard,
                          'Gift',
                          AppColors.gold,
                          () => showGiftSheet(
                            context,
                            onSent: (g) =>
                                showMock(context, '${g.name} sent (mock).'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 14,
                    right: 84,
                    bottom: 100,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Text(
                              '@${c.user}',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const FollowButton(small: true),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(c.caption, style: const TextStyle(height: 1.3)),
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            Icon(Icons.music_note, size: 14),
                            SizedBox(width: 4),
                            Text(
                              'Original Sound — Clefgolive',
                              style: TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
              child: Row(
                children: [
                  RoundAction(
                    icon: Icons.arrow_back_ios_new_rounded,
                    size: 36,
                    onTap: () => Navigator.maybePop(context),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 3; i++)
                          GestureDetector(
                            onTap: () => setState(() => _tab = i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    ['For You', 'Following', 'Trending'][i],
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: i == _tab
                                          ? FontWeight.w900
                                          : FontWeight.w600,
                                      color: i == _tab
                                          ? Colors.white
                                          : Colors.white60,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Container(
                                    height: 2.5,
                                    width: 22,
                                    color: i == _tab
                                        ? AppColors.gold
                                        : Colors.transparent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  RoundAction(
                    icon: Icons.search,
                    size: 36,
                    onTap: () =>
                        Navigator.pushNamed(context, AppRoutes.discover),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 24,
            child: GreenButton(
              label: 'Upload',
              icon: Icons.upload,
              expand: false,
              height: 46,
              fontSize: 14,
              onPressed: _upload,
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(IconData icon, String label, Color color, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Icon(
              icon,
              color: color,
              size: 32,
              shadows: const [Shadow(blurRadius: 8, color: Colors.black)],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(blurRadius: 6, color: Colors.black)],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
