import 'package:sistema_triage/core/config/supabase_env.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sistema_triage/shared/domain/hospital_reception_kind.dart';

/// Panel de administración: usuarios, hospitales y ambulancias
///
/// **RPC** (solo admin, ver `20261130120000_admin_user_management.sql`):
/// `admin_list_users`, `admin_create_user`, `admin_update_user`,
/// `admin_set_user_password`, `admin_list_hospitals`, `admin_save_hospital`,
/// `admin_list_ambulance_units`, `admin_save_ambulance_unit`.
class AdminRepository {
  AdminRepository({SupabaseClient? client})
    : _client =
          client ??
          (SupabaseEnv.isConfigured ? Supabase.instance.client : null);

  final SupabaseClient? _client;

  SupabaseClient get _c {
    final x = _client;
    if (x == null) {
      throw Exception(
        'El servicio no se encuentra configurado en este momento',
      );
    }
    return x;
  }

  List<Map<String, dynamic>> _rows(Object? res) => [
    for (final row in (res as List? ?? const []))
      Map<String, dynamic>.from(row as Map),
  ];

  // Usuarios -------------------------------------------------------------------

  Future<List<AdminUser>> fetchUsers() async =>
      _rows(await _c.rpc('admin_list_users')).map(AdminUser.fromJson).toList();

  Future<String> createUser({
    required String email,
    required String password,
    required String fullName,
    required AdminAssignableRole role,
    String? hospitalId,
    String? ambulanceUnitId,
  }) async {
    final res = await _c.rpc(
      'admin_create_user',
      params: {
        'p_email': email.trim(),
        'p_password': password,
        'p_full_name': fullName.trim(),
        'p_role': role.dbValue,
        'p_hospital_id': role == AdminAssignableRole.medico ? hospitalId : null,
        'p_ambulance_unit_id': role == AdminAssignableRole.paramedico
            ? ambulanceUnitId
            : null,
      },
    );
    return res as String;
  }

  Future<void> updateUser({
    required String userId,
    required String fullName,
    required AdminAssignableRole role,
    required bool isActive,
    String? hospitalId,
    String? ambulanceUnitId,
  }) async {
    await _c.rpc(
      'admin_update_user',
      params: {
        'p_user_id': userId,
        'p_full_name': fullName.trim(),
        'p_role': role.dbValue,
        'p_hospital_id': role == AdminAssignableRole.medico ? hospitalId : null,
        'p_ambulance_unit_id': role == AdminAssignableRole.paramedico
            ? ambulanceUnitId
            : null,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> setUserPassword({
    required String userId,
    required String password,
  }) async {
    await _c.rpc(
      'admin_set_user_password',
      params: {'p_user_id': userId, 'p_password': password},
    );
  }

  // Hospitales -----------------------------------------------------------------

  Future<List<AdminHospital>> fetchHospitals() async => _rows(
    await _c.rpc('admin_list_hospitals'),
  ).map(AdminHospital.fromJson).toList();

  /// [id] nulo crea un hospital; si no, lo edita. Devuelve el id.
  Future<String> saveHospital({
    String? id,
    required String name,
    required bool isActive,
    String? address,
    bool? isPublic,
    String? contactPhone,
    HospitalReceptionKind? kind,
    List<String> acceptedInsurance = const [],
    double? latitude,
    double? longitude,
  }) async {
    final res = await _c.rpc(
      'admin_save_hospital',
      params: {
        'p_id': id,
        'p_name': name.trim(),
        'p_address': address,
        'p_is_public': isPublic,
        'p_contact_phone': contactPhone,
        'p_center_kind': kind?.dbValue,
        'p_accepted_insurance': acceptedInsurance,
        'p_latitude': latitude,
        'p_longitude': longitude,
        'p_is_active': isActive,
      },
    );
    return res as String;
  }

  // Ambulancias ----------------------------------------------------------------

  Future<List<AdminAmbulanceUnit>> fetchAmbulanceUnits() async => _rows(
    await _c.rpc('admin_list_ambulance_units'),
  ).map(AdminAmbulanceUnit.fromJson).toList();

  /// [id] nulo crea una unidad; si no, la edita. Devuelve el id.
  ///
  /// [memberIds] es la lista completa del personal: quien no esté sale de la
  /// unidad (queda sin unidad); `null` lo deja como está. El responsable se
  /// agrega al personal si falta.
  Future<String> saveAmbulanceUnit({
    String? id,
    required String numeroEconomico,
    required bool isActive,
    String? unitType,
    String? plates,
    List<String> equipment = const [],
    String? responsibleId,
    List<String>? memberIds,
  }) async {
    final res = await _c.rpc(
      'admin_save_ambulance_unit',
      params: {
        'p_id': id,
        'p_numero_economico': numeroEconomico.trim(),
        'p_unit_type': unitType,
        'p_is_active': isActive,
        'p_plates': plates,
        'p_equipment': equipment,
        'p_responsible_id': responsibleId,
        'p_member_ids': memberIds,
      },
    );
    return res as String;
  }

  /// Mensaje para el admin a partir de un error de las RPC
  ///
  /// Las RPC levantan mensajes ya redactados en español; los demás errores se
  /// traducen a algo comprensible.
  static String errorMessage(Object error) {
    if (error is PostgrestException) {
      final message = error.message.trim();
      if (const {'22023', '23505', '42501', 'P0002'}.contains(error.code) &&
          message.isNotEmpty) {
        return message;
      }
      if (error.code == '23505') return 'Ese registro ya existe';
      if (error.code == 'PGRST202') {
        return 'Falta aplicar la migración del panel de administración en la base de datos';
      }
      return 'No se pudo completar la acción. Intenta de nuevo.';
    }
    final text = error.toString();
    if (text.contains('SocketException') ||
        text.contains('ClientException') ||
        text.contains('TimeoutException')) {
      return 'Sin conexión con el servidor. Revisa tu red e intenta de nuevo.';
    }
    return text.replaceFirst('Exception: ', '');
  }
}
