// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números.
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Modelos de posición y transacción.
import '../models/holding.dart';
import '../models/transaction.dart';
// Servicios de portafolio y de mercado (precios).
import '../services/portfolio_service.dart';
import '../services/market_service.dart';
// Widgets reutilizables.
import '../widgets/asset_logo.dart';
import '../widgets/kpi_card.dart';
// Pantalla de análisis (al tocar una posición).
import 'stock_screen.dart';

/// Pantalla de Cartera: posiciones con P&L, distancia al +15% y Journal DCA.
class PortfolioScreen extends StatefulWidget {
  // Constructor constante.
  const PortfolioScreen({super.key});
  // Crea el estado.
  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

// Estado de la pantalla de cartera.
class _PortfolioScreenState extends State<PortfolioScreen> {
  // Posiciones (null mientras carga).
  List<Holding>? _holdings;
  // Transacciones del Journal DCA.
  List<Tx> _txs = [];
  // Precios actuales por ticker (se cargan tras las posiciones).
  final Map<String, double> _prices = {};
  // Config del inversor (DCA, máx posiciones, % consolidar).
  Map<String, double> _cfg = {'dca': 400, 'maxPos': 6, 'pct': 15};
  // Formateador de números (2 decimales).
  final _nf = NumberFormat('#,##0.00');

  // Al iniciar, carga todo.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga cartera + journal + precios.
    _load();
  }

