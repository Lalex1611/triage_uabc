# Sistema Triage

Sistema de gestión de emergencias médicas que coordina la atención de pacientes desde el sitio del incidente hasta su ingreso al hospital, y permite a los familiares consultar el estado de un paciente.

## Características Principales

*   **Aplicación móvil** en Flutter (Android e iOS), con una interfaz pensada para operar en situaciones de emergencia.
*   **Flujo completo del paciente**: un paramédico crea un incidente, registra a sus víctimas con triage en sitio y las envía a un hospital; el médico las recibe, puede rechazar un traslado y da el alta.
*   **Tiempo real**: los incidentes, los pacientes y las notificaciones se publican con Supabase Realtime.
*   **Geolocalización**: mapa de incidentes y pacientes con PostGIS y OpenStreetMap.
*   **Consulta por código**: cada paciente tiene un código corto (con QR) que el familiar usa, sin crear cuenta, para ver su estado y el hospital donde está.
*   **Notificaciones dentro de la app** para paramédicos y médicos (traslado en camino, traslado cancelado, nuevo registro en el hospital).
*   <!-- Confirmar alcance --> **Modo offline**: el esquema está preparado para registro sin conexión y sincronización (`sync_client_id`).

## Roles

| Rol | Qué hace |
|---|---|
| `paramedico` | Crea incidentes, registra y clasifica pacientes, los envía a un hospital |
| `medico` | Ve solo los pacientes enviados a su hospital, los recibe, rechaza traslados, registra ingresos directos y da el alta |
| `admin` | Gestiona hospitales y ambulancias y asigna rol y hospital a los usuarios |
| `consulta_externa` | Cuenta sin permisos; los familiares consultan por código sin iniciar sesión |

Todo usuario nuevo nace como `consulta_externa`; un administrador le asigna su rol.

## Arquitectura de la Aplicación (Frontend)

El proyecto implementa Clean Architecture. El directorio `lib/` se estructura así:

*   **`core/`**: configuración de entorno, sesión, enrutador, tokens del tema y utilidades de adaptación a pantalla.
*   **`shared/`**: sistema de diseño (componentes `Triage*`) y enumeraciones de dominio compartidas por varios roles.
*   **`features/`**: módulos por rol, cada uno con sus capas `domain/`, `data/` y `presentation/`:
    *   **`paramedico/`**: incidentes, registro de múltiples víctimas, triage en sitio, mapa y notificaciones.
    *   **`medico/`**: recepción hospitalaria, rechazo de traslados, altas, ingresos directos y notificaciones.
    *   **`consulta_externa/`**: consulta pública del estado de un paciente mediante su código.
    *   **`auth/`**: inicio de sesión y roles de usuario.
    *   **`admin/`**: gestión de usuarios y catálogos (pendiente).

Más detalle en la [Guía de Arquitectura del Frontend](./ARCHITECTURE.md). El sistema de diseño y la lista de componentes están en el `README.md` de `lib/shared/widgets/`.

## Arquitectura del Backend

El backend es Supabase:

*   **PostgreSQL + PostGIS**: base de datos principal y ubicaciones.
*   **Autenticación**: sesiones y roles de usuario.
*   **Seguridad por RLS (Row Level Security)**: las reglas de acceso viven en la base de datos, no en la app.
*   **Funciones (RPC) y triggers**: las operaciones sensibles (crear códigos de consulta, cancelar traslados, fijar la unidad del paramédico), la máquina de estados del paciente, el historial de cambios y las notificaciones se ejecutan en la base de datos.
*   **Storage**: fotografías en buckets privados (`patient_photos` e `incident_photos`).
*   **Realtime**: publicación de cambios en incidentes, pacientes y notificaciones.
*   **Edge Functions** (aún no implementadas): lógica de servidor en TypeScript (Deno), por ejemplo para notificaciones push.

