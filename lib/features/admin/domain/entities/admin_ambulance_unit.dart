/// Paramédico asignado a una unidad
class AdminUnitMember {
  const AdminUnitMember({
    required this.id,
    required this.fullName,
    required this.email,
    required this.isActive,
  });

  factory AdminUnitMember.fromJson(Map<String, dynamic> json) =>
      AdminUnitMember(
        id: json['id'] as String,
        fullName: (json['full_name'] as String?)?.trim() ?? '',
        email: (json['email'] as String?) ?? '',
        isActive: json['is_active'] == true,
      );

  final String id;
  final String fullName;
  final String email;
  final bool isActive;

  String get displayName => fullName.isNotEmpty ? fullName : email;
}

/// Unidad de ambulancia, tal como la devuelve la RPC `admin_list_ambulance_units`
class AdminAmbulanceUnit {
  const AdminAmbulanceUnit({
    required this.id,
    required this.numeroEconomico,
    required this.isActive,
    this.unitType,
    this.plates,
    this.equipment = const [],
    this.responsibleId,
    this.responsibleName,
    this.members = const [],
    this.paramedicCount = 0,
  });

  factory AdminAmbulanceUnit.fromJson(Map<String, dynamic> json) =>
      AdminAmbulanceUnit(
        id: json['id'] as String,
        numeroEconomico: (json['numero_economico'] as String?) ?? '',
        isActive: json['is_active'] == true,
        unitType: json['unit_type'] as String?,
        plates: json['plates'] as String?,
        equipment: [
          for (final x in (json['equipment'] as List?) ?? const [])
            x.toString(),
        ],
        responsibleId: json['responsible_id'] as String?,
        responsibleName: json['responsible_name'] as String?,
        members: [
          for (final m in (json['members'] as List?) ?? const [])
            AdminUnitMember.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
        paramedicCount: (json['paramedic_count'] as num?)?.toInt() ?? 0,
      );

  /// Número de unidad (columna `numero_economico`, el número pintado en la unidad)
  final String numeroEconomico;
  final String id;
  final bool isActive;
  final String? unitType;
  final String? plates;
  final List<String> equipment;
  final String? responsibleId;
  final String? responsibleName;
  final List<AdminUnitMember> members;

  /// Paramédicos activos asignados
  final int paramedicCount;

  /// "CRT-101 · Urgencias básicas"
  String get label {
    final type = unitType?.trim() ?? '';
    return type.isEmpty ? numeroEconomico : '$numeroEconomico · $type';
  }

  /// Resume [paramedicCount]: solo cuenta los paramédicos activos
  String get summary => paramedicCount == 0
      ? 'Sin paramédicos activos'
      : paramedicCount == 1
      ? '1 paramédico activo'
      : '$paramedicCount paramédicos activos';

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      numeroEconomico,
      unitType ?? '',
      plates ?? '',
      responsibleName ?? '',
      for (final m in members) m.displayName,
    ].any((field) => field.toLowerCase().contains(q));
  }
}
