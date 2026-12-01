import 'package:flutter/material.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Grupo de casillas en dos columnas con su título (seguros, equipamiento…)
class AdminCheckGroup extends StatelessWidget {
  const AdminCheckGroup({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.onToggle,
  });

  final String title;
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TriageTextStyles.labelMedium.copyWith(
            color: TriageColors.textSecondary,
          ),
        ),
        const SizedBox(height: TriageSpacing.sm),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - TriageSpacing.sm) / 2;
            return Wrap(
              spacing: TriageSpacing.sm,
              runSpacing: TriageSpacing.sm,
              children: [
                for (final option in options)
                  SizedBox(
                    width: width,
                    child: _CheckBox(
                      label: option,
                      checked: selected.contains(option),
                      onTap: () => onToggle(option),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Casilla del rediseño: cuadro con palomita y nombre
class _CheckBox extends StatelessWidget {
  const _CheckBox({
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  static const double _box = 20;

  @override
  Widget build(BuildContext context) {
    final role = context.triageRole;
    return Semantics(
      checked: checked,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: TriageTapCard(
        onTap: onTap,
        color: checked ? role.soft : TriageColors.surface,
        borderColor: checked ? role.accent : TriageColors.borderMedium,
        borderWidth: checked ? TriageSizes.strokeStrong : TriageSizes.stroke,
        padding: const EdgeInsets.all(TriageSpacing.md),
        child: Row(
          children: [
            Container(
              width: _box,
              height: _box,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: checked ? role.accent : TriageColors.surface,
                borderRadius: BorderRadius.circular(TriageSpacing.xs),
                border: Border.all(
                  color: checked ? role.accent : TriageColors.borderStrong,
                  width: TriageSizes.stroke,
                ),
              ),
              child: checked
                  ? const TriageIcon(
                      TriageIcons.check,
                      size: TriageSizes.iconXSmall,
                      color: TriageColors.textInverse,
                    )
                  : null,
            ),
            const SizedBox(width: TriageSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: TriageTextStyles.labelMedium.copyWith(
                  color: checked
                      ? TriageColors.textPrimary
                      : TriageColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
