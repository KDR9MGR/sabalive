import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/tiles.dart';
import '../common/media_picker_screen.dart';

enum _Stage { form, uploading, failed, done }

/// Upload a short video: pick media, add details, post with progress,
/// failure + retry and completion states. Size / duration limits are
/// placeholders pending confirmation.
class UploadVideoScreen extends StatefulWidget {
  const UploadVideoScreen({super.key});

  @override
  State<UploadVideoScreen> createState() => _UploadVideoScreenState();
}

class _UploadVideoScreenState extends State<UploadVideoScreen> {
  final _caption = TextEditingController();
  final _tags = <String>['live', 'clefgolive'];
  final _tagCtl = TextEditingController();
  int? _media;
  int _privacy = 0;
  bool _comments = true;
  bool _failNext = false;
  String? _err;
  _Stage _stage = _Stage.form;
  double _p = 0;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    _caption.dispose();
    _tagCtl.dispose();
    super.dispose();
  }

  void _post() {
    if (_media == null) {
      setState(() => _err = 'Choose a video first');
      return;
    }
    setState(() {
      _err = null;
      _stage = _Stage.uploading;
      _p = 0;
    });
    _t?.cancel();
    _t = Timer.periodic(const Duration(milliseconds: 120), (t) {
      if (!mounted) return;
      setState(() => _p += 0.04);
      if (_failNext && _p > 0.55) {
        t.cancel();
        setState(() {
          _stage = _Stage.failed;
          _failNext = false;
        });
      } else if (_p >= 1) {
        t.cancel();
        setState(() => _stage = _Stage.done);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'New Video',
      titleIcon: Icons.upload,
      body: switch (_stage) {
        _Stage.form => _form(),
        _Stage.uploading || _Stage.failed => _progress(),
        _Stage.done => _done(),
      },
    );
  }

  Widget _form() {
    return ListView(
      padding: kBodyPadding,
      children: [
        GestureDetector(
          onTap: () async {
            final r = await pickMedia(
              context,
              video: true,
              title: 'Choose a video',
            );
            if (r.isNotEmpty) {
              setState(() {
                _media = r.first;
                _err = null;
              });
            }
          },
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: _media == null
                ? Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: _err != null ? AppColors.live : AppColors.gold,
                        width: 1.4,
                      ),
                    ),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.video_library,
                          color: AppColors.gold,
                          size: 46,
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Tap to choose a video',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'MP4 or MOV • up to 60 s',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  )
                : MockPhoto(
                    seed: 'media$_media',
                    radius: 18,
                    icon: Icons.play_circle_fill,
                    iconAlpha: 0.4,
                  ),
          ),
        ),
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 6),
            child: Text(
              _err!,
              style: const TextStyle(
                color: Color(0xFFFF6B6B),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
        const SizedBox(height: 12),
        NeonTextField(
          hint: 'Write a caption…',
          controller: _caption,
          maxLines: 3,
          maxLength: 150,
        ),
        const SectionTitle(
          'Hashtags',
          padding: EdgeInsets.fromLTRB(2, 10, 2, 8),
        ),
        Row(
          children: [
            Expanded(
              child: NeonTextField(
                hint: 'Add a hashtag',
                icon: Icons.tag,
                controller: _tagCtl,
              ),
            ),
            const SizedBox(width: 8),
            GreenButton(
              label: 'Add',
              expand: false,
              height: 46,
              fontSize: 14,
              onPressed: () {
                final t = _tagCtl.text.trim().replaceAll('#', '');
                if (t.isNotEmpty && !_tags.contains(t)) {
                  setState(() => _tags.add(t));
                }
                _tagCtl.clear();
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final t in _tags)
              InputChip(
                label: Text('#$t'),
                backgroundColor: Colors.black,
                side: const BorderSide(color: AppColors.gold),
                deleteIconColor: AppColors.live,
                onDeleted: () => setState(() => _tags.remove(t)),
              ),
          ],
        ),
        const SectionTitle(
          'Who can watch',
          padding: EdgeInsets.fromLTRB(2, 10, 2, 8),
        ),
        ChoiceChips(
          options: const ['Public', 'Followers', 'Only me'],
          selected: _privacy,
          onChanged: (i) => setState(() => _privacy = i),
        ),
        const SizedBox(height: 6),
        SwitchRow(
          icon: Icons.chat_bubble_outline,
          title: 'Allow comments',
          value: _comments,
          onChanged: (v) => setState(() => _comments = v),
        ),
        const SizedBox(height: 10),
        GreenButton(label: 'Post', icon: Icons.upload, onPressed: _post),
        Center(
          child: TextButton(
            onPressed: () {
              _failNext = true;
              _post();
            },
            child: const Text(
              'Preview: simulate a failed upload',
              style: TextStyle(color: AppColors.gold, fontSize: 12),
            ),
          ),
        ),
      ],
    );
  }

  Widget _progress() {
    final failed = _stage == _Stage.failed;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              failed ? Icons.error : Icons.cloud_upload,
              size: 72,
              color: failed ? AppColors.live : AppColors.gold,
            ),
            const SizedBox(height: 10),
            Text(
              failed
                  ? 'Upload failed'
                  : 'Uploading… ${(_p.clamp(0, 1) * 100).round()}%',
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              failed
                  ? 'Check your connection and try again.'
                  : 'Keep the app open until it finishes.',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: _p.clamp(0, 1),
                minHeight: 10,
                color: failed ? AppColors.live : AppColors.emeraldBright,
                backgroundColor: Colors.black,
              ),
            ),
            const SizedBox(height: 20),
            if (failed)
              GreenButton(label: 'Retry', icon: Icons.refresh, onPressed: _post)
            else
              MiniButton(
                label: 'Cancel',
                filled: false,
                color: AppColors.live,
                height: 40,
                onPressed: () {
                  _t?.cancel();
                  setState(() => _stage = _Stage.form);
                },
              ),
            if (failed)
              TextButton(
                onPressed: () => setState(() => _stage = _Stage.form),
                child: const Text(
                  'Back to edit',
                  style: TextStyle(color: AppColors.gold),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _done() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle,
              color: AppColors.emeraldBright,
              size: 88,
            ),
            const SizedBox(height: 10),
            const GoldText('Posted!', size: 28),
            const SizedBox(height: 6),
            const Text(
              'Your video is live on your profile.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 22),
            GreenButton(
              label: 'Watch videos',
              onPressed: () =>
                  Navigator.pushReplacementNamed(context, AppRoutes.videos),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Done',
                style: TextStyle(color: AppColors.gold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
