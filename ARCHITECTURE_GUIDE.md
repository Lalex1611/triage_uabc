# Guía de Arquitectura - SISTEMA TRIAGE

Documento de referencia para establecer los lineamientos arquitectónicos del Sistema Triage y asegurar la escalabilidad y mantenibilidad del proyecto.

---

## 1. Clean Architecture 

La estructura del directorio `lib/` se divide en tres capas principales:

### 1.1 `lib/core/` (Elementos Compartidos)
Contiene los elementos comunes y de alcance global de la aplicación:
*   **`constants/`**: Definición de la paleta oficial (`app_colors.dart`) y rutas de recursos SVGs (`app_icons.dart`). Se debe evitar la declaración de strings de recursos (assets) directamente en los widgets.
*   **`theme/`**: Configuración global del tema y `app_text_styles.dart`. Toda la tipografía implementa la fuente *Encode Sans Condensed* (identificada con el prefijo `ESC_`).

### 1.2 `lib/shared/` (Compartido entre roles)
*   **`domain/`**: enumeraciones de dominio usadas por varios roles (`triage_level.dart`, `patient_lifecycle_status.dart`).
*   **`widgets/`**: componentes del sistema de diseño (`Triage*`), exportados desde `triage_ui.dart`, y la base de navegación inferior (`app_module_bottom_nav.dart`). Los widgets antiguos compartidos (`AppHeader`, etc.) se conservan hasta que todas las pantallas que los usan estén migradas.

### 1.3 `lib/features/` (Módulos)
Los módulos funcionales se organizan en función del actor o usuario final:
*   `paramedico/`
*   `medico/`
*   `consulta_externa/`
*   `auth/`
*   `admin/`

A su vez, cada una de estas carpetas de rol (o feature) está subdividida internamente en tres capas principales:
*   **`domain/`:** Contiene la lógica central y las reglas de negocio. Aquí se encuentran los modelos de datos (`entities/`) y los catálogos o valores fijos (`constants/`). Esta capa no depende de la base de datos ni de la interfaz gráfica.
*   **`data/` :** Es la capa encargada de la comunicación con el exterior. Aquí viven los repositorios (`repositories/`) que se conectan con Supabase y las funciones que convierten el JSON de la base de datos a las entidades manejables por el dominio.
*   **`presentation/` :** Contiene todo lo visual. Se divide en las pantallas o vistas principales (`_page.dart` o `_screen.dart`), los componentes reutilizables de la interfaz (`widgets/`) y los controladores de estado que manejan la interacción del usuario.

Cada módulo implementa su propia estructura interna subdividida en las capas `domain`, `data` y `presentation`.

---

## 2. Capas y Responsabilidades

*   **Dominio (`domain/`)**: Capa central de la aplicación. Contiene las reglas de negocio, modelos de datos (`entities/`) y catálogos o constantes globales (`constants/`). Los valores estáticos y listas de opciones (por ejemplo, categorías de triage) deben definirse en esta capa mediante enumeradores o clases, evitando hardcodearlos en la Ui.
*   **Datos (`data/`)**: Capa responsable de la comunicación con los servicios externos (Supabase), la implementación de los repositorios y la conversión de estructuras JSON hacia las entidades del dominio.
*   **Presentación (`presentation/`)**: se organiza por pantalla, con estas piezas:
 
| Pieza | Archivo | Responsabilidad |
|---|---|---|
| Página (cascarón) | `*_page.dart` | Solo layout; recibe datos y callbacks ya resueltos |
| Hoja modal | `*_sheet.dart` | Pantalla que se abre sobre otra (ver 2.1) |
| Controlador | `*_controller.dart` | `ChangeNotifier` con el estado y las acciones de la pantalla |
| Conexión | `routing/*_flow_page.dart`, `routing/*_tab_page.dart` | Crean el controlador, lo escuchan y arman la página |
| Componentes | `widgets/*_widget.dart` | Piezas reutilizables de la pantalla |

### 2.1 Páginas y hojas
*   **Página (`_page.dart`)**: pantalla completa. Si una página se reemplaza por completo, se borra la anterior en el mismo cambio (archivo, ruta y referencias) para no dejar código muerto ni nombres duplicados.
*   **Hoja (`_sheet.dart`)**: pantalla modal que sube desde abajo (por ejemplo, incidentes activos o nuevo incidente). Convenciones:
    *   El archivo expone una función pública `show<Nombre>Sheet(BuildContext context)`; el contenido es una clase privada.
    *   La hoja crea y libera su propio controlador.
    *   Se abre con `showTriageSheet`; en formularios a medias, con `dismissible: false`.
    *   Una hoja **devuelve un resultado** con `Navigator.pop(context, valor)`, y quien la abrió navega **después** del `await`. No se cierra la hoja y se navega en el mismo instante.

### 2.2 Navegación
*   El módulo paramédico usa `StatefulShellRoute` con una barra inferior: Mapa, Incidentes (abre una hoja), "+" (abre la hoja de nuevo incidente), Guía START y Perfil.
*   Las pantallas de detalle se abren a pantalla completa sobre el navegador raíz con `pushParamedicoFullScreen`.

## 3. Desarrollo Orientado a la Interfaz (UI-First) y Mocks

