import 'package:flutter/material.dart';
import 'package:sistema_triage/shared/widgets/app_module_bottom_nav.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Barra inferior del panel de administración (misma píldora que el médico)
class AdminNavbar extends StatelessWidget {
  const AdminNavbar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return AppModuleBottomNav(
      tabs: const [
        AppModuleBottomNavTab(iconPath: TriageIcons.users, label: 'Personal'),
        AppModuleBottomNavTab(
          iconPath: TriageIcons.hospital,
          label: 'Hospitales',
        ),
        AppModuleBottomNavTab(
          iconPath: TriageIcons.ambulance,
          label: 'Ambulancias',
        ),
      ],
      currentIndex: currentIndex,
      onTap: onTap,
      activeColor: context.triageRole.accent,
      inactiveColor: TriageColors.textSecondary,
    );
  }
}
