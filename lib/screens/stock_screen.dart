// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números (miles y decimales).
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Modelo de análisis (resultado a mostrar).
import '../models/analysis.dart';
// Servicio de mercado (Finnhub/Yahoo/CryptoCompare vía proxy).
import '../services/market_service.dart';
// Historial de búsqueda (para registrar el activo consultado).
import '../services/search_history.dart';
// Servicio de watchlist (para el botón "añadir a watchlist").
import '../services/watchlist_service.dart';
// Servicio de IA (registro de consulta y evento, Fase 0).
import '../services/ai_service.dart';
// Tarjeta de KPI reutilizable.
import '../widgets/kpi_card.dart';
// Logo del activo con fallback a la inicial.
import '../widgets/asset_logo.dart';

/// Pantalla de análisis de un activo (acción por defecto, o cripto si crypto=true).
class StockScreen extends StatefulWidget {
  // Símbolo a analizar.
  final String symbol;
  // ¿Es cripto? (cambia la fuente de datos).
  final bool crypto;
  // Constructor.
  const StockScreen({super.key, required this.symbol, this.crypto = false});
  // Crea el estado.
  @override
  State<StockScreen> createState() => _StockScreenState();
}

// Estado de la pantalla de análisis.
class _StockScreenState extends State<StockScreen> {
  // Future con el análisis (se carga una sola vez).
  late Future<Analysis> _future;

