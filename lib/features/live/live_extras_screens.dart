import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/avatars.dart';
import '../../core/widgets/brand.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

Widget _sectionCard(String title, IconData icon, List<Widget> children) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: NeonCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.gold, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

Widget _label(String t) => Padding(
  padding: const EdgeInsets.only(top: 4, bottom: 6),
  child: Text(
    t,
    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
  ),
);

/// Live stream settings: visibility, quality, audio, video, chat and gifts.
class LiveSettingsScreen extends StatefulWidget {
  const LiveSettingsScreen({super.key});

  @override
  State<LiveSettingsScreen> createState() => _LiveSettingsScreenState();
}

class _LiveSettingsScreenState extends State<LiveSettingsScreen> {
  int _vis = 0;
  int _quality = 1;
  int _slow = 0;
  bool _noise = true;
  bool _mirror = true;
  bool _chat = true;
  bool _links = false;
  bool _anim = true;
  bool _notify = true;
  double _mic = 70;
  double _music = 40;
  double _beauty = 55;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Live Settings',
      titleIcon: Icons.tune,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _sectionCard('Stream', Icons.sensors, [
            _label('Who can watch'),
            ChoiceChips(
              options: const ['Public', 'Friends', 'Private'],
              selected: _vis,
              onChanged: (i) => setState(() => _vis = i),
            ),
            _label('Quality'),
            ChoiceChips(
              options: const ['480p', '720p', '1080p'],
              selected: _quality,
              onChanged: (i) => setState(() => _quality = i),
            ),
            const Text(
              'Quality options depend on the streaming SDK and device.',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ]),
          _sectionCard('Audio', Icons.mic, [
            SwitchRow(
              icon: Icons.graphic_eq,
              title: 'Noise reduction',
              value: _noise,
              onChanged: (v) => setState(() => _noise = v),
            ),
            _label('Microphone volume  ${_mic.round()}%'),
            NeonSlider(value: _mic, onChanged: (v) => setState(() => _mic = v)),
            _label('Background music  ${_music.round()}%'),
            NeonSlider(
              value: _music,
              onChanged: (v) => setState(() => _music = v),
            ),
          ]),
          _sectionCard('Video', Icons.videocam, [
            SwitchRow(
              icon: Icons.flip,
              title: 'Mirror front camera',
              value: _mirror,
              onChanged: (v) => setState(() => _mirror = v),
            ),
            _label('Beauty level  ${_beauty.round()}%'),
            NeonSlider(
              value: _beauty,
              onChanged: (v) => setState(() => _beauty = v),
            ),
            MenuRow(
              icon: Icons.auto_awesome,
              title: 'Filters & effects',
              onTap: () => showEffectsSheet(context),
            ),
          ]),
          _sectionCard('Chat', Icons.chat, [
            SwitchRow(
              icon: Icons.forum,
              title: 'Allow comments',
              value: _chat,
              onChanged: (v) => setState(() => _chat = v),
            ),
            SwitchRow(
              icon: Icons.link_off,
              title: 'Block links in chat',
              value: _links,
              onChanged: (v) => setState(() => _links = v),
            ),
            _label('Slow mode'),
            ChoiceChips(
              options: const ['Off', '3 s', '5 s', '10 s'],
              selected: _slow,
              onChanged: (i) => setState(() => _slow = i),
            ),
            MenuRow(
              icon: Icons.shield,
              title: 'Moderation & banned users',
              onTap: () => Navigator.pushNamed(
                context,
                AppRoutes.liveModeration,
                arguments: 1,
              ),
            ),
          ]),
          _sectionCard('Gifts & alerts', Icons.card_giftcard, [
            SwitchRow(
              icon: Icons.celebration,
              title: 'Show gift animations',
              value: _anim,
              onChanged: (v) => setState(() => _anim = v),
            ),
            SwitchRow(
              icon: Icons.notifications_active,
              title: 'Notify my followers',
              value: _notify,
              onChanged: (v) => setState(() => _notify = v),
            ),
          ]),
          GreenButton(
            label: 'Save Settings',
            onPressed: () {
              showMock(context, 'Live settings saved.');
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

/// Beauty, filters and stickers panel (bottom sheet) for live rooms.
void showEffectsSheet(BuildContext context) {
  var smooth = 50.0, white = 35.0, slim = 20.0;
  var filter = 0;
  var sticker = -1;
  showNeonSheet<void>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Center(child: GoldText('Beauty & Effects', size: 19)),
            const SizedBox(height: 8),
            Text(
              'Smooth  ${smooth.round()}',
              style: const TextStyle(fontSize: 12.5),
            ),
            NeonSlider(value: smooth, onChanged: (v) => set(() => smooth = v)),
            Text(
              'Brighten  ${white.round()}',
              style: const TextStyle(fontSize: 12.5),
            ),
            NeonSlider(value: white, onChanged: (v) => set(() => white = v)),
            Text(
              'Slim  ${slim.round()}',
              style: const TextStyle(fontSize: 12.5),
            ),
            NeonSlider(value: slim, onChanged: (v) => set(() => slim = v)),
            const SizedBox(height: 4),
            const Text(
              'Filters',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            ChoiceChips(
              options: const ['None', 'Warm', 'Cool', 'Vintage', 'Neon'],
              selected: filter,
              onChanged: (i) => set(() => filter = i),
            ),
            const SizedBox(height: 10),
            const Text(
              'Stickers',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = 0; i < 5; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => set(() => sticker = sticker == i ? -1 : i),
                      child: Container(
                        height: 48,
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sticker == i
                                ? AppColors.emeraldBright
                                : AppColors.gold.withValues(alpha: 0.4),
                            width: sticker == i ? 2 : 1,
                          ),
                        ),
                        child: Icon(
                          [
                            Icons.pets,
                            Icons.star,
                            Icons.favorite,
                            Icons.cruelty_free,
                            Icons.diamond,
                          ][i],
                          color: AppColors.gold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            GreenButton(label: 'Apply', onPressed: () => Navigator.pop(ctx)),
          ],
        ),
      ),
    ),
  );
}

/// Steps shown when camera / microphone access was denied.
Future<void> showPermissionHelp(BuildContext context) {
  return showNeonSheet<void>(
    context,
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.settings_suggest, color: AppColors.gold, size: 52),
          const SizedBox(height: 8),
          const Text(
            'Enable access in Settings',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          for (final s in const [
            'Open your phone Settings',
            'Apps  →  Clefgolive  →  Permissions',
            'Turn on Camera and Microphone',
            'Come back and tap "Try again"',
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    color: AppColors.emeraldBright,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          GreenButton(label: 'Got it', onPressed: () => Navigator.pop(ctx)),
        ],
      ),
    ),
  );
}

