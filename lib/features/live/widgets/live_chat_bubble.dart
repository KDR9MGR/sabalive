import 'package:flutter/material.dart' hide Text;

import '../../../core/widgets/level_star.dart';
import '../../../core/widgets/remote_media.dart';
import '../../../data/models.dart';
import '../../../data/vip_perks.dart';
import '../../../theme/app_colors.dart';
import '../../../core/i18n/text.dart';
import '../../vip/vip_decor.dart';
import 'mentions.dart';

/// One line of live-room chat. Shared by the host's screen and the video /
/// audio viewer screens so they all look the same.
///
/// A join notice ("Riya joined the live stream", written by the server as a
/// `system` message) gets its own look — bold, with a one-off shine sweeping
/// across the name, in brand colours, with the person's Wealth (gold) and
/// Charm (purple) level stars beside the name — so arrivals stand out from
/// ordinary chat. Give each line a `key: ObjectKey(line)` so the shine plays
/// once per notice rather than being reused by a different line that lands in
/// the same list slot.
class LiveChatLineBubble extends StatelessWidget {
  const LiveChatLineBubble({
    super.key,
    required this.line,
    this.backgroundAlpha = 0.32,
    this.pinnedAlpha = 0.35,
    this.myName,
  });

  final LiveChatLine line;
  final double backgroundAlpha;
  final double pinnedAlpha;

  /// The viewer's own name: a line that tags them (@name) is marked as meant for them.
  final String? myName;

  @override
  Widget build(BuildContext context) {
    if (line.notice) return _WarningNotice(text: line.text);
    if (line.isJoin) return _JoinNotice(line: line);
    if (line.isLeave) return _JoinNotice(line: line, verb: 'left');
    if (line.isSticker) {
      return _StickerBubble(line: line, backgroundAlpha: backgroundAlpha);
    }

    // A VIP's line wears what their VIP gives (owner, 2026-11-11): the golden bubble ("Comment Box") and the coloured name. Nothing to wait for: the first answer is "no perks", the
    // bubble changes when the (batched, cached) read arrives; the cache tells its listeners only when an answer really changed.
    return ListenableBuilder(
      listenable: VipPerksCache.instance,
      builder: (context, _) => _text(VipPerksCache.instance.perksFor(line.user.id)),
    );
  }

  Widget _text(VipPerks perks) {
    final forMe = !line.gift && myName != null && mentionsName(line.text, myName!);
    final vipBubble = perks.bubble && !line.pinned;
    final body = RichText(
      text: TextSpan(
        style: const TextStyle(fontFamily: 'Poppins', fontSize: 11.5),
        children: [
          if (line.pinned)
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(
                  Icons.push_pin_rounded,
                  size: 11,
                  color: Colors.white,
                ),
              ),
            ),
          TextSpan(
            text: '${line.user.name}  ',
            style: perks.colourfulName && !line.gift
                ? TextStyle(foreground: vipNamePaint(), fontWeight: FontWeight.w700)
                : TextStyle(
                    color: line.gift ? AppColors.gold : AppColors.primaryBright,
                    fontWeight: FontWeight.w600,
                  ),
          ),
          for (final part in line.gift ? [MentionPart(line.text, false)] : parseMentions(line.text))
            TextSpan(
              // a tagged name keeps its spaces on screen (it is glued together inside the message)
              text: part.isMention ? part.text.replaceAll('\u00A0', ' ') : part.text,
              style: TextStyle(
                color: line.gift
                    ? AppColors.gold
                    : part.isMention
                        ? AppColors.gold
                        : Colors.white,
                fontWeight: line.gift || part.isMention ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
        ],
      ),
    );
    if (vipBubble) return VipBubbleSurface(perks: perks, child: body);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: line.pinned
            ? AppColors.primary.withValues(alpha: pinnedAlpha)
            : forMe
                ? AppColors.primary.withValues(alpha: 0.5)
                : Colors.black.withValues(alpha: backgroundAlpha),
        borderRadius: BorderRadius.circular(14),
        border: forMe ? Border.all(color: AppColors.gold.withValues(alpha: 0.8)) : null,
      ),
      child: body,
    );
  }
}

/// A GIF / animated sticker from the emoji catalog: the sender's name, then the
/// picture playing on its own.
class _StickerBubble extends StatelessWidget {
  const _StickerBubble({required this.line, required this.backgroundAlpha});
  final LiveChatLine line;
  final double backgroundAlpha;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: backgroundAlpha),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            line.user.name,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.primaryBright,
            ),
          ),
          const SizedBox(height: 4),
          SizedBox.square(
            dimension: 72,
            child: RemoteMedia(
              line.stickerUrl!,
              fit: BoxFit.contain,
              fallback: Center(
                child: Text(
                  line.text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Riya joined" / "Riya left": the same bold, level-badged, glowing notice for
/// both — leaving looks exactly like arriving, only the word differs.
/// The house-rules warning at the start of a new arrival's chat: a paragraph in gold, no name.
class _WarningNotice extends StatelessWidget {
  const _WarningNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('live-warning'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: const TextStyle(fontFamily: 'Poppins', fontSize: 11.5, height: 1.35, fontWeight: FontWeight.w600, color: AppColors.gold),
      ),
    );
  }
}

class _JoinNotice extends StatelessWidget {
  const _JoinNotice({required this.line, this.verb = 'joined'});
  final LiveChatLine line;
  final String verb;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primaryBright.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.35),
            blurRadius: 10,
          ),
        ],
      ),
      child: Text.rich(
        TextSpan(
          style: const TextStyle(
            fontFamily: 'Poppins',
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
          ),
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: _ShinyName(name: line.user.name),
            ),
            const WidgetSpan(child: SizedBox(width: 6)),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: LevelStars(
                wealth: line.user.wealthLevel,
                charm: line.user.charmLevel,
                size: 16,
                charmShimmer: StarShimmer.once,
              ),
            ),
            TextSpan(
              text: '  ${tr(verb)}',
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

/// The name in brand colours with a bright band that sweeps across it once.
class _ShinyName extends StatelessWidget {
  const _ShinyName({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1600),
      builder: (_, t, _) {
        final c = t * 1.6 - 0.3;
        double s(double v) => v.clamp(0.0, 1.0);
        return ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (r) => LinearGradient(
            colors: const [AppColors.pink, Colors.white, AppColors.pink],
            stops: [s(c - 0.18), s(c), s(c + 0.18)],
          ).createShader(r),
          child: Text(
            name,
            style: const TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        );
      },
    );
  }
}
