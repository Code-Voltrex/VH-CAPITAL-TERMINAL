// SDK de Supabase (escribimos en las tablas ia_* de la Fase 0).
import 'package:supabase_flutter/supabase_flutter.dart';

/// Servicio de IA · Fase 0 (cimientos de datos).
/// Registra consultas, feedback y eventos, y gestiona el consentimiento.
/// REGLA: solo se usan datos para aprendizaje si el usuario dio consentimiento.
class AiService {
  // Atajo al cliente de Supabase.
  static SupabaseClient get _c => Supabase.instance.client;
  // Id del usuario actual (o null si no hay sesión).
  static String? get _uid => _c.auth.currentUser?.id;

  // ---------------------- Consentimiento ----------------------

  // Lee el consentimiento del usuario (o null si no hay fila todavía).
  static Future<Map<String, dynamic>?> getConsent() async {
    // Sin usuario no hay consentimiento.
    if (_uid == null) return null;
    // Consulta la fila del usuario (o null).
    return await _c
        .from('ia_consent')
        .select()
        .eq('user_id', _uid!)
        .maybeSingle();
  }

  // ¿El usuario aceptó que sus datos se usen para el aprendizaje?
  static Future<bool> hasConsent() async {
    // Lee el registro.
    final r = await getConsent();
    // True solo si existe y consentido = true.
    return r != null && r['consentido'] == true;
  }

  // Guarda/actualiza el consentimiento (upsert por user_id).
  static Future<void> setConsent(bool consentido,
      {String alcance = 'agregado_anonimo'}) async {
    // Sin usuario no hace nada.
    if (_uid == null) return;
    // Inserta o actualiza la fila de consentimiento.
    await _c.from('ia_consent').upsert({
      // Dueño.
      'user_id': _uid,
      // ¿Aceptó?
      'consentido': consentido,
      // Alcance ('agregado_anonimo' o 'completo').
      'alcance': alcance,
      // Marca de tiempo de la decisión.
      'actualizado_en': DateTime.now().toIso8601String(),
    });
  }

  // ---------------------- Registro de datos ----------------------

  /// Registra una consulta/análisis y devuelve su id (para enlazar feedback).
  /// Guardar la consulta del usuario para su propio historial es válido;
  /// su uso para aprendizaje colectivo se rige por el consentimiento.
  static Future<String?> logQuery({
    // Tipo: 'accion' | 'cripto' | 'chat'.
    required String tipo,
    // Texto de la consulta.
    required String consulta,
    // Ticker asociado (opcional).
    String? ticker,
    // Respuesta generada (opcional).
    String? respuesta,
  }) async {
    // Sin usuario no registramos.
    if (_uid == null) return null;
    // Protege la escritura de red.
    try {
      // Inserta la fila y pide de vuelta el id generado.
      final row = await _c
          .from('ia_queries')
          .insert({
            // Dueño.
            'user_id': _uid,
            // Tipo.
            'tipo': tipo,
            // Ticker.
            'ticker': ticker?.toUpperCase(),
            // Consulta.
            'consulta': consulta,
            // Respuesta.
            'respuesta': respuesta,
          })
          .select('id')
          .single();
      // Devuelve el id como String.
      return row['id'] as String?;
      // Si falla, no rompemos la app.
    } catch (_) {
      // Devuelve null en caso de error.
      return null;
    }
  }

  /// Registra el feedback de una respuesta (👍/👎 y si el usuario actuó).
  static Future<void> logFeedback(String queryId, bool util,
      {bool actuo = false}) async {
    // Sin usuario no registramos.
    if (_uid == null) return;
    // Protege la escritura.
    try {
      // Inserta la fila de feedback.
      await _c.from('ia_feedback').insert({
        // Consulta relacionada.
        'query_id': queryId,
        // Dueño.
        'user_id': _uid,
        // ¿Fue útil?
        'util': util,
        // ¿Actuó?
        'actuo': actuo,
      });
      // Ignora errores de red silenciosamente.
    } catch (_) {}
  }

  /// Registra un evento de uso (para la inteligencia colectiva).
  /// evento: 'busqueda' | 'watch_add' | 'compra' | 'apertura' …
  static Future<void> logEvent(String evento,
      {String? ticker, Map<String, dynamic>? meta}) async {
    // Sin usuario no registramos.
    if (_uid == null) return;
    // Protege la escritura.
    try {
      // Inserta el evento.
      await _c.from('ia_events').insert({
        // Dueño.
        'user_id': _uid,
        // Tipo de evento.
        'evento': evento,
        // Ticker (opcional).
        'ticker': ticker?.toUpperCase(),
        // Metadatos libres (JSON).
        'meta': meta,
      });
      // Ignora errores.
    } catch (_) {}
  }

  /// Registra una SEÑAL emitida (Fase 2): tendencia + precio y RSI del momento.
  /// Un job posterior mide el precio futuro y calcula el acierto (ia_outcomes).
  static Future<void> logSignal(String ticker, String senal,
      {double? precioSenal, double? rsi, int horizonteDias = 30}) async {
    // Sin usuario no registramos.
    if (_uid == null) return;
    // Protege la escritura.
    try {
      // Inserta la señal en la tabla ia_signals.
      await _c.from('ia_signals').insert({
        // Dueño de la señal.
        'user_id': _uid,
        // Ticker en mayúsculas.
        'ticker': ticker.toUpperCase(),
        // Señal en minúsculas ('alcista'|'bajista'|'neutral').
        'senal': senal.toLowerCase(),
        // Precio en el momento de la señal.
        'precio_senal': precioSenal,
        // RSI en ese momento (feature para el modelo).
        'rsi': rsi,
        // Horizonte de evaluación en días.
        'horizonte_dias': horizonteDias,
      });
      // Ignora errores de red silenciosamente.
    } catch (_) {}
  }
}

/*
  CÓMO INTEGRARLO (Fase 0):
  - En MarketService.analyzeStock/analyzeCrypto, tras el análisis:
      AiService.logQuery(tipo: 'accion', ticker: sym, consulta: sym);
      AiService.logEvent('busqueda', ticker: sym);
  - En la watchlist, al añadir:  AiService.logEvent('watch_add', ticker: t);
  - En la cartera, al registrar compra:  AiService.logEvent('compra', ticker: t);
  - Mostrar un botón 👍/👎 en el análisis:  AiService.logFeedback(id, true/false);
  - Pedir consentimiento una vez (pantalla/onboarding):  AiService.setConsent(true);
  El servidor (service_role) es quien agrega datos de TODOS respetando el
  consentimiento, calcula ia_outcomes y siembra ia_knowledge (embeddings).
*/
