import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/ekkou_navigation.dart';
import '../../widgets/ekkou_widgets.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    final index = ekkouNavIndexForLocation(location);

    return Scaffold(
      body: child,
      bottomNavigationBar: EkkoUBottomNav(
        currentIndex: index,
        onTap: (i) => handleEkkoUBottomNav(context, i),
      ),
    );
  }
}
