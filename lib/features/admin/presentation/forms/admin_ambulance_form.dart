import 'package:flutter/material.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/constants/admin_ambulance_catalog.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/domain/services/admin_form_validators.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_form_footer_widget.dart';
import 'package:sistema_triage/features/admin/presentation/widgets/admin_check_group_widget.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Abre el alta ([unit] nula) o la edición de una ambulancia; `true` si se guardó
///
/// [users] sirve para agregar paramédicos a la unidad y [units] para mostrar
/// en qué unidad está cada uno.
Future<bool> showAdminAmbulanceForm(
  BuildContext context, {
  required AdminRepository repository,
  required List<AdminUser> users,
  required List<AdminAmbulanceUnit> units,
  AdminAmbulanceUnit? unit,
}) async {
  final saved = await showTriageSheet<bool>(
    context,
    title: unit == null ? 'Nueva unidad' : 'Unidad ${unit.numeroEconomico}',
    subtitle: unit?.unitType,
    dismissible: false,
    builder: (_) => AdminAmbulanceForm(
      repository: repository,
      users: users,
      units: units,
      unit: unit,
    ),
  );
  return saved ?? false;
}

class AdminAmbulanceForm extends StatefulWidget {
  const AdminAmbulanceForm({
    super.key,
    required this.repository,
    this.users = const [],
    this.units = const [],
    this.unit,
  });

  final AdminRepository repository;
  final List<AdminUser> users;
  final List<AdminAmbulanceUnit> units;
  final AdminAmbulanceUnit? unit;

  @override
  State<AdminAmbulanceForm> createState() => _AdminAmbulanceFormState();
}

