/// Seguros que un hospital puede aceptar, para elegirlos con casillas
///
/// Se guardan tal cual en `hospitals.accepted_insurance`. Los nombres de las
/// instituciones públicas coinciden con los que captura el médico al registrar
/// a un paciente (`MedicoInsuranceInstitution`).
abstract final class AdminInsuranceCatalog {
  static const public = <String>[
    'IMSS',
    'ISSSTE',
    'IMSS-Bienestar',
    'ISSSTECALI',
    'Pemex',
    'Sedena / Semar',
  ];

  static const private = <String>[
    'GNP',
    'AXA',
    'MetLife',
    'Seguros Monterrey',
    'Allianz',
    'Mapfre',
    'BUPA',
    'Plan Seguro',
  ];

  static const other = <String>['Sin seguro'];

  static const all = [...public, ...private, ...other];

  /// Valores guardados que no están en el catálogo (capturados antes);
  /// se muestran para no perderlos al editar
  static List<String> extras(Iterable<String> stored) => [
    for (final value in stored)
      if (!all.any((o) => o.toLowerCase() == value.trim().toLowerCase()))
        value.trim(),
  ];

  /// Versión del catálogo de [value] (sin importar mayúsculas), o el mismo valor
  static String canonical(String value) => all.firstWhere(
    (o) => o.toLowerCase() == value.trim().toLowerCase(),
    orElse: () => value.trim(),
  );
}
