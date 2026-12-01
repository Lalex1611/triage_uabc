import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/presentation/admin_home_page.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAdminRepository extends AdminRepository {
  _FakeAdminRepository() : super(client: null);

  final users = <AdminUser>[
    const AdminUser(
      id: 'admin-1',
      email: 'admin@triage.test',
      fullName: 'Admin Triage',
      roleValue: 'admin',
      isActive: true,
      isSuperAdmin: true,
    ),
    const AdminUser(
      id: 'admin-2',
      email: 'admin2@triage.test',
      fullName: 'Admin Normal',
      roleValue: 'admin',
      isActive: true,
    ),
    const AdminUser(
      id: 'par-0',
      email: 'baja@triage.test',
      fullName: 'Paramédico Dado de Baja',
      roleValue: 'paramedico',
      isActive: false,
    ),
    const AdminUser(
      id: 'med-1',
      email: 'medico1@triage.test',
      fullName: 'Dra. Sofía Ramírez',
      roleValue: 'medico',
      isActive: true,
      hospitalId: 'h1',
      hospitalName: 'Hospital General',
    ),
  ];
  final created = <Map<String, Object?>>[];
  final updated = <Map<String, Object?>>[];
  Object? createError;

  @override
  Future<void> updateUser({
    required String userId,
    required String fullName,
    required AdminAssignableRole role,
    required bool isActive,
    String? hospitalId,
    String? ambulanceUnitId,
  }) async {
    updated.add({
      'userId': userId,
      'role': role,
      'isActive': isActive,
      'hospitalId': hospitalId,
      'ambulanceUnitId': ambulanceUnitId,
    });
  }

  @override
  Future<List<AdminUser>> fetchUsers() async => List.of(users);

  @override
  Future<List<AdminHospital>> fetchHospitals() async => const [
    AdminHospital(id: 'h1', name: 'Hospital General', isActive: true),
    AdminHospital(id: 'h2', name: 'Hospital Cerrado', isActive: false),
  ];

  @override
  Future<List<AdminAmbulanceUnit>> fetchAmbulanceUnits() async => const [
    AdminAmbulanceUnit(id: 'a1', numeroEconomico: 'CRT-101', isActive: true),
  ];

  @override
  Future<String> createUser({
    required String email,
    required String password,
    required String fullName,
    required AdminAssignableRole role,
    String? hospitalId,
    String? ambulanceUnitId,
  }) async {
    final error = createError;
    if (error != null) throw error;
    created.add({
      'email': email,
      'password': password,
      'fullName': fullName,
      'role': role,
      'hospitalId': hospitalId,
      'ambulanceUnitId': ambulanceUnitId,
    });
    users.add(
      AdminUser(
        id: 'nuevo',
        email: email,
        fullName: fullName,
        roleValue: role.dbValue,
        isActive: true,
      ),
    );
    return 'nuevo';
  }
}

/// Cada `fetchUsers` queda pendiente hasta que la prueba lo completa
class _GatedUsersRepository extends _FakeAdminRepository {
  final pending = <Completer<List<AdminUser>>>[];

  @override
  Future<List<AdminUser>> fetchUsers() {
    final c = Completer<List<AdminUser>>();
    pending.add(c);
    return c.future;
  }
}

Future<T> _pumpPage<T extends _FakeAdminRepository>(
  WidgetTester tester, {
  String currentUserId = 'admin-1',
  T? repository,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = repository ?? _FakeAdminRepository() as T;
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: const [TriageRoleTheme.admin]),
      home: AdminHomePage(repository: repo, currentUserId: currentUserId),
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return repo;
}

AdminUser _user(String id, String name) => AdminUser(
  id: id,
  email: '$id@triage.test',
  fullName: name,
  roleValue: 'medico',
  isActive: true,
);

/// Campo del rediseño por su etiqueta visible (va fuera del `InputDecorator`)
Finder _field(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w is TriageField || w is TriageSelectField,
  ),
);

