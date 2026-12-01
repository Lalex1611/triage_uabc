/// Tipo de recepción de un hospital (`public.hospital_reception_kind`)
///
/// Lo elige el administrador y se muestra junto al nombre del hospital (p. ej.
/// en el encabezado del médico: «Hospital General de Tijuana · Urgencias").
enum HospitalReceptionKind {
  urgencias('urgencias', 'Urgencias'),
  consultaGeneral('consulta_regular', 'Consulta general'),
  especialidades('especialidades', 'Especialidades'),
  pediatria('pediatria', 'Pediatría'),
  ginecobstetricia('ginecobstetricia', 'Ginecobstetricia'),
  traumatologia('traumatologia', 'Traumatología y ortopedia'),
  cardiologia('cardiologia', 'Cardiología'),
  quemados('quemados', 'Unidad de quemados'),
  psiquiatria('psiquiatria', 'Salud mental');

  const HospitalReceptionKind(this.dbValue, this.label);

  /// Valor en la base de datos (`consulta_regular` se conserva por compatibilidad)
  final String dbValue;
  final String label;

  static HospitalReceptionKind? fromDb(String? raw) {
    for (final kind in values) {
      if (kind.dbValue == raw) return kind;
    }
    return null;
  }
}