class _AdminAmbulanceFormState extends State<AdminAmbulanceForm>
    with AdminFormSubmit<AdminAmbulanceForm> {
  late final AdminAmbulanceUnit? _u = widget.unit;
  late final _numero = TextEditingController(text: _u?.numeroEconomico);
  late final _plates = TextEditingController(text: _u?.plates);
  late String? _typeOption = AdminAmbulanceCatalog.optionFor(_u?.unitType);
  late final _otherType = TextEditingController(
    text: _typeOption == AdminAmbulanceCatalog.otherType ? _u?.unitType : null,
  );
  late final Set<String> _equipment = {...?_u?.equipment};
  late final List<String> _extraEquipment =
      AdminAmbulanceCatalog.extraEquipment(_equipment);
  late final List<AdminUnitMember> _members = [...?_u?.members];

  /// Solo un miembro activo puede ser responsable (la base lo exige); si el
  /// actual está inactivo se empieza sin responsable, que es lo que se ve y lo
  /// que se guarda
  late String? _responsibleId = _members
      .where((m) => m.isActive && m.id == _u?.responsibleId)
      .firstOrNull
      ?.id;
  late bool _isActive = _u?.isActive ?? true;

  bool get _membersChanged {
    final before = {for (final m in _u?.members ?? const []) m.id};
    final now = {for (final m in _members) m.id};
    return before.length != now.length || !before.containsAll(now);
  }

  @override
  void dispose() {
    _numero.dispose();
    _plates.dispose();
    _otherType.dispose();
    super.dispose();
  }

  void _toggleEquipment(String value) => setState(() {
    if (!_equipment.remove(value)) _equipment.add(value);
  });

  void _removeMember(AdminUnitMember member) => setState(() {
    _members.removeWhere((m) => m.id == member.id);
    if (_responsibleId == member.id) _responsibleId = null;
  });

  Future<void> _emptyUnit() async {
    if (busy) return;
    final confirmed = await showTriageConfirm(
      context,
      icon: const TriageMessageIcon(
        TriageIcons.users,
        tone: TriageTone.warning,
      ),
      title: '¿Vaciar la unidad?',
      message:
          'Los ${_members.length} paramédicos quedarán sin unidad asignada. '
          'Sus cuentas siguen activas. El cambio se aplica al guardar.',
      confirmLabel: 'Vaciar unidad',
      confirmVariant: TriageButtonVariant.danger,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _members.clear();
      _responsibleId = null;
    });
  }

  Future<void> _addMember() async {
    if (busy) return;
    final inUnit = {for (final m in _members) m.id};
    final candidates = [
      for (final u in widget.users)
        if (u.role == AdminAssignableRole.paramedico &&
            u.isActive &&
            !inUnit.contains(u.id))
          u,
    ];
    final picked = await showTriageSheet<AdminUser>(
      context,
      title: 'Agregar paramédico',
      subtitle: 'Si ya está en otra unidad, se cambiará a esta',
      builder: (sheetContext) => Padding(
        padding: adminSheetPadding,
        child: candidates.isEmpty
            ? Text(
                'No hay más paramédicos activos. Créalos en la sección Personal.',
                style: TriageTextStyles.bodyMedium.copyWith(
                  color: TriageColors.textSecondary,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final u in candidates) ...[
                    TriageOptionRow(
                      icon: TriageIcons.user,
                      title: u.displayName,
                      detail: u.ambulanceUnitLabel == null
                          ? 'Sin unidad'
                          : u.ambulanceUnitId == _u?.id
                          ? 'Quitado de esta unidad (sin guardar)'
                          : 'Ahora en ${u.ambulanceUnitLabel}',
                      onTap: () => Navigator.pop(sheetContext, u),
                    ),
                    const SizedBox(height: TriageSpacing.sm),
                  ],
                ],
              ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _members.add(
        AdminUnitMember(
          id: picked.id,
          fullName: picked.fullName,
          email: picked.email,
          isActive: picked.isActive,
        ),
      ),
    );
  }

  Future<void> _save() => submit(() async {
    final type = _typeOption == AdminAmbulanceCatalog.otherType
        ? _otherType.text.trim()
        : _typeOption;
    await widget.repository.saveAmbulanceUnit(
      id: _u?.id,
      numeroEconomico: _numero.text,
      plates: _plates.text,
      unitType: type,
      equipment: [
        for (final e in [
          ...AdminAmbulanceCatalog.allEquipment,
          ..._extraEquipment,
        ])
          if (_equipment.contains(e)) e,
      ],
      responsibleId: _responsibleId,
      memberIds: _u == null || _membersChanged
          ? [for (final m in _members) m.id]
          : null,
      isActive: _isActive,
    );
  });

  @override
  Widget build(BuildContext context) {
    final activeMembers = [
      for (final m in _members)
        if (m.isActive) m,
    ];
    return Padding(
      padding: adminSheetPadding,
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TriageField(
                    label: 'Número de unidad',
                    hint: 'Ej. CRT-101',
                    controller: _numero,
                    textInputAction: TextInputAction.next,
                    validator: (v) => AdminFormValidators.required(
                      v,
                      'Escribe el número de unidad',
                    ),
                  ),
                ),
                const SizedBox(width: TriageSpacing.md),
                Expanded(
                  child: TriageField(
                    label: 'Placas',
                    hint: 'Ej. BC-123-X',
                    controller: _plates,
                    textInputAction: TextInputAction.next,
                  ),
                ),
              ],
            ),
            adminFieldGap,
            TriageSelectField<String>(
              label: 'Tipo de unidad',
              hint: 'Elige un tipo',
              options: AdminAmbulanceCatalog.types,
              optionLabel: (t) {
                final detail = AdminAmbulanceCatalog.typeDetails[t];
                return detail == null ? t : '$t · $detail';
              },
              value: _typeOption,
              onChanged: (t) => setState(() => _typeOption = t),
            ),
            if (_typeOption == AdminAmbulanceCatalog.otherType) ...[
              adminFieldGap,
              TriageField(
                label: 'Especifica el tipo',
                hint: 'Ej. Unidad de bomberos',
                controller: _otherType,
                validator: (v) => AdminFormValidators.required(
                  v,
                  'Escribe el tipo de unidad',
                ),
              ),
            ],
            const SizedBox(height: TriageSpacing.xl),
            _SectionTitle('Equipamiento a bordo'),
            const SizedBox(height: TriageSpacing.md),
            AdminCheckGroup(
              title: 'Soporte básico',
              options: AdminAmbulanceCatalog.basicEquipment,
              selected: _equipment,
              onToggle: _toggleEquipment,
            ),
            adminFieldGap,
            AdminCheckGroup(
              title: 'Soporte avanzado',
              options: AdminAmbulanceCatalog.advancedEquipment,
              selected: _equipment,
              onToggle: _toggleEquipment,
            ),
            adminFieldGap,
            AdminCheckGroup(
              title: 'Especial',
              options: [
                ...AdminAmbulanceCatalog.specialEquipment,
                ..._extraEquipment,
              ],
              selected: _equipment,
              onToggle: _toggleEquipment,
            ),
            const SizedBox(height: TriageSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: _SectionTitle(
                    'Personal de la unidad · ${_members.length}',
                  ),
                ),
                TriageSectionAction(
                  label: 'Agregar',
                  icon: TriageIcons.plus,
                  onTap: _addMember,
                ),
              ],
            ),
            const SizedBox(height: TriageSpacing.sm),
            if (_members.isEmpty)
              Text(
                'Sin paramédicos asignados.',
                style: TriageTextStyles.bodySmall.copyWith(
                  color: TriageColors.textSecondary,
                ),
              )
            else ...[
              for (final m in _members) ...[
                _MemberTile(
                  member: m,
                  isResponsible: m.id == _responsibleId,
                  onRemove: () => _removeMember(m),
                ),
                const SizedBox(height: TriageSpacing.sm),
              ],
              Align(
                alignment: Alignment.centerRight,
                child: TriageSectionAction(
                  label: 'Vaciar unidad',
                  icon: TriageIcons.trash,
                  onTap: _emptyUnit,
                ),
              ),
            ],
            if (_membersChanged)
              Padding(
                padding: const EdgeInsets.only(top: TriageSpacing.xs),
                child: Text(
                  'Los cambios de personal se aplican al guardar.',
                  style: TriageTextStyles.bodySmall.copyWith(
                    color: TriageColors.warningText,
                  ),
                ),
              ),
            adminFieldGap,
            TriageSelectField<String?>(
              // Se reconstruye cuando cambia el personal o el responsable
              key: ValueKey(
                '${activeMembers.map((m) => m.id).join()}|$_responsibleId',
              ),
              label: 'Responsable de la unidad',
              options: [null, for (final m in activeMembers) m.id],
              optionLabel: (id) => id == null
                  ? 'Sin responsable'
                  : activeMembers.firstWhere((m) => m.id == id).displayName,
              value: _responsibleId,
              enabled: activeMembers.isNotEmpty,
              hint: activeMembers.isEmpty
                  ? 'Agrega paramédicos para elegir uno'
                  : null,
              onChanged: (id) => setState(() => _responsibleId = id),
            ),
            adminFieldGap,
            TriageOptionRow.toggle(
              icon: TriageIcons.ambulance,
              title: 'Unidad activa',
              detail: _isActive
                  ? 'Se puede asignar a paramédicos'
                  : 'No se puede asignar a paramédicos',
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            const SizedBox(height: TriageSpacing.xxl),
            AdminFormFooter(
              label: _u == null ? 'Crear unidad' : 'Guardar cambios',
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TriageTextStyles.titleSmall.copyWith(
      color: TriageColors.textPrimary,
    ),
  );
}

