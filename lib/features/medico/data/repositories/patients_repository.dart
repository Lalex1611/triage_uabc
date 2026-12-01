import 'package:sistema_triage/core/config/supabase_env.dart';
import 'package:sistema_triage/core/geo/geo_location_parser.dart';
import 'package:sistema_triage/features/medico/domain/constants/medico_triage_category.dart';
import 'package:sistema_triage/features/medico/domain/entities/home/medico_notification_item.dart';
import 'package:sistema_triage/features/medico/domain/entities/home/medico_patient_card_data.dart';
import 'package:sistema_triage/features/medico/domain/entities/patient_review/medico_incoming_review.dart';
import 'package:sistema_triage/features/medico/domain/entities/room_patient/medico_attention_note.dart';
import 'package:sistema_triage/features/medico/domain/entities/room_patient/medico_discharge_info.dart';
import 'package:sistema_triage/features/medico/domain/entities/patient_details/patient_triage_history_entry.dart';
import 'package:sistema_triage/features/paramedico/domain/constants/patient_status.dart';
import 'package:sistema_triage/features/paramedico/domain/constants/triage_catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PatientsRepository {
  static const _patientCardSelect =
      'id, sync_client_id, incident_id, display_name, triage_color, status, created_at, location, '
      'regulation_folio, descriptive_notes, estimated_arrival_at, '
      'ambulancias_unidades ( numero_economico )';

  PatientsRepository({SupabaseClient? client})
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

  Future<List<MedicoPatientCardData>> fetchForMedico({
    required String? hospitalIdFromProfile,
  }) async {
    var builder = _c
        .from('patients')
        .select(_patientCardSelect)
        .eq('is_archived', false)
        .eq('is_deleted', false);

    if (hospitalIdFromProfile != null && hospitalIdFromProfile.isNotEmpty) {
      builder = builder.eq('hospital_id', hospitalIdFromProfile);
    }

    final rows = await builder.order('created_at', ascending: false);
    final list = rows as List<dynamic>;
    return [
      for (var i = 0; i < list.length; i++)
        _mapRow(list[i] as Map<String, dynamic>, number: i + 1),
    ];
  }

  /// Momento más reciente en que cada paciente entró a `recibido` y a
  /// `alta_medica` (según `patient_state_history`). Usado por la Sala.
  Future<
    ({Map<String, DateTime> receivedAt, Map<String, DateTime> dischargedAt})
  >
  fetchStatusTimestamps(List<String> patientIds) async {
    final received = <String, DateTime>{};
    final discharged = <String, DateTime>{};
    final ids = patientIds.where((id) => id.isNotEmpty).toList();
    if (ids.isEmpty) return (receivedAt: received, dischargedAt: discharged);

    final rows = await _c
        .from('patient_state_history')
        .select('patient_id, new_status, created_at')
        .inFilter('patient_id', ids)
        .inFilter('new_status', ['recibido', 'alta_medica'])
        // Solo cambios de estado reales, no cambios de triage con el mismo estado
        .contains('changed_fields', ['status'])
        .order('created_at', ascending: false);

    for (final r in rows as List<dynamic>) {
      final m = r as Map<String, dynamic>;
      final pid = m['patient_id'] as String?;
      final at = DateTime.tryParse(m['created_at'] as String? ?? '');
      if (pid == null || at == null) continue;
      final target = m['new_status'] == 'recibido' ? received : discharged;
      // Orden descendente: el primero visto es el más reciente
      target.putIfAbsent(pid, () => at.toLocal());
    }
    return (receivedAt: received, dischargedAt: discharged);
  }

  static const _incidentPhotosBucket = 'incident_photos';

  /// Datos para revisar a un paciente que viene en camino (mockup 02):
  /// paciente + incidente + unidad + paramédico, hora de clasificación y
  /// enlaces temporales de las fotos del incidente y del paciente.
  Future<MedicoIncomingReview?> fetchIncomingReview(String patientId) async {
    final row = await _c
        .from('patients')
        .select(
          'id, display_name, triage_color, status, created_at, incident_id, '
          'regulation_folio, descriptive_notes, demographics, estimated_arrival_at, '
          'incidents ( generated_title, emergency_type, photo_local_paths ), '
          'ambulancias_unidades ( numero_economico ), '
          'creator:profiles!created_by ( full_name )',
        )
        .eq('id', patientId)
        .eq('is_deleted', false)
        .maybeSingle();
    if (row == null) return null;

    // Última vez que se asignó o cambió el color de triage
    DateTime? classifiedAt;
    try {
      final hist = await _c
          .from('patient_state_history')
          .select('created_at')
          .eq('patient_id', patientId)
          .contains('changed_fields', ['triage_color'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      classifiedAt = DateTime.tryParse(
        hist?['created_at'] as String? ?? '',
      )?.toLocal();
    } catch (_) {}

    // Fotos del incidente en Storage (las que empiezan con / son rutas
    // locales antiguas del teléfono del paramédico y no se pueden mostrar)
    final photoUrls = <String>[];
    final incident = row['incidents'];
    if (incident is Map && incident['photo_local_paths'] is List) {
      final stored = [
        for (final p in incident['photo_local_paths'] as List)
          if (p is String && p.isNotEmpty && !p.startsWith('/')) p,
      ];
      if (stored.isNotEmpty) {
        try {
          final signed = await _c.storage
              .from(_incidentPhotosBucket)
              .createSignedUrls(stored, const Duration(hours: 1).inSeconds);
          photoUrls.addAll(signed.map((s) => s.signedUrl));
        } catch (_) {}
      }
    }

    final demographics = row['demographics'];
    final patientPhotos = demographics is Map
        ? demographics['photo_storage_paths']
        : null;
    if (patientPhotos is List) {
      final stored = patientPhotos
          .whereType<String>()
          .where((path) => path.startsWith('$patientId/'))
          .toSet()
          .toList();
      if (stored.isNotEmpty) {
        try {
          final signed = await _c.storage
              .from('patient_photos')
              .createSignedUrls(stored, const Duration(hours: 1).inSeconds);
          photoUrls.addAll(signed.map((photo) => photo.signedUrl));
        } catch (_) {}
      }
    }

    return MedicoIncomingReview.fromRow(
      Map<String, dynamic>.from(row),
      photoUrls: photoUrls,
      classifiedAt: classifiedAt,
      transferredBy: await _fetchTransferParamedicName(patientId),
    );
  }

  /// Paramédico que envió al paciente al hospital: el último que lo pasó a
  /// «trasladando». No tiene que ser quien lo registró (cualquier ambulancia
  /// puede continuar la atención de un paciente), y si el traslado se reenvía
  /// cuenta el más reciente. Null si no se encuentra
  Future<String?> _fetchTransferParamedicName(String patientId) async {
    try {
      final row = await _c
          .from('patient_state_history')
          .select('actor:profiles!actor_id ( full_name )')
          .eq('patient_id', patientId)
          .eq('new_status', 'trasladando')
          .eq('actor_role', 'paramedico')
          .contains('changed_fields', ['status'])
          .order('created_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final actor = row?['actor'];
      final name = actor is Map ? (actor['full_name'] as String?)?.trim() : null;
      return name == null || name.isEmpty ? null : name;
    } catch (_) {
      return null;
    }
  }

  /// Guarda los datos editables de un paciente en sala (nombre, datos
  /// demográficos y signos vitales) en una sola actualización
  Future<void> updatePatientInfo({
    required String patientId,
    required String displayName,
    required Map<String, dynamic> demographics,
    required Map<String, dynamic> vitalSigns,
  }) async {
    // RPC `medico_update_patient_info`: conserva las fotos que ya están en el
    // servidor (pudieron agregarse después de abrir el formulario)
    await _c.rpc(
      'medico_update_patient_info',
      params: {
        'p_patient_id': patientId,
        'p_display_name': displayName.trim(),
        'p_demographics': demographics,
        'p_vital_signs': vitalSigns.isEmpty ? null : vitalSigns,
      },
    );
  }

  /// Agrega una foto al expediente en el servidor (RPC
  /// `medico_append_patient_photo`): solo concatena la ruta a
  /// `demographics.photo_local_paths`, sin reescribir el resto del JSON
  Future<void> appendPatientPhoto({
    required String patientId,
    required String path,
  }) async {
    await _c.rpc(
      'medico_append_patient_photo',
      params: {'p_patient_id': patientId, 'p_path': path},
    );
  }

  /// Cambia el triage hospitalario de un paciente en sala (RPC
  /// `medico_set_hospital_triage`; el médico no puede hacerlo con un UPDATE)
  Future<void> setHospitalTriage({
    required String patientId,
    required String triageColor,
  }) async {
    await _c.rpc(
      'medico_set_hospital_triage',
      params: {'p_patient_id': patientId, 'p_triage_color': triageColor},
    );
  }

  /// Notas de atención del paciente, de la más reciente a la más antigua
  Future<List<MedicoAttentionNote>> fetchAttentionNotes(
    String patientId,
  ) async {
    final rows = await _c
        .from('patient_attention_notes')
        .select('id, body, created_at, author:profiles!author_id ( full_name )')
        .eq('patient_id', patientId)
        .order('created_at', ascending: false);
    return [
      for (final r in rows as List<dynamic>)
        MedicoAttentionNote.fromRow(Map<String, dynamic>.from(r as Map)),
    ];
  }

  /// Agrega una nota de atención a nombre del médico en sesión
  Future<void> addAttentionNote({
    required String patientId,
    required String body,
  }) async {
    await _c.from('patient_attention_notes').insert({
      'patient_id': patientId,
      'body': body.trim(),
    });
  }

  /// Da de alta al paciente: guarda destino y nota y lo pasa a `alta_medica`
  /// en una sola transacción (RPC `medico_discharge_patient`)
  Future<void> dischargePatient({
    required String patientId,
    required String destination,
    String? note,
  }) async {
    await _c.rpc(
      'medico_discharge_patient',
      params: {
        'p_patient_id': patientId,
        'p_destination': destination,
        'p_note': note?.trim(),
      },
    );
  }

  /// Alta registrada del paciente, o null si no tiene
  Future<MedicoDischargeInfo?> fetchDischarge(String patientId) async {
    final row = await _c
        .from('patient_discharges')
        .select(
          'destination, note, created_at, by:profiles!discharged_by ( full_name )',
        )
        .eq('patient_id', patientId)
        .maybeSingle();
    if (row == null) return null;
    return MedicoDischargeInfo.fromRow(Map<String, dynamic>.from(row));
  }

  Future<void> receivePatient({required String patientId}) async {
    final updated = await _c
        .from('patients')
        .update({'status': 'recibido'})
        .eq('id', patientId)
        .eq('status', 'trasladando')
        .select('id')
        .maybeSingle();
    if (updated == null) {
      throw Exception('El paciente ya no se encuentra en traslado');
    }
  }

  Future<void> cancelTransfer({
    required String patientId,
    required String reason,
  }) async {
    await _c.rpc(
      'medico_cancel_patient_transfer',
      params: {'p_patient_id': patientId, 'p_reason': reason.trim()},
    );
  }

  Future<Map<String, dynamic>> fetchVitalSigns(String patientId) async {
    final row = await _c
        .from('patients')
        .select('vital_signs')
        .eq('id', patientId)
        .eq('is_deleted', false)
        .maybeSingle();
    if (row == null) return {};
    final raw = row['vital_signs'];
    if (raw is Map<String, dynamic>) {
      return Map<String, dynamic>.from(raw);
    }
    return {};
  }

  /// Obtiene el historial de triage y los cambios de estado del paciente
  Future<List<PatientTriageHistoryEntry>> fetchTriageHistory(
    String patientId,
  ) async {
    final rows = await _c
        .from('patient_state_history')
        .select(
          'id, patient_id, old_triage_color, new_triage_color, old_status, new_status, actor_role, changed_fields, created_at',
        )
        .eq('patient_id', patientId)
        .order('created_at', ascending: false);

    final list = rows as List<dynamic>;
    return [for (final r in list) _mapHistoryRow(r as Map<String, dynamic>)];
  }

  static PatientTriageHistoryEntry _mapHistoryRow(Map<String, dynamic> row) {
    final oldColorRaw = row['old_triage_color'] as String?;
    final newColorRaw = row['new_triage_color'] as String? ?? 'amarillo';
    final changedFieldsRaw = row['changed_fields'] as List<dynamic>? ?? [];
    final createdAtRaw = row['created_at'] as String?;
    final dt = createdAtRaw != null
        ? (DateTime.tryParse(createdAtRaw) ?? DateTime.now())
        : DateTime.now();

    return PatientTriageHistoryEntry(
      id: row['id'] as String? ?? '',
      patientId: row['patient_id'] as String? ?? '',
      oldTriageColor: _parseMedicoTriageColor(oldColorRaw),
      newTriageColor:
          _parseMedicoTriageColor(newColorRaw) ?? MedicoTriageCategory.amarillo,
      oldStatus: row['old_status'] as String?,
      newStatus: row['new_status'] as String? ?? 'en_espera',
      actorRole: row['actor_role'] as String?,
      changedFields: [for (final f in changedFieldsRaw) f.toString()],
      changedAt: dt,
    );
  }

  static MedicoTriageCategory? _parseMedicoTriageColor(String? raw) {
    if (raw == null) return null;
    switch (raw.toLowerCase().trim()) {
      case 'rojo':
        return MedicoTriageCategory.rojo;
      case 'naranja':
        return MedicoTriageCategory.naranja;
      case 'amarillo':
        return MedicoTriageCategory.amarillo;
      case 'verde':
        return MedicoTriageCategory.verde;
      case 'azul':
        return MedicoTriageCategory.azul;
      default:
        return null;
    }
  }

  /// Registra un ingreso al hospital sin traslado quedando en estado recibido
  /// Registra a un paciente que llegó por su cuenta (sin traslado) como
  /// `recibido` en el hospital del médico y genera su código de consulta.
  /// Todo ocurre en una sola transacción (RPC `medico_register_walk_in_patient`).
  Future<({String patientId, String consultationCode})> registerWalkInPatient({
    required String triageColor,
    required String displayName,
    required Map<String, dynamic> demographics,
    Map<String, dynamic>? vitalSigns,
    String? reasonForVisit,
  }) async {
    if (_c.auth.currentUser == null) {
      throw Exception('La sesión no es válida o ha expirado');
    }

    final result = await _c.rpc(
      'medico_register_walk_in_patient',
      params: {
        'p_display_name': displayName.trim(),
        'p_triage_color': triageColor,
        'p_demographics': demographics,
        'p_vital_signs': (vitalSigns == null || vitalSigns.isEmpty)
            ? null
            : vitalSigns,
        'p_descriptive_notes': reasonForVisit?.trim(),
      },
    );

    final m = Map<String, dynamic>.from(result as Map);
    return (
      patientId: m['patient_id'] as String,
      consultationCode: m['consultation_code'] as String,
    );
  }

  Future<List<MedicoNotificationItem>> fetchMedicoNotifications() async {
    final uid = _c.auth.currentUser?.id;
    if (uid == null) return [];

    final rows = await _c
        .from('medico_notifications')
        .select()
        .eq('recipient_id', uid)
        .order('created_at', ascending: false)
        .limit(100);

    final list = rows as List<dynamic>;
    return list
        .map((e) => MedicoNotificationItem.fromRow(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> markMedicoNotificationRead(String notificationId) async {
    final uid = _c.auth.currentUser?.id;
    if (uid == null) throw Exception('La sesión no es válida o ha expirado');
    await _c
        .from('medico_notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', notificationId)
        .eq('recipient_id', uid);
  }

  MedicoPatientCardData _mapRow(Map<String, dynamic> row, {int? number}) {
    final id = row['id'] as String;
    final triageRaw = row['triage_color'] as String? ?? 'amarillo';
    final statusRaw = row['status'] as String? ?? 'en_espera';
    final createdAt = row['created_at'] as String?;
    final location = row['location'];
    final folio = row['regulation_folio'] as String?;
    final notes = row['descriptive_notes'] as String?;
    final etaAt = row['estimated_arrival_at'] as String?;
    final unit = row['ambulancias_unidades'];
    final displayNameRaw = (row['display_name'] as String?)?.trim();

    final displayName = (displayNameRaw != null && displayNameRaw.isNotEmpty)
        ? displayNameRaw
        : (folio != null && folio.isNotEmpty)
        ? folio
        : (notes != null && notes.isNotEmpty)
        ? notes.split('\n').first
        : 'Paciente sin identificar';

    final dt = createdAt != null
        ? DateTime.tryParse(createdAt)?.toLocal()
        : null;
    final incidentId = row['incident_id'] as String?;
    final dateStr = dt != null ? _fmt(dt) : '—';

    final coords = _coordsFromLocation(location);
    final eta = _fmtEta(etaAt);

    String unitLabel = 'Unidad no registrada';
    if (unit is Map<String, dynamic>) {
      final ne = unit['numero_economico'] as String?;
      if (ne != null && ne.isNotEmpty) {
        unitLabel = 'Unidad: $ne';
      }
    }

    final shortId = id.length >= 6
        ? id.substring(0, 6).toUpperCase()
        : id.toUpperCase();
    return MedicoPatientCardData(
      patientRecordId: id,
      id: 'PAC-$shortId',
      number: number ?? 1,
      triageCategory: _triageFromDb(triageRaw),
      name: displayName,
      dateStr: dateStr,
      coordinates: coords,
      eta: eta,
      ambulanceUnit: unitLabel,
      status: _lifecycleFromDb(statusRaw),
      incidentId: (incidentId != null && incidentId.isNotEmpty)
          ? incidentId
          : null,
      createdAt: dt,
      footerNote: null,
    );
  }

  static PatientStatus _lifecycleFromDb(String raw) {
    switch (raw) {
      case 'en_espera':
        return PatientStatus.enEspera;
      case 'trasladando':
        return PatientStatus.trasladando;
      case 'recibido':
        return PatientStatus.recibido;
      case 'alta_medica':
        return PatientStatus.alta;
      default:
        return PatientStatus.enEspera;
    }
  }

  static TriageCategory _triageFromDb(String raw) {
    switch (raw) {
      case 'rojo':
        return TriageCategory.rojo;
      case 'naranja':
        return TriageCategory.naranja;
      case 'amarillo':
        return TriageCategory.amarillo;
      case 'verde':
        return TriageCategory.verde;
      case 'azul':
        return TriageCategory.azul;
      case 'negro':
        return TriageCategory.negro;
      default:
        return TriageCategory.amarillo;
    }
  }

  static String _fmt(DateTime d) {
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    final hh = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    final ss = d.second.toString().padLeft(2, '0');
    return '$dd/$mm/${d.year} $hh:$min:$ss';
  }

  static String _coordsFromLocation(dynamic location) =>
      GeoLocationParser.formatForDisplay(location);

  static String _fmtEta(String? iso) {
    if (iso == null) return '—';
    final t = DateTime.tryParse(iso);
    if (t == null) return '—';
    final now = DateTime.now();
    final diff = t.difference(now);
    if (diff.inMinutes.abs() > 24 * 60) return 'ETA ${_fmt(t)}';
    if (diff.inMinutes >= 0) {
      return 'A ${diff.inMinutes} min…';
    }
    return '—';
  }
}
