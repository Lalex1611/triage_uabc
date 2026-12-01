/// Matches `public.user_role` in Postgres
enum AppUserRole {
  admin,
  paramedico,
  medico,
  consultaExterna;

  static AppUserRole? fromDb(String? raw) {
    switch (raw) {
      case 'admin':
        return AppUserRole.admin;
      case 'paramedico':
        return AppUserRole.paramedico;
      case 'medico':
        return AppUserRole.medico;
      case 'consulta_externa':
        return AppUserRole.consultaExterna;
      default:
        return null;
    }
  }

  /// Ruta principal tras login de personal. [consultaExterna] no usa sesión con correo
  /// (la consulta por código es pública en `/consulta-externa` sin `auth`)
  String get homePath {
    switch (this) {
      case AppUserRole.admin:
        return '/admin';
      case AppUserRole.paramedico:
        return '/paramedico/mapa';
      case AppUserRole.medico:
        return '/medico';
      case AppUserRole.consultaExterna:
        return '/consulta-externa';
    }
  }
}
