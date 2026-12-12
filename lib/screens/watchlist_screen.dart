// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números.
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Modelo de cada candidata.
import '../models/watch_item.dart';
// Servicio de la watchlist (Supabase).
import '../services/watchlist_service.dart';
// Servicio de mercado (consulta ligera precio+RSI).
import '../services/market_service.dart';
// Logo/inicial del activo.
import '../widgets/asset_logo.dart';
// Pantalla de análisis (al tocar una candidata).
import 'stock_screen.dart';

/// Pantalla de la Watchlist: candidatas del usuario con precio/RSI en vivo,
/// distancia al precio objetivo y aviso cuando entran en zona de compra.
class WatchlistScreen extends StatefulWidget {
  // Constructor constante.
  const WatchlistScreen({super.key});
  // Crea el estado.
  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

// Estado de la pantalla de watchlist.
class _WatchlistScreenState extends State<WatchlistScreen> {
  // Lista de candidatas (null mientras carga).
  List<WatchItem>? _items;
  // Formateador de números (2 decimales).
  final _nf = NumberFormat('#,##0.00');

  // Al iniciar, carga la lista.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga la watchlist.
    _load();
  }

  // Carga la watchlist desde Supabase.
  Future<void> _load() async {
    // Pide la lista al servicio.
    final list = await WatchlistService.list();
    // Actualiza el estado si el widget sigue montado.
    if (mounted) setState(() => _items = list);
  }

