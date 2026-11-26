import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../../../core/media/effect_crash_note.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../data/models.dart';
import '../../../services/crash_reporting.dart';
import '../../../router/app_nav.dart';
import '../../../state/wallet_controller.dart';
import '../../../theme/app_colors.dart';
import 'gift_icon.dart';
import '../../../core/i18n/text.dart';
import '../../../config/feature_flags.dart';

/// What the sheet resolves to: which gift, how many copies, and who it goes
/// to. [recipient] is the picked person (null when [sendToAll] is true, or
/// when the caller never passed a `recipients` list at all — that caller
/// handles who receives it on its own, e.g. PK's Me/Opponent side picker).
typedef GiftChoice = ({
  Gift gift,
  int quantity,
  AppUser? recipient,
  bool sendToAll,
});

/// Bottom sheet for picking a gift, a quantity, and — when the caller passes
/// [recipients] (everyone currently in the room worth gifting) — who it goes
/// to, right in the same sheet: an avatar row with "All" alongside each
/// person, matching a single-recipient app's own reference layout instead of
/// a separate picker step before or after this one. Returns the chosen
/// [GiftChoice], or null if dismissed.
Future<GiftChoice?> showGiftSheet(
  BuildContext context, {
  required String hostName,
  List<AppUser> recipients = const [],
}) {
  CrashReporting.log('gift sheet opened');
  EffectCrashNote.instance.begin(); // the sheet decodes a screenful of animations: a phone that dies with it open runs in light mode next time
  return showModalBottomSheet<GiftChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgElevated,
    builder: (_) => _GiftSheet(hostName: hostName, recipients: recipients),
  ).whenComplete(EffectCrashNote.instance.end);
}

/// The panel's gift categories, in the panel's order (Gifts -> category): a tab for each one that has at least one gift.
const giftCategoryTabs = [('basic', 'Basic'), ('luxury', 'Luxury'), ('vehicle', 'Vehicle'), ('special', 'Special'), ('event', 'Event')];

/// The tabs on offer: Popular and New, Effects when the panel has any, then a tab for every category that has gifts, so a tab never opens onto nothing.
List<String> giftTabsFor(List<Gift> catalog) => [
      'Popular',
      'New',
      if (catalog.any((g) => g.effect)) 'Effects',
      for (final (key, label) in giftCategoryTabs)
        if (catalog.any((g) => g.category == key)) label,
    ];

/// The gifts shown under [tab] ("Popular" is everything in the panel's order, "New" the same newest first).
List<Gift> giftsForTab(List<Gift> catalog, String tab) {
  switch (tab) {
    case 'New':
      return catalog.reversed.toList();
    case 'Effects':
      return catalog.where((g) => g.effect).toList();
    case 'Popular':
      return catalog;
  }
  final key = giftCategoryTabs.where((c) => c.$2 == tab).map((c) => c.$1).firstOrNull;
  return key == null ? catalog : catalog.where((g) => g.category == key).toList();
}

/// How many people Send All reaches: everyone offered in the sheet, the sender included when they are one of them (the host or someone on a seat): that is the list
/// the server uses too (send_gift_to_all_v3). Never fewer than one.
int giftSendAllPeople(List<AppUser> recipients) => recipients.isEmpty ? 1 : recipients.length;

class _GiftSheet extends StatefulWidget {
  const _GiftSheet({required this.hostName, required this.recipients});
  final String hostName;
  final List<AppUser> recipients;

  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> {
  int _tab = 0;
  int _selected = 0;
  int _quantity = 1;
  late AppUser? _recipient = widget.recipients.isNotEmpty
      ? widget.recipients.first
      : null;
  bool _sendToAll = false;

  static const _quantities = [1, 10, 99];

  int _sendAllPeople(BuildContext context) => giftSendAllPeople(widget.recipients);

  List<String> _tabsFor(List<Gift> catalog) => giftTabsFor(catalog);

  List<Gift> _list(List<Gift> catalog, String tab) => giftsForTab(catalog, tab);

  @override
  Widget build(BuildContext context) {
    final wallet = context.watch<WalletController>();
    final tabs = _tabsFor(wallet.gifts);
    // a tab the panel has since emptied falls back to the first
    final tab = _tab < tabs.length ? _tab : 0;
    final gifts = _list(wallet.gifts, tabs[tab]);

    if (gifts.isEmpty) {
      return SizedBox(
        height: 220,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.primaryBright),
        ),
      );
    }

