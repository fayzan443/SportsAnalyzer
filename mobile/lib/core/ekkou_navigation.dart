import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

/// Bottom nav: 0 Home, 1 Analysis, 2 Record, 3 Reports, 4 Profile
void handleEkkoUBottomNav(BuildContext context, int index) {
  switch (index) {
    case 0:
      context.go('/home');
    case 1:
      context.go('/library');
    case 2:
      context.go('/analyze/sport');
    case 3:
      context.go('/progress');
    case 4:
      context.go('/profile');
  }
}

int ekkouNavIndexForLocation(String location) {
  if (location.startsWith('/library')) return 1;
  if (location.startsWith('/analyze')) return 2;
  if (location.startsWith('/progress') || location.startsWith('/report')) return 3;
  if (location.startsWith('/profile')) return 4;
  return 0;
}

/// Instant navigation with tactile feedback so taps feel immediate.
void goFast(BuildContext context, String location, {Object? extra}) {
  HapticFeedback.selectionClick();
  context.push(location, extra: extra);
}
