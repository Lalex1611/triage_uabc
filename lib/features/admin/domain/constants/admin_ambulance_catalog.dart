/// Tipos y equipamiento de las unidades de ambulancia
///
/// Los tipos siguen la clasificación de la NOM-034-SSA3-2013 (traslado,
/// urgencias básicas, urgencias avanzadas y cuidados intensivos) más las
/// unidades especiales frecuentes. Se guardan como texto en
/// `ambulancias_unidades.unit_type`; con «Otra» el admin escribe el tipo.
abstract final class AdminAmbulanceCatalog {
  static const otherType = 'Otra';

  static const types = <String>[
    'Traslado',
    'Urgencias básicas',
    'Urgencias avanzadas',
    'Cuidados intensivos',
    'Neonatal',
    'Rescate',
    otherType,
  ];

  /// Qué incluye cada tipo, para orientar al elegir
  static const typeDetails = <String, String>{
    'Traslado': 'Pacientes estables, sin urgencia',
    'Urgencias básicas': 'Soporte vital básico',
    'Urgencias avanzadas': 'Soporte vital avanzado',
    'Cuidados intensivos': 'Terapia intensiva móvil',
    'Neonatal': 'Recién nacidos, con incubadora',
    'Rescate': 'Extricación y rescate',
  };

  /// Opción del catálogo para un tipo guardado; lo que no está cae en «Otra»
  static String? optionFor(String? stored) {
    final value = stored?.trim() ?? '';
    if (value.isEmpty) return null;
    for (final t in types) {
      if (t.toLowerCase() == value.toLowerCase()) return t;
    }
    return otherType;
  }

  static const basicEquipment = <String>[
    'Oxígeno portátil',
    'Camilla',
    'Tabla rígida',
    'Collarín cervical',
    'Férulas e inmovilizadores',
    'Botiquín de primeros auxilios',
    'DEA',
  ];

  static const advancedEquipment = <String>[
    'Monitor desfibrilador',
    'Monitor de signos vitales',
    'Electrocardiógrafo',
    'Ventilador mecánico',
    'Vía aérea avanzada',
    'Aspirador de secreciones',
    'Bomba de infusión',
    'Medicamentos de soporte vital',
  ];

  static const specialEquipment = <String>[
    'Incubadora neonatal',
    'Equipo de extricación',
    'Equipo para quemados',
    'Equipo para materiales peligrosos',
  ];

  static const allEquipment = [
    ...basicEquipment,
    ...advancedEquipment,
    ...specialEquipment,
  ];

  /// Equipo guardado que ya no está en el catálogo; se muestra para no perderlo
  static List<String> extraEquipment(Iterable<String> stored) => [
    for (final value in stored)
      if (!allEquipment.contains(value)) value,
  ];
}
