import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';

enum DesktopDestination {
  connect,
  proxies,
  profiles,
  connections,
  logs,
  rules,
  settings;

  IconData get icon {
    switch (this) {
      case DesktopDestination.connect:
        return Icons.bolt_rounded;
      case DesktopDestination.proxies:
        return Icons.public_rounded;
      case DesktopDestination.profiles:
        return Icons.description_outlined;
      case DesktopDestination.connections:
        return Icons.hub_outlined;
      case DesktopDestination.logs:
        return Icons.terminal_rounded;
      case DesktopDestination.rules:
        return Icons.alt_route_rounded;
      case DesktopDestination.settings:
        return Icons.settings_outlined;
    }
  }

  String title(AppStrings s) {
    switch (this) {
      case DesktopDestination.connect:
        return s.tabConnect;
      case DesktopDestination.proxies:
        return s.tabProxies;
      case DesktopDestination.profiles:
        return s.tabProfiles;
      case DesktopDestination.connections:
        return s.navConnections;
      case DesktopDestination.logs:
        return s.navLogs;
      case DesktopDestination.rules:
        return s.navRules;
      case DesktopDestination.settings:
        return s.tabSettings;
    }
  }
}
