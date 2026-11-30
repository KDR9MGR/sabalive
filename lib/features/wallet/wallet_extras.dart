import 'package:flutter/material.dart';

import '../../core/mock_data.dart';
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

/// A saved payout / payment method (local only).
class _Method {
  _Method(this.type, this.label, this.detail, {this.isDefault = false});

  final String type; // UPI | Card | Bank
  final String label;
  final String detail;
  bool isDefault;

  IconData get icon => switch (type) {
    'UPI' => Icons.qr_code_2,
    'Card' => Icons.credit_card,
    _ => Icons.account_balance,
  };
}

/// Withdraw coins-earnings. Withdrawals / payouts are Pending Confirmation in
/// the requirements, so rules, limits and fees here are placeholders.
class WithdrawScreen extends StatefulWidget {
  const WithdrawScreen({super.key});

  @override
  State<WithdrawScreen> createState() => _WithdrawScreenState();
}

class _WithdrawScreenState extends State<WithdrawScreen> {
  static const _withdrawable = 5920.0;
  static const _min = 50.0;
  final _amount = TextEditingController(text: '100');
  int _method = 0;
  int _preset = 1;
  String? _err;
  bool _busy = false;
  final _methods = ['Bank •••• 4821', 'UPI  clef@upi', 'PayPal'];
  final _history = <(String, String, String)>[
    ('\$50.00', '16 Nov 2026', 'Refunded'),
    ('\$200.00', '08 Nov 2026', 'Success'),
    ('\$120.00', '29 Oct 2026', 'Success'),
  ];

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double get _v => double.tryParse(_amount.text.trim()) ?? 0;

  Future<void> _submit() async {
    final v = _v;
    String? e;
    if (v <= 0) {
      e = 'Enter an amount';
    } else if (v < _min) {
      e = 'Minimum withdrawal is \$${_min.toStringAsFixed(0)}';
    } else if (v > _withdrawable) {
      e = 'More than your withdrawable balance (\$${_withdrawable.toStringAsFixed(2)})';
    }
    setState(() => _err = e);
    if (e != null) return;
    final ok = await confirmDialog(
      context,
      title: 'Confirm withdrawal',
      message:
          'Withdraw \$${v.toStringAsFixed(2)} to ${_methods[_method]}?\nFee 3%: \$${(v * 0.03).toStringAsFixed(2)}. You receive \$${(v * 0.97).toStringAsFixed(2)}.',
      confirmLabel: 'Submit Request',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _history.insert(0, ('\$${v.toStringAsFixed(2)}', 'Today', 'Pending'));
    });
    showMock(context, 'Withdrawal request submitted — pending review.');
  }

  @override
  Widget build(BuildContext context) {
    final v = _v;
    return AppScaffold(
      title: 'Withdraw',
      titleIcon: Icons.atm,
      body: ListView(
        padding: kBodyPadding,
        children: [
          const MockNote(
            'Withdrawals and payouts are Pending Confirmation. Limits, fees and timing are placeholders.',
          ),
          NeonCard(
            padding: const EdgeInsets.all(14),
            gradient: const LinearGradient(
              colors: [Color(0xFF0F3A1C), Color(0xFF031008)],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet,
                  color: AppColors.gold,
                  size: 34,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Withdrawable balance',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      GoldText(r'$5,920.00', size: 26),
                    ],
                  ),
                ),
                MiniButton(
                  label: 'History',
                  filled: false,
                  color: AppColors.gold,
                  onPressed: () =>
                      Navigator.pushNamed(context, AppRoutes.transactions),
                ),
              ],
            ),
          ),
          const SectionTitle(
            'Withdraw to',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          for (var i = 0; i < _methods.length; i++)
            MenuRow(
              icon: i == 0
                  ? Icons.account_balance
                  : i == 1
                  ? Icons.qr_code_2
                  : Icons.paypal,
              title: _methods[i],
              trailing: Icon(
                _method == i
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: _method == i
                    ? AppColors.emeraldBright
                    : AppColors.textMuted,
              ),
              onTap: () => setState(() => _method = i),
            ),
          MenuRow(
            icon: Icons.add_circle_outline,
            title: 'Add or manage methods',
            onTap: () => Navigator.pushNamed(context, AppRoutes.paymentMethods),
          ),
          const SectionTitle(
            'Amount (USD)',
            padding: EdgeInsets.fromLTRB(2, 10, 2, 8),
          ),
          NeonTextField(
            hint: 'Amount',
            icon: Icons.attach_money,
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            errorText: _err,
            onChanged: (_) => setState(() {
              _err = null;
              _preset = const [50, 100, 200, 500, 1000].indexOf(_v.toInt());
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < 5; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(left: i == 0 ? 0 : 5),
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _preset = i;
                        _amount.text = '${const [50, 100, 200, 500, 1000][i]}';
                        _err = null;
                      }),
                      child: Container(
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          gradient: i == _preset
                              ? AppColors.emeraldGradient
                              : null,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: i == _preset
                                ? AppColors.gold
                                : AppColors.textMuted,
                          ),
                        ),
                        child: Text(
                          '\$${const [50, 100, 200, 500, 1000][i]}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          NeonCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                KvRow('Fee (3%)', '\$${(v * 0.03).toStringAsFixed(2)}'),
                KvRow(
                  'You receive',
                  '\$${(v * 0.97).clamp(0, 1e9).toStringAsFixed(2)}',
                  valueColor: AppColors.gold,
                ),
                const KvRow('Processing time', '1–3 business days'),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GoldButton(
            label: 'Withdraw Now',
            icon: Icons.send,
            loading: _busy,
            onPressed: _submit,
          ),
          const SectionTitle(
            'Recent withdrawals',
            padding: EdgeInsets.fromLTRB(2, 18, 2, 8),
          ),
          for (final h in _history)
            MenuRow(
              icon: Icons.south_west,
              title: h.$1,
              subtitle: h.$2,
              trailing: StatusChip(h.$3),
            ),
        ],
      ),
    );
  }
}

