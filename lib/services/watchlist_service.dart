// SDK de Supabase (para leer/escribir la tabla watchlist).
import 'package:supabase_flutter/supabase_flutter.dart';
// Modelo de cada elemento de la watchlist.
import '../models/watch_item.dart';
// Servicio de IA (registro de eventos para el aprendizaje, Fase 0).
import 'ai_service.dart';

/// Acceso a la tabla `watchlist` de Supabase (una fila por candidata del usuario).
class WatchlistService {
  // Atajo al cliente de Supabase.
  static SupabaseClient get _c => Supabase.instance.client;

  // Devuelve la watchlist del usuario actual (ordenada por creación).
  static Future<List<WatchItem>> list() async {
    // Id del usuario logueado.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario, lista vacía.
    if (uid == null) return [];
    // Consulta las filas del usuario ordenadas por fecha de creación.
    final data = await _c
        .from('watchlist')
        .select()
        .eq('user_id', uid)
        .order('creado_en');
    // Convierte cada fila en WatchItem.
    return (data as List)
        .map((e) => WatchItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // Añade (o actualiza) una candidata a la watchlist.
  static Future<void> add(String ticker,
      {double? target, double? rsiAlert}) async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario no hace nada.
    if (uid == null) return;
    // Inserta/actualiza la fila (upsert por la clave única user_id+ticker).
    await _c.from('watchlist').upsert({
      // Dueño de la fila.
      'user_id': uid,
      // Ticker en mayúsculas.
      'ticker': ticker.toUpperCase(),
      // Precio objetivo (puede ir null).
      'precio_objetivo': target,
      // Alerta de RSI (puede ir null).
      'alerta_rsi': rsiAlert,
    }, onConflict: 'user_id,ticker');
    // Registra el evento para el aprendizaje colectivo de la IA (Fase 0).
    AiService.logEvent('watch_add', ticker: ticker);
  }

  // Elimina una candidata de la watchlist por su ticker.
  static Future<void> remove(String ticker) async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario no hace nada.
    if (uid == null) return;
    // Borra la fila que coincide con el usuario y el ticker.
    await _c
        .from('watchlist')
        .delete()
        .eq('user_id', uid)
        .eq('ticker', ticker.toUpperCase());
  }
}
