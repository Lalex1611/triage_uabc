import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/constants/admin_ambulance_catalog.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_ambulance_form.dart';
import 'package:sistema_triage/features/medico/domain/entities/patient_review/medico_incoming_review.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

class _FakeRepository extends AdminRepository {
  _FakeRepository() : super(client: null);

  Map<String, Object?>? saved;

  /// Si está puesto, el guardado espera a que se complete (formulario ocupado)
  Completer<void>? gate;

  @override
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
    saved = {
      'id': id,
      'numero': numeroEconomico,
      'type': unitType,
      'plates': plates,
      'equipment': equipment,
      'responsible': responsibleId,
      'members': memberIds,
    };
    await gate?.future;
    return id ?? 'nueva';
  }
}

const _users = [
  AdminUser(
    id: 'p1',
    email: 'luis@triage.test',
    fullName: 'Luis Hernández',
    roleValue: 'paramedico',
    isActive: true,
    ambulanceUnitId: 'u2',
    ambulanceUnitLabel: 'CRT-102',
  ),
  AdminUser(
    id: 'p2',
    email: 'ana@triage.test',
    fullName: 'Ana Castillo',
    roleValue: 'paramedico',
    isActive: true,
  ),
  AdminUser(
    id: 'm1',
    email: 'medico@triage.test',
    fullName: 'Dra. Médica',
    roleValue: 'medico',
    isActive: true,
  ),
];

const _unit = AdminAmbulanceUnit(
  id: 'u1',
  numeroEconomico: 'CRT-101',
  isActive: true,
  unitType: 'Unidad de Bomberos',
  plates: 'BC-1',
  equipment: ['DEA', 'Equipo viejo'],
  responsibleId: 'p3',
  responsibleName: 'Pedro Responsable',
  members: [
    AdminUnitMember(
      id: 'p3',
      fullName: 'Pedro Responsable',
      email: 'pedro@triage.test',
      isActive: true,
    ),
    AdminUnitMember(
      id: 'p4',
      fullName: 'Rosa Apoyo',
      email: 'rosa@triage.test',
      isActive: true,
    ),
  ],
);

Future<_FakeRepository> _pump(
  WidgetTester tester, {
  AdminAmbulanceUnit? unit,
}) async {
  tester.view.physicalSize = const Size(600, 3600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeRepository();
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: const [TriageRoleTheme.admin]),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showAdminAmbulanceForm(
                context,
                repository: repo,
                users: _users,
                units: const [_unit],
                unit: unit,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return repo;
}

Finder _field(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w is TriageField || w is TriageSelectField,
  ),
);