/// Transfer coins to another user by ID.
class TransferScreen extends StatefulWidget {
  const TransferScreen({super.key});

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends State<TransferScreen> {
  final _to = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String? _toErr;
  String? _amountErr;
  String? _picked;
  bool _busy = false;
  bool _done = false;

  @override
  void dispose() {
    _to.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final amt = int.tryParse(_amount.text.trim()) ?? 0;
    String? te;
    String? ae;
    if (_to.text.trim().isEmpty) te = 'Enter a user ID or pick a friend';
    if (amt <= 0) {
      ae = 'Enter the number of coins';
    } else if (amt > kMockCoins) {
      ae = 'Not enough coins — you have ${formatNum(kMockCoins)}';
    }
    setState(() {
      _toErr = te;
      _amountErr = ae;
    });
    if (te != null || ae != null) return;
    setState(() => _busy = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return AppScaffold(
        title: 'Transfer',
        titleIcon: Icons.swap_horiz,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle,
                  color: AppColors.emeraldBright,
                  size: 84,
                ),
                const SizedBox(height: 12),
                const GoldText('Transfer sent', size: 24),
                const SizedBox(height: 6),
                Text(
                  '${_amount.text} coins to ${_picked ?? _to.text}',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Reference TX-91204',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 20),
                GreenButton(
                  label: 'View Transactions',
                  onPressed: () => Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.transactions,
                  ),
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
        ),
      );
    }
    return AppScaffold(
      title: 'Transfer',
      titleIcon: Icons.swap_horiz,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const CoinIcon(size: 30),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Available coins',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
                GoldText(formatNum(kMockCoins), size: 22),
              ],
            ),
          ),
          const SectionTitle(
            'Send to',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          NeonTextField(
            hint: 'User ID',
            icon: Icons.tag,
            controller: _to,
            keyboardType: TextInputType.number,
            errorText: _toErr,
            suffix: IconButton(
              icon: const Icon(Icons.people, color: AppColors.gold),
              onPressed: () async {
                final p = await showFriendPicker(
                  context,
                  title: 'Pick a friend',
                  actionLabel: 'Select',
                  max: 1,
                );
                if (p != null && p.isNotEmpty) {
                  final u = mockHosts.firstWhere((h) => h.name == p.first);
                  setState(() {
                    _picked = u.name;
                    _to.text = u.id;
                    _toErr = null;
                  });
                }
              },
            ),
          ),
          if (_picked != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  MockAvatar(name: _picked!, size: 30),
                  const SizedBox(width: 8),
                  Text(
                    _picked!,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ],
              ),
            ),
          const SectionTitle(
            'Coins',
            padding: EdgeInsets.fromLTRB(2, 14, 2, 8),
          ),
          NeonTextField(
            hint: 'Amount',
            icon: Icons.monetization_on,
            controller: _amount,
            keyboardType: TextInputType.number,
            errorText: _amountErr,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final p in const [1000, 5000, 10000])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: MiniButton(
                    label: formatNum(p),
                    filled: false,
                    color: AppColors.gold,
                    onPressed: () => setState(() {
                      _amount.text = '$p';
                      _amountErr = null;
                    }),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          NeonTextField(
            hint: 'Note (optional)',
            icon: Icons.edit_note,
            controller: _note,
            maxLength: 60,
          ),
          const SizedBox(height: 8),
          const MockNote(
            'Transfers between users may not be part of the first release — shown for UI review.',
          ),
          GreenButton(label: 'Send Coins', loading: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

/// Redeem a promo code. Try CLEFGO100 (valid), USED1 (already used),
/// OLD2025 (expired); anything else is invalid.
class RedeemScreen extends StatefulWidget {
  const RedeemScreen({super.key});

  @override
  State<RedeemScreen> createState() => _RedeemScreenState();
}

class _RedeemScreenState extends State<RedeemScreen> {
  final _code = TextEditingController();
  String? _err;
  bool _busy = false;
  final _history = <(String, String)>[('WELCOME50', '+5,000 coins')];

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    final c = _code.text.trim().toUpperCase();
    if (c.isEmpty) {
      setState(() => _err = 'Enter a code');
      return;
    }
    setState(() {
      _busy = true;
      _err = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;
    setState(() => _busy = false);
    switch (c) {
      case 'CLEFGO100':
        setState(() => _history.insert(0, (c, '+1,000 coins')));
        _code.clear();
        showMock(context, 'Code redeemed: +1,000 coins');
      case 'USED1':
        setState(() => _err = 'This code has already been redeemed');
      case 'OLD2025':
        setState(() => _err = 'This code has expired');
      default:
        setState(() => _err = 'Invalid code. Check it and try again');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Redeem Code',
      titleIcon: Icons.confirmation_number,
      body: ListView(
        padding: kBodyPadding,
        children: [
          NeonCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const Icon(Icons.redeem, color: AppColors.gold, size: 52),
                const SizedBox(height: 8),
                const Text(
                  'Have a promo code?',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 12),
                NeonTextField(
                  hint: 'Enter code',
                  icon: Icons.confirmation_number_outlined,
                  controller: _code,
                  errorText: _err,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _redeem(),
                ),
                const SizedBox(height: 12),
                GreenButton(
                  label: 'Redeem',
                  loading: _busy,
                  onPressed: _redeem,
                ),
              ],
            ),
          ),
          const MockNote(
            'Preview codes: CLEFGO100 works, USED1 is already used, OLD2025 is expired. Real codes are validated on the server.',
          ),
          const SectionTitle(
            'Redeemed codes',
            padding: EdgeInsets.fromLTRB(2, 6, 2, 8),
          ),
          if (_history.isEmpty)
            const EmptyState(
              icon: Icons.history,
              title: 'No codes redeemed yet',
              compact: true,
            )
          else
            for (final h in _history)
              MenuRow(
                icon: Icons.check_circle,
                iconColor: AppColors.emeraldBright,
                title: h.$1,
                subtitle: h.$2,
              ),
        ],
      ),
    );
  }
}

