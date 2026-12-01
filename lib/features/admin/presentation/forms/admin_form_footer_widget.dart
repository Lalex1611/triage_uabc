import 'package:flutter/material.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Error del último intento y botón de guardar de los formularios del panel
class AdminFormFooter extends StatelessWidget {
  const AdminFormFooter({
    super.key,
    required this.label,
    required this.busy,
    required this.onSave,
    this.error,
  });

  final String label;
  final bool busy;
  final VoidCallback onSave;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null) ...[
          TriageAlert(
            tone: TriageTone.danger,
            title: 'No se pudo guardar',
            message: error,
          ),
          const SizedBox(height: TriageSpacing.lg),
        ],
        TriageButton(label: label, isLoading: busy, onPressed: onSave),
      ],
    );
  }
}

/// Estado común de los formularios: ocupado, error y envío con validación
mixin AdminFormSubmit<T extends StatefulWidget> on State<T> {
  final formKey = GlobalKey<FormState>();
  bool busy = false;
  String? error;

  /// Valida el `Form`, ejecuta [action] y cierra la hoja con `true` si sale bien
  Future<void> submit(Future<void> Function() action) async {
    if (busy) return;
    if (!(formKey.currentState?.validate() ?? false)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      if (mounted) _closeOwnRoute();
    } catch (e) {
      if (mounted) setState(() => error = AdminRepository.errorMessage(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Cierra solo la ruta de la hoja, aunque haya otra encima (mapa, diálogo),
  /// para que el resultado `true` no lo reciba una ruta ajena
  void _closeOwnRoute() {
    final route = ModalRoute.of(context);
    if (route == null || route.isCurrent) {
      Navigator.pop(context, true);
    } else if (route.isActive) {
      Navigator.removeRoute(context, route, true);
    }
  }
}

/// Separación vertical entre campos de los formularios del panel
const adminFieldGap = SizedBox(height: TriageSpacing.lg);

/// Márgenes del contenido de las hojas del panel
const adminSheetPadding = EdgeInsets.fromLTRB(
  TriageSpacing.xl,
  TriageSpacing.lg,
  TriageSpacing.xl,
  TriageSpacing.xxl,
);
