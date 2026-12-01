import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Contador de la banda del encabezado; al tocarlo filtra la lista
class AdminHeaderStat {
  const AdminHeaderStat({
    required this.count,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final int count;
  final String label;
  final bool selected;
  final VoidCallback onTap;
}

/// Encabezado del panel de administración, como el inicio del médico (C01)
///
/// Banda del color del rol con avatar, nombre y botón de salida; debajo, tres
/// contadores que también funcionan como filtro rápido.
class AdminHeader extends StatelessWidget {
  const AdminHeader({
    super.key,
    required this.userName,
    required this.subtitle,
    required this.stats,
    required this.onSignOut,
  });

  final String userName;
  final String subtitle;
  final List<AdminHeaderStat> stats;
  final VoidCallback onSignOut;

  static const double _avatar = 44;
  static const double _bandRadius = 22;

  @override
  Widget build(BuildContext context) {
    final accent = context.triageRole.accent;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        decoration: BoxDecoration(
          color: accent,
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(_bandRadius),
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              TriageSpacing.lg,
              TriageSpacing.md,
              TriageSpacing.md,
              TriageSpacing.lg,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: _avatar,
                      height: _avatar,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: TriageColors.overlayOnAccent,
                        shape: BoxShape.circle,
                      ),
                      child: const TriageIcon(
                        TriageIcons.shield,
                        size: TriageSizes.iconLarge,
                        color: TriageColors.textInverse,
                      ),
                    ),
                    const SizedBox(width: TriageSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              userName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TriageTextStyles.titleMedium.copyWith(
                                color: TriageColors.textInverse,
                              ),
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TriageTextStyles.bodySmall.copyWith(
                              color: TriageColors.textInverse.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TriageIconButton(
                      icon: TriageIcons.logout,
                      tooltip: 'Cerrar sesión',
                      onPressed: onSignOut,
                      variant: TriageIconButtonVariant.onAccent,
                    ),
                  ],
                ),
                const SizedBox(height: TriageSpacing.lg),
                Row(
                  children: [
                    for (var i = 0; i < stats.length; i++) ...[
                      if (i > 0) const SizedBox(width: TriageSpacing.sm),
                      Expanded(child: _StatTile(stat: stats[i])),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.stat});

  final AdminHeaderStat stat;

  @override
  Widget build(BuildContext context) {
    final accent = context.triageRole.accent;
    final selected = stat.selected;
    final foreground = selected ? accent : TriageColors.textInverse;
    return Semantics(
      button: true,
      selected: selected,
      label: '${stat.count} ${stat.label}',
      onTap: stat.onTap,
      excludeSemantics: true,
      child: Material(
        color: selected ? TriageColors.surface : TriageColors.overlayOnAccent,
        borderRadius: BorderRadius.circular(TriageRadii.md),
        child: InkWell(
          onTap: stat.onTap,
          borderRadius: BorderRadius.circular(TriageRadii.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TriageSpacing.md,
              vertical: TriageSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${stat.count}',
                  style: TriageTextStyles.dataLarge.copyWith(color: foreground),
                ),
                Text(
                  stat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriageTextStyles.bodySmall.copyWith(color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
