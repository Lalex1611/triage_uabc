/// Rol que el admin puede asignar (consulta externa no inicia sesión con correo)
enum AdminAssignableRole {
  medico('medico', 'Médico'),
  paramedico('paramedico', 'Paramédico'),
  admin('admin', 'Administrador');

  const AdminAssignableRole(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static AdminAssignableRole? fromDb(String? raw) {
    for (final role in values) {
      if (role.dbValue == raw) return role;
    }
    return null;
  }
}

/// Cuenta del personal, tal como la devuelve la RPC `admin_list_users`
class AdminUser {
  const AdminUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.roleValue,
    required this.isActive,
    this.isSuperAdmin = false,
    this.hospitalId,
    this.hospitalName,
    this.ambulanceUnitId,
    this.ambulanceUnitLabel,
    this.lastSignInAt,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    id: json['id'] as String,
    email: (json['email'] as String?) ?? '',
    fullName: (json['full_name'] as String?)?.trim() ?? '',
    roleValue: (json['role'] as String?) ?? '',
    isActive: json['is_active'] == true,
    isSuperAdmin: json['is_super_admin'] == true,
    hospitalId: json['hospital_id'] as String?,
    hospitalName: json['hospital_name'] as String?,
    ambulanceUnitId: json['ambulance_unit_id'] as String?,
    ambulanceUnitLabel: json['ambulance_unit_label'] as String?,
    lastSignInAt: DateTime.tryParse(json['last_sign_in_at'] as String? ?? ''),
  );

  final String id;
  final String email;
  final String fullName;

  /// Valor crudo de `profiles.role` (puede ser `consulta_externa`)
  final String roleValue;
  final bool isActive;

  /// Cuenta protegida del sistema: solo ella misma se edita (nombre y contraseña)
  final bool isSuperAdmin;
  final String? hospitalId;
  final String? hospitalName;
  final String? ambulanceUnitId;
  final String? ambulanceUnitLabel;
  final DateTime? lastSignInAt;

  AdminAssignableRole? get role => AdminAssignableRole.fromDb(roleValue);

  String get displayName => fullName.isNotEmpty ? fullName : email;

  String get roleLabel =>
      isSuperAdmin ? 'Super admin' : role?.label ?? 'Sin rol de personal';

  /// Si quien tiene la sesión ([actorId], super admin o no) puede editar esta cuenta
  ///
  /// Mismas reglas que la base de datos: el super admin solo se edita a sí
  /// mismo; a los administradores solo los gestiona el super admin (cada admin
  /// puede editar su propio nombre y contraseña).
  bool canBeManagedBy({required String? actorId, required bool actorIsSuper}) {
    if (id == actorId) return true;
    if (isSuperAdmin) return false;
    if (role == AdminAssignableRole.admin) return actorIsSuper;
    return true;
  }

  /// "Médico · Hospital General" / "Paramédico · CRT-101"
  String get assignmentLabel => switch (role) {
    AdminAssignableRole.medico =>
      '$roleLabel · ${hospitalName ?? 'sin hospital'}',
    AdminAssignableRole.paramedico =>
      '$roleLabel · ${ambulanceUnitLabel ?? 'sin unidad'}',
    _ => roleLabel,
  };

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      fullName,
      email,
      roleLabel,
      hospitalName ?? '',
      ambulanceUnitLabel ?? '',
    ].any((field) => field.toLowerCase().contains(q));
  }
}
