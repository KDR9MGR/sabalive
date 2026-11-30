import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/background.dart';
import '../../core/widgets/brand.dart';

/// Opening screen: brand, feature icons, loading bar (mock timing).
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  );
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _c.forward();
    _t = Timer(const Duration(milliseconds: 3000), () {
      if (mounted) {
        Navigator.pushReplacementNamed(context, AppRoutes.onboarding);
      }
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
    const features = [
      (Icons.videocam, 'Live\nStreaming'),
      (Icons.mic, 'Audio\nRoom'),
      (Icons.sports_esports, 'Gaming &\nEsports'),
      (Icons.groups, 'Social\nCommunity'),
      (Icons.account_balance_wallet, 'Wallet &\nRewards'),
    ];
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: AppBackground(
        intensity: 1.6,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                const Spacer(flex: 3),
                const BrandLogo(size: 42, stacked: true),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.gold),
                    color: Colors.black.withValues(alpha: 0.5),
                  ),
                  child: const GoldText(
                    'Live Streaming Platform',
                    size: 15,
                    italic: true,
                  ),
                ),
                const SizedBox(height: 34),
                Row(
                  children: [
                    for (final f in features)
                      Expanded(
                        child: Column(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.6),
                                border: Border.all(
                                  color: AppColors.gold,
                                  width: 1.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.gold.withValues(
                                      alpha: 0.3,
                                    ),
                                    blurRadius: 10,
                                  ),
                                ],
                              ),
                              child: Icon(
                                f.$1,
                                color: AppColors.gold,
                                size: 24,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              f.$2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const Spacer(flex: 3),
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, _) {
                    final pct = (_c.value * 100).round();
                    return Column(
                      children: [
                        Container(
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.gold),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: _c.value.clamp(0.02, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: AppColors.emeraldGradient,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Loading... $pct%',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                const Text(
                  'Version 1.0.0',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
