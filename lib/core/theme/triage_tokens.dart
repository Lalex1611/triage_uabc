import 'package:flutter/material.dart';

/// Tokens del rediseño (Figma "Componentes · TRIAGE")
///
/// Fuente única de colores, tipografía y sombras para los componentes nuevos.
/// Los nombres siguen las variables de Figma traducidas al inglés
/// (p. ej. `Texto/Secundario` → [TriageColors.textSecondary]).
/// [AppColors] y [AppTextStyles] se mantienen hasta migrar cada pantalla.
class TriageColors {
  TriageColors._();

  // Texto
  static const Color textPrimary = Color(0xFF121924);
  static const Color textSecondary = Color(0xFF4A5667);
  static const Color textTertiary = Color(0xFF8695A8);
  static const Color textInverse = Color(0xFFFFFFFF);

  // Fondo
  static const Color surface = Color(0xFFFFFFFF);
  static const Color canvas = Color(0xFFF1F5F9);
  static const Color sunken = Color(0xFFE6EBF1);
  static const Color inverse = Color(0xFF121924);

  // Borde
  static const Color borderSubtle = Color(0xFFE6EBF1);
  static const Color borderMedium = Color(0xFFD4DCE5);
  static const Color borderStrong = Color(0xFFB3BFCC);

  // Rol: Campo (paramédico) y Hospital (médico)
  static const Color paramedicAccent = Color(0xFFC30508);
  static const Color paramedicSoft = Color(0xFFFEF2F3);
  static const Color hospitalAccent = Color(0xFF1D71B8);
  static const Color hospitalSoft = Color(0xFFEFF6FC);

  // Rol: Administración (no está en Figma; gris pizarra para no confundirse
  // con campo ni hospital)
  static const Color adminAccent = Color(0xFF334155);
  static const Color adminSoft = Color(0xFFF1F4F8);

  // Señal
  static const Color success = Color(0xFF0F9D58);
  static const Color successBackground = Color(0xFFE6F6EC);
  static const Color danger = Color(0xFFC30508);
  static const Color dangerBackground = Color(0xFFFDECEC);
  static const Color warning = Color(0xFFD98300);
  static const Color warningBackground = Color(0xFFFDF2DF);
  static const Color info = Color(0xFF0A7EA4);
  static const Color infoBackground = Color(0xFFE4F4F9);

  // Texto de señal sobre su fondo: más oscuro que Figma para llegar a 4.5:1 (WCAG AA)
  static const Color warningText = Color(0xFF9E6000);
  static const Color infoText = Color(0xFF09769A);
  static const Color successText = Color(0xFF0C7F47);

  // Señal sobre fondo oscuro ([inverse]), p. ej. el Aviso breve: ≥ 9:1
  static const Color infoOnInverse = Color(0xFF93C5FD);
  static const Color successOnInverse = Color(0xFF4ADE80);
  static const Color dangerOnInverse = Color(0xFFFCA5A5);

  // Círculos translúcidos sobre la banda del color del rol (avatar, campana)
  static const Color overlayOnAccent = Color(0x33FFFFFF);

  // TRIAGE (Figma no define fondo para naranja ni azul)
  static const Color triageRed = Color(0xFFC30508);
  static const Color triageRedBackground = Color(0xFFFDECEF);
  static const Color triageOrange = Color(0xFFF2711C);
  static const Color triageYellow = Color(0xFFF5C518);
  static const Color triageYellowBackground = Color(0xFFFEF8DF);
  static const Color triageGreen = Color(0xFF16A34A);
  static const Color triageGreenBackground = Color(0xFFE8F7EE);
  static const Color triageBlue = Color(0xFF2563EB);
  static const Color triageBlack = Color(0xFF1F2430);
  static const Color triageBlackBackground = Color(0xFFE7E9ED);
}

/// Estilos de texto de Figma. Sin color: cada componente lo asigna con `copyWith`.
class TriageTextStyles {
  TriageTextStyles._();

  static const String fontFamily = 'Inter';

  /// Pantalla/Título
  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 34 / 28,
    letterSpacing: -0.6,
  );

  /// Título/Grande
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 28 / 22,
    letterSpacing: -0.4,
  );

  /// Título/Medio
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    height: 24 / 18,
    letterSpacing: -0.2,
  );

  /// Título/Chico
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 22 / 16,
    letterSpacing: -0.1,
  );

  /// Cuerpo/Medio
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 22 / 15,
  );

  /// Cuerpo/Chico
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 19 / 13,
  );

  /// Etiqueta/Grande
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 20 / 15,
    letterSpacing: -0.1,
  );

  /// Etiqueta/Media
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w600,
    height: 18 / 13,
  );

  /// Etiqueta/Chica
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 14 / 11,
    letterSpacing: 0.4,
  );

  /// Dato/Grande
  static const TextStyle dataLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 28 / 24,
    letterSpacing: -0.6,
  );
}

