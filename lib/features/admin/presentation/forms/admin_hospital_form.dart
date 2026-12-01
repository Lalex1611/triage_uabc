import 'package:flutter/material.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/constants/admin_insurance_catalog.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/services/admin_form_validators.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_form_footer_widget.dart';
import 'package:sistema_triage/features/admin/presentation/widgets/admin_check_group_widget.dart';
import 'package:sistema_triage/features/paramedico/presentation/create_incident/widgets/incident_location_map_dialog_widget.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

/// Abre el alta ([hospital] nulo) o la edición de un hospital; `true` si se guardó
Future<bool> showAdminHospitalForm(
  BuildContext context, {
  required AdminRepository repository,
  AdminHospital? hospital,
}) async {
  final saved = await showTriageSheet<bool>(
    context,
    title: hospital == null ? 'Nuevo hospital' : 'Editar hospital',
    dismissible: false,
    builder: (_) =>
        AdminHospitalForm(repository: repository, hospital: hospital),
  );
  return saved ?? false;
}

/// Elige un punto en el mapa (B06)
typedef AdminPickLocation =
    Future<({double lat, double lng})?> Function(
      BuildContext context,
      double lat,
      double lng,
    );

Future<({double lat, double lng})?> _pickOnMap(
  BuildContext context,
  double lat,
  double lng,
) async {
  final point = await IncidentLocationMapDialog.show(
    context,
    lat: lat,
    lng: lng,
    pinHint: 'El pin marca la entrada del hospital',
  );
  return point == null ? null : (lat: point.latitude, lng: point.longitude);
}

/// Público, privado o sin capturar (`hospitals.is_public` admite null)
enum _Sector {
  public('Público', true),
  private('Privado', false),
  unknown('Sin especificar', null);

  const _Sector(this.label, this.value);

  final String label;
  final bool? value;

  static _Sector of(bool? value) =>
      values.firstWhere((s) => s.value == value, orElse: () => unknown);
}

class AdminHospitalForm extends StatefulWidget {
  const AdminHospitalForm({
    super.key,
    required this.repository,
    this.hospital,
    this.pickLocation = _pickOnMap,
  });

  final AdminRepository repository;
  final AdminHospital? hospital;

  /// Inyectable para pruebas
  final AdminPickLocation pickLocation;

  @override
  State<AdminHospitalForm> createState() => _AdminHospitalFormState();
}

