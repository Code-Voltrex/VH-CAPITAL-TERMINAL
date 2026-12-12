// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números.
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Modelo de análisis (resultado por acción).
import '../models/analysis.dart';
// Servicio de mercado (analyzeStock).
import '../services/market_service.dart';
// Pantalla de análisis (al tocar un ticker en el encabezado).
import 'stock_screen.dart';

/// Comparador: pone hasta 4 acciones lado a lado con sus métricas clave.
class CompareScreen extends StatefulWidget {
  // Constructor constante.
  const CompareScreen({super.key});
  // Crea el estado.
  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

// Estado del comparador.
class _CompareScreenState extends State<CompareScreen> {
  // Controlador del campo para añadir un ticker.
  final _input = TextEditingController();
  // Lista de tickers en comparación (máximo 4).
  final List<String> _tickers = [];
  // Análisis por ticker (null = cargando).
  final Map<String, Analysis?> _data = {};
  // Tickers que fallaron al cargar.
  final Set<String> _errors = {};
  // Formateador de números (2 decimales).
  final _nf = NumberFormat('#,##0.00');
  // Orden de las métricas a comparar (filas de la tabla).
  static const _metrics = [
    'Precio',
    'Cambio %',
    'RSI',
    'Tendencia',
    'P/E',
    'ROE',
    'Nº Graham',
    'vs Graham',
  ];

  // Añade un ticker a la comparación y carga su análisis.
  Future<void> _add([String? t]) async {
    // Toma el texto (parámetro o campo), en mayúsculas y sin espacios.
    final sym = (t ?? _input.text).trim().toUpperCase();
    // Ignora si está vacío, ya está, o si ya hay 4.
    if (sym.isEmpty || _tickers.contains(sym) || _tickers.length >= 4) return;
    // Limpia el campo de entrada.
    _input.clear();
    // Añade el ticker y márcalo como "cargando".
    setState(() {
      // Agrega a la lista.
      _tickers.add(sym);
      // Marca cargando (null).
      _data[sym] = null;
      // Quita de errores por si estaba.
      _errors.remove(sym);
    });
    // Carga el análisis de la acción.
    try {
      // Pide el análisis completo.
      final a = await MarketService.analyzeStock(sym);
      // Guarda el resultado si sigue montado y el ticker sigue en la lista.
      if (mounted && _tickers.contains(sym)) setState(() => _data[sym] = a);
      // Si falla, márcalo como error.
    } catch (_) {
      // Marca error para ese ticker.
      if (mounted) setState(() => _errors.add(sym));
    }
  }

