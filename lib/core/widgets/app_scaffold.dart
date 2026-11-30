import 'package:flutter/material.dart';

import '../routes.dart';
import '../theme/app_colors.dart';
import 'avatars.dart';
import 'background.dart';
import 'brand.dart';
import 'neon.dart';
import 'tiles.dart';

/// Circular gold-edged icon button used in headers.
class HeaderIcon extends StatelessWidget {
  const HeaderIcon({
    super.key,
    required this.icon,
    required this.onTap,
    this.badge,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? badge;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.5),
              border: Border.all(color: AppColors.gold, width: 1.3),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.25),
                  blurRadius: 8,
                ),
              ],
            ),
            child: Icon(icon, size: size * 0.5, color: Colors.white),
          ),
        ),
        if (badge != null)
          Positioned(top: -5, right: -5, child: CountBadge(badge!)),
      ],
    );
  }
}

/// Header for inner screens: back, brand mark, title pill, actions.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    this.title,
    this.titleIcon,
    this.actions = const [],
    this.showBack = true,
    this.onBack,
  });

  final String? title;
  final IconData? titleIcon;
  final List<Widget> actions;
  final bool showBack;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: Row(
        children: [
          if (showBack) ...[
            HeaderIcon(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack ?? () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 8),
          ],
          BrandLogo(size: 15, showTagline: false, showMark: true),
          const SizedBox(width: 8),
          Expanded(
            child: title == null
                ? const SizedBox.shrink()
                : Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(19),
                      border: Border.all(color: AppColors.gold, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.gold.withValues(alpha: 0.2),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (titleIcon != null) ...[
                          Icon(titleIcon, size: 17, color: AppColors.gold),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          for (final a in actions) ...[const SizedBox(width: 8), a],
        ],
      ),
    );
  }
}

/// Home-style brand header: logo left, search / bell / avatar right.
class BrandHeader extends StatelessWidget {
  const BrandHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(
        children: [
          const Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: BrandLogo(size: 24),
            ),
          ),
          const SizedBox(width: 8),
          HeaderIcon(
            icon: Icons.search,
            onTap: () => Navigator.pushNamed(context, AppRoutes.discover),
          ),
          const SizedBox(width: 8),
          HeaderIcon(
            icon: Icons.notifications_none_rounded,
            badge: '9+',
            onTap: () => Navigator.pushNamed(context, AppRoutes.notifications),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => Navigator.pushNamed(context, AppRoutes.profile),
            child: const MockAvatar(name: 'You', size: 40, badge: VipChip()),
          ),
        ],
      ),
    );
  }
}

/// Standard screen frame: backdrop, safe area, header and body.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.title,
    this.titleIcon,
    this.actions = const [],
    this.showBack = true,
    this.header,
    this.bottom,
    this.intensity = 1,
    this.floating,
    this.resizeForKeyboard = true,
  });

  final Widget body;
  final String? title;
  final IconData? titleIcon;
  final List<Widget> actions;
  final bool showBack;

  /// Replaces the default [PageHeader].
  final Widget? header;
  final Widget? bottom;
  final double intensity;
  final Widget? floating;
  final bool resizeForKeyboard;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      resizeToAvoidBottomInset: resizeForKeyboard,
      floatingActionButton: floating,
      body: AppBackground(
        intensity: intensity,
        child: SafeArea(
          child: Column(
            children: [
              header ??
                  PageHeader(
                    title: title,
                    titleIcon: titleIcon,
                    actions: actions,
                    showBack: showBack && Navigator.canPop(context),
                  ),
              Expanded(child: body),
              ?bottom,
            ],
          ),
        ),
      ),
    );
  }
}

/// Reads typed arguments passed through `Navigator.pushNamed`.
T? routeArgs<T>(BuildContext context) {
  final a = ModalRoute.of(context)?.settings.arguments;
  return a is T ? a : null;
}

/// Pads a scrollable body consistently.
const kBodyPadding = EdgeInsets.fromLTRB(14, 4, 14, 24);

/// Banner reminding reviewers a screen runs on placeholder data.
class MockNote extends StatelessWidget {
  const MockNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.gold.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textSecondary,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