Más detalle en la sección de backend de la [Guía de Arquitectura](./ARCHITECTURE.md#7-backend-y-base-de-datos-supabase).

## Desarrollo Local

### 1. Requisitos
*   Flutter SDK (la misma versión que usa el equipo: `flutter --version`).
*   Un proyecto de Supabase con las migraciones aplicadas (ver más abajo).
*   Para iOS: un Mac con Xcode y una cuenta de desarrollador de Apple.
*   Opcional: [Supabase CLI](https://supabase.com/docs/guides/cli) y Docker, para una base local de pruebas.

### 2. Configuración de entorno
La aplicación lee la URL y la llave pública de Supabase de `assets/supabase_runtime.json`. Ese archivo **no se versiona**: copia la plantilla y rellénala.

```bash
cp supabase.define.example.json assets/supabase_runtime.json
```

```json
{
  "SUPABASE_URL": "https://tu-proyecto.supabase.co",
  "SUPABASE_ANON_KEY": "tu_llave_publica"
}
```

> Usa **solo** la llave pública (`anon` o `publishable`). La `service_role` y las llaves `sb_secret_` nunca van en la app ni en el repositorio.

<!-- Confirmar con SupabaseEnv si --dart-define tiene prioridad sobre el archivo -->
También pueden pasarse con `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`.

### 3. Ejecución
```bash
flutter pub get
flutter run
```

Para probar una versión de producción en un dispositivo: `flutter run --release`.

### 4. iOS
Con la carpeta `ios/` ya incluida:

1. Abre `ios/Runner.xcworkspace` en Xcode, elige tu equipo en *Signing & Capabilities* y revisa el Bundle ID.
2. Conecta el dispositivo y activa el **Modo desarrollador** (*Ajustes → Privacidad y seguridad*). Solo aparece después de emparejar el dispositivo con Xcode.
3. Ejecuta `flutter run --release -d <id-del-dispositivo>`.
4. Para repartir la app a probadores: `flutter build ipa --release` y subir el `.ipa` a TestFlight.

El `Info.plist` debe incluir los textos de permiso de cámara, galería y ubicación.

## Pruebas Visuales

La carpeta `test/` contiene sandboxes visuales de componentes y pantallas, con datos simulados e interruptores de rol y de texto al 200 %. Se ejecutan con, por ejemplo:

```bash
flutter run -t test/shared/widgets/triage_chip_visual_test.dart
```

## Base de datos y migraciones

El esquema está en `supabase/migrations/`, dividido por responsabilidad y en orden de ejecución: extensiones y tipos, tablas, funciones auxiliares, triggers, políticas RLS, RPC, y Storage con Realtime. Los cambios nuevos se agregan como **migraciones nuevas** con fecha posterior; una migración ya aplicada no se edita.

**Aplicarlas en un proyecto de Supabase en la nube:**
```bash
supabase login
supabase link --project-ref <ref-del-proyecto>
supabase db push
```

**Probar con una base local (Docker):**
```bash
supabase start
supabase db reset
```

> `supabase db reset --linked` borra todos los datos del proyecto en la nube. Úsalo solo en el proyecto de desarrollo, nunca en producción.

**Primer administrador.** Después de aplicar las migraciones, regístrate desde Authentication y asigna el rol en el editor SQL:
```sql
update public.profiles set role = 'admin'
where id = (select id from auth.users where email = 'tu@correo.com');
```
Los hospitales y las ambulancias se crean con una cuenta admin o por SQL.

**Portabilidad.** Las migraciones usan funciones propias de Supabase (`auth.users`, `auth.uid()`, `storage.*` y la publicación `supabase_realtime`), así que no basta con cualquier proveedor de PostgreSQL: el destino debe ser Supabase (en la nube o autoalojado). Si se migrara a otro backend, habría que reescribir las políticas, las RPC y los repositorios de `data/`. Como la app usa Clean Architecture, ese cambio se concentra en la capa `data/` y no afecta a la interfaz.