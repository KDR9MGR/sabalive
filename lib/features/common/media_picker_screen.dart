import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/neon.dart';

/// Arguments for [MediaPickerScreen]. The screen pops with `List<int>` (the
/// chosen item indexes) or null when cancelled.
class MediaPickerArgs {
  const MediaPickerArgs({
    this.max = 1,
    this.video = false,
    this.title = 'Select photo',
  });

  final int max;
  final bool video;
  final String title;
}

/// Opens the picker and returns the chosen indexes (empty if cancelled).
Future<List<int>> pickMedia(
  BuildContext context, {
  int max = 1,
  bool video = false,
  String title = 'Select photo',
}) async {
  final r = await Navigator.pushNamed<List<int>>(
    context,
    AppRoutes.mediaPicker,
    arguments: MediaPickerArgs(max: max, video: video, title: title),
  );
  return r ?? const [];
}

/// Gallery-style picker with placeholder thumbnails (no real device media).
class MediaPickerScreen extends StatefulWidget {
  const MediaPickerScreen({super.key});

  @override
  State<MediaPickerScreen> createState() => _MediaPickerScreenState();
}

class _MediaPickerScreenState extends State<MediaPickerScreen> {
  final _selected = <int>[];
  int _tab = 0;
  int _cameraShots = 0;

  @override
  Widget build(BuildContext context) {
    final a = routeArgs<MediaPickerArgs>(context) ?? const MediaPickerArgs();
    final count = 24 + _cameraShots;
    return AppScaffold(
      title: a.title,
      titleIcon: a.video ? Icons.video_library : Icons.photo_library,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Recent', 'Favorites', 'Albums'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
              ),
              itemCount: count + 1,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return GestureDetector(
                    onTap: () => setState(() {
                      _cameraShots++;
                      if (_selected.length < a.max) _selected.add(0);
                    }),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.gold),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            a.video ? Icons.videocam : Icons.photo_camera,
                            color: AppColors.gold,
                            size: 30,
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Camera',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final idx = i - 1 + _tab * 100;
                final order = _selected.indexOf(idx);
                final on = order >= 0;
                return GestureDetector(
                  onTap: () => setState(() {
                    if (on) {
                      _selected.remove(idx);
                    } else if (_selected.length < a.max) {
                      _selected.add(idx);
                    } else if (a.max == 1) {
                      _selected
                        ..clear()
                        ..add(idx);
                    }
                  }),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: on
                            ? AppColors.emeraldBright
                            : Colors.transparent,
                        width: 2.5,
                      ),
                    ),
                    child: MockPhoto(
                      seed: 'media$idx',
                      radius: 10,
                      icon: a.video
                          ? Icons.play_circle_outline
                          : Icons.landscape,
                      iconAlpha: 0.3,
                      child: Stack(
                        children: [
                          if (a.video)
                            const Positioned(
                              left: 6,
                              bottom: 4,
                              child: Text(
                                '0:24',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              width: 24,
                              height: 24,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: on
                                    ? AppColors.emerald
                                    : Colors.black.withValues(alpha: 0.5),
                                border: Border.all(color: Colors.white70),
                              ),
                              child: on
                                  ? Text(
                                      '${order + 1}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: Row(
              children: [
                Text(
                  '${_selected.length}/${a.max} selected',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const Spacer(),
                GreenButton(
                  label: 'Done',
                  expand: false,
                  height: 44,
                  fontSize: 15,
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, List<int>.of(_selected)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
