import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/domain/services/admin_form_validators.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_form_footer_widget.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_password_form.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Abre el alta ([user] nulo) o la edición de un usuario; `true` si se guardó
Future<bool> showAdminUserForm(
  BuildContext context, {
  required AdminRepository repository,
  required List<AdminHospital> hospitals,
  required List<AdminAmbulanceUnit> units,
  required String? currentUserId,
  required bool canManageAdmins,
  AdminUser? user,
}) async {
  final saved = await showTriageSheet<bool>(
    context,
    title: user == null ? 'Nuevo usuario' : 'Editar usuario',
    subtitle: user?.email,
    dismissible: false,
    builder: (_) => AdminUserForm(
      repository: repository,
      hospitals: hospitals,
      units: units,
      user: user,
      isSelf: user != null && user.id == currentUserId,
      canManageAdmins: canManageAdmins,
    ),
  );
  return saved ?? false;
}

class AdminUserForm extends StatefulWidget {
  const AdminUserForm({
    super.key,
    required this.repository,
    required this.hospitals,
    required this.units,
    this.user,
    this.isSelf = false,
    this.canManageAdmins = false,
  });

  final AdminRepository repository;
  final List<AdminHospital> hospitals;
  final List<AdminAmbulanceUnit> units;
  final AdminUser? user;

  /// El admin se edita a sí mismo: no puede cambiar su rol ni desactivarse
  final bool isSelf;

  /// Solo el super admin crea y gestiona administradores
  final bool canManageAdmins;

  @override
  State<AdminUserForm> createState() => _AdminUserFormState();
}

