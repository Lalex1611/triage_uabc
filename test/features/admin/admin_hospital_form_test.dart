import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/constants/admin_insurance_catalog.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_hospital_form.dart';
import 'package:sistema_triage/features/medico/domain/entities/profile/medico_profile_summary.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';

class _FakeRepository extends AdminRepository {
  _FakeRepository() : super(client: null);

  Map<String, Object?>? saved;

  /// Lo que devolvió la ruta del formulario al cerrarse
  Object? popResult;

  /// Si está puesto, el guardado espera a que se complete (formulario ocupado)
  Completer<void>? gate;

  /// Veces que se abrió el mapa
  int pickCalls = 0;

  @override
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
    saved = {
      'id': id,
      'name': name,
      'kind': kind,
      'insurance': acceptedInsurance,
      'lat': latitude,
      'lng': longitude,
    };
    await gate?.future;
    return id ?? 'nuevo';
  }
}

Future<_FakeRepository> _pump(
  WidgetTester tester, {
  AdminHospital? hospital,
  ({double lat, double lng})? pickResult,
}) async {
  tester.view.physicalSize = const Size(600, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _FakeRepository();
  // El formulario se abre encima de un inicio que se queda, como la hoja real
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(extensions: const [TriageRoleTheme.admin]),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                repo.popResult = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      body: SingleChildScrollView(
                        child: AdminHospitalForm(
                          repository: repo,
                          hospital: hospital,
                          pickLocation: (_, _, _) async {
                            repo.pickCalls++;
                            return pickResult;
                          },
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Inicio'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Inicio'));
  await tester.pumpAndSettle();
  return repo;
}

/// Tras guardar, solo se cierra la ruta del formulario y devuelve `true`
void _expectClosedOverHome(_FakeRepository repo) {
  expect(find.byType(AdminHospitalForm), findsNothing);
  expect(find.text('Inicio'), findsOneWidget);
  expect(repo.popResult, isTrue);
}

const _withLocation = AdminHospital(
  id: 'h1',
  name: 'Hospital Ángeles',
  isActive: true,
  latitude: 32.5,
  longitude: -117,
);

void main() {
  testWidgets('los seguros se eligen con casillas y la ubicación en el mapa', (
    tester,
  ) async {
    final repo = await _pump(tester, pickResult: (lat: 32.53, lng: -117.01));

    expect(find.text('Sin ubicación'), findsOneWidget);
    await tester.tap(find.text('Sin ubicación'));
    await tester.pumpAndSettle();
    expect(find.text('Ubicación guardada'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Hospital Nuevo');
    // Se marcan en desorden; se guardan en el orden del catálogo
    await tester.tap(find.text('GNP'));
    await tester.tap(find.text('IMSS'));
    await tester.tap(find.text('AXA'));
    await tester.tap(find.text('AXA'));
    await tester.pump();

    await tester.tap(find.text('Crear hospital'));
    await tester.pumpAndSettle();

    _expectClosedOverHome(repo);
    expect(repo.saved, {
      'id': null,
      'name': 'Hospital Nuevo',
      'kind': HospitalReceptionKind.urgencias,
      'insurance': ['IMSS', 'GNP'],
      'lat': 32.53,
      'lng': -117.01,
    });
  });

  testWidgets('al editar conserva los seguros capturados fuera del catálogo', (
    tester,
  ) async {
    final repo = await _pump(
      tester,
      hospital: const AdminHospital(
        id: 'h1',
        name: 'Hospital Ángeles',
        isActive: true,
        kind: HospitalReceptionKind.pediatria,
        acceptedInsurance: ['gnp', 'Seguro Antiguo'],
        latitude: 32.5,
        longitude: -117,
      ),
    );

    expect(find.text('Pediatría'), findsOneWidget);
    expect(find.text('Seguro Antiguo'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('GNP')),
      isSemantics(isChecked: true, hasCheckedState: true),
    );

    // Quitar la ubicación la deja vacía al guardar
    await tester.tap(find.text('Quitar ubicación'));
    await tester.pump();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    _expectClosedOverHome(repo);
    expect(repo.saved!['insurance'], ['GNP', 'Seguro Antiguo']);
    expect(repo.saved!['lat'], isNull);
    expect(repo.saved!['kind'], HospitalReceptionKind.pediatria);
  });

  testWidgets('al editar un hospital sin tipo lo guarda sin tipo', (
    tester,
  ) async {
    final repo = await _pump(
      tester,
      hospital: const AdminHospital(
        id: 'h2',
        name: 'Clínica sin tipo',
        isActive: true,
      ),
    );

    expect(find.text('Sin especificar'), findsWidgets);
    await tester.tap(find.text('Guardar cambios'));
    await tester.pumpAndSettle();

    _expectClosedOverHome(repo);
    expect(repo.saved!['kind'], isNull);
  });

  testWidgets('mientras guarda, la ubicación no se puede elegir ni quitar', (
    tester,
  ) async {
    final repo = await _pump(
      tester,
      hospital: _withLocation,
      pickResult: (lat: 1, lng: 1),
    );
    expect(find.text('Quitar ubicación'), findsOneWidget);

    repo.gate = Completer<void>();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();

    expect(find.text('Quitar ubicación'), findsNothing);
    await tester.tap(find.text('Ubicación guardada'));
    await tester.pump();
    expect(repo.pickCalls, 0);

    repo.gate!.complete();
    await tester.pumpAndSettle();
    _expectClosedOverHome(repo);
    expect(repo.saved!['lat'], 32.5);
  });

  testWidgets('si al terminar de guardar hay otra ruta encima, solo se cierra '
      'el formulario', (tester) async {
    final repo = await _pump(tester, hospital: _withLocation);

    repo.gate = Completer<void>();
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump();

    // Otra ruta (p. ej. el mapa) queda encima del formulario mientras guarda
    unawaited(
      Navigator.of(tester.element(find.byType(AdminHospitalForm))).push(
        MaterialPageRoute<Object?>(
          builder: (_) => const Scaffold(body: Text('Mapa encima')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    repo.gate!.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // La ruta de encima sigue y no recibió el resultado; el formulario se quitó
    expect(find.text('Mapa encima'), findsOneWidget);
    expect(find.byType(AdminHospitalForm, skipOffstage: false), findsNothing);
    expect(repo.popResult, isTrue);

    Navigator.of(tester.element(find.text('Mapa encima'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Inicio'), findsOneWidget);
  });

  testWidgets('las casillas se marcan con el lector de pantalla', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await tester.enterText(find.byType(TextField).first, 'Hospital Nuevo');

    tester.semantics.tap(find.semantics.byLabel('IMSS'));
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('IMSS')),
      isSemantics(isChecked: true, hasCheckedState: true, hasTapAction: true),
    );

    await tester.tap(find.text('Crear hospital'));
    await tester.pumpAndSettle();
    expect(repo.saved!['insurance'], ['IMSS']);
  });

  test('tipos de recepción y su etiqueta en el encabezado del médico', () {
    expect(
      HospitalReceptionKind.fromDb('consulta_regular'),
      HospitalReceptionKind.consultaGeneral,
    );
    expect(
      MedicoProfileSummary.areaLabelOf('consulta_regular'),
      'Consulta general',
    );
    expect(MedicoProfileSummary.areaLabelOf('quemados'), 'Unidad de quemados');
    expect(MedicoProfileSummary.areaLabelOf('desconocido'), isNull);
  });

  test('catálogo de seguros', () {
    expect(AdminInsuranceCatalog.canonical(' imss '), 'IMSS');
    expect(AdminInsuranceCatalog.extras(['IMSS', 'Otro Seguro']), [
      'Otro Seguro',
    ]);
  });
}
