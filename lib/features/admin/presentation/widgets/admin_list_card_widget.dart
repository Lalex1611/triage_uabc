import 'package:flutter/material.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Colores de una categoría del panel (rol del usuario, hospital o unidad)
class AdminTone {
  const AdminTone(this.color, this.soft);

  final Color color;
  final Color soft;

  static const medico = AdminTone(
    TriageColors.hospitalAccent,
    TriageColors.hospitalSoft,
  );
  static const paramedico = AdminTone(
    TriageColors.paramedicAccent,
    TriageColors.paramedicSoft,
  );
  static const admin = AdminTone(
    TriageColors.adminAccent,
    TriageColors.adminSoft,
  );
  static const inactive = AdminTone(
    TriageColors.textTertiary,
    TriageColors.sunken,
  );
}

/// Tarjeta de un registro del panel, como las del inicio del médico (C01)
///
/// Franja lateral del color de la categoría, título, insignia a la derecha y
/// una píldora con el dato principal (hospital, unidad…). Inactiva, se atenúa.
class AdminRecordCard extends StatelessWidget {
  const AdminRecordCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.tone,
    required this.isActive,
    required this.onTap,
    this.infoIcon,
    this.info,
    this.meta,
  });

  final String title;
  final String subtitle;

  /// Texto de la insignia ("Médico", "Urgencias"…)
  final String badge;
  final AdminTone tone;
  final bool isActive;
  final VoidCallback onTap;
  final String? infoIcon;
  final String? info;

  /// Dato secundario bajo la píldora ("Último acceso hace 2 h")
  final String? meta;

  static const double _stripe = 4;

  @override
  Widget build(BuildContext context) {
    final t = isActive ? tone : AdminTone.inactive;
    final info = this.info;
    final meta = this.meta;
    return TriageTapCard(
      onTap: onTap,
      shadow: TriageShadows.card,
      padding: EdgeInsets.zero,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: TriageSpacing.lg),
              child: Container(
                width: _stripe,
                margin: const EdgeInsets.only(left: TriageSpacing.md),
                decoration: BoxDecoration(
                  color: t.color,
                  borderRadius: BorderRadius.circular(_stripe),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  TriageSpacing.md,
                  TriageSpacing.lg,
                  TriageSpacing.lg,
                  TriageSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TriageTextStyles.titleSmall.copyWith(
                              color: isActive
                                  ? TriageColors.textPrimary
                                  : TriageColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(width: TriageSpacing.sm),
                        TriageStatusBadge(
                          label: isActive ? badge : 'Inactivo',
                          dotColor: t.color,
                          textColor: t.color,
                          background: t.soft,
                        ),
                      ],
                    ),
                    if (subtitle.trim().isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TriageTextStyles.bodySmall.copyWith(
                          color: TriageColors.textSecondary,
                        ),
                      ),
                    if (info != null && info.trim().isNotEmpty) ...[
                      const SizedBox(height: TriageSpacing.sm),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: TriageSpacing.md,
                          vertical: TriageSpacing.sm,
                        ),
                        decoration: BoxDecoration(
                          color: t.soft,
                          borderRadius: BorderRadius.circular(TriageRadii.sm),
                        ),
                        child: Row(
                          children: [
                            if (infoIcon != null) ...[
                              TriageIcon(
                                infoIcon!,
                                size: TriageSizes.iconSmall,
                                color: t.color,
                              ),
                              const SizedBox(width: TriageSpacing.sm),
                            ],
                            Expanded(
                              child: Text(
                                info,
                                style: TriageTextStyles.labelMedium.copyWith(
                                  color: isActive
                                      ? t.color
                                      : TriageColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (meta != null) ...[
                      const SizedBox(height: TriageSpacing.xs),
                      Text(
                        meta,
                        style: TriageTextStyles.bodySmall.copyWith(
                          color: TriageColors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
