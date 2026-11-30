import 'dart:async';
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

class _Member {
  _Member(this.name, this.role);

  final String name;
  String role; // Owner | Admin | Member
}

/// Family member list with role actions for admins.
class FamilyMembersScreen extends StatefulWidget {
  const FamilyMembersScreen({super.key});

  @override
  State<FamilyMembersScreen> createState() => _FamilyMembersScreenState();
}

class _FamilyMembersScreenState extends State<FamilyMembersScreen> {
  int _tab = 0;
  String _q = '';
  final _members = [
    _Member('Dream Girl', 'Owner'),
    _Member('Star Boy', 'Admin'),
    _Member('Angel Queen', 'Admin'),
    _Member('Cute Rose', 'Member'),
    _Member('Zara Khan', 'Member'),
    _Member('Ali Khan', 'Member'),
  ];
  final _requests = ['Mehak Shah', 'Aryan Singh'];

  void _actions(_Member m) {
    if (m.role == 'Owner') return;
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              m.name,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            MenuRow(
              icon: Icons.person,
              title: 'View profile',
              onTap: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(
                  context,
                  AppRoutes.userProfile,
                  arguments: m.name,
                );
              },
            ),
            MenuRow(
              icon: m.role == 'Admin'
                  ? Icons.arrow_downward
                  : Icons.arrow_upward,
              title: m.role == 'Admin' ? 'Make member' : 'Make admin',
              onTap: () {
                Navigator.pop(ctx);
                setState(() => m.role = m.role == 'Admin' ? 'Member' : 'Admin');
              },
            ),
            MenuRow(
              icon: Icons.person_remove,
              iconColor: AppColors.live,
              title: 'Remove from family',
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _members.remove(m));
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _members
        .where(
          (m) => _q.isEmpty || m.name.toLowerCase().contains(_q.toLowerCase()),
        )
        .toList();
    return AppScaffold(
      title: 'Family Members',
      titleIcon: Icons.groups,
      actions: [
        HeaderIcon(
          icon: Icons.person_add,
          onTap: () async {
            final p = await showFriendPicker(
              context,
              title: 'Invite to family',
              actionLabel: 'Invite',
            );
            if (p != null && p.isNotEmpty && context.mounted) {
              showMock(context, 'Invited ${p.length} friend(s).');
            }
          },
        ),
      ],
      body: Column(
        children: [
          NeonTabs(
            labels: [
              'Members (${_members.length})',
              'Requests (${_requests.length})',
            ],
            expand: true,
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: _tab == 0
                ? ListView(
                    padding: kBodyPadding,
                    children: [
                      const SizedBox(height: 6),
                      NeonTextField(
                        hint: 'Search members',
                        icon: Icons.search,
                        onChanged: (v) => setState(() => _q = v.trim()),
                      ),
                      const SizedBox(height: 8),
                      for (final m in list)
                        NeonCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          radius: 14,
                          padding: const EdgeInsets.all(10),
                          onTap: () => m.role == 'Owner'
                              ? Navigator.pushNamed(
                                  context,
                                  AppRoutes.userProfile,
                                  arguments: m.name,
                                )
                              : _actions(m),
                          child: Row(
                            children: [
                              MockAvatar(name: m.name, size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              StatusChip(
                                m.role,
                                color: m.role == 'Owner'
                                    ? AppColors.gold
                                    : m.role == 'Admin'
                                    ? AppColors.cyan
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                    ],
                  )
                : _requests.isEmpty
                ? const EmptyState(
                    icon: Icons.mark_email_read_outlined,
                    title: 'No join requests',
                  )
                : ListView(
                    padding: kBodyPadding,
                    children: [
                      for (final r in List.of(_requests))
                        NeonCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          radius: 14,
                          padding: const EdgeInsets.all(10),
                          child: Row(
                            children: [
                              MockAvatar(name: r, size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  r,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              MiniButton(
                                label: 'Reject',
                                filled: false,
                                color: AppColors.live,
                                onPressed: () =>
                                    setState(() => _requests.remove(r)),
                              ),
                              const SizedBox(width: 6),
                              MiniButton(
                                label: 'Accept',
                                onPressed: () => setState(() {
                                  _requests.remove(r);
                                  _members.add(_Member(r, 'Member'));
                                }),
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
}

/// Create a family. Pops with the family name when created.
class CreateFamilyScreen extends StatefulWidget {
  const CreateFamilyScreen({super.key});

  @override
  State<CreateFamilyScreen> createState() => _CreateFamilyScreenState();
}

class _CreateFamilyScreenState extends State<CreateFamilyScreen> {
  final _name = TextEditingController();
  final _notice = TextEditingController();
  int _emblem = 0;
  int _join = 0;
  String? _err;
  bool _busy = false;

  static const _emblems = [
    Icons.shield,
    Icons.star,
    Icons.bolt,
    Icons.local_fire_department,
    Icons.diamond,
    Icons.pets,
  ];

  @override
  void dispose() {
    _name.dispose();
    _notice.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().length < 3) {
      setState(() => _err = 'Family name must be at least 3 characters');
      return;
    }
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Create Family',
      titleIcon: Icons.family_restroom,
      body: ListView(
        padding: kBodyPadding,
        children: [
          Center(
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.purpleGradient,
                border: Border.all(color: AppColors.gold, width: 3),
              ),
              child: Icon(_emblems[_emblem], color: AppColors.gold, size: 46),
            ),
          ),
          const SizedBox(height: 12),
          const SectionTitle(
            'Emblem',
            padding: EdgeInsets.fromLTRB(2, 4, 2, 8),
          ),
          Row(
            children: [
              for (var i = 0; i < _emblems.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _emblem = i),
                    child: Container(
                      height: 46,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: i == _emblem
                              ? AppColors.emeraldBright
                              : AppColors.gold.withValues(alpha: 0.4),
                          width: i == _emblem ? 2 : 1,
                        ),
                      ),
                      child: Icon(_emblems[i], color: AppColors.gold),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          NeonTextField(
            hint: 'Family name',
            icon: Icons.badge,
            controller: _name,
            maxLength: 20,
            errorText: _err,
            onChanged: (_) => setState(() => _err = null),
          ),
          const SizedBox(height: 10),
          NeonTextField(
            hint: 'Announcement (optional)',
            controller: _notice,
            maxLines: 3,
            maxLength: 120,
          ),
          const SectionTitle(
            'Who can join',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          ChoiceChips(
            options: const ['Anyone', 'With approval', 'Invite only'],
            selected: _join,
            onChanged: (i) => setState(() => _join = i),
          ),
          const SizedBox(height: 18),
          GreenButton(
            label: 'Create Family',
            loading: _busy,
            onPressed: _create,
          ),
        ],
      ),
    );
  }
}

/// Create a CP (couple) room and open it as host.
class CreateCpRoomScreen extends StatefulWidget {
  const CreateCpRoomScreen({super.key});

  @override
  State<CreateCpRoomScreen> createState() => _CreateCpRoomScreenState();
}

class _CreateCpRoomScreenState extends State<CreateCpRoomScreen> {
  final _name = TextEditingController(text: 'Our CP Room');
  String? _partner;
  int _privacy = 0;
  int _theme = 0;
  String? _err;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _partner ??= routeArgs<String>(context);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Create CP Room',
      titleIcon: Icons.favorite,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            borderColor: AppColors.pink,
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const MockAvatar(name: 'Angel Queen', size: 64),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(Icons.favorite, color: AppColors.pink, size: 28),
                ),
                GestureDetector(
                  onTap: () async {
                    final p = await showFriendPicker(
                      context,
                      title: 'Choose your partner',
                      actionLabel: 'Select',
                      max: 1,
                    );
                    if (p != null && p.isNotEmpty) {
                      setState(() {
                        _partner = p.first;
                        _err = null;
                      });
                    }
                  },
                  child: _partner == null
                      ? Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.pink, width: 2),
                          ),
                          child: const Icon(
                            Icons.add,
                            color: AppColors.pink,
                            size: 30,
                          ),
                        )
                      : MockAvatar(
                          name: _partner!,
                          size: 64,
                          ringColor: AppColors.pink,
                        ),
                ),
              ],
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
          const SizedBox(height: 14),
          NeonTextField(
            hint: 'Room name',
            icon: Icons.title,
            controller: _name,
            maxLength: 30,
          ),
          const SectionTitle(
            'Privacy',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          ChoiceChips(
            options: const ['Public', 'Followers', 'Partner only'],
            selected: _privacy,
            onChanged: (i) => setState(() => _privacy = i),
          ),
          const SectionTitle(
            'Theme',
            padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
          ),
          ChoiceChips(
            options: const ['Rose', 'Starry night', 'Garden', 'Golden'],
            selected: _theme,
            onChanged: (i) => setState(() => _theme = i),
          ),
          const SizedBox(height: 18),
          GreenButton(
            label: 'Create & Go Live',
            icon: Icons.sensors,
            onPressed: () {
              if (_partner == null) {
                setState(() => _err = 'Pick a partner to invite');
                return;
              }
              Navigator.pushReplacementNamed(
                context,
                AppRoutes.liveRoom,
                arguments: 'HOST',
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Couple match: animated search, a suggested match and next steps.
class CoupleMatchScreen extends StatefulWidget {
  const CoupleMatchScreen({super.key});

  @override
  State<CoupleMatchScreen> createState() => _CoupleMatchScreenState();
}

class _CoupleMatchScreenState extends State<CoupleMatchScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();
  bool _found = false;
  int _round = 0;
  Timer? _t;

  static const _names = ['Zoya Khan', 'Raza King', 'Mehak Shah', 'Aryan Singh'];

  @override
  void initState() {
    super.initState();
    _search();
  }

  void _search() {
    setState(() => _found = false);
    _t?.cancel();
    _t = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _found = true);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final match = _names[_round % _names.length];
    return AppScaffold(
      title: 'Couple Match',
      titleIcon: Icons.favorite,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _found
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GoldText("It's a match!", size: 28),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const MockAvatar(name: 'Angel Queen', size: 84),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Icon(
                            Icons.favorite,
                            color: AppColors.pink,
                            size: 34,
                          ),
                        ),
                        MockAvatar(
                          name: match,
                          size: 84,
                          ringColor: AppColors.pink,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      match,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      '${82 + _round * 3}% compatibility',
                      style: const TextStyle(
                        color: AppColors.pink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 22),
                    GreenButton(
                      label: 'Invite to CP room',
                      icon: Icons.favorite,
                      onPressed: () => Navigator.pushReplacementNamed(
                        context,
                        AppRoutes.createCp,
                        arguments: match,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: MiniButton(
                            label: 'View profile',
                            filled: false,
                            color: AppColors.gold,
                            height: 42,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.userProfile,
                              arguments: match,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: MiniButton(
                            label: 'Try again',
                            filled: false,
                            color: AppColors.textSecondary,
                            height: 42,
                            onPressed: () {
                              setState(() => _round++);
                              _search();
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 200,
                      height: 200,
                      child: AnimatedBuilder(
                        animation: _c,
                        builder: (_, _) => Stack(
                          alignment: Alignment.center,
                          children: [
                            for (var i = 0; i < 3; i++)
                              Container(
                                width: 70 + 130 * ((_c.value + i / 3) % 1),
                                height: 70 + 130 * ((_c.value + i / 3) % 1),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: AppColors.pink.withValues(
                                      alpha: 1 - ((_c.value + i / 3) % 1),
                                    ),
                                    width: 2,
                                  ),
                                ),
                              ),
                            Transform.scale(
                              scale:
                                  1 + 0.15 * math.sin(_c.value * math.pi * 2),
                              child: const Icon(
                                Icons.favorite,
                                color: AppColors.pink,
                                size: 56,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Finding your match…',
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Looking for people who like what you like',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(color: AppColors.gold),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
