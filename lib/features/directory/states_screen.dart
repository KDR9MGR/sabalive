import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_scaffold.dart';
import '../../core/widgets/feedback.dart';
import '../../core/widgets/neon.dart';
import '../../core/widgets/states.dart';

/// Reference for the standard screen states every data-driven page needs:
/// loading, empty, error, offline and success.
class StatesScreen extends StatefulWidget {
  const StatesScreen({super.key});

  @override
  State<StatesScreen> createState() => _StatesScreenState();
}

class _StatesScreenState extends State<StatesScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'UI States',
      titleIcon: Icons.layers,
      body: Column(
        children: [
          NeonTabs(
            labels: const ['Loading', 'Empty', 'Error', 'Offline', 'Success'],
            selected: _tab,
            onChanged: (i) => setState(() => _tab = i),
            height: 34,
            fontSize: 13,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: switch (_tab) {
              0 => ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: const [
                  SkeletonBox(height: 140, radius: 16),
                  SizedBox(height: 14),
                  SkeletonList(rows: 5),
                ],
              ),
              1 => EmptyState(
                icon: Icons.inbox_outlined,
                title: 'Nothing here yet',
                message:
                    'When there is something to show, it will appear on this screen.',
                actionLabel: 'Explore Live Rooms',
                onAction: () => Navigator.maybePop(context),
              ),
              2 => ErrorState(
                onRetry: () => showMock(context, 'Retrying… (mock)'),
              ),
              3 => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  OfflineBanner(
                    onRetry: () =>
                        showMock(context, 'Checking connection… (mock)'),
                  ),
                  const SizedBox(height: 40),
                  const ErrorState(
                    icon: Icons.wifi_off_rounded,
                    title: 'No internet connection',
                    message: 'Check your Wi-Fi or mobile data and try again.',
                  ),
                ],
              ),
              _ => const Center(
                child: Padding(
                  padding: EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle,
                        color: AppColors.emeraldBright,
                        size: 84,
                      ),
                      SizedBox(height: 12),
                      Text(
                        'All done!',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'Your action completed successfully.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}