  // Elimina una candidata y recarga.
  Future<void> _remove(String ticker) async {
    // Borra en Supabase.
    await WatchlistService.remove(ticker);
    // Recarga la lista.
    await _load();
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior con título y botón de añadir.
      appBar: AppBar(
        // Título.
        title: const Text('Watchlist'),
        // Acciones: botón "+" para añadir candidata.
        actions: [
          // Ícono de añadir.
          IconButton(
            // Ícono "+".
            icon: const Icon(Icons.add),
            // Abre el diálogo de añadir.
            onPressed: _addDialog,
          ),
        ],
      ),
      // Cuerpo según el estado de carga.
      body: _items == null
          // Mientras carga: spinner.
          ? const Center(child: CircularProgressIndicator())
          // Si está vacía: mensaje; si no: la lista.
          : (_items!.isEmpty ? _empty() : _list()),
    );
  }

  // Mensaje cuando no hay candidatas.
  Widget _empty() => const Center(
        // Relleno.
        child: Padding(
          // Margen.
          padding: EdgeInsets.all(24),
          // Texto guía.
          child: Text(
              'Tu watchlist está vacía.\nToca "+" para añadir una candidata.',
              // Centrado.
              textAlign: TextAlign.center,
              // Estilo apagado.
              style: TextStyle(color: AppColors.mut)),
        ),
      );

  // Lista de tarjetas de candidatas.
  Widget _list() => RefreshIndicator(
        // Al deslizar hacia abajo, recarga.
        onRefresh: _load,
        // Lista desplazable.
        child: ListView.separated(
          // Margen.
          padding: const EdgeInsets.all(14),
          // Cantidad de elementos.
          itemCount: _items!.length,
          // Separador entre tarjetas.
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          // Construye cada tarjeta.
          itemBuilder: (_, i) => _card(_items![i]),
        ),
      );

  // Tarjeta de una candidata (carga su precio/RSI en vivo).
  Widget _card(WatchItem it) {
    // Tarjeta con tap para abrir el análisis.
    return InkWell(
      // Al tocar, abre la pantalla de análisis del ticker.
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => StockScreen(symbol: it.ticker))),
      // Bordes redondeados del área táctil.
      borderRadius: BorderRadius.circular(12),
      // Contenedor con estilo de tarjeta.
      child: Container(
        // Relleno interno.
        padding: const EdgeInsets.all(12),
        // Estilo.
        decoration: BoxDecoration(
            // Fondo de panel.
            color: AppColors.panel,
            // Esquinas.
            borderRadius: BorderRadius.circular(12),
            // Borde.
            border: Border.all(color: AppColors.line)),
        // Contenido: logo + datos + borrar.
        child: Row(
          // Alinea al centro vertical.
          children: [
            // Logo/inicial del ticker.
            AssetLogo(symbol: it.ticker, size: 34),
            // Separación.
            const SizedBox(width: 12),
            // Datos (ticker + precio/RSI en vivo).
            Expanded(
              // Carga asíncrona del precio y RSI.
              child: FutureBuilder<Map<String, double?>>(
                // Consulta ligera precio+RSI.
                future: MarketService.priceAndRsi(it.ticker),
                // Construye según el estado.
                builder: (context, snap) {
                  // Datos (o null mientras carga).
                  final d = snap.data;
                  // Precio actual (o null).
                  final price = d?['price'];
                  // Cambio porcentual (o null).
                  final chg = d?['changePct'];
                  // RSI (o null).
                  final rsi = d?['rsi'];
                  // ¿Está en zona de compra? (precio ≤ objetivo o RSI ≤ alerta).
                  final enZona = (it.target != null &&
                          price != null &&
                          price <= it.target!) ||
                      (it.rsiAlert != null &&
                          rsi != null &&
                          rsi <= it.rsiAlert!);
                  // Columna con la información.
                  return Column(
                    // Alinea a la izquierda.
                    crossAxisAlignment: CrossAxisAlignment.start,
                    // Ocupa el alto mínimo.
                    mainAxisSize: MainAxisSize.min,
                    // Contenido.
                    children: [
                      // Fila: ticker + badge "En zona" si aplica.
                      Row(
                        // Contenido.
                        children: [
                          // Ticker en negrita.
                          Text(it.ticker,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 15)),
                          // Separación.
                          const SizedBox(width: 8),
                          // Badge de alerta si está en zona.
                          if (enZona)
                            // Contenedor del badge.
                            Container(
                              // Relleno del badge.
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              // Estilo verde translúcido.
                              decoration: BoxDecoration(
                                  color: AppColors.accent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(20)),
                              // Texto del badge.
                              child: const Text('🔔 En zona',
                                  style: TextStyle(
                                      color: AppColors.accent,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                      // Separación.
                      const SizedBox(height: 3),
                      // Línea con precio, cambio y RSI (o "cargando…").
                      Text(
                        // Si aún no hay datos, muestra "Cargando…".
                        price == null
                            ? 'Cargando…'
                            // Precio + cambio% + RSI.
                            : '\$${_nf.format(price)}   ${(chg ?? 0) >= 0 ? '+' : ''}${(chg ?? 0).toStringAsFixed(2)}%'
                                '${rsi != null ? '   RSI ${rsi.toStringAsFixed(0)}' : ''}',
                        // Estilo apagado.
                        style: const TextStyle(
                            color: AppColors.mut, fontSize: 12.5),
                      ),
                      // Si hay objetivo, muestra la distancia hasta él.
                      if (it.target != null && price != null)
                        // Texto de distancia al objetivo.
                        Text(
                          // Objetivo + distancia %.
                          'Objetivo \$${_nf.format(it.target)} · '
                          '${(((it.target! - price) / price) * 100).toStringAsFixed(1)}%',
                          // Color según si ya llegó (verde) o falta (apagado).
                          style: TextStyle(
                              color: price <= it.target!
                                  ? AppColors.accent
                                  : AppColors.mut,
                              fontSize: 11.5),
                        ),
                    ],
                  );
                },
              ),
            ),
            // Botón de eliminar la candidata.
            IconButton(
              // Ícono de basura.
              icon: const Icon(Icons.delete_outline, color: AppColors.mut),
              // Al pulsar, elimina y recarga.
              onPressed: () => _remove(it.ticker),
            ),
          ],
        ),
      ),
    );
  }

  // Diálogo para añadir una candidata (ticker + objetivo + alerta RSI).
  Future<void> _addDialog() async {
    // Controlador del ticker.
    final tk = TextEditingController();
    // Controlador del precio objetivo.
    final tg = TextEditingController();
    // Controlador de la alerta de RSI.
    final rs = TextEditingController();
    // Muestra el diálogo y espera el resultado (true = guardar).
    final ok = await showDialog<bool>(
      // Contexto.
      context: context,
      // Constructor del diálogo.
      builder: (_) => AlertDialog(
        // Fondo del diálogo.
        backgroundColor: AppColors.panel,
        // Título.
        title: const Text('Añadir candidata'),
        // Contenido: tres campos.
        content: Column(
          // Alto mínimo.
          mainAxisSize: MainAxisSize.min,
          // Campos.
          children: [
            // Campo del ticker (sin autofill).
            TextField(
              // Controlador.
              controller: tk,
              // Mayúsculas automáticas.
              textCapitalization: TextCapitalization.characters,
              // Sin autofill.
              autofillHints: null,
              // Sugerencia.
              decoration: const InputDecoration(hintText: 'Ticker (ej. NVDA)'),
            ),
            // Separación.
            const SizedBox(height: 10),
            // Campo del precio objetivo (numérico, opcional).
            TextField(
              // Controlador.
              controller: tg,
              // Teclado numérico con decimales.
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              // Sin autofill.
              autofillHints: null,
              // Sugerencia.
              decoration:
                  const InputDecoration(hintText: 'Precio objetivo (opcional)'),
            ),
            // Separación.
            const SizedBox(height: 10),
            // Campo de la alerta de RSI (numérico, opcional).
            TextField(
              // Controlador.
              controller: rs,
              // Teclado numérico.
              keyboardType: TextInputType.number,
              // Sin autofill.
              autofillHints: null,
              // Sugerencia.
              decoration:
                  const InputDecoration(hintText: 'Alerta RSI ≤ (opcional)'),
            ),
          ],
        ),
        // Botones del diálogo.
        actions: [
          // Botón cancelar (devuelve false).
          TextButton(
            // Cierra sin guardar.
            onPressed: () => Navigator.pop(context, false),
            // Texto.
            child: const Text('Cancelar'),
          ),
          // Botón añadir (devuelve true).
          FilledButton(
            // Cierra guardando.
            onPressed: () => Navigator.pop(context, true),
            // Texto.
            child: const Text('Añadir'),
          ),
        ],
      ),
    );
    // Si canceló o el ticker está vacío, no hace nada.
    if (ok != true || tk.text.trim().isEmpty) return;
    // Guarda la candidata en Supabase (convierte los números si vienen).
    await WatchlistService.add(
      // Ticker.
      tk.text.trim(),
      // Precio objetivo (o null si no es número).
      target: double.tryParse(tg.text.trim()),
      // Alerta de RSI (o null).
      rsiAlert: double.tryParse(rs.text.trim()),
    );
    // Recarga la lista con la nueva candidata.
    await _load();
  }
}