Future<void> _selectOption(
  WidgetTester tester,
  String field,
  String option,
) async {
  await tester.tap(
    find.descendant(of: _field(field), matching: find.byType(InputDecorator)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String text) =>
    tester.enterText(
      find.descendant(of: _field(label), matching: find.byType(TextField)),
      text,
    );

void main() {
  testWidgets('muestra el personal con contadores, la cuenta propia y busca', (
    tester,
  ) async {
    await _pumpPage(tester);

    expect(find.text('Personal · 4'), findsOneWidget);
    expect(find.text('Admin Triage (tú)'), findsOneWidget);
    // Píldora con el hospital del médico e insignia del rol
    expect(find.text('Hospital General'), findsOneWidget);
    expect(find.text('MÉDICO'), findsOneWidget);
    expect(find.text('Aún no inicia sesión'), findsNWidgets(4));

    await tester.enterText(find.byType(TextField).first, 'sofía');
    await tester.pumpAndSettle();
    expect(find.text('Personal · 1'), findsOneWidget);
    expect(find.text('Dra. Sofía Ramírez'), findsOneWidget);
  });

  testWidgets(
    'los contadores de la banda filtran y se desactivan al tocarlos',
    (tester) async {
      await _pumpPage(tester);

      // Contador "Inactivos" de la banda (el chip lleva la misma etiqueta)
      await tester.tap(find.bySemanticsLabel('1 Inactivos'));
      await tester.pumpAndSettle();
      expect(find.text('Personal · 1'), findsOneWidget);
      expect(find.text('Paramédico Dado de Baja'), findsOneWidget);
      expect(find.text('INACTIVO'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('1 Inactivos'));
      await tester.pumpAndSettle();
      expect(find.text('Personal · 4'), findsOneWidget);

      await tester.tap(find.text('Médicos').last);
      await tester.pumpAndSettle();
      expect(find.text('Personal · 1'), findsOneWidget);
    },
  );

  testWidgets('barra inferior: hospitales y ambulancias', (tester) async {
    await _pumpPage(tester);

    await tester.tap(find.text('Hospitales'));
    await tester.pumpAndSettle();
    expect(find.text('Hospitales · 2'), findsOneWidget);
    expect(find.text('Hospital Cerrado'), findsOneWidget);
    expect(find.text('INACTIVO'), findsOneWidget);
    expect(find.text('+ Nuevo hospital'), findsOneWidget);

    await tester.tap(find.text('Ambulancias'));
    await tester.pumpAndSettle();
    expect(find.text('CRT-101'), findsOneWidget);
    expect(find.text('Sin paramédicos activos'), findsOneWidget);
    expect(find.text('+ Nueva unidad'), findsOneWidget);
  });

  testWidgets('crea un médico con hospital y contraseña generada', (
    tester,
  ) async {
    final repo = await _pumpPage(tester);

    await tester.tap(find.text('+ Nuevo usuario'));
    await tester.pumpAndSettle();

    // Sin datos no se envía
    await tester.ensureVisible(find.text('Crear usuario'));
    await tester.tap(find.text('Crear usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre completo'), findsOneWidget);
    expect(find.text('Un médico necesita un hospital'), findsOneWidget);
    expect(repo.created, isEmpty);

    // Solo se ofrecen hospitales activos
    await tester.ensureVisible(_field('Hospital donde trabaja'));
    await tester.tap(
      find.descendant(
        of: _field('Hospital donde trabaja'),
        matching: find.byType(InputDecorator),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Hospital Cerrado'), findsNothing);
    await tester.tap(find.text('Hospital General').last);
    await tester.pumpAndSettle();

    await _enter(tester, 'Nombre completo', 'Dr. Nuevo');
    await _enter(tester, 'Correo electrónico', 'nuevo@triage.test');
    await tester.ensureVisible(find.text('Generar contraseña'));
    await tester.tap(find.text('Generar contraseña'));
    await tester.pumpAndSettle();
    expect(
      find.text('Contraseña generada · compártela con la persona'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Crear usuario'));
    await tester.tap(find.text('Crear usuario'));
    await tester.pumpAndSettle();

    final created = repo.created.single;
    expect(created['email'], 'nuevo@triage.test');
    expect(created['fullName'], 'Dr. Nuevo');
    expect(created['role'], AdminAssignableRole.medico);
    expect(created['hospitalId'], 'h1');
    expect(created['ambulanceUnitId'], isNull);
    expect(created['password'], hasLength(10));
    expect(find.text('Usuario creado'), findsOneWidget);
    expect(find.text('Personal · 5'), findsOneWidget);
  });

  testWidgets('si se edita la contraseña generada, la tarjeta desaparece', (
    tester,
  ) async {
    await _pumpPage(tester);
    await tester.tap(find.text('+ Nuevo usuario'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Generar contraseña'));
    await tester.tap(find.text('Generar contraseña'));
    await tester.pumpAndSettle();
    const card = 'Contraseña generada · compártela con la persona';
    expect(find.text(card), findsOneWidget);

    await _enter(tester, 'Contraseña inicial', 'OtraClave123');
    await tester.pump();
    expect(find.text(card), findsNothing);
  });

  testWidgets('los contadores filtran con el lector de pantalla', (
    tester,
  ) async {
    await _pumpPage<_FakeAdminRepository>(tester);
    expect(find.text('Dra. Sofía Ramírez'), findsOneWidget);

    tester.semantics.tap(find.semantics.byLabel('1 Inactivos'));
    await tester.pumpAndSettle();

    expect(find.text('Paramédico Dado de Baja'), findsOneWidget);
    expect(find.text('Dra. Sofía Ramírez'), findsNothing);
  });

  testWidgets(
    'una carga anterior que termina tarde no pisa a la más reciente',
    (tester) async {
      final repo = await _pumpPage(
        tester,
        repository: _GatedUsersRepository(),
        settle: false,
      );
      await tester.pump();
      expect(repo.pending, hasLength(1));

      // Se refresca mientras la primera carga sigue pendiente
      await tester.fling(
        find.byType(ListView).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(repo.pending, hasLength(2));

      repo.pending[1].complete([_user('nuevo', 'Lista reciente')]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      repo.pending[0].complete([_user('viejo', 'Lista vieja')]);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.text('Lista reciente'), findsOneWidget);
      expect(find.text('Lista vieja'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    },
  );

  testWidgets('el hospital inactivo del médico se muestra y se conserva', (
    tester,
  ) async {
    final repo = _FakeAdminRepository()
      ..users.add(
        const AdminUser(
          id: 'med-2',
          email: 'medico2@triage.test',
          fullName: 'Dr. Hospital Cerrado',
          roleValue: 'medico',
          isActive: true,
          hospitalId: 'h2',
          hospitalName: 'Hospital Cerrado',
        ),
      );
    await _pumpPage(tester, repository: repo);

    await tester.tap(find.text('Dr. Hospital Cerrado'));
    await tester.pumpAndSettle();
    expect(find.text('Hospital Cerrado (inactivo)'), findsOneWidget);

    await tester.ensureVisible(find.text('Guardar cambios'));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(repo.updated.single['userId'], 'med-2');
    expect(repo.updated.single['hospitalId'], 'h2');
  });

  testWidgets('un paramédico pide unidad y el error del servidor se muestra', (
    tester,
  ) async {
    (await _pumpPage(tester)).createError = const PostgrestException(
      message: 'Ya existe una cuenta con ese correo',
      code: '23505',
    );

    await tester.tap(find.text('+ Nuevo usuario'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paramédico').last);
    await tester.pumpAndSettle();
    expect(find.text('Unidad de ambulancia'), findsOneWidget);
    expect(find.text('Hospital donde trabaja'), findsNothing);
    await _selectOption(tester, 'Unidad de ambulancia', 'CRT-101');

    await _enter(tester, 'Nombre completo', 'Ana');
    await _enter(tester, 'Correo electrónico', 'medico1@triage.test');
    await _enter(tester, 'Contraseña inicial', 'Clave1234');
    await _enter(tester, 'Confirmar contraseña', 'Clave1234');
    await tester.ensureVisible(find.text('Crear usuario'));
    await tester.tap(find.text('Crear usuario'));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo guardar'), findsOneWidget);
    expect(find.text('Ya existe una cuenta con ese correo'), findsOneWidget);
    // La hoja sigue abierta con los datos
    expect(find.text('Nuevo usuario'), findsOneWidget);
  });

  testWidgets('el admin no puede desactivarse ni cambiarse el rol', (
    tester,
  ) async {
    await _pumpPage(tester);

    await tester.tap(find.text('Admin Triage (tú)'));
    await tester.pumpAndSettle();

    expect(find.text('Editar usuario'), findsOneWidget);
    expect(
      find.textContaining('Tu cuenta es la del super administrador'),
      findsOneWidget,
    );
    expect(find.text('No puedes desactivar tu propia cuenta'), findsOneWidget);

    // Tocar otro rol no lo cambia: el formulario sigue sin campo de hospital
    await tester.tap(find.text('Médico').last);
    await tester.pumpAndSettle();
    expect(find.text('Hospital donde trabaja'), findsNothing);
    expect(find.text('Cambiar contraseña'), findsOneWidget);
  });

  testWidgets('el super admin se ve protegido y puede crear administradores', (
    tester,
  ) async {
    await _pumpPage(tester);

    expect(find.text('Super administrador'), findsOneWidget);
    expect(find.text('SUPER ADMIN'), findsOneWidget);
    expect(find.text('Cuenta protegida del sistema'), findsOneWidget);

    await tester.tap(find.text('+ Nuevo usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('un admin normal no ve la opción Admin ni toca administradores', (
    tester,
  ) async {
    await _pumpPage(tester, currentUserId: 'admin-2');

    expect(find.text('Administración del sistema'), findsOneWidget);

    await tester.tap(find.text('Admin Triage'));
    await tester.pumpAndSettle();
    expect(
      find.text('La cuenta del super administrador está protegida.'),
      findsOneWidget,
    );
    expect(find.text('Editar usuario'), findsNothing);

    await tester.tap(find.text('+ Nuevo usuario'));
    await tester.pumpAndSettle();
    expect(find.text('Médico'), findsOneWidget);
    expect(find.text('Paramédico'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('un admin normal sí edita su propia cuenta', (tester) async {
    await _pumpPage(tester, currentUserId: 'admin-2');

    await tester.tap(find.text('Admin Normal (tú)'));
    await tester.pumpAndSettle();
    expect(find.text('Editar usuario'), findsOneWidget);
    expect(find.text('No puedes cambiar tu propio rol.'), findsOneWidget);
  });
}
