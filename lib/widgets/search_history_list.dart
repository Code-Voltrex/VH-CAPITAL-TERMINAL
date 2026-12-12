// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';
// Servicio del historial (fuente de datos + acciones).
import '../services/search_history.dart';
// Modelo de cada elemento.
import '../models/search_item.dart';
// Logo del activo con respaldo a inicial.
import 'asset_logo.dart';

/// Lista del historial de búsqueda: cada activo con su icono, clickeable para
/// reabrirlo, y una "×" a la derecha para eliminarlo individualmente.
class SearchHistoryList extends StatelessWidget {
  // Callback cuando se toca un elemento (para navegar a su análisis).
  final void Function(SearchItem item) onTap;
  // Constructor.
  const SearchHistoryList({super.key, required this.onTap});

  // Construye el widget.
  @override
  Widget build(BuildContext context) {
    // Se reconstruye cuando cambia el historial (AnimatedBuilder escucha).
    return AnimatedBuilder(
      // Escucha la instancia del historial (ChangeNotifier).
      animation: SearchHistory.instance,
      // Constructor que se llama en cada cambio.
      builder: (context, _) {
        // Lista actual de elementos.
        final items = SearchHistory.instance.items;
        // Si no hay historial, no muestra nada.
        if (items.isEmpty) return const SizedBox.shrink();
        // Columna con encabezado + chips.
        return Column(
          // Alineado a la izquierda.
          crossAxisAlignment: CrossAxisAlignment.start,
          // Contenido.
          children: [
            // Fila del encabezado (título + "Borrar todo").
            Row(
              // Separa extremos.
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              // Contenido.
              children: [
                // Título de la sección.
                const Text('🕘  BÚSQUEDAS RECIENTES',
                    style: TextStyle(
                        color: AppColors.mut,
                        fontSize: 11,
                        letterSpacing: .5,
                        fontWeight: FontWeight.w700)),
                // Botón para borrar todo el historial.
                TextButton(
                  // Acción: limpiar historial.
                  onPressed: () => SearchHistory.instance.clear(),
                  // Texto del botón.
                  child: const Text('Borrar todo',
                      style: TextStyle(color: AppColors.mut, fontSize: 11)),
                ),
              ],
            ),
            // Separación.
            const SizedBox(height: 6),
            // Los chips se acomodan y saltan de línea (Wrap).
            Wrap(
              // Espacio horizontal entre chips.
              spacing: 8,
              // Espacio vertical entre filas.
              runSpacing: 8,
              // Convierte cada elemento en un chip.
              children: items.map((it) => _chip(context, it)).toList(),
            ),
          ],
        );
      },
    );
  }

  // Construye un chip del historial (icono + símbolo + "×").
  Widget _chip(BuildContext context, SearchItem it) {
    // Contenedor con forma de píldora.
    return Container(
      // Estilo del chip.
      decoration: BoxDecoration(
          // Fondo oscuro.
          color: const Color(0xFF10151F),
          // Bordes muy redondeados (píldora).
          borderRadius: BorderRadius.circular(20),
          // Borde de línea.
          border: Border.all(color: AppColors.line)),
      // Relleno interno.
      padding: const EdgeInsets.only(left: 5, right: 4, top: 4, bottom: 4),
      // Fila con parte clickeable + botón de borrar.
      child: Row(
        // Ancho mínimo necesario.
        mainAxisSize: MainAxisSize.min,
        // Contenido.
        children: [
          // Zona clickeable (icono + símbolo) que reabre el activo.
          InkWell(
            // Acción al tocar: navegar al análisis.
            onTap: () => onTap(it),
            // Fila con icono + símbolo.
            child: Row(
              // Ancho mínimo.
              mainAxisSize: MainAxisSize.min,
              // Contenido.
              children: [
                // Logo del activo (o inicial de respaldo).
                AssetLogo(symbol: it.symbol, url: it.logo, size: 26),
                // Separación.
                const SizedBox(width: 7),
                // Símbolo en negrita.
                Text(it.symbol,
                    style: const TextStyle(
                        color: AppColors.txt,
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
              ],
            ),
          ),
          // Separación.
          const SizedBox(width: 4),
          // Botón "×" para eliminar SOLO este elemento.
          InkWell(
            // Área táctil redonda.
            borderRadius: BorderRadius.circular(20),
            // Acción: eliminar este símbolo del historial.
            onTap: () => SearchHistory.instance.remove(it.symbol),
            // Ícono de cerrar.
            child: const Padding(
              // Relleno del ícono.
              padding: EdgeInsets.all(3),
              // La "×".
              child: Icon(Icons.close, size: 15, color: AppColors.mut),
            ),
          ),
        ],
      ),
    );
  }
}
