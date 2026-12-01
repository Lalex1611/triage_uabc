// Crea o verifica la cuenta del super administrador en Supabase.
//
//   dart run tool/ensure_super_admin.dart             (usa .env)
//   dart run tool/ensure_super_admin.dart .env.nube   (otro archivo)
//
// Lee del archivo: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY,
// SUPER_ADMIN_EMAIL, SUPER_ADMIN_PASSWORD y SUPER_ADMIN_NAME (opcional).
// Ver .env.example y supabase/MIGRACIONES.md.
//
// Se puede correr cuantas veces sea necesario:
//   * si la cuenta no existe, la crea (correo ya confirmado) y la marca como
//     super administrador;
//   * si ya existe, no cambia su contraseña; verifica la marca y confirma el
//     correo si faltaba (setup_super_admin);
//   * si ya hay OTRO super administrador, se detiene sin reemplazarlo.
//
// La llave de servicio salta todos los permisos: solo va en el .env de quien
// administra el proyecto, nunca en la app ni en git.

import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  final envPath = args.isEmpty ? '.env' : args.first;
  final env = _readEnv(envPath);

  final url = _require(env, 'SUPABASE_URL').replaceAll(RegExp(r'/+$'), '');
  final key = _require(env, 'SUPABASE_SERVICE_ROLE_KEY');
  final email = _require(env, 'SUPER_ADMIN_EMAIL').trim().toLowerCase();
  final password = _require(env, 'SUPER_ADMIN_PASSWORD');
  final name = (env['SUPER_ADMIN_NAME'] ?? '').trim().isEmpty
      ? 'Super administrador'
      : env['SUPER_ADMIN_NAME']!.trim();

  if (password.length < 8) {
    _fail('SUPER_ADMIN_PASSWORD debe tener al menos 8 caracteres.');
  }

  stdout.writeln('Proyecto: $url');
  stdout.writeln('Super administrador: $email');

  final client = HttpClient();
  try {
    // 1. Marcarla si ya existe. Así, si hay OTRO super administrador, se
    //    detiene antes de crear una cuenta que quedaría suelta.
    var setup = await _setup(client, url, key, email);
    if (setup.missingAccount) {
      // 2. No existe: crearla en Supabase Auth (correo ya confirmado).
      final created = await _send(
        client,
        'POST',
        Uri.parse('$url/auth/v1/admin/users'),
        key,
        {
          'email': email,
          'password': password,
          'email_confirm': true,
          'user_metadata': {'full_name': name},
        },
      );
      if (created.status != 200 && created.status != 201) {
        _fail(
          'No se pudo crear la cuenta (HTTP ${created.status}): '
          '${_errorMessage(created.body)}\n'
          'Revisa SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY.',
        );
      }
      stdout.writeln('· Cuenta creada.');
      setup = await _setup(client, url, key, email);
    } else {
      stdout.writeln('· La cuenta ya existía; su contraseña no se modifica.');
    }
    stdout.writeln('· ${setup.message}');
    stdout.writeln('Listo. Ya puedes iniciar sesión en la app con $email.');
  } on SocketException catch (e) {
    _fail(
      'No hay conexión con $url (${e.message}).\n'
      'En local, ¿está corriendo Supabase? (npx supabase start)',
    );
  } finally {
    client.close();
  }
}

Map<String, String> _readEnv(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    _fail('No existe $path. Cópialo de .env.example y llena los valores.');
  }
  final values = <String, String>{};
  for (final raw in file.readAsLinesSync()) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final eq = line.indexOf('=');
    if (eq <= 0) continue;
    var value = line.substring(eq + 1).trim();
    if (value.length >= 2 &&
        (value.startsWith('"') && value.endsWith('"') ||
            value.startsWith("'") && value.endsWith("'"))) {
      value = value.substring(1, value.length - 1);
    }
    values[line.substring(0, eq).trim()] = value;
  }
  return values;
}

String _require(Map<String, String> env, String name) {
  final value = env[name];
  if (value == null || value.trim().isEmpty) {
    _fail('Falta $name en el archivo .env.');
  }
  return value;
}

Future<({int status, String body})> _send(
  HttpClient client,
  String method,
  Uri uri,
  String key,
  Object body,
) async {
  final request = await client.openUrl(method, uri);
  request.headers
    ..set('apikey', key)
    ..contentType = ContentType.json;
  // Las llaves nuevas (sb_secret_…) van solo en `apikey`; las anteriores
  // (JWT) también en Authorization
  if (key.startsWith('eyJ')) {
    request.headers.set('Authorization', 'Bearer $key');
  }
  request.write(jsonEncode(body));
  final response = await request.close();
  final text = await response.transform(utf8.decoder).join();
  return (status: response.statusCode, body: text);
}

/// Llama a `setup_super_admin`. [missingAccount] indica que la cuenta aún no
/// existe en Auth; cualquier otro error detiene el script
Future<({bool missingAccount, String message})> _setup(
  HttpClient client,
  String url,
  String key,
  String email,
) async {
  final res = await _send(
    client,
    'POST',
    Uri.parse('$url/rest/v1/rpc/setup_super_admin'),
    key,
    {'p_email': email},
  );
  if (res.status == 200) {
    return (missingAccount: false, message: jsonDecode(res.body).toString());
  }
  final message = _errorMessage(res.body);
  if (message.startsWith('No existe una cuenta')) {
    return (missingAccount: true, message: message);
  }
  if (res.status == 401 || res.status == 403) {
    _fail(
      'La llave no tiene permiso (HTTP ${res.status}): $message\n'
      'Usa la llave service_role / secret, no la anon / publishable.',
    );
  }
  if (res.status == 404 || message.contains('setup_super_admin')) {
    _fail(
      'Falta aplicar las migraciones del super administrador '
      '(#31, #34 y #44) en este proyecto.\n$message',
    );
  }
  _fail('No se pudo marcar como super administrador: $message');
}

String _errorMessage(String body) {
  try {
    final json = jsonDecode(body);
    if (json is Map) {
      return (json['message'] ?? json['msg'] ?? json['error'] ?? body)
          .toString();
    }
  } catch (_) {}
  return body;
}

Never _fail(String message) {
  stderr.writeln('Error: $message');
  exit(1);
}
