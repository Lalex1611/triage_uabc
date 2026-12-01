import 'package:flutter/material.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/domain/services/admin_form_validators.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_form_footer_widget.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Asigna una contraseña nueva a [user]; `true` si se guardó
Future<bool> showAdminPasswordForm(
  BuildContext context, {
  required AdminRepository repository,
  required AdminUser user,
}) async {
  final saved = await showTriageSheet<bool>(
    context,
    title: 'Cambiar contraseña',
    subtitle: user.displayName,
    dismissible: false,
    builder: (_) => AdminPasswordForm(repository: repository, user: user),
  );
  return saved ?? false;
}

class AdminPasswordForm extends StatefulWidget {
  const AdminPasswordForm({
    super.key,
    required this.repository,
    required this.user,
  });

  final AdminRepository repository;
  final AdminUser user;

  @override
  State<AdminPasswordForm> createState() => _AdminPasswordFormState();
}

class _AdminPasswordFormState extends State<AdminPasswordForm>
    with AdminFormSubmit<AdminPasswordForm> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: adminSheetPadding,
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TriageField(
              label: 'Contraseña nueva',
              hint:
                  'Mínimo ${AdminFormValidators.minPasswordLength} caracteres',
              controller: _password,
              obscureText: true,
              textInputAction: TextInputAction.next,
              validator: AdminFormValidators.password,
            ),
            adminFieldGap,
            TriageField(
              label: 'Confirmar contraseña',
              controller: _confirm,
              obscureText: true,
              textInputAction: TextInputAction.done,
              validator: AdminFormValidators.confirmPassword(
                () => _password.text,
              ),
            ),
            const SizedBox(height: TriageSpacing.sm),
            Text(
              'Se cerrarán las sesiones abiertas de esta cuenta.',
              style: TriageTextStyles.bodySmall.copyWith(
                color: TriageColors.textSecondary,
              ),
            ),
            const SizedBox(height: TriageSpacing.xxl),
            AdminFormFooter(
              label: 'Guardar contraseña',
              busy: busy,
              error: error,
              onSave: () => submit(
                () => widget.repository.setUserPassword(
                  userId: widget.user.id,
                  password: _password.text,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