/// Saved payment / payout methods with add, default and remove.
class PaymentMethodsScreen extends StatefulWidget {
  const PaymentMethodsScreen({super.key});

  @override
  State<PaymentMethodsScreen> createState() => _PaymentMethodsScreenState();
}

class _PaymentMethodsScreenState extends State<PaymentMethodsScreen> {
  final _items = [
    _Method('UPI', 'UPI', 'clef@upi', isDefault: true),
    _Method('Card', 'Visa', '•••• 4242'),
    _Method('Bank', 'Bank account', '•••• 4821'),
  ];

  void _add() {
    var type = 0;
    final detail = TextEditingController();
    final label = TextEditingController();
    String? err;
    showNeonSheet<void>(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(child: GoldText('Add a method', size: 20)),
              const SizedBox(height: 12),
              ChoiceChips(
                options: const ['UPI', 'Card', 'Bank'],
                selected: type,
                onChanged: (i) => set(() => type = i),
              ),
              const SizedBox(height: 12),
              NeonTextField(
                hint: 'Nickname (optional)',
                icon: Icons.label_outline,
                controller: label,
              ),
              const SizedBox(height: 10),
              NeonTextField(
                hint: [
                  'UPI ID (name@bank)',
                  'Card number',
                  'Account number',
                ][type],
                icon: [
                  Icons.qr_code_2,
                  Icons.credit_card,
                  Icons.account_balance,
                ][type],
                controller: detail,
                errorText: err,
              ),
              const SizedBox(height: 14),
              GreenButton(
                label: 'Save',
                onPressed: () {
                  final d = detail.text.trim();
                  if (d.length < 4) {
                    set(() => err = 'Enter valid details');
                    return;
                  }
                  Navigator.pop(ctx);
                  final t = ['UPI', 'Card', 'Bank'][type];
                  setState(
                    () => _items.add(
                      _Method(
                        t,
                        label.text.trim().isEmpty ? t : label.text.trim(),
                        t == 'UPI' ? d : '•••• ${d.substring(d.length - 4)}',
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Payment Methods',
      titleIcon: Icons.payment,
      floating: FloatingActionButton.extended(
        backgroundColor: AppColors.emerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add method',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        onPressed: _add,
      ),
      body: _items.isEmpty
          ? EmptyState(
              icon: Icons.credit_card_off,
              title: 'No saved methods',
              message: 'Add a method for faster recharges and withdrawals.',
              actionLabel: 'Add method',
              onAction: _add,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
              children: [
                const MockNote(
                  'Payment details are never stored in the app. A payment provider handles card and bank data.',
                ),
                for (final m in _items)
                  NeonCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    radius: 14,
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.black,
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: Icon(m.icon, color: AppColors.gold),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    m.label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  if (m.isDefault) ...[
                                    const SizedBox(width: 6),
                                    const StatusChip(
                                      'Default',
                                      color: AppColors.gold,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                m.detail,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          color: AppColors.surfaceHigh,
                          icon: const Icon(
                            Icons.more_vert,
                            color: AppColors.gold,
                          ),
                          onSelected: (v) {
                            setState(() {
                              if (v == 'default') {
                                for (final x in _items) {
                                  x.isDefault = x == m;
                                }
                              } else {
                                _items.remove(m);
                                if (_items.isNotEmpty &&
                                    !_items.any((x) => x.isDefault)) {
                                  _items.first.isDefault = true;
                                }
                              }
                            });
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'default',
                              child: Text('Make default'),
                            ),
                            PopupMenuItem(
                              value: 'remove',
                              child: Text('Remove'),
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
