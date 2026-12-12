// SDK de Supabase (tablas holdings, transactions, profiles).
import 'package:supabase_flutter/supabase_flutter.dart';
// Modelo de posición.
import '../models/holding.dart';
// Modelo de transacción (compra).
import '../models/transaction.dart';
// Servicio de IA (registro de eventos para el aprendizaje, Fase 0).
import 'ai_service.dart';

/// Acceso a la cartera (holdings) y al Journal DCA (transactions) en Supabase.
class PortfolioService {
  // Atajo al cliente de Supabase.
  static SupabaseClient get _c => Supabase.instance.client;

  // Devuelve las posiciones del usuario (tabla holdings).
  static Future<List<Holding>> holdings() async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario, vacío.
    if (uid == null) return [];
    // Consulta las posiciones del usuario ordenadas por creación.
    final data =
        await _c.from('holdings').select().eq('user_id', uid).order('creado_en');
    // Convierte cada fila en Holding.
    return (data as List)
        .map((e) => Holding.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // Devuelve el Journal DCA (transacciones) del usuario, más recientes primero.
  static Future<List<Tx>> transactions() async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario, vacío.
    if (uid == null) return [];
    // Consulta las transacciones ordenadas por fecha descendente.
    final data = await _c
        .from('transactions')
        .select()
        .eq('user_id', uid)
        .order('fecha', ascending: false);
    // Convierte cada fila en Tx.
    return (data as List)
        .map((e) => Tx.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  // Lee la config del inversor desde el perfil (DCA, máx posiciones, % consolidar).
  static Future<Map<String, double>> settings() async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Valores por defecto (tus reglas: $400/mes, 6 posiciones, +15%).
    const def = {'dca': 400.0, 'maxPos': 6.0, 'pct': 15.0};
    // Sin usuario, usa los defaults.
    if (uid == null) return Map.of(def);
    // Lee la fila del perfil (o null).
    final p =
        await _c.from('profiles').select().eq('id', uid).maybeSingle();
    // Si no hay perfil, defaults.
    if (p == null) return Map.of(def);
    // Devuelve los valores del perfil o los defaults si faltan.
    return {
      // DCA mensual.
      'dca': (p['dca_mensual'] is num)
          ? (p['dca_mensual'] as num).toDouble()
          : def['dca']!,
      // Máximo de posiciones.
      'maxPos': (p['max_posiciones'] is num)
          ? (p['max_posiciones'] as num).toDouble()
          : def['maxPos']!,
      // Porcentaje de consolidación (+15%).
      'pct': (p['pct_consolidar'] is num)
          ? (p['pct_consolidar'] as num).toDouble()
          : def['pct']!,
    };
  }

  /// Registra una compra: inserta la transacción Y actualiza el costo promedio
  /// de la posición (recalcula holdings).  pares = acciones compradas.
  static Future<void> addBuy(
    // Ticker comprado.
    String ticker, {
    // Cantidad de pares/acciones.
    required double pares,
    // Precio de compra.
    required double precio,
    // Fecha (yyyy-MM-dd); por defecto hoy si es null.
    String? fecha,
    // Nota opcional.
    String? nota,
    // Nombre de la empresa (opcional, para la posición nueva).
    String? nombre,
    // Sector (opcional).
    String? sector,
  }) async {
    // Id del usuario.
    final uid = _c.auth.currentUser?.id;
    // Sin usuario no hace nada.
    if (uid == null) return;
    // Ticker en mayúsculas.
    final tk = ticker.toUpperCase();
    // 1) Inserta la transacción en el Journal DCA.
    await _c.from('transactions').insert({
      // Dueño.
      'user_id': uid,
      // Ticker.
      'ticker': tk,
      // Fecha (o la de hoy).
      'fecha': fecha ?? DateTime.now().toIso8601String().substring(0, 10),
      // Pares comprados.
      'pares': pares,
      // Precio.
      'precio': precio,
      // Nota.
      'nota': nota,
    });
    // Registra el evento de compra para el aprendizaje de la IA (Fase 0).
    AiService.logEvent('compra', ticker: tk, meta: {'pares': pares, 'precio': precio});
    // 2) Busca si ya existe la posición (holdings no tiene unique, buscamos manual).
    final existing = await _c
        .from('holdings')
        .select()
        .eq('user_id', uid)
        .eq('ticker', tk)
        .limit(1);
    // Lista de filas encontradas.
    final rows = existing as List;
    // Si ya existe la posición, recalcula el costo promedio y actualiza.
    if (rows.isNotEmpty) {
      // Fila existente.
      final row = Map<String, dynamic>.from(rows.first);
      // Cantidad previa.
      final oldQty =
          (row['cantidad'] is num) ? (row['cantidad'] as num).toDouble() : 0.0;
      // Costo promedio previo.
      final oldAvg = (row['precio_compra'] is num)
          ? (row['precio_compra'] as num).toDouble()
          : 0.0;
      // Nueva cantidad total.
      final newQty = oldQty + pares;
      // Nuevo costo promedio ponderado (evita dividir por cero).
      final newAvg =
          newQty > 0 ? ((oldQty * oldAvg) + (pares * precio)) / newQty : precio;
      // Actualiza la fila por su id.
      await _c.from('holdings').update({
        // Nueva cantidad.
        'cantidad': newQty,
        // Nuevo costo promedio.
        'precio_compra': newAvg,
      }).eq('id', row['id']);
    } else {
      // Si no existía, crea la posición nueva con esta compra.
      await _c.from('holdings').insert({
        // Dueño.
        'user_id': uid,
        // Ticker.
        'ticker': tk,
        // Nombre (opcional).
        'nombre': nombre,
        // Sector (opcional).
        'sector': sector,
        // Cantidad inicial = pares comprados.
        'cantidad': pares,
        // Costo promedio inicial = precio de compra.
        'precio_compra': precio,
      });
    }
  }
}