  // Se ejecuta al crear el widget.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Elige la fuente según sea cripto o acción y guarda el Future.
    _future = (widget.crypto
            // Análisis de cripto.
            ? MarketService.analyzeCrypto(widget.symbol)
            // Análisis de acción.
            : MarketService.analyzeStock(widget.symbol))
        // Cuando termina con éxito, registra en el historial con su logo.
        .then((a) {
      // Añade al historial (símbolo, tipo y logo obtenido del análisis).
      SearchHistory.instance.add(
          a.quote.symbol, widget.crypto ? 'crypto' : 'stock',
          logo: a.quote.logo);
      // Registra la consulta para el aprendizaje de la IA (Fase 0).
      AiService.logQuery(
          // Tipo de activo consultado.
          tipo: widget.crypto ? 'cripto' : 'accion',
          // Ticker consultado.
          ticker: a.quote.symbol,
          // La consulta (aquí, el propio símbolo analizado).
          consulta: a.quote.symbol,
          // Guarda el veredicto como respuesta resumida.
          respuesta: a.verdict);
      // Registra el evento de búsqueda (inteligencia colectiva).
      AiService.logEvent('busqueda', ticker: a.quote.symbol);
      // Registra la SEÑAL emitida (tendencia + precio) para medir su acierto (Fase 2).
      AiService.logSignal(a.quote.symbol, a.trend,
          precioSenal: a.quote.price, rsi: a.rsi);
      // Devuelve el análisis para el FutureBuilder.
      return a;
    });
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar (título = símbolo).
    return Scaffold(
      // Barra superior con el símbolo y (para acciones) botón de watchlist.
      appBar: AppBar(
        // Título = símbolo.
        title: Text(widget.symbol),
        // Acciones a la derecha.
        actions: [
          // Solo para acciones (la watchlist guarda tickers de acciones).
          if (!widget.crypto)
            // Botón para añadir a la watchlist.
            IconButton(
              // Ícono de marcador con "+".
              icon: const Icon(Icons.bookmark_add_outlined),
              // Texto de ayuda.
              tooltip: 'Añadir a watchlist',
              // Al pulsar: guarda y muestra confirmación.
              onPressed: () async {
                // Añade el ticker a la watchlist en Supabase.
                await WatchlistService.add(widget.symbol);
                // Si sigue montado, muestra un aviso.
                if (mounted) {
                  // SnackBar de confirmación.
                  ScaffoldMessenger.of(context).showSnackBar(
                    // Contenido del aviso.
                    SnackBar(
                        content:
                            Text('${widget.symbol} añadido a tu watchlist')),
                  );
                }
              },
            ),
        ],
      ),
      // Cuerpo que reacciona al Future del análisis.
      body: FutureBuilder<Analysis>(
        // Fuente de datos.
        future: _future,
        // Construye según el estado del Future.
        builder: (context, snap) {
          // Mientras carga, muestra un spinner centrado.
          if (snap.connectionState != ConnectionState.done) {
            // Indicador de progreso.
            return const Center(child: CircularProgressIndicator());
          }
          // Si hubo error, muestra un mensaje.
          if (snap.hasError) {
            // Mensaje centrado con el detalle del error.
            return Center(
              // Relleno.
              child: Padding(
                // Margen.
                padding: const EdgeInsets.all(24),
                // Texto del error.
                child: Text(
                    'No se pudo cargar "${widget.symbol}".\n${snap.error.toString().replaceAll('Exception: ', '')}',
                    // Centrado.
                    textAlign: TextAlign.center,
                    // Estilo apagado.
                    style: const TextStyle(color: AppColors.mut)),
              ),
            );
          }
          // Con datos: dibuja el cuerpo del análisis.
          return _body(snap.data!);
        },
      ),
    );
  }

  // Cuerpo con todos los datos del análisis.
  Widget _body(Analysis a) {
    // Cotización.
    final q = a.quote;
    // Formateador con separador de miles y 2 decimales.
    final nf = NumberFormat('#,##0.00');
    // ¿Sube el activo? (para colores).
    final up = q.up;
    // Lista desplazable con el contenido.
    return ListView(
      // Margen.
      padding: const EdgeInsets.all(16),
      // Secciones del análisis.
      children: [
        // Encabezado: logo + nombre + precio.
        Row(children: [
          // Logo del activo.
          AssetLogo(symbol: q.symbol, url: q.logo, size: 46),
          // Separación.
          const SizedBox(width: 12),
          // Nombre y símbolo (ocupan el espacio disponible).
          Expanded(
            // Columna con símbolo y nombre.
            child: Column(
              // Alineado a la izquierda.
              crossAxisAlignment: CrossAxisAlignment.start,
              // Contenido.
              children: [
                // Símbolo grande.
                Text(q.symbol,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800)),
                // Nombre en apagado.
                Text(q.name,
                    style:
                        const TextStyle(color: AppColors.mut, fontSize: 13)),
              ],
            ),
          ),
          // Precio y cambio a la derecha.
          Column(
            // Alineado a la derecha.
            crossAxisAlignment: CrossAxisAlignment.end,
            // Contenido.
            children: [
              // Precio con formato.
              Text('\$${nf.format(q.price)}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800)),
              // Cambio porcentual con flecha y color.
              Text('${up ? '▲ +' : '▼ '}${q.changePct.toStringAsFixed(2)}%',
                  style: TextStyle(
                      color: up ? AppColors.up : AppColors.down,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ]),
        // Sello de dato: hora exacta (FMP) + validación cruzada de fuentes.
        _stamp(a),
        // Separación.
        const SizedBox(height: 16),
        // Mini-gráfico si hay suficientes cierres.
        if (a.closes.length > 2)
          // Contenedor del gráfico.
          Container(
            // Alto del gráfico.
            height: 120,
            // Estilo del contenedor.
            decoration: BoxDecoration(
                // Fondo de panel.
                color: AppColors.panel,
                // Esquinas redondeadas.
                borderRadius: BorderRadius.circular(12),
                // Borde.
                border: Border.all(color: AppColors.line)),
            // Relleno interno.
            padding: const EdgeInsets.all(10),
            // Dibuja la línea con un CustomPainter.
            child: CustomPaint(
                painter: _Spark(a.closes, up), size: Size.infinite),
          ),
        // Separación.
        const SizedBox(height: 16),
        // Rejilla de KPIs (RSI, volumen, tendencia, medias, rango).
        GridView.count(
          // 3 columnas.
          crossAxisCount: 3,
          // Se ajusta al contenido.
          shrinkWrap: true,
          // No hace scroll propio (lo hace el ListView).
          physics: const NeverScrollableScrollPhysics(),
          // Espacio vertical entre celdas.
          mainAxisSpacing: 8,
          // Espacio horizontal entre celdas.
          crossAxisSpacing: 8,
          // Relación ancho/alto de cada celda.
          childAspectRatio: 1.5,
          // Celdas KPI.
          children: [
            // KPI de RSI con color según zona.
            KpiCard(
                // Etiqueta.
                label: 'RSI (14)',
                // Valor o "—".
                value: a.rsi == null ? '—' : a.rsi!.toStringAsFixed(0),
                // Color: rojo sobrecompra, verde sobreventa, ámbar medio.
                color: a.rsi == null
                    ? null
                    : (a.rsi! >= 70
                        ? AppColors.down
                        : a.rsi! <= 30
                            ? AppColors.up
                            : AppColors.warn)),
            // KPI de volumen.
            KpiCard(label: 'Volumen', value: _vol(q.volume)),
            // KPI de tendencia con color del veredicto.
            KpiCard(
                label: 'Tendencia',
                value: a.trend,
                color: _tc(a.verdictColor)),
            // KPI de SMA 50.
            KpiCard(
                label: 'SMA 50',
                value: a.sma50 == null ? '—' : '\$${nf.format(a.sma50)}'),
            // KPI de SMA 200.
            KpiCard(
                label: 'SMA 200',
                value: a.sma200 == null ? '—' : '\$${nf.format(a.sma200)}'),
            // KPI de rango de 52 semanas.
            KpiCard(
                label: 'Rango 52s',
                value: (q.yearLow != null && q.yearHigh != null)
                    ? '${nf.format(q.yearLow)}–${nf.format(q.yearHigh)}'
                    : '—'),
          ],
        ),
        // Si NO es cripto, muestra los fundamentales.
        if (!widget.crypto) ...[
          // Separación.
          const SizedBox(height: 10),
          // Bloque de fundamentales.
          _fundamentals(a),
        ],
        // Separación.
        const SizedBox(height: 16),
        // Banner de veredicto.
        _verdict(a),
        // Separación.
        const SizedBox(height: 14),
        // Lista de notas.
        _notes(a),
        // Espacio al final.
        const SizedBox(height: 30),
      ],
    );
  }

  // Sello con la hora exacta del dato (FMP) y la validación cruzada de fuentes.
  Widget _stamp(Analysis a) {
    // Si no hay marca de tiempo, no muestra nada.
    if (a.dataTime == null) return const SizedBox.shrink();
    // Convierte los milisegundos a fecha/hora local.
    final dt = DateTime.fromMillisecondsSinceEpoch(a.dataTime!);
    // Formatea como "dd-MMM HH:mm".
    final f = DateFormat('dd-MMM HH:mm').format(dt);
    // Texto de validación según cuántas fuentes confirmaron el precio.
    final conf = a.srcCount >= 2
        // Con 2 fuentes: confirmado si coinciden, o aviso de discrepancia.
        ? (a.srcAgree == true
            ? '✓ confirmado por 2 fuentes'
            : '⚠ discrepancia entre fuentes')
        // Con una sola fuente.
        : '1 fuente';
    // Fila con el sello (texto pequeño y apagado).
    return Padding(
      // Margen superior.
      padding: const EdgeInsets.only(top: 8),
      // Texto del sello.
      child: Text('Dato al $f · $conf',
          style: const TextStyle(color: AppColors.mut, fontSize: 11.5)),
    );
  }

  // Bloque con los fundamentales (P/E, ROE, deuda, dividendo, Graham).
  Widget _fundamentals(Analysis a) {
    // Mapa de fundamentales.
    final f = a.fundamentals;
    // Helper para formatear un valor (o "—"), con opción de porcentaje.
    String p(double? v, {bool pct = false}) => v == null
        ? '—'
        : (pct ? '${v.toStringAsFixed(1)}%' : v.toStringAsFixed(2));
    // Contenedor del bloque.
    return Container(
      // Relleno.
      padding: const EdgeInsets.all(14),
      // Estilo.
      decoration: BoxDecoration(
          // Fondo de panel.
          color: AppColors.panel,
          // Esquinas.
          borderRadius: BorderRadius.circular(12),
          // Borde.
          border: Border.all(color: AppColors.line)),
      // Contenido en columna.
      child: Column(
        // Alineado a la izquierda.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Filas.
        children: [
          // Título.
          const Text('Fundamentales (TTM)',
              style: TextStyle(fontWeight: FontWeight.w800)),
          // Separación.
          const SizedBox(height: 8),
          // P/E.
          _kv('P/E', p(f['pe'])),
          // ROE en %.
          _kv('ROE', p(f['roe'], pct: true)),
          // Deuda/Patrimonio.
          _kv('Deuda/Patrimonio', p(f['deuda'])),
          // Dividendo en %.
          _kv('Dividendo', p(f['dividendo'], pct: true)),
          // Número de Graham (valor intrínseco aproximado, desde FMP).
          _kv('Nº Graham',
              f['graham'] == null ? '—' : '\$${f['graham']!.toStringAsFixed(2)}'),
        ],
      ),
    );
  }

  // Fila clave-valor para los fundamentales.
  Widget _kv(String k, String v) => Padding(
        // Margen vertical.
        padding: const EdgeInsets.symmetric(vertical: 4),
        // Fila con clave a la izquierda y valor a la derecha.
        child: Row(
          // Separa extremos.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          // Contenido.
          children: [
            // Nombre del dato.
            Text(k, style: const TextStyle(color: AppColors.mut, fontSize: 13)),
            // Valor del dato.
            Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );

  // Banner del veredicto (color según tendencia).
  Widget _verdict(Analysis a) {
    // Color según el veredicto.
    final c = _tc(a.verdictColor);
    // Contenedor a lo ancho.
    return Container(
      // Ancho completo.
      width: double.infinity,
      // Relleno.
      padding: const EdgeInsets.all(14),
      // Estilo con color translúcido.
      decoration: BoxDecoration(
        // Fondo con opacidad baja del color.
        color: c.withOpacity(0.12),
        // Esquinas.
        borderRadius: BorderRadius.circular(12),
        // Borde con opacidad media.
        border: Border.all(color: c.withOpacity(0.5)),
      ),
      // Contenido en columna.
      child: Column(
        // Alineado a la izquierda.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Filas.
        children: [
          // Encabezado del veredicto con la tendencia.
          Text('Veredicto — ${a.trend}',
              style: TextStyle(color: c, fontWeight: FontWeight.w800)),
          // Separación.
          const SizedBox(height: 6),
          // Texto del veredicto.
          Text(a.verdict,
              style: const TextStyle(color: AppColors.txt, height: 1.4)),
        ],
      ),
    );
  }

  // Lista de notas (viñetas).
  Widget _notes(Analysis a) => Column(
        // Alineado a la izquierda.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Convierte cada nota en una fila con viñeta.
        children: a.notes
            .map((n) => Padding(
                  // Margen vertical.
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  // Fila viñeta + texto.
                  child: Row(
                    // Alinea arriba.
                    crossAxisAlignment: CrossAxisAlignment.start,
                    // Contenido.
                    children: [
                      // Viñeta verde.
                      const Text('•  ',
                          style: TextStyle(color: AppColors.accent)),
                      // Texto de la nota (se expande).
                      Expanded(
                          child: Text(n,
                              style: const TextStyle(
                                  color: AppColors.mut,
                                  fontSize: 13,
                                  height: 1.4))),
                    ],
                  ),
                ))
            .toList(),
      );

  // Convierte el código de color del veredicto en un Color real.
  Color _tc(int vc) =>
      // 1=verde, -1=rojo, 0=ámbar.
      vc > 0 ? AppColors.up : (vc < 0 ? AppColors.down : AppColors.warn);

  // Formatea el volumen a K/M/B.
  String _vol(double v) {
    // Miles de millones.
    if (v >= 1e9) return '${(v / 1e9).toStringAsFixed(2)}B';
    // Millones.
    if (v >= 1e6) return '${(v / 1e6).toStringAsFixed(2)}M';
    // Miles.
    if (v >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}K';
    // Valor tal cual.
    return v.toStringAsFixed(0);
  }
}

/// Pintor del mini-gráfico de línea (sparkline) con los cierres.
class _Spark extends CustomPainter {
  // Serie de cierres a dibujar.
  final List<double> data;
  // ¿Tendencia al alza? (color verde/rojo).
  final bool up;
  // Constructor.
  _Spark(this.data, this.up);

  // Dibuja la línea en el lienzo.
  @override
  void paint(Canvas canvas, Size size) {
    // Con menos de 2 puntos no hay línea.
    if (data.length < 2) return;
    // Valor mínimo de la serie.
    final lo = data.reduce((a, b) => a < b ? a : b);
    // Valor máximo de la serie.
    final hi = data.reduce((a, b) => a > b ? a : b);
    // Rango (evita división por cero).
    final rng = (hi - lo) == 0 ? 1 : (hi - lo);
    // Trazo del gráfico.
    final path = Path();
    // Convierte cada punto en coordenadas del lienzo.
    for (var i = 0; i < data.length; i++) {
      // Posición X proporcional al índice.
      final x = size.width * i / (data.length - 1);
      // Posición Y invertida y escalada al rango.
      final y = size.height - ((data[i] - lo) / rng) * size.height;
      // El primer punto mueve el lápiz; los demás trazan línea.
      if (i == 0) {
        // Mueve al inicio.
        path.moveTo(x, y);
      } else {
        // Traza hasta el punto.
        path.lineTo(x, y);
      }
    }
    // Estilo del trazo (color, grosor).
    final paint = Paint()
      // Verde si sube, rojo si baja.
      ..color = up ? AppColors.up : AppColors.down
      // Solo contorno (no relleno).
      ..style = PaintingStyle.stroke
      // Grosor de la línea.
      ..strokeWidth = 2
      // Uniones redondeadas.
      ..strokeJoin = StrokeJoin.round;
    // Dibuja el trazo.
    canvas.drawPath(path, paint);
  }

  // Solo repinta si cambian los datos.
  @override
  bool shouldRepaint(covariant _Spark old) => old.data != data;
}