class _AdminHospitalFormState extends State<AdminHospitalForm>
    with AdminFormSubmit<AdminHospitalForm> {
  /// Centro de Tijuana, igual que el alta de incidentes
  static const _defaultLat = 32.5027;
  static const _defaultLng = -117.00371;

  late final AdminHospital? _h = widget.hospital;
  late final _name = TextEditingController(text: _h?.name);
  late final _address = TextEditingController(text: _h?.address);
  late final _phone = TextEditingController(text: _h?.contactPhone);

  /// Urgencias por defecto solo al crear; al editar se respeta «sin tipo»
  late HospitalReceptionKind? _kind = _h == null
      ? HospitalReceptionKind.urgencias
      : _h.kind;
  late _Sector _sector = _Sector.of(_h?.isPublic);
  late bool _isActive = _h?.isActive ?? true;
  late double? _lat = _h?.latitude;
  late double? _lng = _h?.longitude;

  /// Seguros elegidos (con el nombre del catálogo)
  late final Set<String> _insurance = {
    for (final value in _h?.acceptedInsurance ?? const <String>[])
      AdminInsuranceCatalog.canonical(value),
  };

  /// Capturados antes fuera del catálogo: se muestran para poder quitarlos
  late final List<String> _extras = AdminInsuranceCatalog.extras(_insurance);

  @override
  void dispose() {
    for (final c in [_name, _address, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _chooseLocation() async {
    if (busy) return;
    final picked = await widget.pickLocation(
      context,
      _lat ?? _defaultLat,
      _lng ?? _defaultLng,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lat = picked.lat;
      _lng = picked.lng;
    });
  }

  void _toggleInsurance(String value) => setState(() {
    if (!_insurance.remove(value)) _insurance.add(value);
  });

  Future<void> _save() => submit(() async {
    await widget.repository.saveHospital(
      id: _h?.id,
      name: _name.text,
      address: _address.text,
      contactPhone: _phone.text,
      isPublic: _sector.value,
      kind: _kind,
      // En el orden del catálogo
      acceptedInsurance: [
        for (final o in [...AdminInsuranceCatalog.all, ..._extras])
          if (_insurance.contains(o)) o,
      ],
      latitude: _lat,
      longitude: _lng,
      isActive: _isActive,
    );
  });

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
              label: 'Nombre',
              hint: 'Ej. Hospital General de Tijuana',
              controller: _name,
              textInputAction: TextInputAction.next,
              validator: (v) => AdminFormValidators.required(
                v,
                'Escribe el nombre del hospital',
              ),
            ),
            adminFieldGap,
            TriageField(
              label: 'Dirección',
              controller: _address,
              textInputAction: TextInputAction.next,
            ),
            adminFieldGap,
            TriageField(
              label: 'Teléfono de contacto',
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
            ),
            adminFieldGap,
            TriageSelectField<HospitalReceptionKind?>(
              label: 'Tipo de recepción',
              options: [null, ...HospitalReceptionKind.values],
              optionLabel: (k) => k?.label ?? 'Sin especificar',
              value: _kind,
              onChanged: (k) => setState(() => _kind = k),
            ),
            adminFieldGap,
            TriageSelectField<_Sector>(
              label: 'Sector',
              options: _Sector.values,
              optionLabel: (s) => s.label,
              value: _sector,
              onChanged: (s) => setState(() => _sector = s ?? _Sector.unknown),
            ),
            adminFieldGap,
            _LocationTile(
              hasLocation: _lat != null && _lng != null,
              enabled: !busy,
              onChoose: _chooseLocation,
              onClear: () => setState(() {
                _lat = null;
                _lng = null;
              }),
            ),
            const SizedBox(height: TriageSpacing.xl),
            Text(
              'Seguros aceptados',
              style: TriageTextStyles.titleSmall.copyWith(
                color: TriageColors.textPrimary,
              ),
            ),
            const SizedBox(height: TriageSpacing.md),
            AdminCheckGroup(
              title: 'Públicos',
              options: AdminInsuranceCatalog.public,
              selected: _insurance,
              onToggle: _toggleInsurance,
            ),
            adminFieldGap,
            AdminCheckGroup(
              title: 'Privados',
              options: AdminInsuranceCatalog.private,
              selected: _insurance,
              onToggle: _toggleInsurance,
            ),
            adminFieldGap,
            AdminCheckGroup(
              title: 'Otros',
              options: [...AdminInsuranceCatalog.other, ..._extras],
              selected: _insurance,
              onToggle: _toggleInsurance,
            ),
            const SizedBox(height: TriageSpacing.xl),
            TriageOptionRow.toggle(
              icon: TriageIcons.hospital,
              title: 'Hospital activo',
              detail: _isActive
                  ? 'Aparece como destino y se puede asignar a médicos'
                  : 'No se puede elegir como destino ni asignar',
              value: _isActive,
              onChanged: (v) => setState(() => _isActive = v),
            ),
            const SizedBox(height: TriageSpacing.xxl),
            AdminFormFooter(
              label: _h == null ? 'Crear hospital' : 'Guardar cambios',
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

/// Ubicación del hospital: se elige tocando el mapa, sin escribir coordenadas
class _LocationTile extends StatelessWidget {
  const _LocationTile({
    required this.hasLocation,
    required this.enabled,
    required this.onChoose,
    required this.onClear,
  });

  final bool hasLocation;

  /// Desactivada mientras se guarda: abrir el mapa encima de la hoja haría que
  /// el cierre tras guardar alcanzara al mapa
  final bool enabled;
  final VoidCallback onChoose;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final tone = hasLocation ? TriageTone.success : TriageTone.warning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Ubicación en el mapa',
          style: TriageTextStyles.labelMedium.copyWith(
            color: TriageColors.textSecondary,
          ),
        ),
        const SizedBox(height: TriageSpacing.sm),
        TriageTapCard(
          onTap: enabled ? onChoose : null,
          color: tone.background,
          child: Row(
            children: [
              TriageIcon(
                TriageIcons.location,
                size: TriageSizes.iconLarge,
                color: tone.color,
              ),
              const SizedBox(width: TriageSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasLocation ? 'Ubicación guardada' : 'Sin ubicación',
                      style: TriageTextStyles.labelLarge.copyWith(
                        color: TriageColors.textPrimary,
                      ),
                    ),
                    Text(
                      hasLocation
                          ? 'Toca para cambiarla en el mapa'
                          : 'Recomendada: el paramédico la usa como destino '
                                'y para la ruta del traslado',
                      style: TriageTextStyles.bodySmall.copyWith(
                        color: TriageColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: TriageSpacing.sm),
              Text(
                hasLocation ? 'Cambiar' : 'Elegir',
                style: TriageTextStyles.labelMedium.copyWith(
                  color: context.triageRole.accent,
                ),
              ),
            ],
          ),
        ),
        if (hasLocation && enabled)
          Align(
            alignment: Alignment.centerRight,
            child: TriageSectionAction(
              label: 'Quitar ubicación',
              onTap: onClear,
            ),
          ),
      ],
    );
  }
}
