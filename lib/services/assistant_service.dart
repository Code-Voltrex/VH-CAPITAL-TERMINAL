// SDK de Supabase (para invocar la Edge Function 'assistant').
import 'package:supabase_flutter/supabase_flutter.dart';

/// Respuesta del asistente: texto + fuentes + id de la consulta (para feedback).
class AssistantReply {
  // Texto de la respuesta generada.
  final String answer;
  // Lista de fuentes/documentos usados (para mostrar de dónde salió).
  final List<String> sources;
  // Id de la consulta en ia_queries (para enlazar el 👍/👎).
  final String? queryId;

  // Constructor.
  AssistantReply(this.answer, this.sources, this.queryId);
}

/// Cliente del asistente IA (Fase 1 · RAG). Llama a la Edge Function 'assistant'.
class AssistantService {
  // Atajo al cliente de Supabase.
  static SupabaseClient get _c => Supabase.instance.client;

  /// Envía una pregunta al asistente y devuelve su respuesta.
  static Future<AssistantReply> ask(String query, {String? ticker}) async {
    // Invoca la Edge Function 'assistant' con la pregunta.
    final res = await _c.functions.invoke(
      // Nombre de la función desplegada.
      'assistant',
      // Cuerpo con la consulta, ticker opcional y el id del usuario.
      body: {
        // La pregunta del usuario.
        'query': query,
        // Ticker asociado (opcional).
        'ticker': ticker,
        // Id del usuario (para el bucle de aprendizaje).
        'user_id': _c.auth.currentUser?.id,
      },
    );
    // La respuesta viene en res.data como Map.
    final data = (res.data is Map)
        // Convierte a Map tipado.
        ? Map<String, dynamic>.from(res.data as Map)
        // Si no vino Map, usa uno vacío.
        : <String, dynamic>{};
    // Si el servidor devolvió error, lo lanzamos.
    if (data['error'] != null) {
      // Excepción con el mensaje del servidor.
      throw Exception(data['error'].toString());
    }
    // Construye y devuelve la respuesta tipada.
    return AssistantReply(
      // Texto (o mensaje por defecto).
      (data['answer'] ?? 'Sin respuesta.').toString(),
      // Fuentes (lista de textos, filtrando nulos).
      ((data['sources'] as List?) ?? [])
          .where((e) => e != null)
          .map((e) => e.toString())
          .toList(),
      // Id de la consulta (para feedback).
      data['query_id']?.toString(),
    );
  }
}