class _AdminUserFormState extends State<AdminUserForm>
    with AdminFormSubmit<AdminUserForm> {
  late final _name = TextEditingController(text: widget.user?.fullName);
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  late AdminAssignableRole? _role =
      widget.user?.role ?? AdminAssignableRole.medico;
  late String? _hospitalId = _hospitalOptions
      .where((h) => h.id == widget.user?.hospitalId)
      .firstOrNull
      ?.id;
  late String? _unitId = _unitOptions
      .where((u) => u.id == widget.user?.ambulanceUnitId)
      .firstOrNull
      ?.id;
  late bool _isActive = widget.user?.isActive ?? true;

  /// Contraseña generada con [_generatePassword], visible para compartirla
  String? _generated;

  bool get _isNew => widget.user == null;

  /// Activos más el hospital actual del usuario aunque esté inactivo, para
  /// poder editarlo (desactivarlo, renombrarlo) sin cambiarle el hospital
  List<AdminHospital> get _hospitalOptions => widget.hospitals
      .where((h) => h.isActive || h.id == widget.user?.hospitalId)
      .toList();

  /// Activas más la unidad actual del usuario aunque esté inactiva
  List<AdminAmbulanceUnit> get _unitOptions => widget.units
      .where((u) => u.isActive || u.id == widget.user?.ambulanceUnitId)
      .toList();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() => submit(() async {
    final role = _role!;
    if (_isNew) {
      await widget.repository.createUser(
        email: _email.text,
        password: _password.text,
        fullName: _name.text,
        role: role,
        hospitalId: _hospitalId,
        ambulanceUnitId: _unitId,
      );
    } else {
      await widget.repository.updateUser(
        userId: widget.user!.id,
        fullName: _name.text,
        role: role,
        isActive: _isActive,
        hospitalId: _hospitalId,
        ambulanceUnitId: _unitId,
      );
    }
  });

  /// Sin caracteres que se confunden al dictarla (0/O, 1/l/I)
  static const _passwordAlphabet =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789';

  void _generatePassword() {
    final random = Random.secure();
    final value = List.generate(
      10,
      (_) => _passwordAlphabet[random.nextInt(_passwordAlphabet.length)],
    ).join();
    setState(() {
      _generated = value;
      _password.text = value;
      _confirm.text = value;
    });
  }

  Future<void> _copyGenerated() async {
    final value = _generated;
    if (value == null) return;
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) showTriageToast(context, 'Contraseña copiada');
  }

  Future<void> _changePassword() async {
    final user = widget.user!;
    final changed = await showAdminPasswordForm(
      context,
      repository: widget.repository,
      user: user,
    );
    if (changed && mounted) {
      showTriageToast(
        context,
        'Contraseña actualizada para ${user.displayName}',
        tone: TriageTone.success,
      );
    }
  }

  static String _unitLabel(AdminAmbulanceUnit u) =>
      u.isActive ? u.label : '${u.label} (inactiva)';

  @override
  Widget build(BuildContext context) {
    final hospitals = _hospitalOptions;
    final units = _unitOptions;
    return Padding(
      padding: adminSheetPadding,
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RoleSelector(
              value: _role,
              roles: widget.canManageAdmins || widget.isSelf
                  ? AdminAssignableRole.values
                  : const [
                      AdminAssignableRole.medico,
                      AdminAssignableRole.paramedico,
                    ],
              enabled: !widget.isSelf,
              onChanged: (r) => setState(() => _role = r),
            ),
            if (widget.isSelf) ...[
              const SizedBox(height: TriageSpacing.sm),
              Text(
                widget.user?.isSuperAdmin == true
                    ? 'Tu cuenta es la del super administrador: está protegida, '
                          'solo puedes cambiar tu nombre y tu contraseña.'
                    : 'No puedes cambiar tu propio rol.',
                style: TriageTextStyles.bodySmall.copyWith(
                  color: TriageColors.textSecondary,
                ),
              ),
            ],
            adminFieldGap,
            TriageField(
              label: 'Nombre completo',
              hint: 'Ej. Dra. Sofía Ramírez',
              controller: _name,
              textInputAction: TextInputAction.next,
              validator: AdminFormValidators.fullName,
            ),
            if (_isNew) ...[
              adminFieldGap,
              TriageField(
                label: 'Correo electrónico',
                hint: 'nombre@hospital.mx',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validator: AdminFormValidators.email,
              ),
            ],
            if (_role == AdminAssignableRole.medico) ...[
              adminFieldGap,
              if (hospitals.isEmpty)
                const TriageAlert(
                  tone: TriageTone.warning,
                  title: 'No hay hospitales activos',
                  message:
                      'Crea un hospital en la pestaña «Hospitales» antes de dar de alta a un médico.',
                )
              else
                TriageSelectField<String>(
                  label: 'Hospital donde trabaja',
                  hint: 'Elige un hospital',
                  options: [for (final h in hospitals) h.id],
                  optionLabel: (id) {
                    final h = hospitals.firstWhere((h) => h.id == id);
                    return h.isActive ? h.name : '${h.name} (inactivo)';
                  },
                  value: _hospitalId,
                  onChanged: (id) => setState(() => _hospitalId = id),
                  validator: (id) =>
                      id == null ? 'Un médico necesita un hospital' : null,
                ),
            ],
            if (_role == AdminAssignableRole.paramedico) ...[
              adminFieldGap,
              if (units.isEmpty)
                const TriageAlert(
                  tone: TriageTone.info,
                  title: 'No hay unidades activas',
                  message:
                      'Puedes crear al paramédico ahora y asignarlo después desde la pestaña «Ambulancias».',
                )
              else
                TriageSelectField<String?>(
                  label: 'Unidad de ambulancia',
                  options: [null, for (final u in units) u.id],
                  optionLabel: (id) => id == null
                      ? 'Sin unidad por ahora'
                      : _unitLabel(units.firstWhere((u) => u.id == id)),
                  value: _unitId,
                  onChanged: (id) => setState(() => _unitId = id),
                ),
            ],
            if (_isNew) ...[
              adminFieldGap,
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Acceso',
                      style: TriageTextStyles.titleSmall.copyWith(
                        color: TriageColors.textPrimary,
                      ),
                    ),
                  ),
                  TriageSectionAction(
                    label: 'Generar contraseña',
                    icon: TriageIcons.lock,
                    onTap: _generatePassword,
                  ),
                ],
              ),
              if (_generated != null) ...[
                const SizedBox(height: TriageSpacing.sm),
                _GeneratedPassword(value: _generated!, onCopy: _copyGenerated),
              ],
              const SizedBox(height: TriageSpacing.sm),
              TriageField(
                label: 'Contraseña inicial',
                hint:
                    'Mínimo ${AdminFormValidators.minPasswordLength} caracteres',
                controller: _password,
                obscureText: true,
                textInputAction: TextInputAction.next,
                validator: AdminFormValidators.password,
                // Si se edita, la tarjeta ya no muestra la que se guardará
                onChanged: (v) {
                  if (_generated != null && v != _generated) {
                    setState(() => _generated = null);
                  }
                },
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
                'Comparte la contraseña con la persona; podrá iniciar sesión '
                'en cuanto guardes.',
                style: TriageTextStyles.bodySmall.copyWith(
                  color: TriageColors.textSecondary,
                ),
              ),
            ] else ...[
              adminFieldGap,
              TriageOptionRow.toggle(
                icon: TriageIcons.user,
                title: 'Cuenta activa',
                detail: widget.isSelf
                    ? 'No puedes desactivar tu propia cuenta'
                    : _isActive
                    ? 'Puede iniciar sesión'
                    : 'No puede iniciar sesión ni ver datos',
                value: _isActive,
                onChanged: widget.isSelf
                    ? null
                    : (v) => setState(() => _isActive = v),
              ),
              const SizedBox(height: TriageSpacing.sm),
              TriageOptionRow(
                icon: TriageIcons.lock,
                title: 'Cambiar contraseña',
                detail: 'Asigna una contraseña nueva y cierra sus sesiones',
                onTap: busy ? null : _changePassword,
              ),
            ],
            const SizedBox(height: TriageSpacing.xxl),
            AdminFormFooter(
              label: _isNew ? 'Crear usuario' : 'Guardar cambios',
              busy: busy,
              error: error,
              onSave: _save,
            ),
          ],
        ),
      ),
    );
  }
}