class _Person {
  _Person(this.name, this.level);

  final String name;
  final int level;
  bool muted = false;
  bool banned = false;
  bool removed = false;
}

/// Live moderation: audience list, muted / banned users and chat filters.
/// Route argument: initial tab index (0 audience, 1 muted & banned, 2 filters).
class LiveModerationScreen extends StatefulWidget {
  const LiveModerationScreen({super.key});

  @override
  State<LiveModerationScreen> createState() => _LiveModerationScreenState();
}

class _LiveModerationScreenState extends State<LiveModerationScreen> {
  int _tab = 0;
  bool _init = false;
  final _people = [
    _Person('Star Boy', 60),
    _Person('Dream Girl', 65),
    _Person('Cute Rose', 72),
    _Person('Ali Khan', 56),
    _Person('Zara Malik', 68),
    _Person('Sara Queen', 49),
  ]..[2].muted = true;
  final _words = <String>['spam', 'scam'];
  final _wordCtl = TextEditingController();
  bool _links = true;
  bool _profanity = true;
  bool _followersOnly = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_init) return;
    _init = true;
    final a = routeArgs<int>(context);
    if (a != null && a >= 0 && a < 3) _tab = a;
  }

  @override
  void dispose() {
    _wordCtl.dispose();
    super.dispose();
  }

  void _actions(_Person p) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              p.name,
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
                  arguments: p.name,
                );
              },
            ),
            MenuRow(
              icon: p.muted ? Icons.volume_up : Icons.volume_off,
              title: p.muted ? 'Unmute in chat' : 'Mute in chat',
              onTap: () {
                Navigator.pop(ctx);
                setState(() => p.muted = !p.muted);
              },
            ),
            MenuRow(
              icon: Icons.person_remove,
              title: 'Remove from room',
              iconColor: AppColors.orange,
              onTap: () {
                Navigator.pop(ctx);
                setState(() => p.removed = true);
                showMock(context, '${p.name} was removed from the room.');
              },
            ),
            MenuRow(
              icon: Icons.block,
              title: 'Ban from this room',
              iconColor: AppColors.live,
              onTap: () {
                Navigator.pop(ctx);
                setState(() => p.banned = true);
                showMock(context, '${p.name} is banned from this room.');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final audience = _people.where((p) => !p.removed && !p.banned).toList();
    final restricted = _people
        .where((p) => p.banned || (p.muted && !p.removed))
        .toList();
    return AppScaffold(
      title: 'Live Moderation',
      titleIcon: Icons.shield,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Audience', 'Muted & Banned', 'Chat filters'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          Expanded(
            child: switch (_tab) {
              0 =>
                audience.isEmpty
                    ? const EmptyState(
                        icon: Icons.groups_outlined,
                        title: 'No one in the room',
                      )
                    : ListView(
                        padding: kBodyPadding,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              '${audience.length} in the room • tap a person for actions',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          for (final p in audience)
                            NeonCard(
                              margin: const EdgeInsets.only(bottom: 8),
                              radius: 14,
                              padding: const EdgeInsets.all(10),
                              onTap: () => _actions(p),
                              child: Row(
                                children: [
                                  MockAvatar(name: p.name, size: 44),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        LevelChip(p.level),
                                      ],
                                    ),
                                  ),
                                  if (p.muted)
                                    const StatusChip(
                                      'Muted',
                                      color: AppColors.orange,
                                    ),
                                  const Icon(
                                    Icons.more_vert,
                                    color: AppColors.gold,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              1 =>
                restricted.isEmpty
                    ? const EmptyState(
                        icon: Icons.verified_user_outlined,
                        title: 'No muted or banned users',
                        message: 'People you mute or ban appear here.',
                      )
                    : ListView(
                        padding: kBodyPadding,
                        children: [
                          for (final p in restricted)
                            NeonCard(
                              margin: const EdgeInsets.only(bottom: 8),
                              radius: 14,
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  MockAvatar(name: p.name, size: 44),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      p.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  StatusChip(
                                    p.banned ? 'Banned' : 'Muted',
                                    color: p.banned
                                        ? AppColors.live
                                        : AppColors.orange,
                                  ),
                                  const SizedBox(width: 8),
                                  MiniButton(
                                    label: p.banned ? 'Unban' : 'Unmute',
                                    filled: false,
                                    color: AppColors.gold,
                                    onPressed: () => setState(() {
                                      p.banned = false;
                                      p.muted = false;
                                    }),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              _ => ListView(
                padding: kBodyPadding,
                children: [
                  const SizedBox(height: 8),
                  SwitchRow(
                    icon: Icons.link_off,
                    title: 'Block links',
                    value: _links,
                    onChanged: (v) => setState(() => _links = v),
                  ),
                  SwitchRow(
                    icon: Icons.sentiment_dissatisfied,
                    title: 'Filter offensive words',
                    value: _profanity,
                    onChanged: (v) => setState(() => _profanity = v),
                  ),
                  SwitchRow(
                    icon: Icons.person_add,
                    title: 'Followers-only chat',
                    value: _followersOnly,
                    onChanged: (v) => setState(() => _followersOnly = v),
                  ),
                  const SectionTitle(
                    'Blocked keywords',
                    padding: EdgeInsets.fromLTRB(2, 12, 2, 8),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: NeonTextField(
                          hint: 'Add a keyword',
                          controller: _wordCtl,
                          icon: Icons.add_comment,
                        ),
                      ),
                      const SizedBox(width: 8),
                      GreenButton(
                        label: 'Add',
                        expand: false,
                        height: 46,
                        fontSize: 14,
                        onPressed: () {
                          final w = _wordCtl.text.trim().toLowerCase();
                          if (w.isNotEmpty && !_words.contains(w)) {
                            setState(() => _words.add(w));
                          }
                          _wordCtl.clear();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (_words.isEmpty)
                    const Text(
                      'No blocked keywords.',
                      style: TextStyle(color: AppColors.textMuted),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final w in _words)
                          InputChip(
                            label: Text(w),
                            backgroundColor: Colors.black,
                            side: const BorderSide(color: AppColors.gold),
                            deleteIconColor: AppColors.live,
                            onDeleted: () => setState(() => _words.remove(w)),
                          ),
                      ],
                    ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Sched {
  _Sched(this.title, this.when, {this.reminder = true});

  String title;
  String when;
  bool reminder;
}

/// Host live schedule: upcoming sessions with reminders and a create form.
/// Scheduled live is a roadmap item and needs separate confirmation.
class LiveScheduleScreen extends StatefulWidget {
  const LiveScheduleScreen({super.key});

  @override
  State<LiveScheduleScreen> createState() => _LiveScheduleScreenState();
}

class _LiveScheduleScreenState extends State<LiveScheduleScreen> {
  final _items = [
    _Sched('Evening live', 'Today, 9:00 PM'),
    _Sched('PK practice', 'Tomorrow, 8:30 PM'),
    _Sched('Weekend music night', 'Sat, 10:00 PM', reminder: false),
  ];

  Future<void> _edit([_Sched? item]) async {
    final title = TextEditingController(text: item?.title ?? '');
    var date = DateTime.now().add(const Duration(days: 1));
    var time = const TimeOfDay(hour: 21, minute: 0);
    String? err;
    await showNeonSheet<void>(
      context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            14,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GoldText(
                item == null ? 'New schedule' : 'Edit schedule',
                size: 20,
              ),
              const SizedBox(height: 12),
              NeonTextField(
                hint: 'Title',
                icon: Icons.title,
                controller: title,
                errorText: err,
              ),
              const SizedBox(height: 10),
              MenuRow(
                icon: Icons.calendar_today,
                title: '${date.day}/${date.month}/${date.year}',
                subtitle: 'Date',
                onTap: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 90)),
                  );
                  if (d != null) set(() => date = d);
                },
              ),
              MenuRow(
                icon: Icons.access_time,
                title: time.format(ctx),
                subtitle: 'Time',
                onTap: () async {
                  final t = await showTimePicker(
                    context: ctx,
                    initialTime: time,
                  );
                  if (t != null) set(() => time = t);
                },
              ),
              GreenButton(
                label: 'Save',
                onPressed: () {
                  if (title.text.trim().isEmpty) {
                    set(() => err = 'Add a title');
                    return;
                  }
                  final when = '${date.day}/${date.month}, ${time.format(ctx)}';
                  Navigator.pop(ctx);
                  setState(() {
                    if (item == null) {
                      _items.insert(0, _Sched(title.text.trim(), when));
                    } else {
                      item
                        ..title = title.text.trim()
                        ..when = when;
                    }
                  });
                },
              ),
            ],
          ),
        ),
      ),
    );
    title.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Live Schedule',
      titleIcon: Icons.event,
      floating: FloatingActionButton.extended(
        backgroundColor: AppColors.emerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'New live',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        onPressed: _edit,
      ),
      body: _items.isEmpty
          ? EmptyState(
              icon: Icons.event_busy,
              title: 'Nothing scheduled',
              message: 'Plan your next live so followers get a reminder.',
              actionLabel: 'Schedule a live',
              onAction: _edit,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
              children: [
                const MockNote(
                  'Scheduled live is a roadmap item and needs separate confirmation.',
                ),
                for (final s in _items)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    radius: 14,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.event_available,
                          color: AppColors.gold,
                          size: 30,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                s.when,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.gold,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Column(
                          children: [
                            const Text(
                              'Remind',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                              ),
                            ),
                            NeonSwitch(
                              value: s.reminder,
                              onChanged: (v) => setState(() => s.reminder = v),
                            ),
                          ],
                        ),
                        PopupMenuButton<String>(
                          color: AppColors.surfaceHigh,
                          icon: const Icon(
                            Icons.more_vert,
                            color: AppColors.gold,
                          ),
                          onSelected: (v) {
                            if (v == 'edit') {
                              _edit(s);
                            } else {
                              setState(() => _items.remove(s));
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Audio room host settings: name, seats, mic rules, password, chat, gifts.
class AudioRoomSettingsScreen extends StatefulWidget {
  const AudioRoomSettingsScreen({super.key});

  @override
  State<AudioRoomSettingsScreen> createState() =>
      _AudioRoomSettingsScreenState();
}

class _AudioRoomSettingsScreenState extends State<AudioRoomSettingsScreen> {
  final _name = TextEditingController(text: 'Music & Chill');
  final _pass = TextEditingController();
  int _seats = 1;
  int _mic = 1;
  int _theme = 0;
  bool _password = false;
  bool _chat = true;
  bool _gifts = true;
  bool _musicBot = false;
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Room Settings',
      titleIcon: Icons.settings_voice,
      body: ListView(
        padding: kBodyPadding,
        children: [
          _sectionCard('Room info', Icons.meeting_room, [
            NeonTextField(
              hint: 'Room name',
              icon: Icons.title,
              controller: _name,
              maxLength: 30,
              errorText: _err,
            ),
            const SizedBox(height: 8),
            _label('Theme'),
            ChoiceChips(
              options: const ['Emerald', 'Royal', 'Sunset', 'Ocean'],
              selected: _theme,
              onChanged: (i) => setState(() => _theme = i),
            ),
          ]),
          _sectionCard('Seats & mic', Icons.event_seat, [
            _label('Speaker seats'),
            ChoiceChips(
              options: const ['4', '8', '12'],
              selected: _seats,
              onChanged: (i) => setState(() => _seats = i),
            ),
            _label('Who can take a seat'),
            ChoiceChips(
              options: const ['Anyone', 'With approval', 'Invite only'],
              selected: _mic,
              onChanged: (i) => setState(() => _mic = i),
            ),
          ]),
          _sectionCard('Privacy', Icons.lock, [
            SwitchRow(
              icon: Icons.password,
              title: 'Room password',
              subtitle: 'Private rooms are not in the baseline',
              value: _password,
              onChanged: (v) => setState(() => _password = v),
            ),
            if (_password)
              NeonTextField(
                hint: 'Set a password',
                icon: Icons.lock_outline,
                controller: _pass,
                obscure: true,
              ),
          ]),
          _sectionCard('Features', Icons.extension, [
            SwitchRow(
              icon: Icons.chat,
              title: 'Room chat',
              value: _chat,
              onChanged: (v) => setState(() => _chat = v),
            ),
            SwitchRow(
              icon: Icons.card_giftcard,
              title: 'Gifts',
              value: _gifts,
              onChanged: (v) => setState(() => _gifts = v),
            ),
            SwitchRow(
              icon: Icons.library_music,
              title: 'Background music',
              value: _musicBot,
              onChanged: (v) => setState(() => _musicBot = v),
            ),
          ]),
          MenuRow(
            icon: Icons.shield,
            title: 'Moderation & banned users',
            onTap: () => Navigator.pushNamed(context, AppRoutes.liveModeration),
          ),
          const SizedBox(height: 6),
          GreenButton(
            label: 'Save Settings',
            onPressed: () {
              if (_name.text.trim().isEmpty) {
                setState(() => _err = 'Give the room a name');
                return;
              }
              showMock(context, 'Room settings saved.');
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }
}

/// Audience and top-gifters sheet for any live room. [initial]: 0 audience,
/// 1 top gifters.
void showAudienceSheet(BuildContext context, {int initial = 0}) {
  var tab = initial;
  showNeonSheet<void>(
    context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final people = [
          ('Star Boy', 60),
          ('Dream Girl', 65),
          ('Cute Rose', 72),
          ('Ali Khan', 56),
          ('Zara Malik', 68),
          ('Sara Queen', 49),
        ];
        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.6,
          child: Column(
            children: [
              const SizedBox(height: 10),
              NeonTabs(
                labels: const ['Audience', 'Top gifters'],
                expand: true,
                selected: tab,
                onChanged: (i) => set(() => tab = i),
                height: 34,
                fontSize: 13,
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
                  children: [
                    for (var i = 0; i < people.length; i++)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: tab == 1
                            ? SizedBox(
                                width: 70,
                                child: Row(
                                  children: [
                                    Text(
                                      '${i + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.gold,
                                        fontSize: 16,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    MockAvatar(name: people[i].$1, size: 40),
                                  ],
                                ),
                              )
                            : MockAvatar(name: people[i].$1, size: 42),
                        title: Text(
                          people[i].$1,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        subtitle: tab == 1
                            ? Text(
                                '${(60 - i * 7)}K coins sent',
                                style: const TextStyle(
                                  color: AppColors.gold,
                                  fontSize: 12,
                                ),
                              )
                            : LevelChip(people[i].$2),
                        onTap: () {
                          Navigator.pop(ctx);
                          Navigator.pushNamed(
                            context,
                            AppRoutes.userProfile,
                            arguments: people[i].$1,
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}
