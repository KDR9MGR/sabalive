import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;

import '../../core/widgets/remote_media.dart';
import '../../data/models.dart';
import '../../data/vip_perks.dart';
import '../../theme/app_colors.dart';
import '../../core/i18n/text.dart';
import '../profile/widgets/country_picker.dart';

/// What a person's VIP DRAWS (owner, 2026-11-11: "all the functions of VIP are applied to his profile ... profile card, chat bubble ..."). The facts come from [VipPerksCache]; these
/// are the small widgets that use them. Every one of them shows exactly what it showed before when the person has no VIP, and none of them ever waits for the network (the first
/// answer is "nothing", the perk appears when it arrives).

/// The colours of a coloured VIP name.
const List<Color> kVipNameColours = [Color(0xFFFFD54F), Color(0xFFFF8A65), Color(0xFFF06292), Color(0xFFBA68C8), Color(0xFF64B5F6)];

/// The paint of a coloured name inside a TextSpan (a span can not use a ShaderMask). Its style must carry NO `color`.
Paint vipNamePaint({double width = 140}) => Paint()
  ..shader = ui.Gradient.linear(
    Offset.zero,
    Offset(width, 0),
    kVipNameColours,
    // more than two colours need their positions spelled out (without them the engine throws)
    [for (var i = 0; i < kVipNameColours.length; i++) i / (kVipNameColours.length - 1)],
  );

/// A name that is drawn in colour while the person's VIP has the "Colourful User Name" benefit, and exactly as [style] says otherwise.
class VipName extends StatelessWidget {
  const VipName(this.userId, this.name, {super.key, this.style, this.overflow, this.maxLines});

  final String userId;
  final String name;
  final TextStyle? style;
  final TextOverflow? overflow;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VipPerksCache.instance,
      builder: (context, _) {
        final text = Text(name, style: style, overflow: overflow, maxLines: maxLines);
        if (!VipPerksCache.instance.perksFor(userId).colourfulName) return text;
        return ShaderMask(
          key: const ValueKey('vip-coloured-name'),
          blendMode: BlendMode.srcIn,
          shaderCallback: (rect) => const LinearGradient(colors: kVipNameColours).createShader(rect),
          child: text,
        );
      },
    );
  }
}

/// A golden backdrop behind a profile card while the person's VIP has the "Short Profile Decoration" benefit: the benefit's picture (darkened a little so the text stays readable)
/// or, without a picture, a golden-purple wash with a gold edge. Anything else (no VIP, no such benefit) is just [child].
class VipCardBackdrop extends StatelessWidget {
  const VipCardBackdrop({super.key, required this.userId, required this.child, this.padding = const EdgeInsets.all(12), this.margin = EdgeInsets.zero, this.radius = 20});

  final String userId;
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: VipPerksCache.instance,
      builder: (context, _) {
        final perks = VipPerksCache.instance.perksFor(userId);
        if (!perks.profileCard) return child;
        final image = perks.profileCardImageUrl;
        return Container(
          key: const ValueKey('vip-profile-card'),
          margin: margin,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: AppColors.gold.withValues(alpha: 0.85), width: 1.2),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.gold.withValues(alpha: 0.30), AppColors.primary.withValues(alpha: 0.28)],
            ),
            boxShadow: [BoxShadow(color: AppColors.gold.withValues(alpha: 0.25), blurRadius: 14)],
          ),
          child: Stack(
            children: [
              if (image != null) ...[
                Positioned.fill(child: RemoteMedia(image, fit: BoxFit.cover)),
                Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: 0.35))),
              ],
              Padding(padding: padding, child: child),
            ],
          ),
        );
      },
    );
  }
}

/// The golden bubble of a VIP's chat line ("Comment Box"): the benefit's picture as the bubble's background when the panel gave one, else a golden wash with a gold edge. The text on
/// it stays as it is. Used by `LiveChatLineBubble`.
class VipBubbleSurface extends StatelessWidget {
  const VipBubbleSurface({super.key, required this.perks, required this.child, this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 6)});

  final VipPerks perks;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final image = perks.bubbleImageUrl;
    return Container(
      key: const ValueKey('vip-chat-bubble'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.9), width: 1.2),
        gradient: LinearGradient(colors: [AppColors.gold.withValues(alpha: 0.34), Colors.black.withValues(alpha: 0.42)]),
        boxShadow: [BoxShadow(color: AppColors.gold.withValues(alpha: 0.28), blurRadius: 8)],
      ),
      child: Stack(
        children: [
          if (image != null) Positioned.fill(child: RemoteMedia(image, fit: BoxFit.fill)),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// The country flag next to a name, hidden from OTHER people while the person's VIP has "Hide Country". The person always sees their own flag on their own profile.
class VipFlag extends StatelessWidget {
  const VipFlag(this.user, {super.key, this.size = 18, this.ownProfile = false});

  final AppUser user;
  final double size;

  /// True on the person's own profile: the owner of the VIP still sees the flag they chose.
  final bool ownProfile;

  @override
  Widget build(BuildContext context) {
    final flag = flagOfUser(user);
    if (flag == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: VipPerksCache.instance,
      builder: (context, _) {
        final hidden = !ownProfile && VipPerksCache.instance.perksFor(user.id).hideCountry;
        if (hidden) return const SizedBox.shrink();
        return Padding(padding: const EdgeInsets.only(left: 6), child: CountryFlag(flag, size: size));
      },
    );
  }
}