Para desarrollar la interfaz en paralelo y sin depender del backend, los componentes se diseñan primero con datos simulados (mocks) en sus sandboxes (sección 5). Las páginas y hojas **de producción** no usan mocks: reciben sus datos del controlador y este, de los repositorios. Al conectar una pantalla se conservan la página, el controlador, las rutas, los objetos `*Data` y los repositorios; solo se cambian las piezas visuales.

---

## 4. Diseño de Interfaz y Elementos Fijos 

Para optimizar la usabilidad en situaciones de emergencia:
*   **Acciones principales fijas abajo** con `TriageActionBar`. En pantallas con campos de texto se coloca al final del cuerpo (no en `Scaffold.bottomNavigationBar`), para que suba con el teclado.
*   **Sin valores sueltos.** No se escriben colores ni medidas a mano: se usan los tokens de `triage_tokens.dart`. Si falta uno, se agrega ahí.
*   **Alto mínimo, no fijo.** `BoxConstraints(minHeight: ...)` en lugar de `height:` en cualquier elemento con texto. Se evitan `Positioned` con valores fijos.
*   **Texto al 200 %.** Toda pantalla debe verse bien con el texto agrandado y de 280 a 800 de ancho.
*   **Zona táctil** mínima de 48 (`TriageSizes.touchTarget`) y **contraste** de texto de al menos 4.5:1.
*   Los encabezados (`TriageHomeHeader`, `TriageDetailHeader`) van como primer hijo del `body`, no en `Scaffold.appBar`.
*   Detalle completo y tabla de componentes en el README del sistema de diseño.
 
Los márgenes inferiores fijos (por ejemplo, `SizedBox(height: 120)`) solo se usan en pantallas que todavía no migran a `TriageActionBar`.
 
---

## 5. Sandboxes y Pruebas Visuales

Metodología para el desarrollo modular de componentes:
1. Crear el componente. Los del sistema de diseño van en `lib/shared/widgets/triage_<nombre>_widget.dart` (clase `Triage<Nombre>`) y se exportan en `triage_ui.dart`; los propios de una pantalla, en `presentation/.../widgets/<nombre>_widget.dart`.
2. Documentar en la cabecera del archivo el propósito del widget y sus parámetros.
3. Crear el sandbox `test/.../<nombre>_visual_test.dart` con datos simulados, con interruptores de rol y de texto al 200 %.
4. Crear el test automatizado `<nombre>_widget_test.dart`: distribución, toque, lectura en pantalla, contraste y texto grande sin desbordarse.
5. (Opcional) Dejar en un comentario el comando para ejecutar el sandbox, por ejemplo `flutter run -t test/shared/widgets/triage_chip_visual_test.dart`.
6. Integrar el componente validado en la página o la hoja.

---

## 6. Convenciones de Nomenclatura

*   **Páginas**: sufijo `_page.dart`.
*   **Hojas modales**: sufijo `_sheet.dart`, con la función `show<Nombre>Sheet`.
*   **Conexión de rutas**: sufijos `_flow_page.dart` y `_tab_page.dart`, en `presentation/routing/`.
*   **Controladores**: sufijo `_controller.dart`.
*   **Repositorios**: sufijo `_repository.dart`, en `data/repositories/`.
*   **Componentes visuales**: sufijo `_widget.dart`, dentro de `/widgets/`.
*   **Pruebas visuales**: sufijo `_visual_test.dart`.
 
Se usa exclusivamente `snake_case` para archivos y `PascalCase` para clases.

---

## 7. Backend y Base de Datos (Supabase)
 
El esquema vive en `supabase/migrations/`, dividido por responsabilidad (extensiones y tipos, tablas, funciones, triggers, políticas RLS, RPC, storage). Reglas:
 
*   **Roles:** `admin`, `paramedico`, `medico` y `consulta_externa`. Todo usuario nuevo nace como `consulta_externa`; solo un admin cambia rol, hospital o unidad. Nunca se confía en datos de rol enviados por el cliente.
*   **Estados del paciente:** `en_espera → trasladando → recibido → alta_medica`. El único retroceso permitido (`trasladando → en_espera`) lo ejecuta el hospital con la función `medico_cancel_patient_transfer`.
*   **Acceso a datos:** la seguridad la dan las políticas RLS, no la app. El médico solo ve pacientes enviados a su hospital; `consulta_externa` no lee tablas y consulta por código con una función pública con límite de intentos.
*   **Operaciones sensibles solo por RPC:** crear códigos de consulta (`create_consultation_code`), cancelar traslados, fijar la unidad del paramédico y actualizar la ubicación del paciente. No se hacen `insert` directos a esas tablas desde la app.
*   **Storage:** buckets privados `patient_photos` (ruta `{patient_id}/archivo`) e `incident_photos` (ruta `{incident_id}/archivo`).
*   **Migraciones:** todo cambio de esquema es un archivo nuevo con fecha posterior. **Una migración ya aplicada no se edita** (no se vuelve a ejecutar). No se hacen cambios a mano en el panel de Supabase. `supabase db reset --linked` solo se usa en el proyecto de desarrollo, nunca en producción.
*   **Entornos:** un proyecto de Supabase para desarrollo y otro para producción.
*   **Secretos:** en la app solo va la llave pública (`anon` o `publishable`). La `service_role` y cualquier llave `sb_secret_` nunca se incluyen en la app ni en el repositorio. `assets/supabase_runtime.json` no se versiona; se mantiene un `supabase_runtime.example.json` como plantilla.
 
---