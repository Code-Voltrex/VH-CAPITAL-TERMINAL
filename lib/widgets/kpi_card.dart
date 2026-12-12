// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';

/// Tarjeta de KPI: etiqueta arriba y valor abajo (estilo del terminal).
class KpiCard extends StatelessWidget {
  // Texto de la etiqueta (p.ej. "RSI (14)").
  final String label;
  // Valor a mostrar (p.ej. "58").
  final String value;
  // Color opcional del valor (para semáforo de RSI/tendencia).
  final Color? color;
  // Constructor.
  const KpiCard(
      {super.key, required this.label, required this.value, this.color});

  // Construye la tarjeta.
  @override
  Widget build(BuildContext context) {
    // Contenedor con estilo de tarjeta.
    return Container(
      // Relleno interno.
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
      // Estilo de la tarjeta.
      decoration: BoxDecoration(
        // Fondo de panel.
        color: AppColors.panel,
        // Esquinas redondeadas.
        borderRadius: BorderRadius.circular(12),
        // Borde de línea.
        border: Border.all(color: AppColors.line),
      ),
      // Contenido en columna.
      child: Column(
        // Alineado a la izquierda.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Ocupa el alto mínimo.
        mainAxisSize: MainAxisSize.min,
        // Filas.
        children: [
          // Etiqueta en mayúsculas y apagada.
          Text(label.toUpperCase(),
              style: const TextStyle(
                  color: AppColors.mut, fontSize: 10.5, letterSpacing: .4)),
          // Separación.
          const SizedBox(height: 5),
          // Valor grande (con color opcional).
          Text(value,
              style: TextStyle(
                  color: color ?? AppColors.txt,
                  fontSize: 17,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