  // Quita un ticker de la comparación.
  void _remove(String sym) {
    // Actualiza el estado eliminando el ticker y sus datos.
    setState(() {
      // Quita de la lista.
      _tickers.remove(sym);
      // Quita sus datos.
      _data.remove(sym);
      // Quita de errores.
      _errors.remove(sym);
    });
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(title: const Text('Comparar acciones')),
      // Cuerpo.
      body: Column(
        // Contenido.
        children: [
          // Fila para añadir un ticker.
          Padding(
            // Margen.
            padding: const EdgeInsets.all(14),
            // Fila: campo + botón.
            child: Row(
              // Contenido.
              children: [
                // Campo de texto (sin autofill).
                Expanded(
                  // TextField.
                  child: TextField(
                    // Controlador.
                    controller: _input,
                    // Mayúsculas automáticas.
                    textCapitalization: TextCapitalization.characters,
                    // Sin autocorrección.
                    autocorrect: false,
                    // Sin sugerencias.
                    enableSuggestions: false,
                    // Sin autofill de contraseña.
                    autofillHints: null,
                    // Sugerencia.
                    decoration: const InputDecoration(
                        hintText: 'Añade un ticker (máx. 4)'),
                    // Añade al presionar Enter.
                    onSubmitted: (_) => _add(),
                  ),
                ),
                // Separación.
                const SizedBox(width: 10),
                // Botón añadir.
                FilledButton(
                  // Acción: añadir.
                  onPressed: _add,
                  // Texto.
                  child: const Padding(
                    // Relleno.
                    padding: EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                    // Texto.
                    child: Text('Añadir',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
          // Contenido principal: mensaje o tabla comparativa.
          Expanded(
            // Si no hay tickers, muestra una guía; si hay, la tabla.
            child: _tickers.isEmpty
                // Mensaje guía.
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                          'Añade 2 a 4 acciones para compararlas lado a lado.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.mut)),
                    ),
                  )
                // Tabla comparativa con scroll vertical.
                : SingleChildScrollView(
                    // Margen.
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    // La tabla.
                    child: _table(),
                  ),
          ),
        ],
      ),
    );
  }

  // Construye la tabla comparativa (fila por métrica, columna por ticker).
  Widget _table() {
    // Bordes suaves entre celdas.
    final border = BorderSide(color: AppColors.line, width: 0.6);
    // Construye la tabla.
    return Table(
      // Bordes internos horizontales.
      border: TableBorder(horizontalInside: border),
      // La primera columna (etiquetas) es fija; el resto se reparte.
      columnWidths: const {0: FixedColumnWidth(92)},
      // Alinea el contenido de las celdas al centro vertical.
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      // Filas de la tabla.
      children: [
        // Fila de encabezado con los tickers.
        _headerRow(),
        // Una fila por métrica.
        ..._metrics.map(_metricRow),
      ],
    );
  }

  // Fila de encabezado: celda vacía + un ticker por columna (con × para quitar).
  TableRow _headerRow() => TableRow(
        // Celdas del encabezado.
        children: [
          // Celda vacía (esquina).
          const SizedBox(height: 44),
          // Una celda por ticker.
          ..._tickers.map((t) => Padding(
                // Relleno.
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                // Columna: ticker (clickeable) + botón quitar.
                child: Column(
                  // Contenido.
                  children: [
                    // Ticker que abre su análisis al tocarlo.
                    GestureDetector(
                      // Acción: abrir análisis.
                      onTap: () => Navigator.push(context,
                          MaterialPageRoute(
                              builder: (_) => StockScreen(symbol: t))),
                      // Texto del ticker.
                      child: Text(t,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14)),
                    ),
                    // Botón "×" para quitar el ticker de la comparación.
                    GestureDetector(
                      // Acción: quitar.
                      onTap: () => _remove(t),
                      // Ícono pequeño de cerrar.
                      child: const Padding(
                        // Relleno.
                        padding: EdgeInsets.only(top: 2),
                        // Texto "quitar".
                        child: Text('× quitar',
                            style: TextStyle(
                                color: AppColors.mut, fontSize: 10.5)),
                      ),
                    ),
                  ],
                ),
              )),
        ],
      );

  // Fila de una métrica: etiqueta + valor por ticker.
  TableRow _metricRow(String metric) => TableRow(
        // Celdas de la fila.
        children: [
          // Celda de la etiqueta de la métrica.
          Padding(
            // Relleno.
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            // Texto de la etiqueta.
            child: Text(metric,
                style: const TextStyle(color: AppColors.mut, fontSize: 12)),
          ),
          // Una celda de valor por ticker.
          ..._tickers.map((t) => Padding(
                // Relleno.
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                // Valor de la métrica para ese ticker.
                child: _valueCell(t, metric),
              )),
        ],
      );

  // Devuelve el widget de valor de una métrica para un ticker.
  Widget _valueCell(String ticker, String metric) {
    // Si el ticker falló, muestra un guion rojo.
    if (_errors.contains(ticker)) {
      // Guion de error.
      return const Text('—', style: TextStyle(color: AppColors.down));
    }
    // Análisis del ticker (null = cargando).
    final a = _data[ticker];
    // Si aún carga, muestra puntos suspensivos.
    if (a == null) {
      // Indicador de carga textual.
      return const Text('…', style: TextStyle(color: AppColors.mut));
    }
    // Calcula el texto y color del valor según la métrica.
    final vc = _metricValue(a, metric);
    // Texto del valor con su color.
    return Text(vc.$1,
        style: TextStyle(
            color: vc.$2 ?? AppColors.txt,
            fontWeight: FontWeight.w700,
            fontSize: 13));
  }

  // Devuelve (texto, color?) de una métrica a partir del análisis.
  (String, Color?) _metricValue(Analysis a, String metric) {
    // Cotización.
    final q = a.quote;
    // Fundamentales.
    final f = a.fundamentals;
    // Según la métrica pedida.
    switch (metric) {
      // Precio.
      case 'Precio':
        // Precio con formato.
        return ('\$${_nf.format(q.price)}', null);
      // Cambio porcentual (coloreado).
      case 'Cambio %':
        // Texto + color por signo.
        return (
          '${q.changePct >= 0 ? '+' : ''}${q.changePct.toStringAsFixed(2)}%',
          q.changePct >= 0 ? AppColors.up : AppColors.down
        );
      // RSI (coloreado por zona).
      case 'RSI':
        // Sin dato.
        if (a.rsi == null) return ('—', null);
        // Color: rojo sobrecompra, verde sobreventa, ámbar medio.
        final c = a.rsi! >= 70
            ? AppColors.down
            : (a.rsi! <= 30 ? AppColors.up : AppColors.warn);
        // Texto + color.
        return (a.rsi!.toStringAsFixed(0), c);
      // Tendencia (coloreada por veredicto).
      case 'Tendencia':
        // Color por veredicto.
        final c = a.verdictColor > 0
            ? AppColors.up
            : (a.verdictColor < 0 ? AppColors.down : AppColors.warn);
        // Texto + color.
        return (a.trend, c);
      // P/E.
      case 'P/E':
        // Valor o guion.
        return (f['pe'] == null ? '—' : f['pe']!.toStringAsFixed(2), null);
      // ROE en %.
      case 'ROE':
        // Valor o guion.
        return (
          f['roe'] == null ? '—' : '${f['roe']!.toStringAsFixed(1)}%',
          null
        );
      // Número de Graham.
      case 'Nº Graham':
        // Valor o guion.
        return (
          f['graham'] == null ? '—' : '\$${f['graham']!.toStringAsFixed(2)}',
          null
        );
      // Margen vs Graham (valor intrínseco menos precio, en %).
      case 'vs Graham':
        // Sin Graham no hay margen.
        if (f['graham'] == null || q.price <= 0) return ('—', null);
        // Margen de seguridad en %.
        final ms = ((f['graham']! - q.price) / q.price) * 100;
        // Texto + color por signo (verde si el activo está barato vs Graham).
        return (
          '${ms >= 0 ? '+' : ''}${ms.toStringAsFixed(0)}%',
          ms >= 0 ? AppColors.up : AppColors.down
        );
      // Caso por defecto.
      default:
        // Vacío.
        return ('', null);
    }
  }
}