/// Espaciado: escala de 4 con medio paso de 2
///
/// Figma no define variables de espacio; sus medidas se redondean al paso más
/// cercano (en empate, al menor) para que márgenes y separaciones sean los
/// mismos en toda la app.
class TriageSpacing {
  TriageSpacing._();

  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

/// Radios de esquina de Figma
class TriageRadii {
  TriageRadii._();

  /// Insignias, conteos
  static const double sm = 8;

  /// Campos, avisos, pestañas
  static const double md = 14;

  /// Métricas, botón grande
  static const double lg = 16;

  /// Tarjetas, aviso breve
  static const double xl = 18;

  /// Encabezado
  static const double xxl = 26;

  /// Forma de píldora
  static const double full = 999;
}

/// Tamaños de íconos, controles, bordes y zonas táctiles
///
/// Los controles usan estos valores como alto mínimo, nunca fijo: crecen si
/// el usuario agranda el texto.
class TriageSizes {
  TriageSizes._();

  static const double iconXSmall = 16;
  static const double iconSmall = 18;
  static const double icon = 20;
  static const double iconLarge = 24;

  /// Zona táctil mínima de Material (48)
  static const double touchTarget = kMinInteractiveDimension;

  /// Zona táctil mínima de Apple y WCAG 2.5.5 (44): botón mediano, chips
  static const double touchTargetCompact = 44;

  /// Botón grande
  static const double controlLarge = 54;

  /// Píldoras de chips y pestañas (su zona táctil es mayor)
  static const double pill = 38;

  /// Insignias, pastillas y cuadros de conteo
  static const double tag = 26;

  /// Borde normal y borde de elemento seleccionado o enfocado
  static const double stroke = 1.25;
  static const double strokeStrong = 1.75;

  /// Líneas divisorias
  static const double hairline = 1;
}

/// Opacidades de estado (deshabilitado, presionado, encima)
class TriageOpacity {
  TriageOpacity._();

  static const double disabled = 0.4;
  static const double pressed = 0.12;
  static const double hover = 0.08;
}

/// Sombras de Figma (`Sombra`, `Sombra/Tarjeta`, `Sombra/Barra`, `Sombra/Hoja`,
/// `Sombra/Marcador`, `Sombra/Flotante`)
class TriageShadows {
  TriageShadows._();

  static const List<BoxShadow> base = [
    BoxShadow(color: Color(0x260A121F), offset: Offset(0, 3), blurRadius: 3),
  ];

  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0D0A121F), offset: Offset(0, 1), blurRadius: 2),
    BoxShadow(
      color: Color(0x170A121F),
      offset: Offset(0, 6),
      blurRadius: 16,
      spreadRadius: -4,
    ),
  ];

  /// Pestaña seleccionada
  static const List<BoxShadow> subtle = [
    BoxShadow(color: Color(0x1A0A121F), offset: Offset(0, 1), blurRadius: 1.5),
  ];

  static const List<BoxShadow> bar = [
    BoxShadow(color: Color(0x0F0A121F), offset: Offset(0, -1)),
    BoxShadow(
      color: Color(0x140A121F),
      offset: Offset(0, -8),
      blurRadius: 24,
      spreadRadius: -8,
    ),
  ];

  static const List<BoxShadow> sheet = [
    BoxShadow(
      color: Color(0x240A121F),
      offset: Offset(0, -6),
      blurRadius: 28,
      spreadRadius: -4,
    ),
  ];

  static const List<BoxShadow> marker = [
    BoxShadow(color: Color(0x4D0A121F), offset: Offset(0, 2), blurRadius: 6),
  ];

  static const List<BoxShadow> floating = [
    BoxShadow(
      color: Color(0x1A0A121F),
      offset: Offset(0, 4),
      blurRadius: 10,
      spreadRadius: -2,
    ),
    BoxShadow(
      color: Color(0x290A121F),
      offset: Offset(0, 12),
      blurRadius: 28,
      spreadRadius: -6,
    ),
  ];

  /// Resplandor de color bajo los botones con relleno
  static const List<BoxShadow> paramedicButton = [
    BoxShadow(color: Color(0x59C20508), offset: Offset(0, 3), blurRadius: 3),
  ];
  static const List<BoxShadow> hospitalButton = [
    BoxShadow(color: Color(0x401D71B8), offset: Offset(0, 3), blurRadius: 3),
  ];
  static const List<BoxShadow> adminButton = [
    BoxShadow(color: Color(0x40334155), offset: Offset(0, 3), blurRadius: 3),
  ];
  static const List<BoxShadow> successButton = [
    BoxShadow(color: Color(0x400F9D58), offset: Offset(0, 3), blurRadius: 3),
  ];
}
