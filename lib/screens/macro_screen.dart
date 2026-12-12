// Widgets de Material Design.
import 'package:flutter/material.dart';
// Formateo de números y fechas.
import 'package:intl/intl.dart';
// Colores del tema.
import '../theme.dart';
// Servicio macro (indicadores, curva y noticias vía proxy).
import '../services/macro_service.dart';
// Tarjeta de KPI reutilizable.
import '../widgets/kpi_card.dart';

/// Pantalla Macro y Geopolítica: riesgo global, indicadores en vivo,
/// curva de bonos y feed de noticias reales del mercado.
class MacroScreen extends StatefulWidget {
  // Constructor constante.
  const MacroScreen({super.key});
  // Crea el estado.
  @override
  State<MacroScreen> createState() => _MacroScreenState();
}

// Estado de la pantalla macro.
class _MacroScreenState extends State<MacroScreen> {
  // Indicadores (null mientras carga).
  List<Map<String, dynamic>>? _ind;
  // Curva de bonos.
  List<Map<String, dynamic>> _yld = [];
  // Noticias del mercado.
  List<Map<String, dynamic>> _news = [];
  // ¿Hubo error al cargar?
  String? _error;
  // Formateador de números (2 decimales).
  final _nf = NumberFormat('#,##0.00');

  // Al iniciar, carga todo.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga macro + curva + noticias.
    _load();
  }

  // Carga indicadores, curva y noticias en paralelo.
  Future<void> _load() async {
    // Reinicia el estado de error.
    if (mounted) setState(() => _error = null);
    // Protege las llamadas de red.
    try {
      // Pide las tres fuentes en paralelo.
      final results = await Future.wait([
        // Indicadores macro.
        MacroService.indicators(),
        // Curva de bonos.
        MacroService.yields(),
        // Noticias del mercado.
        MacroService.news(),
      ]);
      // Actualiza el estado si sigue montado.
      if (mounted) {
        // setState con los datos.
        setState(() {
          // Indicadores.
          _ind = results[0];
          // Curva.
          _yld = results[1];
          // Noticias.
          _news = results[2];
        });
      }
      // Si algo falla, guarda el mensaje de error.
    } catch (e) {
      // Muestra el error en la UI.
      if (mounted) {
        setState(() => _error =
            'No se pudo cargar la macro. Revisa tu conexión.');
      }
    }
  }

  // Busca el valor del VIX entre los indicadores (para el semáforo).
  double? get _vix {
    // Si no hay indicadores, null.
    if (_ind == null) return null;
    // Recorre buscando el VIX.
    for (final m in _ind!) {
      // Si es el VIX, devuelve su precio.
      if (m['label'] == 'VIX') return (m['price'] as num?)?.toDouble();
    }
    // Si no está, null.
    return null;
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(title: const Text('Macro y Geopolítica')),
      // Cuerpo según el estado.
      body: _error != null
          // Si hubo error, muestra el mensaje centrado.
          ? Center(
              child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(_error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.mut))))
          // Si aún no hay indicadores, spinner.
          : _ind == null
              ? const Center(child: CircularProgressIndicator())
              // Con datos: contenido con pull-to-refresh.
              : RefreshIndicator(
                  // Recarga al deslizar.
                  onRefresh: _load,
                  // Lista desplazable.
                  child: ListView(
                    // Margen.
                    padding: const EdgeInsets.all(16),
                    // Secciones.
                    children: [
                      // Semáforo de riesgo global (según VIX).
                      _riskBanner(),
                      // Separación.
                      const SizedBox(height: 16),
                      // Título de indicadores.
                      const Text('Indicadores en vivo',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      // Separación.
                      const SizedBox(height: 8),
                      // Rejilla de indicadores.
                      _indicatorsGrid(),
                      // Separación.
                      const SizedBox(height: 18),
                      // Título de la curva de bonos.
                      const Text('Curva de bonos (Tesoro EE.UU.)',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      // Separación.
                      const SizedBox(height: 8),
                      // Fila de rendimientos + nota de pendiente.
                      _yieldsRow(),
                      // Separación.
                      const SizedBox(height: 18),
                      // Título del feed de noticias.
                      const Text('Contexto · noticias del mercado',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      // Separación.
                      const SizedBox(height: 8),
                      // Lista de noticias (o mensaje si vacía).
                      if (_news.isEmpty)
                        // Mensaje si no hay noticias.
                        const Text('Sin noticias por ahora.',
                            style: TextStyle(color: AppColors.mut))
                      else
                        // Genera una fila por noticia.
                        ..._news.map(_newsRow),
                      // Espacio final.
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
    );
  }

  // Banner de riesgo global según el nivel del VIX.
  Widget _riskBanner() {
    // Valor del VIX (o null).
    final v = _vix;
    // Nivel textual y color según el VIX.
    String nivel;
    // Color del banner.
    Color color;
    // Sin VIX: nivel desconocido.
    if (v == null) {
      // Texto neutro.
      nivel = 'Riesgo: sin dato';
      // Color ámbar.
      color = AppColors.warn;
      // VIX bajo (<15): riesgo bajo.
    } else if (v < 15) {
      // Texto.
      nivel = 'Riesgo BAJO · mercado tranquilo';
      // Verde.
      color = AppColors.up;
      // VIX medio (15–25): riesgo medio.
    } else if (v <= 25) {
      // Texto.
      nivel = 'Riesgo MEDIO · cautela';
      // Ámbar.
      color = AppColors.warn;
      // VIX alto (>25): riesgo alto.
    } else {
      // Texto.
      nivel = 'Riesgo ALTO · alta volatilidad';
      // Rojo.
      color = AppColors.down;
    }
    // Contenedor del banner.
    return Container(
      // Ancho completo.
      width: double.infinity,
      // Relleno.
      padding: const EdgeInsets.all(14),
      // Estilo translúcido con el color del nivel.
      decoration: BoxDecoration(
          // Fondo con opacidad baja.
          color: color.withOpacity(0.12),
          // Esquinas.
          borderRadius: BorderRadius.circular(12),
          // Borde.
          border: Border.all(color: color.withOpacity(0.5))),
      // Contenido en columna.
      child: Column(
        // Alinea a la izquierda.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Filas.
        children: [
          // Nivel de riesgo.
          Text(nivel,
              style: TextStyle(color: color, fontWeight: FontWeight.w800)),
          // Detalle con el valor del VIX.
          Text(
              v == null
                  // Sin VIX.
                  ? 'No se pudo leer el VIX.'
                  // Con VIX: valor + guía.
                  : 'VIX ${v.toStringAsFixed(2)} — el "índice del miedo". Alto = más nerviosismo.',
              style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
        ],
      ),
    );
  }

  // Rejilla de tarjetas de indicadores (precio + cambio%).
  Widget _indicatorsGrid() => GridView.count(
        // 2 columnas.
        crossAxisCount: 2,
        // Se ajusta al contenido.
        shrinkWrap: true,
        // No hace scroll propio.
        physics: const NeverScrollableScrollPhysics(),
        // Espacio vertical.
        mainAxisSpacing: 8,
        // Espacio horizontal.
        crossAxisSpacing: 8,
        // Relación ancho/alto de cada celda.
        childAspectRatio: 2.4,
        // Una tarjeta por indicador.
        children: _ind!.map((m) {
          // Precio.
          final price = (m['price'] as num?)?.toDouble() ?? 0;
          // Cambio%.
          final chg = (m['changePct'] as num?)?.toDouble() ?? 0;
          // Color según suba o baje.
          final c = chg >= 0 ? AppColors.up : AppColors.down;
          // Tarjeta KPI con etiqueta = label y valor = precio + cambio%.
          return KpiCard(
            // Etiqueta del indicador.
            label: m['label'].toString(),
            // Precio + cambio% en dos líneas.
            value:
                '${_nf.format(price)}\n${chg >= 0 ? '+' : ''}${chg.toStringAsFixed(2)}%',
            // Color del cambio.
            color: c,
          );
        }).toList(),
      );

  // Fila de rendimientos de la curva + nota de pendiente (10a vs 3m).
  Widget _yieldsRow() {
    // Mapa rápido plazo->rendimiento para calcular la pendiente.
    final map = <String, double>{};
    // Rellena el mapa.
    for (final y in _yld) {
      // Guarda el rendimiento por etiqueta.
      map[y['label'].toString()] = (y['yield'] as num?)?.toDouble() ?? 0;
    }
    // Rendimiento a 10 años.
    final y10 = map['10 años'];
    // Rendimiento a 3 meses.
    final y3m = map['3 meses'];
    // Pendiente (10a - 3m); positiva = curva normal.
    final slope = (y10 != null && y3m != null) ? (y10 - y3m) : null;
    // Columna con las tarjetas y la nota.
    return Column(
      // Contenido.
      children: [
        // Fila de tarjetas de cada plazo.
        Row(
          // Distribuye el espacio.
          children: _yld.map((y) {
            // Rendimiento del plazo.
            final v = (y['yield'] as num?)?.toDouble() ?? 0;
            // Cada plazo ocupa una parte igual.
            return Expanded(
              // Margen entre tarjetas.
              child: Padding(
                // Separación horizontal.
                padding: const EdgeInsets.symmetric(horizontal: 3),
                // Tarjeta con plazo y rendimiento.
                child: KpiCard(
                    // Plazo.
                    label: y['label'].toString(),
                    // Rendimiento en %.
                    value: '${v.toStringAsFixed(2)}%'),
              ),
            );
          }).toList(),
        ),
        // Separación.
        const SizedBox(height: 8),
        // Nota de la pendiente de la curva (si se pudo calcular).
        if (slope != null)
          // Alinea a la izquierda.
          Align(
            // Izquierda.
            alignment: Alignment.centerLeft,
            // Texto de la pendiente y su lectura.
            child: Text(
                // Pendiente + interpretación (invertida = señal recesiva).
                'Pendiente 10a–3m: ${slope >= 0 ? '+' : ''}${slope.toStringAsFixed(2)} pp · ${slope < 0 ? 'invertida (señal clásica de recesión)' : 'normal'}',
                style: TextStyle(
                    color: slope < 0 ? AppColors.down : AppColors.mut,
                    fontSize: 12)),
          ),
      ],
    );
  }

  // Fila de una noticia (titular + fuente + hace cuánto).
  Widget _newsRow(Map<String, dynamic> n) {
    // Epoch en segundos de la noticia.
    final ts = (n['datetime'] as int?) ?? 0;
    // Texto de "hace cuánto" (o vacío si no hay fecha).
    final ago = ts > 0 ? _timeAgo(ts) : '';
    // Fila con viñeta + texto.
    return Padding(
      // Margen vertical.
      padding: const EdgeInsets.symmetric(vertical: 7),
      // Fila.
      child: Row(
        // Alinea arriba.
        crossAxisAlignment: CrossAxisAlignment.start,
        // Contenido.
        children: [
          // Viñeta.
          const Text('•  ', style: TextStyle(color: AppColors.accent)),
          // Texto de la noticia (se expande).
          Expanded(
            // Columna con titular + fuente/fecha.
            child: Column(
              // Alinea a la izquierda.
              crossAxisAlignment: CrossAxisAlignment.start,
              // Contenido.
              children: [
                // Titular.
                Text(n['headline'].toString(),
                    style: const TextStyle(
                        color: AppColors.txt, fontSize: 13, height: 1.35)),
                // Fuente + hace cuánto.
                Text(
                    '${n['source']}${ago.isNotEmpty ? ' · $ago' : ''}',
                    style: const TextStyle(
                        color: AppColors.mut, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Convierte un epoch (segundos) en un texto tipo "hace 2 h".
  String _timeAgo(int epochSec) {
    // Diferencia en minutos entre ahora y la noticia.
    final mins = (DateTime.now().millisecondsSinceEpoch ~/ 1000 - epochSec) ~/ 60;
    // Menos de 60 min: en minutos.
    if (mins < 60) return 'hace ${mins}m';
    // Menos de 24 h: en horas.
    if (mins < 1440) return 'hace ${mins ~/ 60}h';
    // Si no, en días.
    return 'hace ${mins ~/ 1440}d';
  }
}
