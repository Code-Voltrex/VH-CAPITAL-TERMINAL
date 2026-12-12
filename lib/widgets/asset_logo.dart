// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';

/// Logo de un activo. Si la imagen no carga, muestra la inicial del símbolo.
class AssetLogo extends StatelessWidget {
  // Símbolo del activo (para la inicial de respaldo).
  final String symbol;
  // URL del logo (puede ser null).
  final String? url;
  // Tamaño (ancho=alto) del logo.
  final double size;
  // Constructor.
  const AssetLogo(
      {super.key, required this.symbol, this.url, this.size = 28});

  // Construye el widget.
  @override
  Widget build(BuildContext context) {
    // Respaldo: círculo con la inicial del símbolo.
    final letter = Container(
      // Ancho.
      width: size,
      // Alto.
      height: size,
      // Centra la letra.
      alignment: Alignment.center,
      // Fondo circular.
      decoration: const BoxDecoration(
          color: AppColors.head, shape: BoxShape.circle),
      // Primera letra del símbolo (o "?").
      child: Text(
        // Toma la primera letra si existe.
        symbol.isNotEmpty ? symbol[0] : '?',
        // Estilo de la letra.
        style: TextStyle(
            color: AppColors.accent,
            fontWeight: FontWeight.w800,
            fontSize: size * 0.45),
      ),
    );
    // Si no hay URL, devuelve directamente el respaldo con la inicial.
    if (url == null) return letter;
    // Si hay URL, intenta cargar la imagen en un círculo.
    return ClipOval(
      // Contenedor con fondo blanco (los logos suelen ser sobre blanco).
      child: Container(
        // Ancho.
        width: size,
        // Alto.
        height: size,
        // Fondo blanco.
        color: Colors.white,
        // Imagen de red con manejo de error.
        child: Image.network(
          // URL del logo.
          url!,
          // Ancho.
          width: size,
          // Alto.
          height: size,
          // Ajuste sin recortar.
          fit: BoxFit.contain,
          // Si falla la carga, muestra la inicial de respaldo.
          errorBuilder: (_, __, ___) => letter,
        ),
      ),
    );
  }
}
