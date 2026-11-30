import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';
import '../../core/widgets/tiles.dart';

/// Transaction history with type + status filters and a detail sheet.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  static const _kinds = ['All', 'Gifts', 'Recharge', 'Withdrawals', 'Rewards'];
  static const _statuses = ['Any', 'Success', 'Pending', 'Failed', 'Refunded'];
  int _kind = 0;
  int _status = 0;

  List<MockTransaction> get _list => mockTransactions.where((t) {
    final k = _kind == 0 || t.kind == _kinds[_kind];
    final s = _status == 0 || t.status == _statuses[_status];
    return k && s;
  }).toList();

  IconData _icon(String k) => switch (k) {
    'Gifts' => Icons.card_giftcard,
    'Recharge' => Icons.monetization_on,
    'Withdrawals' => Icons.account_balance,
    _ => Icons.emoji_events,
  };

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return AppScaffold(
      title: 'Transactions',
      titleIcon: Icons.receipt_long,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: const [
                Expanded(
                  child: StatTile(value: '86', label: 'Transactions'),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: StatTile(value: r'$12,480', label: 'Total Amount'),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: StatTile(value: r'$9,805', label: 'Net Balance'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          NeonTabs(
            labels: _kinds,
            selected: _kind,
            onChanged: (i) => setState(() => _kind = i),
            height: 34,
            fontSize: 13,
          ),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              itemCount: _statuses.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final on = i == _status;
                return Center(
                  child: GestureDetector(
                    onTap: () => setState(() => _status = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: on
                            ? StatusChip.colorFor(
                                _statuses[i],
                              ).withValues(alpha: 0.18)
                            : null,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: on
                              ? StatusChip.colorFor(_statuses[i])
                              : AppColors.textMuted.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        _statuses[i],
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: on
                              ? StatusChip.colorFor(_statuses[i])
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? const EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No transactions',
                    message: 'Nothing matches these filters.',
                  )
                : ListView.builder(
                    padding: kBodyPadding,
                    itemCount: list.length,
                    itemBuilder: (_, i) {
                      final t = list[i];
                      final neg = t.amount.startsWith('-');
                      return NeonCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        radius: 14,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        onTap: () => _detail(t),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black,
                                border: Border.all(
                                  color: AppColors.gold.withValues(alpha: 0.7),
                                ),
                              ),
                              child: Icon(
                                _icon(t.kind),
                                color: AppColors.gold,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    t.date,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  t.amount,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                    color: neg
                                        ? const Color(0xFFFF7A7A)
                                        : AppColors.emeraldBright,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                StatusChip(t.status),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _detail(MockTransaction t) {
    showNeonSheet<void>(
      context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t.title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            StatusChip(t.status),
            const SizedBox(height: 14),
            _kv('Amount', t.amount),
            _kv('Type', t.kind),
            _kv('Date', t.date),
            _kv('Reference', t.ref),
            const SizedBox(height: 14),
            GreenButton(
              label: 'Contact Support',
              height: 44,
              fontSize: 15,
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, AppRoutes.contactSupport);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Text(k, style: const TextStyle(color: AppColors.textSecondary)),
        const Spacer(),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );
}
