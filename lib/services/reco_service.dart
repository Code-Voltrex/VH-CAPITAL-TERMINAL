// SDK de Supabase (para llamar a las funciones RPC de recomendación).
import 'package:supabase_flutter/supabase_flutter.dart';

/// Recomendación colectiva (Fase 3). Llama a las funciones agregadas de la DB.
/// Todas devuelven solo tickers + totales (sin datos personales).
class RecoService {
  // Atajo al cliente de Supabase.
  static SupabaseClient get _c => Supabase.instance.client;

  // Convierte la respuesta de un RPC en una lista de tickers.
  static List<String> _tickers(dynamic data) {
    // Si no es lista, devuelve vacío.
    if (data is! List) return [];
    // Mapea cada fila a su 'ticker' y filtra vacíos.
    return data
        // Toma el campo ticker de cada fila.
        .map((e) => (e is Map ? (e['ticker'] ?? '') : '').toString())
        // Descarta cadenas vacías.
        .where((s) => s.isNotEmpty)
        // Convierte a lista.
        .toList();
  }

  /// Tendencias: los tickers más buscados por todos (últimos 30 días).
  static Future<List<String>> tendencias({int limite = 8}) async {
    // Protege la llamada de red.
    try {
      // Ejecuta la función ia_trending.
      final data = await _c.rpc('ia_trending', params: {'limite': limite});
      // Devuelve la lista de tickers.
      return _tickers(data);
      // Si falla, lista vacía (la UI simplemente no muestra la sección).
    } catch (_) {
      // Vacío ante error.
      return [];
    }
  }

  /// Para ti: tendencias que el usuario actual aún no ha tocado.
  static Future<List<String>> paraTi({int limite = 6}) async {
    // Protege la llamada.
    try {
      // Ejecuta la función ia_recomendar.
      final data = await _c.rpc('ia_recomendar', params: {'limite': limite});
      // Devuelve los tickers.
      return _tickers(data);
      // Vacío ante error.
    } catch (_) {
      // Vacío.
      return [];
    }
  }

  /// Relacionados: "quienes vieron X también vieron Y".
  static Future<List<String>> relacionados(String ticker,
      {int limite = 6}) async {
    // Protege la llamada.
    try {
      // Ejecuta la función ia_covisita con el ticker.
      final data = await _c
          .rpc('ia_covisita', params: {'p_ticker': ticker, 'limite': limite});
      // Devuelve los tickers relacionados.
      return _tickers(data);
      // Vacío ante error.
    } catch (_) {
      // Vacío.
      return [];
    }
  }
}
