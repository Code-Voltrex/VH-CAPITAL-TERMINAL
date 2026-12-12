// Widgets y utilidades de Material Design (Color, ThemeData, etc.).
import 'package:flutter/material.dart';

/// Paleta de colores aprobada (fondo #0B0E14), consistente con el terminal web.
class AppColors {
  // Fondo principal oscuro.
  static const bg = Color(0xFF0B0E14);
  // Fondo de tarjetas/paneles.
  static const panel = Color(0xFF141925);
  // Fondo de encabezados/cabeceras.
  static const head = Color(0xFF1F2A3D);
  // Color de bordes/líneas.
  static const line = Color(0xFF243044);
  // Texto claro por defecto.
  static const txt = Color(0xFFE6EAF2);
  // Texto secundario (apagado).
  static const mut = Color(0xFF9FB3C8);
  // Verde de acento (alcista).
  static const accent = Color(0xFF3FB950);
  // Verde para valores que suben.
  static const up = Color(0xFF3FB950);
  // Rojo para valores que bajan.
  static const down = Color(0xFFF85149);
  // Ámbar para advertencias/neutral.
  static const warn = Color(0xFFE3B341);
}

/// Construye el ThemeData oscuro que usa toda la app.
ThemeData buildTheme() {
  // Punto de partida: tema oscuro de Material 3.
  final base = ThemeData.dark(useMaterial3: true);
  // Devuelve una copia del tema con nuestros colores.
  return base.copyWith(
    // Color de fondo de las pantallas.
    scaffoldBackgroundColor: AppColors.bg,
    // Ajusta el esquema de color (primario y superficie).
    colorScheme: base.colorScheme.copyWith(
      // Color primario = acento verde.
      primary: AppColors.accent,
      // Superficie = color de panel.
      surface: AppColors.panel,
    ),
    // Color de lienzo general.
    canvasColor: AppColors.bg,
    // Color de las tarjetas (Card).
    cardColor: AppColors.panel,
    // Color de los divisores.
    dividerColor: AppColors.line,
    // Estilo de la barra superior (AppBar).
    appBarTheme: const AppBarTheme(
      // Fondo de la AppBar.
      backgroundColor: AppColors.bg,
      // Color del texto/íconos de la AppBar.
      foregroundColor: AppColors.txt,
      // Sin sombra.
      elevation: 0,
    ),
    // Aplica colores de texto claros a toda la tipografía.
    textTheme: base.textTheme.apply(
      // Color del cuerpo del texto.
      bodyColor: AppColors.txt,
      // Color de títulos grandes.
      displayColor: AppColors.txt,
    ),
    // Estilo por defecto de los campos de texto (TextField).
    inputDecorationTheme: InputDecorationTheme(
      // Fondo relleno.
      filled: true,
      // Color de relleno.
      fillColor: AppColors.head,
      // Color del texto de sugerencia (hint).
      hintStyle: const TextStyle(color: AppColors.mut),
      // Relleno interior del campo.
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      // Borde normal.
      border: OutlineInputBorder(
        // Esquinas redondeadas.
        borderRadius: BorderRadius.circular(10),
        // Color del borde.
        borderSide: const BorderSide(color: AppColors.line),
      ),
      // Borde cuando el campo está habilitado.
      enabledBorder: OutlineInputBorder(
        // Esquinas redondeadas.
        borderRadius: BorderRadius.circular(10),
        // Color del borde.
        borderSide: const BorderSide(color: AppColors.line),
      ),
      // Borde cuando el campo está enfocado.
      focusedBorder: OutlineInputBorder(
        // Esquinas redondeadas.
        borderRadius: BorderRadius.circular(10),
        // Borde verde de acento al enfocar.
        borderSide: const BorderSide(color: AppColors.accent),
      ),
    ),
    // Estilo por defecto de los botones rellenos (FilledButton).
    filledButtonTheme: FilledButtonThemeData(
      // Define el estilo.
      style: FilledButton.styleFrom(
        // Fondo verde de acento.
        backgroundColor: AppColors.accent,
        // Texto negro (contraste sobre verde).
        foregroundColor: Colors.black,
        // Esquinas redondeadas.
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
  );
}