/// Paramédico de la unidad con botón para quitarlo
class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.member,
    required this.isResponsible,
    required this.onRemove,
  });

  final AdminUnitMember member;
  final bool isResponsible;
  final VoidCallback onRemove;

  static const double _avatar = 36;

  @override
  Widget build(BuildContext context) {
    final role = context.triageRole;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        TriageSpacing.md,
        TriageSpacing.sm,
        TriageSpacing.xs,
        TriageSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: TriageColors.surface,
        borderRadius: BorderRadius.circular(TriageRadii.md),
        border: Border.all(
          color: isResponsible ? role.accent : TriageColors.borderSubtle,
          width: TriageSizes.stroke,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: _avatar,
            height: _avatar,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: TriageColors.paramedicSoft,
              shape: BoxShape.circle,
            ),
            child: const TriageIcon(
              TriageIcons.user,
              size: TriageSizes.iconSmall,
              color: TriageColors.paramedicAccent,
            ),
          ),
          const SizedBox(width: TriageSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.displayName,
                  style: TriageTextStyles.labelLarge.copyWith(
                    color: member.isActive
                        ? TriageColors.textPrimary
                        : TriageColors.textSecondary,
                  ),
                ),
                Text(
                  [
                    if (isResponsible) 'Responsable',
                    if (!member.isActive) 'Cuenta inactiva',
                    member.email,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TriageTextStyles.bodySmall.copyWith(
                    color: isResponsible
                        ? role.accent
                        : TriageColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TriageIconButton(
            icon: TriageIcons.close,
            tooltip: 'Quitar de la unidad',
            onPressed: onRemove,
            variant: TriageIconButtonVariant.plain,
            color: TriageColors.textSecondary,
          ),
        ],
      ),
    );
  }
}