    final gift = gifts[_selected.clamp(0, gifts.length - 1)];
    // Send All charges the gift to EVERY person (price x people x quantity): the button shows what will really be spent
    final people = _sendAllPeople(context);
    final total = gift.price * _quantity * (_sendToAll ? people : 1);
    final canAfford = wallet.canAfford(total);
    final canSend = _sendToAll || _recipient != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.stroke,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Row(
              children: [
                const Text(
                  'Send a Gift',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  // no top-up on iOS (coins cannot be bought from an iPhone app until In-App Purchase is built)
                  onTap: !FeatureFlags.buyCoinsVisible
                      ? null
                      : () {
                          Navigator.pop(context);
                          AppNav.buyCoins(context);
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.stroke),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.monetization_on_rounded,
                          color: AppColors.coin,
                          size: 16,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          compactCount(wallet.coins),
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (FeatureFlags.buyCoinsVisible)
                          Icon(
                            Icons.add_circle,
                            color: AppColors.primaryBright,
                            size: 16,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (widget.recipients.isNotEmpty) _recipientRow(),
          // up to eight tabs (Popular, New, Effects and the five categories): the row scrolls sideways instead of overflowing
          SizedBox(
            height: 30,
            child: ListView(
              key: const ValueKey('gift-tabs'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final (i, label) in tabs.indexed)
                  Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        _tab = i;
                        _selected = 0;
                      }),
                      child: Center(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: tab == i
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.34,
            ),
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.86,
              ),
              itemCount: gifts.length,
              itemBuilder: (context, i) {
                final g = gifts[i];
                final sel = i == _selected;
                return GestureDetector(
                  onTap: () => setState(() => _selected = i),
                  child: Container(
                    decoration: BoxDecoration(
                      color: sel
                          ? AppColors.primary.withValues(alpha: 0.18)
                          : AppColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: sel ? AppColors.primaryBright : AppColors.stroke,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        GiftIcon(g, size: 28),
                        const SizedBox(height: 4),
                        Text(
                          g.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.monetization_on_rounded,
                              color: AppColors.coin,
                              size: 10,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '${g.price}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: AppColors.coin,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          // Quantity + Send row — recipient is already picked via the avatar
          // row above, so this is a single Send action regardless of who
          // (or "All") it's going to.
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              14 + MediaQuery.of(context).padding.bottom,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _quantityPicker(),
                const SizedBox(width: 10),
                Expanded(
                  child: _sendButton(
                    label: !canSend
                        ? 'Pick who to send to'
                        : canAfford
                        ? (_sendToAll ? 'Send All · $total' : 'Send · $total')
                        : (FeatureFlags.buyCoinsVisible ? 'Not enough coins — top up' : 'Not enough coins'),
                    gradient: _sendToAll ? AppColors.goldGradient : null,
                    onTap: !canSend
                        ? null
                        : () {
                            if (!canAfford) {
                              if (FeatureFlags.buyCoinsVisible) {
                                Navigator.pop(context);
                                AppNav.buyCoins(context);
                              }
                              return;
                            }
                            Navigator.pop(context, (
                              gift: gift,
                              quantity: _quantity,
                              recipient: _sendToAll ? null : _recipient,
                              sendToAll: _sendToAll,
                            ));
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _recipientRow() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: SizedBox(
        height: 62,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            if (widget.recipients.length > 1)
              _recipientChip(
                selected: _sendToAll,
                label: 'All',
                onTap: () => setState(() => _sendToAll = true),
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.surface,
                  child: Icon(
                    Icons.groups_rounded,
                    color: AppColors.primaryBright,
                  ),
                ),
              ),
            for (final r in widget.recipients)
              _recipientChip(
                selected: !_sendToAll && _recipient?.id == r.id,
                label: r.name,
                onTap: () => setState(() {
                  _sendToAll = false;
                  _recipient = r;
                }),
                child: AppAvatar(name: r.name, imageUrl: r.avatarUrl, size: 44),
              ),
          ],
        ),
      ),
    );
  }

  Widget _recipientChip({
    required bool selected,
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected
                      ? AppColors.primaryBright
                      : Colors.transparent,
                  width: 2,
                ),
              ),
              child: child,
            ),
            const SizedBox(height: 3),
            SizedBox(
              width: 48,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 9.5,
                  color: AppColors.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quantityPicker() {
    return GestureDetector(
      onTap: () async {
        final picked = await showModalBottomSheet<int>(
          context: context,
          backgroundColor: AppColors.bgElevated,
          builder: (_) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                    'Quantity',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                for (final q in _quantities)
                  ListTile(
                    title: Text('x$q'),
                    trailing: q == _quantity
                        ? Icon(
                            Icons.check_rounded,
                            color: AppColors.primaryBright,
                          )
                        : null,
                    onTap: () => Navigator.pop(context, q),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
        if (picked != null) setState(() => _quantity = picked);
      },
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.stroke),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'x$_quantity',
              style: const TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppColors.textMuted,
            ),
          ],
        ),
      ),
    );
  }

  Widget _sendButton({
    required String label,
    required VoidCallback? onTap,
    Gradient? gradient,
  }) {
    final active = onTap != null;
    return Opacity(
      opacity: active ? 1 : 0.5,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Ink(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              gradient: gradient ?? AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _sendToAll ? Icons.groups_rounded : Icons.send_rounded,
                    size: 17,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