/// Elección del rol con tres tarjetas grandes (ícono + nombre) en lugar de
/// una lista desplegable: se ve de un vistazo y se cambia con un toque
class _RoleSelector extends StatelessWidget {
  const _RoleSelector({
    required this.value,
    required this.roles,
    required this.enabled,
    required this.onChanged,
  });

  final AdminAssignableRole? value;
  final List<AdminAssignableRole> roles;
  final bool enabled;
  final ValueChanged<AdminAssignableRole> onChanged;

  static (String, Color, Color) _style(AdminAssignableRole role) =>
      switch (role) {
        AdminAssignableRole.medico => (
          TriageIcons.medicalCross,
          TriageColors.hospitalAccent,
          TriageColors.hospitalSoft,
        ),
        AdminAssignableRole.paramedico => (
          TriageIcons.ambulance,
          TriageColors.paramedicAccent,
          TriageColors.paramedicSoft,
        ),
        AdminAssignableRole.admin => (
          TriageIcons.shield,
          TriageColors.adminAccent,
          TriageColors.adminSoft,
        ),
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Rol',
          style: TriageTextStyles.labelMedium.copyWith(
            color: TriageColors.textSecondary,
          ),
        ),
        const SizedBox(height: TriageSpacing.sm),
        Row(
          children: [
            for (final role in roles) ...[
              if (role != roles.first) const SizedBox(width: TriageSpacing.sm),
              Expanded(child: _option(role)),
            ],
          ],
        ),
      ],
    );
  }

  Widget _option(AdminAssignableRole role) {
    final (icon, color, soft) = _style(role);
    final selected = value == role;
    return Opacity(
      opacity: enabled || selected ? 1 : TriageOpacity.disabled,
      child: TriageTapCard(
        onTap: enabled ? () => onChanged(role) : null,
        selected: selected,
        exclusive: true,
        color: selected ? soft : TriageColors.surface,
        borderColor: selected ? color : TriageColors.borderMedium,
        borderWidth: selected ? TriageSizes.strokeStrong : TriageSizes.stroke,
        padding: const EdgeInsets.symmetric(
          horizontal: TriageSpacing.xs,
          vertical: TriageSpacing.md,
        ),
        child: Column(
          children: [
            TriageIcon(
              icon,
              size: TriageSizes.iconLarge,
              color: selected ? color : TriageColors.textSecondary,
            ),
            const SizedBox(height: TriageSpacing.xs),
            Text(
              role == AdminAssignableRole.admin ? 'Admin' : role.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TriageTextStyles.labelMedium.copyWith(
                color: selected ? color : TriageColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Contraseña recién generada, visible y con botón para copiarla
class _GeneratedPassword extends StatelessWidget {
  const _GeneratedPassword({required this.value, required this.onCopy});

  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        TriageSpacing.lg,
        TriageSpacing.sm,
        TriageSpacing.xs,
        TriageSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: TriageColors.successBackground,
        borderRadius: BorderRadius.circular(TriageRadii.md),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Contraseña generada · compártela con la persona',
                  style: TriageTextStyles.bodySmall.copyWith(
                    color: TriageColors.successText,
                  ),
                ),
                SelectableText(
                  value,
                  style: TriageTextStyles.dataLarge.copyWith(
                    color: TriageColors.textPrimary,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
          TriageIconButton(
            icon: TriageIcons.copy,
            tooltip: 'Copiar contraseña',
            onPressed: onCopy,
            variant: TriageIconButtonVariant.plain,
            color: TriageColors.successText,
          ),
        ],
      ),
    );
  }
}
