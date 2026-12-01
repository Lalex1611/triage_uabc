import 'dart:convert';

/// Validaciones de los formularios del panel de administración
///
/// Repiten en la app las reglas de las RPC `admin_*` para avisar antes de
/// enviar; la base de datos las vuelve a comprobar.
class AdminFormValidators {
  AdminFormValidators._();

  static const int minPasswordLength = 8;

  /// En bytes UTF-8: bcrypt ignora lo que pase de 72 bytes
  static const int maxPasswordBytes = 72;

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
    if (utf8.encode(v).length > maxPasswordBytes) {
      return 'Es demasiado larga: usa menos caracteres (los acentos y emojis cuentan doble o más)';
    }
    return null;
  }

  static String? Function(String?) confirmPassword(
    String Function() original,
  ) =>
      (value) => value == original() ? null : 'Las contraseñas no coinciden';
}
