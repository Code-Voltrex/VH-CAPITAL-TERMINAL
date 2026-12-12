// Cliente del proxy (Yahoo passthrough + Finnhub provider).
import 'api_client.dart';

/// Datos macro en vivo (índices, riesgo, divisa, commodities, bonos) + noticias.
/// Todo real vía proxy: Yahoo Finance (mercado/bonos) y Finnhub (noticias).
class MacroService {
  // Convierte dinámico a double (0 si no se puede).
  static double _d(dynamic v) =>
      v == null ? 0 : (v is num ? v.toDouble() : double.tryParse('$v') ?? 0);

  // Consulta un símbolo de Yahoo y devuelve precio + cambio% del día.
  static Future<Map<String, double>> _yq(String symbol) async {
    // Pide 5 días de datos para tener precio y cierre previo.
    final j = await ApiClient.passthrough(
        'https://query1.finance.yahoo.com/v8/finance/chart/$symbol?range=5d&interval=1d');
    // Bloque principal del chart (o null).
    final res = (((j?['chart']?['result']) as List?)?.isNotEmpty ?? false)
        // Primer resultado.
        ? j['chart']['result'][0]
        // Null si no hay.
        : null;
    // Metadatos (precio y cierre previo).
    final meta = (res?['meta'] as Map?) ?? {};
    // Precio actual.
    final price = _d(meta['regularMarketPrice']);
    // Cierre previo (para el cambio%).
    final prev = _d(meta['chartPreviousClose'] ?? meta['previousClose']);
    // Cambio porcentual (0 si no hay cierre previo).
    final chg = prev > 0 ? ((price - prev) / prev) * 100 : 0.0;
    // Devuelve precio y cambio%.
    return {'price': price, 'changePct': chg};
  }

  // Etiqueta + símbolo de cada indicador macro (Yahoo).
  static const _indicators = <List<String>>[
    // S&P 500.
    ['S&P 500', '^GSPC'],
    // NASDAQ.
    ['NASDAQ', '^IXIC'],
    // Dow Jones.
    ['Dow Jones', '^DJI'],
    // VIX (índice de miedo/volatilidad).
    ['VIX', '^VIX'],
    // Índice del dólar (DXY).
    ['Dólar (DXY)', 'DX-Y.NYB'],
    // Oro.
    ['Oro', 'GC=F'],
    // Petróleo WTI.
    ['Petróleo WTI', 'CL=F'],
    // Bitcoin.
    ['Bitcoin', 'BTC-USD'],
  ];

  // Etiqueta + símbolo de cada plazo de la curva de bonos (Yahoo, en %).
  static const _yields = <List<String>>[
    // 3 meses.
    ['3 meses', '^IRX'],
    // 5 años.
    ['5 años', '^FVX'],
    // 10 años.
    ['10 años', '^TNX'],
    // 30 años.
    ['30 años', '^TYX'],
  ];

  // Devuelve todos los indicadores macro con su precio y cambio%.
  static Future<List<Map<String, dynamic>>> indicators() async {
    // Consulta todos los símbolos en paralelo.
    final data = await Future.wait(_indicators.map((row) async {
      // Cotiza el símbolo.
      final q = await _yq(row[1]);
      // Arma el mapa con etiqueta + datos.
      return {
        // Etiqueta legible.
        'label': row[0],
        // Símbolo (para navegar si se quiere).
        'symbol': row[1],
        // Precio.
        'price': q['price'],
        // Cambio%.
        'changePct': q['changePct'],
      };
    }));
    // Devuelve la lista.
    return data;
  }

  // Devuelve los rendimientos de la curva de bonos (en %).
  static Future<List<Map<String, dynamic>>> yields() async {
    // Consulta cada plazo en paralelo.
    final data = await Future.wait(_yields.map((row) async {
      // Cotiza el símbolo del bono.
      final q = await _yq(row[1]);
      // Arma el mapa con plazo + rendimiento.
      return {
        // Plazo (etiqueta).
        'label': row[0],
        // Rendimiento (precio del índice = yield en %).
        'yield': q['price'],
      };
    }));
    // Devuelve la curva.
    return data;
  }

  // Devuelve titulares reales del mercado (Finnhub) como feed de contexto.
  static Future<List<Map<String, dynamic>>> news() async {
    // Pide las noticias generales del mercado.
    final j = await ApiClient.provider('finnhub', 'news?category=general');
    // Si no es lista, devuelve vacío.
    if (j is! List) return [];
    // Toma las primeras 15 y extrae los campos útiles.
    return j.take(15).map<Map<String, dynamic>>((e) {
      // Cada elemento es un mapa.
      final m = Map<String, dynamic>.from(e as Map);
      // Devuelve titular, fuente y fecha (epoch en segundos).
      return {
        // Titular.
        'headline': (m['headline'] ?? '').toString(),
        // Fuente.
        'source': (m['source'] ?? '').toString(),
        // Fecha (epoch segundos -> int).
        'datetime': (m['datetime'] is num) ? (m['datetime'] as num).toInt() : 0,
      };
    }).toList();
  }
}
