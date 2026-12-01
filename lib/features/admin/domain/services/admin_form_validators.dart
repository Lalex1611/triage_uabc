/// Validaciones de los formularios del panel de administración
///
/// Repiten en la app las reglas de las RPC `admin_*` para avisar antes de
/// enviar; la base de datos las vuelve a comprobar.
class AdminFormValidators {
  AdminFormValidators._();

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 72;

  static final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static String? required(String? value, String message) =>
      (value == null || value.trim().isEmpty) ? message : null;

  static String? fullName(String? value) =>
      required(value, 'Escribe el nombre completo');

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Escribe el correo electrónico';
    if (!_email.hasMatch(v)) return 'Escribe un correo electrónico válido';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.length < minPasswordLength) {
      return 'Usa al menos $minPasswordLength caracteres';
    }
    if (v.length > maxPasswordLength) {
      return 'Usa como máximo $maxPasswordLength caracteres';
    }
    return null;
  }

  static String? Function(String?) confirmPassword(
    String Function() original,
  ) =>
      (value) => value == original() ? null : 'Las contraseñas no coinciden';
}
