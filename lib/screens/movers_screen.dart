// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números.
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Servicio de mercado (método movers).
import '../services/market_service.dart';
// Logo/inicial del activo.
import '../widgets/asset_logo.dart';
// Pantalla de análisis (al tocar una fila).
import 'stock_screen.dart';

/// Top del día: mayores subidas y caídas del mercado (datos reales de Yahoo).
class MoversScreen extends StatefulWidget {
  // Constructor constante.
  const MoversScreen({super.key});
  // Crea el estado.
  @override
  State<MoversScreen> createState() => _MoversScreenState();
}

// Estado de la pantalla Top del día.
class _MoversScreenState extends State<MoversScreen> {
  // Mayores subidas (null mientras carga).
  List<Map<String, dynamic>>? _gainers;
  // Mayores caídas.
  List<Map<String, dynamic>> _losers = [];
  // ¿Mostrar subidas (true) o caídas (false)?
  bool _showGainers = true;
  // Mensaje de error (o null).
  String? _error;
  // Formateador de números.
  final _nf = NumberFormat('#,##0.00');

  // Al iniciar, carga los datos.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga subidas y caídas.
    _load();
  }

  // Carga subidas y caídas en paralelo.
  Future<void> _load() async {
    // Limpia el error previo.
    if (mounted) setState(() => _error = null);
    // Protege las llamadas de red.
    try {
      // Pide subidas y caídas a la vez.
      final results = await Future.wait([
        // Mayores subidas.
        MarketService.movers('day_gainers'),
        // Mayores caídas.
        MarketService.movers('day_losers'),
      ]);
      // Actualiza el estado si sigue montado.
      if (mounted) {
        // setState con los datos.
        setState(() {
          // Subidas.
          _gainers = results[0];
          // Caídas.
          _losers = results[1];
        });
      }
      // Si falla, muestra error.
    } catch (e) {
      // Guarda el mensaje de error.
      if (mounted) {
        setState(() =>
            _error = 'No se pudo cargar el Top del día. Intenta de nuevo.');
      }
    }
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Lista actualmente visible según el toggle.
    final list = _showGainers ? (_gainers ?? []) : _losers;
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(title: const Text('Top del día')),
      // Cuerpo según el estado.
      body: _error != null
          // Error centrado.
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.mut))))
          // Si aún no cargó, spinner.
          : _gainers == null
              ? const Center(child: CircularProgressIndicator())
              // Con datos: toggle + lista.
              : Column(
                  // Contenido.
                  children: [
                    // Selector Subidas/Caídas.
                    Padding(
                      // Margen.
                      padding: const EdgeInsets.all(14),
                      // El selector.
                      child: _toggle(),
                    ),
                    // La lista ocupa el resto.
                    Expanded(
                      // Lista con pull-to-refresh.
                      child: RefreshIndicator(
                        // Recarga al deslizar.
                        onRefresh: _load,
                        // Lista separada.
                        child: ListView.separated(
                          // Margen.
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          // Cantidad de filas.
                          itemCount: list.length,
                          // Separador.
                          separatorBuilder: (_, __) =>
                              const Divider(color: AppColors.line, height: 1),
                          // Construye cada fila.
                          itemBuilder: (_, i) => _row(list[i]),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  // Selector segmentado Subidas/Caídas.
  Widget _toggle() => Container(
        // Estilo del contenedor.
        decoration: BoxDecoration(
            // Fondo.
            color: AppColors.head,
            // Esquinas.
            borderRadius: BorderRadius.circular(10)),
        // Relleno.
        padding: const EdgeInsets.all(4),
        // Fila con los dos segmentos.
        child: Row(children: [
          // Segmento subidas.
          _seg('▲ Subidas', _showGainers,
              () => setState(() => _showGainers = true), AppColors.up),
          // Segmento caídas.
          _seg('▼ Caídas', !_showGainers,
              () => setState(() => _showGainers = false), AppColors.down),
        ]),
      );

  // Construye un segmento del selector.
  Widget _seg(String t, bool active, VoidCallback onTap, Color activeColor) =>
      // Ocupa la mitad.
      Expanded(
        // Detecta toques.
        child: GestureDetector(
          // Acción al tocar.
          onTap: onTap,
          // Contenedor con estilo según activo.
          child: Container(
            // Relleno vertical.
            padding: const EdgeInsets.symmetric(vertical: 9),
            // Fondo del color si activo.
            decoration: BoxDecoration(
                // Color según estado.
                color: active ? activeColor : Colors.transparent,
                // Esquinas.
                borderRadius: BorderRadius.circular(8)),
            // Texto del segmento.
            child: Text(t,
                // Centrado.
                textAlign: TextAlign.center,
                // Color del texto según estado.
                style: TextStyle(
                    color: active ? Colors.black : AppColors.mut,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
        ),
      );

  // Fila de un activo (logo + símbolo/nombre + precio/cambio%).
  Widget _row(Map<String, dynamic> m) {
    // Símbolo.
    final sym = m['symbol'].toString();
    // Precio.
    final price = (m['price'] as num?)?.toDouble() ?? 0;
    // Cambio%.
    final chg = (m['changePct'] as num?)?.toDouble() ?? 0;
    // Color según suba o baje.
    final c = chg >= 0 ? AppColors.up : AppColors.down;
    // Fila táctil que abre el análisis.
    return InkWell(
      // Al tocar, abre el análisis del símbolo.
      onTap: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => StockScreen(symbol: sym))),
      // Contenido de la fila.
      child: Padding(
        // Relleno vertical.
        padding: const EdgeInsets.symmetric(vertical: 11),
        // Fila.
        child: Row(
          // Contenido.
          children: [
            // Logo/inicial.
            AssetLogo(symbol: sym, size: 32),
            // Separación.
            const SizedBox(width: 12),
            // Símbolo + nombre.
            Expanded(
              // Columna.
              child: Column(
                // Alinea a la izquierda.
                crossAxisAlignment: CrossAxisAlignment.start,
                // Contenido.
                children: [
                  // Símbolo.
                  Text(sym,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14)),
                  // Nombre (una línea, con puntos suspensivos si es largo).
                  Text(m['name'].toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.mut, fontSize: 11.5)),
                ],
              ),
            ),
            // Precio + cambio% a la derecha.
            Column(
              // Alinea a la derecha.
              crossAxisAlignment: CrossAxisAlignment.end,
              // Contenido.
              children: [
                // Precio.
                Text('\$${_nf.format(price)}',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                // Cambio% con color.
                Text('${chg >= 0 ? '+' : ''}${chg.toStringAsFixed(2)}%',
                    style: TextStyle(color: c, fontSize: 12.5)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