Future<void> _choose(WidgetTester tester, String field, String option) async {
  await tester.ensureVisible(_field(field));
  await tester.tap(
    find.descendant(of: _field(field), matching: find.byType(InputDecorator)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('crea una unidad con placas, tipo «Otra», equipo y personal', (
    tester,
  ) async {
    final repo = await _pump(tester);

    await tester.enterText(
      find.descendant(
        of: _field('Número de unidad'),
        matching: find.byType(TextField),
      ),
      'CRT-200',
    );
    await tester.enterText(
      find.descendant(of: _field('Placas'), matching: find.byType(TextField)),
      'bc-200-x',
    );
    await _choose(tester, 'Tipo de unidad', 'Otra');
    // «Otra» pide escribir el tipo
    await _tap(tester, 'Crear unidad');
    expect(find.text('Escribe el tipo de unidad'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: _field('Especifica el tipo'),
        matching: find.byType(TextField),
      ),
      'Unidad de bomberos',
    );

    await _tap(tester, 'Ventilador mecánico');
    await _tap(tester, 'Oxígeno portátil');

    // Solo se ofrecen paramédicos activos, con su unidad actual
    await _tap(tester, 'Agregar');
    expect(find.text('Dra. Médica'), findsNothing);
    expect(find.text('Ahora en CRT-102'), findsOneWidget);
    await _tap(tester, 'Luis Hernández');
    expect(find.text('Personal de la unidad · 1'), findsOneWidget);

    await _choose(tester, 'Responsable de la unidad', 'Luis Hernández');
    await _tap(tester, 'Crear unidad');

    expect(repo.saved, {
      'id': null,
      'numero': 'CRT-200',
      'type': 'Unidad de bomberos',
      'plates': 'bc-200-x',
      'equipment': ['Oxígeno portátil', 'Ventilador mecánico'],
      'responsible': 'p1',
      'members': ['p1'],
    });
  });

  testWidgets('al editar muestra el personal, permite quitarlo y vaciar', (
    tester,
  ) async {
    final repo = await _pump(tester, unit: _unit);

    // Tipo fuera del catálogo: «Otra» con el texto guardado
    expect(find.text('Unidad de Bomberos'), findsWidgets);
    expect(find.text('Equipo viejo'), findsOneWidget);
    expect(find.text('Personal de la unidad · 2'), findsOneWidget);
    expect(find.textContaining('Responsable · pedro@'), findsOneWidget);

    // Quitar al responsable lo deja sin responsable
    await tester.ensureVisible(find.byTooltip('Quitar de la unidad').first);
    await tester.tap(find.byTooltip('Quitar de la unidad').first);
    await tester.pumpAndSettle();
    expect(find.text('Personal de la unidad · 1'), findsOneWidget);
    expect(
      find.text('Los cambios de personal se aplican al guardar.'),
      findsOneWidget,
    );

    await _tap(tester, 'Vaciar unidad');
    await _tap(tester, 'Vaciar unidad');
    expect(find.text('Sin paramédicos asignados.'), findsOneWidget);

    await _tap(tester, 'Guardar cambios');
    expect(repo.saved!['members'], isEmpty);
    expect(repo.saved!['responsible'], isNull);
    expect(repo.saved!['type'], 'Unidad de Bomberos');
    expect(repo.saved!['equipment'], ['DEA', 'Equipo viejo']);
  });

  testWidgets('sin cambios de personal no envía la lista', (tester) async {
    final repo = await _pump(tester, unit: _unit);
    await _tap(tester, 'Guardar cambios');
    expect(repo.saved!['members'], isNull);
    expect(repo.saved!['responsible'], 'p3');
  });

  testWidgets('mientras guarda, «Agregar» y «Vaciar unidad» no abren nada', (
    tester,
  ) async {
    final repo = await _pump(tester, unit: _unit);
    repo.gate = Completer<void>();
    await tester.ensureVisible(find.text('Guardar cambios'));
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();

    await tester.ensureVisible(find.text('Agregar'));
    await tester.tap(find.text('Agregar'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Agregar paramédico'), findsNothing);

    await tester.ensureVisible(find.text('Vaciar unidad'));
    await tester.tap(find.text('Vaciar unidad'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('¿Vaciar la unidad?'), findsNothing);

    repo.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AdminAmbulanceForm), findsNothing);
    expect(repo.saved!['members'], isNull);
  });

  testWidgets('un responsable inactivo no se muestra ni se envía', (
    tester,
  ) async {
    const unit = AdminAmbulanceUnit(
      id: 'u1',
      numeroEconomico: 'CRT-101',
      isActive: true,
      responsibleId: 'p3',
      responsibleName: 'Pedro Responsable',
      members: [
        AdminUnitMember(
          id: 'p3',
          fullName: 'Pedro Responsable',
          email: 'pedro@triage.test',
          isActive: false,
        ),
      ],
    );
    final repo = await _pump(tester, unit: unit);
    expect(find.text('Sin responsable'), findsOneWidget);
    await _tap(tester, 'Guardar cambios');
    expect(repo.saved!['responsible'], isNull);
  });

  test('catálogo de tipos', () {
    expect(
      AdminAmbulanceCatalog.optionFor('urgencias básicas'),
      'Urgencias básicas',
    );
    expect(AdminAmbulanceCatalog.optionFor('Bomberos'), 'Otra');
    expect(AdminAmbulanceCatalog.optionFor(null), isNull);
  });

  test(
    'el médico ve al paramédico que hizo el traslado, no al que registró',
    () {
      final row = {
        'id': 'pac-1',
        'triage_color': 'rojo',
        'creator': {'full_name': 'Luis Hernández'},
      };
      expect(
        MedicoIncomingReview.fromRow(
          row,
          transferredBy: 'Alan Paramédico',
        ).paramedicName,
        'Alan Paramédico',
      );
      // Sin historial de traslado se conserva el comportamiento anterior
      expect(MedicoIncomingReview.fromRow(row).paramedicName, 'Luis Hernández');
    },
  );
}
