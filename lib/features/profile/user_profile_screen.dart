import 'package:flutter/material.dart' hide Text;
import '../../config/feature_flags.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/utils/errors.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/ids.dart';
import '../../core/widgets/app_avatar.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/level_star.dart';
import '../../data/models.dart';
import '../../data/profile_visits_repository.dart';
import '../../data/social_repository.dart';
import '../../router/app_nav.dart';
import '../../state/auth_controller.dart';
import '../../state/session_controller.dart';
import '../../theme/app_colors.dart';
import 'user_safety_menu.dart';
import '../vip/vip_decor.dart';
import 'widgets/profile_labels.dart';
import '../../core/i18n/text.dart';

/// Another user's profile — real `profiles` data, follow/unfollow, and a
/// shortcut into their live room if they're broadcasting.
class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.user});
  final AppUser user;

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final _repo = SocialRepository();
  late AppUser _user = widget.user;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    if (isRealId(widget.user.id)) {
      ProfileVisitsRepository().logVisit(widget.user.id);
    }
  }

  Future<void> _refresh() async {
    final fresh = await _repo.profile(widget.user.id);
    if (fresh != null && mounted) setState(() => _user = fresh);
  }

  Future<void> _toggleFollow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<SessionController>().toggleFollow(_user.id);
      await _refresh();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The big picture. Its footprint includes the frame (bigger when there is one, so the picture stays near 78), so the
  /// frame is never cut off or laid over the name.
  Widget _photo() {
    final footprint = AppAvatar.showsFrame(136, _user.frameUrl) ? 136.0 : 96.0;
    return AppAvatar(name: _user.name, imageUrl: _user.avatarUrl, frameUrl: _user.frameUrl, size: footprint, ring: true);
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthController>().user;
    final isMe = me?.id == _user.id;
    final following = context.watch<SessionController>().isFollowing(_user.id);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Spacer(),
                  if (!isMe)
                    IconButton(
                      onPressed: _overflowMenu,
                      icon: const Icon(Icons.more_vert_rounded),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              // a person with VIP "Short Profile Decoration" has their top block on a golden backdrop (nothing changes for anybody else)
              VipCardBackdrop(
                userId: _user.id,
                margin: const EdgeInsets.symmetric(horizontal: 16),
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: _photo()),
                    const SizedBox(height: 12),
                    Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: VipName(_user.id, _user.name,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge),
                          ),
                          if (_user.verified) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.verified_rounded,
                                color: AppColors.primaryBright, size: 18),
                          ],
                          // the flag of the country they chose (hidden from others by VIP "Hide Country")
                          VipFlag(_user, size: 19, ownProfile: isMe),
                        ],
                      ),
                    ),
                    Center(child: _copyableId(context, _user.displayId)),
                    Center(
                      child: ProfileLabelsRow(
                        profileId: _user.id,
                        alignment: WrapAlignment.center,
                        onBadgesTap: () => AppNav.badges(context, _user.id),
                      ),
                    ),
                  ],
                ),
              ),
              if (_user.bio.isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: Text(_user.bio,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                          height: 1.5)),
                ),
              ],
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _stat('Followers', compactCount(_user.followers),
                        () => AppNav.followList(context, _user.id, followers: true)),
                    _dot(),
                    _stat('Following', compactCount(_user.following),
                        () => AppNav.followList(context, _user.id, followers: false)),
                    _dot(),
                    _stat('Fans', compactCount(_user.fans), () => AppNav.fansList(context, _user.id)),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (!isMe)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: following
                            ? OutlinePillButton(
                                label: 'Following',
                                icon: Icons.check_rounded,
                                height: 46,
                                onPressed: _toggleFollow,
                              )
                            : GradientButton(
                                label: 'Follow',
                                height: 46,
                                loading: _busy,
                                onPressed: _toggleFollow,
                              ),
                      ),
                      // no private chat on the core-only iPhone build (FeatureFlags.directMessagesVisible)
                      if (FeatureFlags.directMessagesVisible) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinePillButton(
                            label: 'Message',
                            icon: Icons.chat_bubble_outline_rounded,
                            height: 46,
                            onPressed: () => AppNav.chatWith(context, _user),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              if (_user.isLive) ...[
                const SizedBox(height: 14),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GradientButton(
                    label: 'Watch Live',
                    icon: Icons.podcasts_rounded,
                    height: 46,
                    onPressed: () => AppNav.watchHostLive(context, _user),
                  ),
                ),
              ],
              const SizedBox(height: 28),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_user.isHost)
                      const Padding(
                        padding: EdgeInsets.only(right: 10),
                        child: Text('Host',
                            style: TextStyle(
                                fontSize: 12, color: AppColors.textMuted)),
                      ),
                    LevelStars(
                      wealth: _user.wealthLevel,
                      charm: _user.charmLevel,
                      size: 24,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, VoidCallback? onTap) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 16)),
            Text(label,
                style:
                    const TextStyle(fontSize: 11, color: AppColors.textMuted)),
          ],
        ),
      );

  Widget _dot() => Container(width: 1, height: 28, color: AppColors.stroke);

  Widget _copyableId(BuildContext context, String id) {
    final text = 'ID: $id';
    return GestureDetector(
      onTap: () async {
        await Clipboard.setData(ClipboardData(text: id));
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Copied "$id"'), duration: const Duration(seconds: 1)),
          );
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12.5)),
          const SizedBox(width: 4),
          const Icon(Icons.copy_rounded, size: 13, color: AppColors.textMuted),
        ],
      ),
    );
  }

  Future<void> _overflowMenu() => showUserSafetyMenu(context, _user, repo: _repo);
}
