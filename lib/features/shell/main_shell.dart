import 'package:flutter/material.dart';

import '../../core/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/background.dart';
import '../../core/widgets/nav_bar.dart';
import '../chat/messages_screen.dart';
import '../home/discover_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';

/// Post-login frame: 4 tabs + raised "Go Live" button.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.royalBlack,
      body: AppBackground(
        // Bottom inset keeps the nav bar clear of Android's gesture bar.
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: const [
                    HomeScreen(),
                    DiscoverScreen(embedded: true),
                    SizedBox.shrink(),
                    MessagesScreen(embedded: true),
                    ProfileScreen(embedded: true),
                  ],
                ),
              ),
              MainNavBar(
                index: _index,
                messageBadge: '99+',
                onTap: (i) => setState(() => _index = i),
                onGoLive: () => Navigator.pushNamed(context, AppRoutes.goLive),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