  // Carga posiciones, transacciones, config y precios en vivo.
  Future<void> _load() async {
    // Pide posiciones, transacciones y config en paralelo.
    final results = await Future.wait([
      // Posiciones.
      PortfolioService.holdings(),
      // Transacciones (journal).
      PortfolioService.transactions(),
      // Config del perfil.
      PortfolioService.settings(),
    ]);
    // Posiciones tipadas.
    final hs = results[0] as List<Holding>;
    // Transacciones tipadas.
    final txs = results[1] as List<Tx>;
    // Config tipada.
    final cfg = results[2] as Map<String, double>;
    // Carga el precio actual de cada posición en paralelo.
    await Future.wait(hs.map((h) async {
      // Consulta ligera de precio+RSI.
      final d = await MarketService.priceAndRsi(h.ticker);
      // Guarda el precio (o 0 si no vino).
      _prices[h.ticker] = d['price'] ?? 0;
    }));
    // Actualiza el estado si sigue montado.
    if (mounted) {
      // setState con todos los datos.
      setState(() {
        // Guarda posiciones.
        _holdings = hs;
        // Guarda transacciones.
        _txs = txs;
        // Guarda config.
        _cfg = cfg;
      });
    }
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior con título y botón de registrar compra.
      appBar: AppBar(
        // Título.
        title: const Text('Mi Cartera'),
        // Acción: registrar compra (+).
        actions: [
          // Botón "+".
          IconButton(
            // Ícono.
            icon: const Icon(Icons.add),
            // Texto de ayuda.
            tooltip: 'Registrar compra',
            // Abre el diálogo.
            onPressed: _addDialog,
          ),
        ],
      ),
      // Cuerpo según carga.
      body: _holdings == null
          // Spinner mientras carga.
          ? const Center(child: CircularProgressIndicator())
          // Contenido con pull-to-refresh.
          : RefreshIndicator(
              // Recarga al deslizar.
              onRefresh: _load,
              // Lista desplazable.
              child: ListView(
                // Margen.
                padding: const EdgeInsets.all(16),
                // Secciones.
                children: [
                  // Cabecera de totales.
                  _header(),
                  // Separación.
                  const SizedBox(height: 18),
                  // Título de posiciones.
                  const Text('Posiciones',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  // Separación.
                  const SizedBox(height: 8),
                  // Si no hay posiciones, mensaje; si hay, las tarjetas.
                  if (_holdings!.isEmpty)
                    // Mensaje vacío.
                    const Padding(
                      // Margen.
                      padding: EdgeInsets.symmetric(vertical: 10),
                      // Texto.
                      child: Text(
                          'Aún no tienes posiciones. Toca "+" para registrar tu primera compra.',
                          style: TextStyle(color: AppColors.mut)),
                    )
                  else
                    // Genera una tarjeta por posición.
                    ..._holdings!.map(_posCard),
                  // Separación.
                  const SizedBox(height: 20),
                  // Título del Journal.
                  const Text('Journal DCA',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                  // Separación.
                  const SizedBox(height: 8),
                  // Journal (o mensaje si está vacío).
                  if (_txs.isEmpty)
                    // Mensaje vacío del journal.
                    const Text('Sin compras registradas todavía.',
                        style: TextStyle(color: AppColors.mut))
                  else
                    // Genera una fila por transacción.
                    ..._txs.map(_txRow),
                  // Espacio final.
                  const SizedBox(height: 30),
                ],
              ),
            ),
    );
  }

  // Cabecera con los totales de la cartera.
  Widget _header() {
    // Total invertido (suma de cantidad*costo promedio).
    double invertido = 0;
    // Valor de mercado actual (suma de cantidad*precio actual).
    double valor = 0;
    // Recorre las posiciones para acumular.
    for (final h in _holdings!) {
      // Suma lo invertido.
      invertido += h.invertido;
      // Precio actual (o 0).
      final price = _prices[h.ticker] ?? 0;
      // Suma el valor de mercado.
      valor += h.cantidad * price;
    }
    // Ganancia/pérdida total.
    final pnl = valor - invertido;
    // Porcentaje de P&L (evita dividir por cero).
    final pnlPct = invertido > 0 ? (pnl / invertido) * 100 : 0;
    // Color del P&L.
    final pnlColor = pnl >= 0 ? AppColors.up : AppColors.down;
    // Columna con KPIs + contador de posiciones.
    return Column(
      // Contenido.
      children: [
        // Fila de tres KPIs.
        Row(
          // Contenido.
          children: [
            // Invertido.
            Expanded(
                child: KpiCard(
                    label: 'Invertido',
                    value: '\$${_nf.format(invertido)}')),
            // Separación.
            const SizedBox(width: 8),
            // Valor de mercado.
            Expanded(
                child: KpiCard(
                    label: 'Valor', value: '\$${_nf.format(valor)}')),
            // Separación.
            const SizedBox(width: 8),
            // P&L con color.
            Expanded(
                child: KpiCard(
                    label: 'P&L',
                    value:
                        '${pnl >= 0 ? '+' : ''}${_nf.format(pnl)}\n${pnlPct.toStringAsFixed(1)}%',
                    color: pnlColor)),
          ],
        ),
        // Separación.
        const SizedBox(height: 8),
        // Contador de posiciones respecto al máximo (tu regla: 6).
        Align(
          // Alinea a la izquierda.
          alignment: Alignment.centerLeft,
          // Texto del contador.
          child: Text(
              'Posiciones ${_holdings!.length}/${_cfg['maxPos']!.toInt()} · DCA \$${_nf.format(_cfg['dca'])}/mes',
              style: const TextStyle(color: AppColors.mut, fontSize: 12)),
        ),
      ],
    );
  }

  // Tarjeta de una posición con P&L y distancia al +pct%.
  Widget _posCard(Holding h) {
    // Precio actual (o 0 si no cargó).
    final price = _prices[h.ticker] ?? 0;
    // Valor de mercado de la posición.
    final valor = h.cantidad * price;
    // Ganancia/pérdida en dólares.
    final pnl = valor - h.invertido;
    // Porcentaje de P&L vs costo promedio.
    final pnlPct = h.precioCompra > 0
        ? ((price - h.precioCompra) / h.precioCompra) * 100
        : 0;
    // Porcentaje objetivo de consolidación (tu regla: +15%).
    final pct = _cfg['pct']!;
    // Precio objetivo (+pct% sobre el costo promedio).
    final objetivo = h.objetivo(pct);
    // ¿Ya alcanzó el +pct%?
    final alcanzado = price >= objetivo && price > 0;
    // Color del P&L.
    final c = pnl >= 0 ? AppColors.up : AppColors.down;
    // Tarjeta con tap al análisis.
    return Padding(
      // Margen inferior entre tarjetas.
      padding: const EdgeInsets.only(bottom: 10),
      // Área táctil.
      child: InkWell(
        // Abre el análisis del ticker.
        onTap: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => StockScreen(symbol: h.ticker))),
        // Bordes del área táctil.
        borderRadius: BorderRadius.circular(12),
        // Contenedor con estilo de tarjeta.
        child: Container(
          // Relleno.
          padding: const EdgeInsets.all(12),
          // Estilo.
          decoration: BoxDecoration(
              // Fondo.
              color: AppColors.panel,
              // Esquinas.
              borderRadius: BorderRadius.circular(12),
              // Borde.
              border: Border.all(color: AppColors.line)),
          // Fila: logo + datos + P&L.
          child: Row(
            // Contenido.
            children: [
              // Logo/inicial.
              AssetLogo(symbol: h.ticker, size: 34),
              // Separación.
              const SizedBox(width: 12),
              // Datos de la posición.
              Expanded(
                // Columna.
                child: Column(
                  // Alinea a la izquierda.
                  crossAxisAlignment: CrossAxisAlignment.start,
                  // Contenido.
                  children: [
                    // Fila: ticker + badge "+pct% alcanzado".
                    Row(
                      // Contenido.
                      children: [
                        // Ticker.
                        Text(h.ticker,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15)),
                        // Separación.
                        const SizedBox(width: 8),
                        // Badge si alcanzó el objetivo.
                        if (alcanzado)
                          // Contenedor del badge.
                          Container(
                            // Relleno.
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            // Estilo verde.
                            decoration: BoxDecoration(
                                color: AppColors.accent.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20)),
                            // Texto.
                            child: Text('✓ +${pct.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                    color: AppColors.accent,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                    // Separación.
                    const SizedBox(height: 3),
                    // Cantidad y costo promedio.
                    Text(
                        '${_nf.format(h.cantidad)} acc · costo prom \$${_nf.format(h.precioCompra)}',
                        style: const TextStyle(
                            color: AppColors.mut, fontSize: 12)),
                    // Precio actual y distancia al objetivo (si no alcanzado).
                    Text(
                        price == 0
                            // Si no cargó el precio.
                            ? 'Cargando precio…'
                            // Precio actual + estado del objetivo.
                            : 'Precio \$${_nf.format(price)}'
                                '${alcanzado ? '' : ' · faltan ${(((objetivo - price) / price) * 100).toStringAsFixed(1)}% al +${pct.toStringAsFixed(0)}%'}',
                        style: const TextStyle(
                            color: AppColors.mut, fontSize: 11.5)),
                  ],
                ),
              ),
              // Bloque de P&L a la derecha.
              Column(
                // Alinea a la derecha.
                crossAxisAlignment: CrossAxisAlignment.end,
                // Contenido.
                children: [
                  // Valor de mercado.
                  Text('\$${_nf.format(valor)}',
                      style:
                          const TextStyle(fontWeight: FontWeight.w800)),
                  // P&L con color.
                  Text(
                      '${pnl >= 0 ? '+' : ''}${_nf.format(pnl)} (${pnlPct.toStringAsFixed(1)}%)',
                      style: TextStyle(color: c, fontSize: 12)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Fila de una transacción del Journal DCA.
  Widget _txRow(Tx t) => Padding(
        // Margen vertical.
        padding: const EdgeInsets.symmetric(vertical: 6),
        // Fila: fecha/ticker/pares@precio + monto.
        child: Row(
          // Separa extremos.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          // Contenido.
          children: [
            // Texto de la izquierda (fecha + ticker + detalle).
            Expanded(
              // Columna.
              child: Column(
                // Alinea a la izquierda.
                crossAxisAlignment: CrossAxisAlignment.start,
                // Contenido.
                children: [
                  // Ticker + pares @ precio.
                  Text(
                      '${t.ticker} · ${_nf.format(t.pares)} @ \$${_nf.format(t.precio)}',
                      style: const TextStyle(
                          color: AppColors.txt,
                          fontWeight: FontWeight.w600,
                          fontSize: 13)),
                  // Fecha + nota (si hay).
                  Text('${t.fecha}${t.nota != null && t.nota!.isNotEmpty ? ' · ${t.nota}' : ''}',
                      style: const TextStyle(
                          color: AppColors.mut, fontSize: 11)),
                ],
              ),
            ),
            // Monto total de la compra.
            Text('\$${_nf.format(t.monto)}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  // Diálogo para registrar una compra (ticker + pares + precio + nota).
  Future<void> _addDialog() async {
    // Controlador del ticker.
    final tk = TextEditingController();
    // Controlador de los pares.
    final pa = TextEditingController();
    // Controlador del precio.
    final pr = TextEditingController();
    // Controlador de la nota.
    final nt = TextEditingController();
    // Muestra el diálogo y espera resultado.
    final ok = await showDialog<bool>(
      // Contexto.
      context: context,
      // Constructor del diálogo.
      builder: (_) => AlertDialog(
        // Fondo.
        backgroundColor: AppColors.panel,
        // Título.
        title: const Text('Registrar compra'),
        // Contenido con scroll (por si el teclado achica).
        content: SingleChildScrollView(
          // Columna de campos.
          child: Column(
            // Alto mínimo.
            mainAxisSize: MainAxisSize.min,
            // Campos.
            children: [
              // Ticker.
              TextField(
                // Controlador.
                controller: tk,
                // Mayúsculas.
                textCapitalization: TextCapitalization.characters,
                // Sin autofill.
                autofillHints: null,
                // Sugerencia.
                decoration:
                    const InputDecoration(hintText: 'Ticker (ej. NVDA)'),
              ),
              // Separación.
              const SizedBox(height: 10),
              // Pares/acciones.
              TextField(
                // Controlador.
                controller: pa,
                // Teclado numérico.
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                // Sin autofill.
                autofillHints: null,
                // Sugerencia.
                decoration:
                    const InputDecoration(hintText: 'Pares / acciones'),
              ),
              // Separación.
              const SizedBox(height: 10),
              // Precio.
              TextField(
                // Controlador.
                controller: pr,
                // Teclado numérico.
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                // Sin autofill.
                autofillHints: null,
                // Sugerencia.
                decoration:
                    const InputDecoration(hintText: 'Precio de compra'),
              ),
              // Separación.
              const SizedBox(height: 10),
              // Nota opcional.
              TextField(
                // Controlador.
                controller: nt,
                // Sin autofill.
                autofillHints: null,
                // Sugerencia.
                decoration:
                    const InputDecoration(hintText: 'Nota (opcional)'),
              ),
            ],
          ),
        ),
        // Botones.
        actions: [
          // Cancelar.
          TextButton(
            // Cierra sin guardar.
            onPressed: () => Navigator.pop(context, false),
            // Texto.
            child: const Text('Cancelar'),
          ),
          // Registrar.
          FilledButton(
            // Cierra guardando.
            onPressed: () => Navigator.pop(context, true),
            // Texto.
            child: const Text('Registrar'),
          ),
        ],
      ),
    );
    // Valida: canceló, o faltan pares/precio.
    final pares = double.tryParse(pa.text.trim());
    // Precio parseado.
    final precio = double.tryParse(pr.text.trim());
    // Si canceló o faltan datos clave, sale.
    if (ok != true || tk.text.trim().isEmpty || pares == null || precio == null) {
      // No hace nada.
      return;
    }
    // Registra la compra (inserta tx + recalcula costo promedio).
    await PortfolioService.addBuy(
      // Ticker.
      tk.text.trim(),
      // Pares.
      pares: pares,
      // Precio.
      precio: precio,
      // Nota (o null si vacía).
      nota: nt.text.trim().isEmpty ? null : nt.text.trim(),
    );
    // Recarga la cartera con la nueva compra.
    await _load();
  }
}
