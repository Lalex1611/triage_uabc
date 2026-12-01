import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:sistema_triage/core/session/auth_gate.dart';
import 'package:sistema_triage/core/util/time_ago.dart';
import 'package:sistema_triage/features/admin/data/repositories/admin_repository.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_ambulance_unit.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_hospital.dart';
import 'package:sistema_triage/features/admin/domain/entities/admin_user.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_ambulance_form.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_hospital_form.dart';
import 'package:sistema_triage/features/admin/presentation/forms/admin_user_form.dart';
import 'package:sistema_triage/features/admin/presentation/widgets/admin_header_widget.dart';
import 'package:sistema_triage/features/admin/presentation/widgets/admin_list_card_widget.dart';
import 'package:sistema_triage/features/admin/presentation/widgets/admin_navbar_widget.dart';
import 'package:sistema_triage/shared/widgets/triage_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _AdminTab { users, hospitals, units }

/// Filtro de la lista: etiqueta del chip y qué registros deja pasar
class _Filter<T> {
  const _Filter(this.label, this.test);

  final String label;
  final bool Function(T item) test;
}

final _userFilters = <_Filter<AdminUser>>[
  _Filter('Todos', (_) => true),
  _Filter('Médicos', (u) => u.isActive && u.role == AdminAssignableRole.medico),
  _Filter(
    'Paramédicos',
    (u) => u.isActive && u.role == AdminAssignableRole.paramedico,
  ),
  _Filter('Admins', (u) => u.isActive && u.role == AdminAssignableRole.admin),
  _Filter('Inactivos', (u) => !u.isActive),
];

final _hospitalFilters = <_Filter<AdminHospital>>[
  _Filter('Todos', (_) => true),
  _Filter('Activos', (h) => h.isActive),
  _Filter(
    'Urgencias',
    (h) => h.isActive && h.kind == HospitalReceptionKind.urgencias,
  ),
  _Filter('Inactivos', (h) => !h.isActive),
];

final _unitFilters = <_Filter<AdminAmbulanceUnit>>[
  _Filter('Todas', (_) => true),
  _Filter('Activas', (a) => a.isActive),
  _Filter('Sin personal', (a) => a.isActive && a.paramedicCount == 0),
  _Filter('Inactivas', (a) => !a.isActive),
];

/// Panel de administración: alta y edición del personal (médicos, paramédicos
/// y administradores), hospitales y unidades de ambulancia
///
/// Sigue el inicio del médico (C01): banda con contadores que filtran,
/// buscador, chips, tarjetas con franja de color y barra inferior flotante.
class AdminHomePage extends StatefulWidget {
  const AdminHomePage({super.key, this.repository, this.currentUserId});

  /// Inyectables para pruebas
  final AdminRepository? repository;
  final String? currentUserId;

