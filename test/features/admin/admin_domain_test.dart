import 'package:flutter_test/flutter_test.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/domain/services/admin_form_validators.dart';
import 'package:sistema_triage/features/auth/domain/user_role.dart';
import 'package:sistema_triage/shared/domain/hospital_reception_kind.dart';

void main() {
  group('AppUserRole', () {
    test('reconoce al administrador y lo manda al panel', () {
      expect(AppUserRole.fromDb('admin'), AppUserRole.admin);
      expect(AppUserRole.admin.homePath, '/admin');
    });
  });

  group('AdminFormValidators', () {
    test('correo', () {
      expect(AdminFormValidators.email(''), isNotNull);
      expect(AdminFormValidators.email('sin-arroba'), isNotNull);
      expect(AdminFormValidators.email('a@b'), isNotNull);
      expect(AdminFormValidators.email(' medico@triage.test '), isNull);
    });

    test('contraseña entre 8 y 72 caracteres', () {
      expect(AdminFormValidators.password('1234567'), isNotNull);
      expect(AdminFormValidators.password('12345678'), isNull);
      expect(AdminFormValidators.password('x' * 73), isNotNull);
      expect(AdminFormValidators.password('x' * 72), isNull);
      // 40 caracteres pero 80 bytes: bcrypt la truncaría
      expect(AdminFormValidators.password('ñ' * 40), isNotNull);
    });

    test('confirmación', () {
      final check = AdminFormValidators.confirmPassword(() => 'Clave1234');
      expect(check('Clave1234'), isNull);
      expect(check('otra'), isNotNull);
    });
  });

  group('entidades', () {
    test('usuario sin rol de personal', () {
      final user = AdminUser.fromJson({
        'id': 'u1',
        'email': 'ciudadano@correo.test',
        'full_name': null,
        'role': 'consulta_externa',
        'is_active': true,
      });
      expect(user.role, isNull);
      expect(user.displayName, 'ciudadano@correo.test');
      expect(user.assignmentLabel, 'Sin rol de personal');
    });

    test('paramédico sin unidad y búsqueda', () {
      final user = AdminUser.fromJson({
        'id': 'u2',
        'email': 'p@triage.test',
        'full_name': 'Ana Castillo',
        'role': 'paramedico',
        'is_active': true,
      });
      expect(user.assignmentLabel, 'Paramédico · sin unidad');
      expect(user.matches('castillo'), isTrue);
      expect(user.matches('paramédico'), isTrue);
      expect(user.matches('hospital'), isFalse);
    });

    test('hospital', () {
      final h = AdminHospital.fromJson({
        'id': 'h1',
        'name': 'Hospital General',
        'is_active': true,
        'is_public': true,
        'center_kind': 'urgencias',
        'accepted_insurance': ['IMSS'],
        'latitude': 32.5,
        'longitude': -117,
        'medico_count': 1,
      });
      expect(h.kind, HospitalReceptionKind.urgencias);
      expect(h.longitude, -117.0);
      expect(h.summary, 'Urgencias · Público · 1 médico');
    });

    test('unidad', () {
      final a = AdminAmbulanceUnit.fromJson({
        'id': 'a1',
        'numero_economico': 'CRT-101',
        'unit_type': 'Ambulancia',
        'is_active': true,
        'paramedic_count': 2,
      });
      expect(a.label, 'CRT-101 · Ambulancia');
      expect(a.summary, '2 paramédicos activos');
    });
  });

  group('permisos', () {
    const superAdmin = AdminUser(
      id: 's',
      email: 's@t.test',
      fullName: 'Super',
      roleValue: 'admin',
      isActive: true,
      isSuperAdmin: true,
    );
    const admin = AdminUser(
      id: 'a',
      email: 'a@t.test',
      fullName: 'Admin',
      roleValue: 'admin',
      isActive: true,
    );
    const medico = AdminUser(
      id: 'm',
      email: 'm@t.test',
      fullName: 'Médico',
      roleValue: 'medico',
      isActive: true,
    );

    test('el super admin solo se edita a sí mismo', () {
      expect(superAdmin.roleLabel, 'Super admin');
      expect(
        superAdmin.canBeManagedBy(actorId: 's', actorIsSuper: true),
        isTrue,
      );
      expect(
        superAdmin.canBeManagedBy(actorId: 'a', actorIsSuper: false),
        isFalse,
      );
    });

    test('a los administradores solo los gestiona el super admin', () {
      expect(admin.canBeManagedBy(actorId: 's', actorIsSuper: true), isTrue);
      expect(admin.canBeManagedBy(actorId: 'x', actorIsSuper: false), isFalse);
      expect(admin.canBeManagedBy(actorId: 'a', actorIsSuper: false), isTrue);
    });

    test('cualquier admin gestiona médicos y paramédicos', () {
      expect(medico.canBeManagedBy(actorId: 'a', actorIsSuper: false), isTrue);
    });
  });
}
