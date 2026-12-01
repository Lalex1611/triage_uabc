import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sistema_triage/shared/domain/hospital_reception_kind.dart';

void main() {
  late List<http.Request> requests;
  late Object? Function(String rpc) reply;

  AdminRepository repository() {
    final client = MockClient((request) async {
      requests.add(request);
      final rpc = request.url.pathSegments.last;
      final body = reply(rpc);
      if (body is http.Response) {
        return http.Response(
          body.body,
          body.statusCode,
          headers: body.headers,
          request: request,
        );
      }
      return http.Response(
        jsonEncode(body),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    });
    return AdminRepository(
      client: SupabaseClient(
        'https://example.test',
        'clave-ficticia',
        httpClient: client,
      ),
    );
  }

  Map<String, dynamic> bodyOf(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  setUp(() {
    requests = [];
    reply = (_) => null;
  });

  test('lista usuarios desde admin_list_users', () async {
    reply = (_) => [
      {
        'id': 'u1',
        'email': 'medico1@triage.test',
        'full_name': 'Dra. Sofía Ramírez',
        'role': 'medico',
        'hospital_id': 'h1',
        'hospital_name': 'Hospital General',
        'ambulance_unit_id': null,
        'ambulance_unit_label': null,
        'is_active': true,
        'last_sign_in_at': '2026-11-30T10:00:00Z',
      },
    ];

    final users = await repository().fetchUsers();

    expect(requests.single.url.path, '/rest/v1/rpc/admin_list_users');
    expect(users.single.role, AdminAssignableRole.medico);
    expect(users.single.assignmentLabel, 'Médico · Hospital General');
    expect(users.single.lastSignInAt, isNotNull);
  });

  test('al crear un médico solo envía el hospital, no la unidad', () async {
    reply = (_) => 'nuevo-id';

    final id = await repository().createUser(
      email: '  nuevo@triage.test ',
      password: 'Clave1234',
      fullName: ' Dr. Nuevo ',
      role: AdminAssignableRole.medico,
      hospitalId: 'h1',
      ambulanceUnitId: 'u-que-no-aplica',
    );

    expect(id, 'nuevo-id');
    expect(requests.single.url.path, '/rest/v1/rpc/admin_create_user');
    expect(bodyOf(requests.single), {
      'p_email': 'nuevo@triage.test',
      'p_password': 'Clave1234',
      'p_full_name': 'Dr. Nuevo',
      'p_role': 'medico',
      'p_hospital_id': 'h1',
      'p_ambulance_unit_id': null,
    });
  });

  test('al editar un paramédico solo envía la unidad', () async {
    reply = (_) => null;

    await repository().updateUser(
      userId: 'u1',
      fullName: 'Luis',
      role: AdminAssignableRole.paramedico,
      isActive: false,
      hospitalId: 'h-que-no-aplica',
      ambulanceUnitId: 'a1',
    );

    expect(bodyOf(requests.single), {
      'p_user_id': 'u1',
      'p_full_name': 'Luis',
      'p_role': 'paramedico',
      'p_hospital_id': null,
      'p_ambulance_unit_id': 'a1',
      'p_is_active': false,
    });
  });

  test('guarda un hospital con coordenadas y seguros', () async {
    reply = (_) => 'h9';

    await repository().saveHospital(
      name: 'Hospital Nuevo',
      isActive: true,
      kind: HospitalReceptionKind.consultaGeneral,
      isPublic: false,
      acceptedInsurance: const ['IMSS', 'GNP'],
      latitude: 32.5,
      longitude: -117,
    );

    final body = bodyOf(requests.single);
    expect(requests.single.url.path, '/rest/v1/rpc/admin_save_hospital');
    expect(body['p_id'], isNull);
    expect(body['p_center_kind'], 'consulta_regular');
    expect(body['p_is_public'], false);
    expect(body['p_accepted_insurance'], ['IMSS', 'GNP']);
    expect(body['p_latitude'], 32.5);
    expect(body['p_longitude'], -117);
  });

  test('muestra el mensaje en español que levanta la RPC', () async {
    reply = (_) => http.Response(
      jsonEncode({
        'code': '23505',
        'message': 'Ya existe una cuenta con ese correo',
      }),
      409,
      headers: {'content-type': 'application/json'},
    );

    Object? error;
    try {
      await repository().createUser(
        email: 'x@triage.test',
        password: 'Clave1234',
        fullName: 'X',
        role: AdminAssignableRole.admin,
      );
    } catch (e) {
      error = e;
    }

    expect(error, isA<PostgrestException>());
    expect(
      AdminRepository.errorMessage(error!),
      'Ya existe una cuenta con ese correo',
    );
  });

  test('avisa si falta la migración del panel', () {
    expect(
      AdminRepository.errorMessage(
        const PostgrestException(message: 'not found', code: 'PGRST202'),
      ),
      contains('migración'),
    );
  });
}