  @override
  State<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends State<AdminHomePage> {
  late final AdminRepository _repo = widget.repository ?? AdminRepository();
  final _search = TextEditingController();

  _AdminTab _tab = _AdminTab.users;
  int _filter = 0;
  List<AdminUser> _users = const [];
  List<AdminHospital> _hospitals = const [];
  List<AdminAmbulanceUnit> _units = const [];
  bool _loading = true;
  String? _error;

  /// Solo la carga más reciente actualiza la pantalla
  int _loadId = 0;

  /// Ancho máximo del contenido en pantallas anchas
  static const double _maxContentWidth = 640;

  String? get _currentUserId {
    if (widget.currentUserId != null) return widget.currentUserId;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    bool isLatest() => mounted && id == _loadId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _repo.fetchUsers(),
        _repo.fetchHospitals(),
        _repo.fetchAmbulanceUnits(),
      ]);
      if (!isLatest()) return;
      setState(() {
        _users = results[0] as List<AdminUser>;
        _hospitals = results[1] as List<AdminHospital>;
        _units = results[2] as List<AdminAmbulanceUnit>;
      });
    } catch (e) {
      if (isLatest()) setState(() => _error = AdminRepository.errorMessage(e));
    } finally {
      if (isLatest()) setState(() => _loading = false);
    }
  }

  Future<void> _afterSave(bool saved, String message) async {
    if (!saved || !mounted) return;
    showTriageToast(context, message, tone: TriageTone.success);
    await _load();
  }

  /// La sesión actual es la del super admin (sale de la lista de usuarios)
  bool get _isSuperAdmin =>
      _users.any((u) => u.id == _currentUserId && u.isSuperAdmin);

  Future<void> _openUser([AdminUser? user]) async {
    if (user != null &&
        !user.canBeManagedBy(
          actorId: _currentUserId,
          actorIsSuper: _isSuperAdmin,
        )) {
      showTriageToast(
        context,
        user.isSuperAdmin
            ? 'La cuenta del super administrador está protegida.'
            : 'Solo el super administrador puede modificar administradores.',
        tone: TriageTone.warning,
      );
      return;
    }
    final saved = await showAdminUserForm(
      context,
      repository: _repo,
      hospitals: _hospitals,
      units: _units,
      currentUserId: _currentUserId,
      canManageAdmins: _isSuperAdmin,
      user: user,
    );
    await _afterSave(
      saved,
      user == null ? 'Usuario creado' : 'Usuario actualizado',
    );
  }

  Future<void> _openHospital([AdminHospital? hospital]) async {
    final saved = await showAdminHospitalForm(
      context,
      repository: _repo,
      hospital: hospital,
    );
    await _afterSave(
      saved,
      hospital == null ? 'Hospital creado' : 'Hospital actualizado',
    );
  }

  Future<void> _openUnit([AdminAmbulanceUnit? unit]) async {
    final saved = await showAdminAmbulanceForm(
      context,
      repository: _repo,
      users: _users,
      units: _units,
      unit: unit,
    );
    await _afterSave(
      saved,
      unit == null ? 'Unidad creada' : 'Unidad actualizada',
    );
  }

  Future<void> _signOut() async {
    final confirmed = await showTriageConfirm(
      context,
      icon: const TriageMessageIcon.role(TriageIcons.logout),
      title: '¿Cerrar sesión?',
      confirmLabel: 'Cerrar sesión',
    );
    if (!confirmed) return;
    await AuthGate.instance.signOut();
    if (mounted) context.go('/auth');
  }

  void _selectTab(int index) {
    if (index == _tab.index) return;
    setState(() {
      _tab = _AdminTab.values[index];
      _filter = 0;
      _search.clear();
    });
  }

  /// Tocar un filtro ya elegido regresa a "Todos"
  void _toggleFilter(int index) =>
      setState(() => _filter = _filter == index ? 0 : index);

  List<String> get _filterLabels => switch (_tab) {
    _AdminTab.users => [for (final f in _userFilters) f.label],
    _AdminTab.hospitals => [for (final f in _hospitalFilters) f.label],
    _AdminTab.units => [for (final f in _unitFilters) f.label],
  };

  /// Contadores de la banda: índices de filtro que representan
  List<AdminHeaderStat> get _stats {
    AdminHeaderStat stat<T>(List<_Filter<T>> filters, List<T> items, int i) =>
        AdminHeaderStat(
          count: items.where(filters[i].test).length,
          label: filters[i].label,
          selected: _filter == i,
          onTap: () => _toggleFilter(i),
        );
    return switch (_tab) {
      _AdminTab.users => [
        stat(_userFilters, _users, 1),
        stat(_userFilters, _users, 2),
        stat(_userFilters, _users, 4),
      ],
      _AdminTab.hospitals => [
        stat(_hospitalFilters, _hospitals, 1),
        stat(_hospitalFilters, _hospitals, 2),
        stat(_hospitalFilters, _hospitals, 3),
      ],
      _AdminTab.units => [
        stat(_unitFilters, _units, 1),
        stat(_unitFilters, _units, 2),
        stat(_unitFilters, _units, 3),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final (sectionTitle, addLabel, VoidCallback onAdd) = switch (_tab) {
      _AdminTab.users => ('Personal', 'Nuevo usuario', _openUser),
      _AdminTab.hospitals => ('Hospitales', 'Nuevo hospital', _openHospital),
      _AdminTab.units => ('Ambulancias', 'Nueva unidad', _openUnit),
    };
    final cards = _buildCards();

    return Scaffold(
      backgroundColor: TriageColors.canvas,
      extendBody: true,
      bottomNavigationBar: AdminNavbar(
        currentIndex: _tab.index,
        onTap: _selectTab,
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdminHeader(
            userName: AuthGate.instance.fullName ?? 'Administrador',
            subtitle: _isSuperAdmin
                ? 'Super administrador'
                : 'Administración del sistema',
            stats: _stats,
            onSignOut: _signOut,
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    // Deja pasar la barra inferior flotante
                    padding: const EdgeInsets.fromLTRB(
                      TriageSpacing.lg,
                      TriageSpacing.lg,
                      TriageSpacing.lg,
                      TriageSpacing.xxl * 5,
                    ),
                    children: [
                      TriageSearchBar(
                        hint: switch (_tab) {
                          _AdminTab.users => 'Buscar por nombre o correo',
                          _AdminTab.hospitals => 'Buscar hospital',
                          _AdminTab.units => 'Buscar unidad',
                        },
                        controller: _search,
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: TriageSpacing.sm),
                      SizedBox(
                        height: TriageSizes.touchTargetCompact,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _filterLabels.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(width: TriageSpacing.sm),
                          itemBuilder: (_, i) => TriageChip(
                            label: _filterLabels[i],
                            selected: _filter == i,
                            onTap: () => setState(() => _filter = i),
                          ),
                        ),
                      ),
                      const SizedBox(height: TriageSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text(
                                _loading && cards.isEmpty
                                    ? sectionTitle
                                    : '$sectionTitle · ${cards.length}',
                                style: TriageTextStyles.titleSmall.copyWith(
                                  color: TriageColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                          TriageButton(
                            label: '+ $addLabel',
                            size: TriageButtonSize.medium,
                            onPressed: _loading ? null : onAdd,
                          ),
                        ],
                      ),
                      const SizedBox(height: TriageSpacing.md),
                      ..._buildBody(cards),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildBody(List<Widget> cards) {
    final error = _error;
    if (error != null) {
      return [
        TriageAlert(
          tone: TriageTone.danger,
          title: 'No se pudieron cargar los datos',
          message: error,
        ),
        const SizedBox(height: TriageSpacing.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TriageButton(
            label: 'Reintentar',
            variant: TriageButtonVariant.secondary,
            size: TriageButtonSize.medium,
            onPressed: _load,
          ),
        ),
      ];
    }
    if (_loading && cards.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.only(top: TriageSpacing.xxl * 2),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (cards.isEmpty) {
      final filtered = _search.text.trim().isNotEmpty || _filter != 0;
      return [
        Padding(
          padding: const EdgeInsets.only(top: TriageSpacing.xxl * 2),
          child: Text(
            filtered
                ? 'No hay resultados con esta búsqueda o filtro.'
                : 'Todavía no hay registros. Toca el botón de arriba para crear el primero.',
            textAlign: TextAlign.center,
            style: TriageTextStyles.bodyMedium.copyWith(
              color: TriageColors.textSecondary,
            ),
          ),
        ),
      ];
    }
    return [
      for (final card in cards) ...[
        card,
        const SizedBox(height: TriageSpacing.md),
      ],
    ];
  }

  List<Widget> _buildCards() {
    final query = _search.text;
    return switch (_tab) {
      _AdminTab.users => [
        for (final u in _users.where(
          (u) => _userFilters[_filter].test(u) && u.matches(query),
        ))
          _userCard(u),
      ],
      _AdminTab.hospitals => [
        for (final h in _hospitals.where(
          (h) => _hospitalFilters[_filter].test(h) && h.matches(query),
        ))
          AdminRecordCard(
            title: h.name,
            subtitle: h.address ?? 'Sin dirección',
            badge: h.kind?.label ?? 'Hospital',
            tone: AdminTone.medico,
            isActive: h.isActive,
            infoIcon: TriageIcons.users,
            info: h.medicoCount == 1
                ? '1 médico asignado'
                : '${h.medicoCount} médicos asignados',
            meta: [
              if (h.isPublic != null) h.isPublic! ? 'Público' : 'Privado',
              if (h.contactPhone != null) 'Tel. ${h.contactPhone}',
              if (h.latitude == null) 'Sin ubicación en el mapa',
            ].join(' · '),
            onTap: () => _openHospital(h),
          ),
      ],
      _AdminTab.units => [
        for (final a in _units.where(
          (a) => _unitFilters[_filter].test(a) && a.matches(query),
        ))
          AdminRecordCard(
            title: a.numeroEconomico,
            subtitle: [
              a.unitType ?? 'Sin tipo',
              if (a.plates != null) 'Placas ${a.plates}',
            ].join(' · '),
            badge: 'Unidad',
            tone: AdminTone.paramedico,
            isActive: a.isActive,
            infoIcon: TriageIcons.user,
            info: a.responsibleName == null
                ? 'Sin responsable'
                : 'Responsable: ${a.responsibleName}',
            meta: [
              a.summary,
              if (a.equipment.isNotEmpty)
                a.equipment.length == 1
                    ? '1 equipo'
                    : '${a.equipment.length} equipos',
            ].join(' · '),
            onTap: () => _openUnit(a),
          ),
      ],
    };
  }

  Widget _userCard(AdminUser u) {
    final (AdminTone tone, String icon, String info) = switch (u.role) {
      AdminAssignableRole.medico => (
        AdminTone.medico,
        TriageIcons.hospital,
        u.hospitalName ?? 'Sin hospital asignado',
      ),
      AdminAssignableRole.paramedico => (
        AdminTone.paramedico,
        TriageIcons.ambulance,
        u.ambulanceUnitLabel == null
            ? 'Sin unidad asignada'
            : 'Unidad ${u.ambulanceUnitLabel}',
      ),
      AdminAssignableRole.admin when u.isSuperAdmin => (
        AdminTone.admin,
        TriageIcons.lock,
        'Cuenta protegida del sistema',
      ),
      AdminAssignableRole.admin => (
        AdminTone.admin,
        TriageIcons.shield,
        'Gestiona personal y catálogos',
      ),
      null => (
        AdminTone.inactive,
        TriageIcons.user,
        'Sin rol de personal: asígnale uno',
      ),
    };
    final lastSignIn = u.lastSignInAt;
    return AdminRecordCard(
      title: u.id == _currentUserId ? '${u.displayName} (tú)' : u.displayName,
      subtitle: u.email,
      badge: u.roleLabel,
      tone: tone,
      isActive: u.isActive,
      infoIcon: icon,
      info: info,
      meta: lastSignIn == null
          ? 'Aún no inicia sesión'
          : 'Último acceso ${timeAgo(lastSignIn.toLocal())}',
      onTap: () => _openUser(u),
    );
  }
}
