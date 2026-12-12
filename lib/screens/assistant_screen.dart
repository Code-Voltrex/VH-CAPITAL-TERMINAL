// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';
// Servicio del asistente (llama a la Edge Function RAG).
import '../services/assistant_service.dart';
// Servicio de IA (para registrar el feedback 👍/👎).
import '../services/ai_service.dart';

/// Un mensaje del chat (del usuario o del asistente).
class _Msg {
  // Texto del mensaje.
  final String text;
  // ¿Es del usuario? (true) o del asistente (false).
  final bool user;
  // Fuentes usadas por el asistente (solo en respuestas del bot).
  final List<String> sources;
  // Id de la consulta (para enlazar el feedback; solo en respuestas del bot).
  final String? queryId;
  // Constructor.
  _Msg(this.text, this.user, {this.sources = const [], this.queryId});
}

/// Pantalla del Asistente IA (Fase 1 · RAG): chat con memoria + fuentes.
class AssistantScreen extends StatefulWidget {
  // Constructor constante.
  const AssistantScreen({super.key});
  // Crea el estado.
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

// Estado de la pantalla del asistente.
class _AssistantScreenState extends State<AssistantScreen> {
  // Controlador del campo de texto.
  final _input = TextEditingController();
  // Controlador de scroll para bajar al último mensaje.
  final _scroll = ScrollController();
  // Lista de mensajes del chat.
  final List<_Msg> _msgs = [];
  // ¿Está esperando respuesta del asistente?
  bool _busy = false;

  // Envía la pregunta al asistente.
  Future<void> _send() async {
    // Toma el texto sin espacios.
    final q = _input.text.trim();
    // Si está vacío o ya hay una petición en curso, no hace nada.
    if (q.isEmpty || _busy) return;
    // Actualiza la UI: agrega el mensaje del usuario y marca "ocupado".
    setState(() {
      // Añade el mensaje del usuario.
      _msgs.add(_Msg(q, true));
      // Marca ocupado.
      _busy = true;
    });
    // Limpia el campo de entrada.
    _input.clear();
    // Baja el scroll al final.
    _toBottom();
    // Protege la llamada de red.
    try {
      // Pregunta al asistente (Edge Function RAG).
      final r = await AssistantService.ask(q);
      // Si sigue montado, agrega la respuesta del bot.
      if (mounted) {
        // Actualiza la UI con la respuesta.
        setState(() {
          // Añade el mensaje del asistente con sus fuentes e id.
          _msgs.add(_Msg(r.answer, false,
              sources: r.sources, queryId: r.queryId));
        });
      }
      // Si falla, muestra un mensaje de error como respuesta.
    } catch (e) {
      // Agrega un mensaje de error del bot.
      if (mounted) {
        setState(() => _msgs.add(_Msg(
            'No pude responder ahora. Revisa la conexión o inténtalo de nuevo.',
            false)));
      }
      // Pase lo que pase, quita el estado "ocupado".
    } finally {
      // Si sigue montado, desmarca ocupado y baja el scroll.
      if (mounted) {
        // Quita ocupado.
        setState(() => _busy = false);
        // Baja al final.
        _toBottom();
      }
    }
  }

  // Desplaza el chat hasta el último mensaje.
  void _toBottom() {
    // Tras el siguiente frame (ya con el mensaje pintado)…
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Si el scroll está listo…
      if (_scroll.hasClients) {
        // Anima hasta el fondo.
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(title: const Text('Asistente IA')),
      // Cuerpo: lista de mensajes + barra de entrada.
      body: Column(
        // Contenido en columna.
        children: [
          // La lista de mensajes ocupa el espacio disponible.
          Expanded(
            // Si no hay mensajes, muestra una ayuda; si hay, la lista.
            child: _msgs.isEmpty
                // Estado vacío con sugerencia.
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(28),
                      child: Text(
                          'Pregúntame sobre una acción o cripto.\nEj.: "¿NVDA está cara según Graham?"',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.mut)),
                    ),
                  )
                // Lista desplazable de burbujas.
                : ListView.builder(
                    // Controlador de scroll.
                    controller: _scroll,
                    // Margen.
                    padding: const EdgeInsets.all(14),
                    // Cantidad de mensajes.
                    itemCount: _msgs.length,
                    // Construye cada burbuja.
                    itemBuilder: (_, i) => _bubble(_msgs[i]),
                  ),
          ),
          // Indicador de "escribiendo…" mientras espera.
          if (_busy)
            const Padding(
              // Margen.
              padding: EdgeInsets.only(bottom: 6),
              // Texto tenue.
              child: Text('El asistente está pensando…',
                  style: TextStyle(color: AppColors.mut, fontSize: 12)),
            ),
          // Barra de entrada (campo + botón enviar).
          _inputBar(),
        ],
      ),
    );
  }

  // Burbuja de un mensaje (usuario a la derecha, bot a la izquierda).
  Widget _bubble(_Msg m) {
    // Alinea a la derecha si es del usuario, a la izquierda si es del bot.
    return Align(
      // Alineación según el emisor.
      alignment: m.user ? Alignment.centerRight : Alignment.centerLeft,
      // Contenedor de la burbuja.
      child: Container(
        // Ancho máximo del 82% de la pantalla.
        constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.82),
        // Margen vertical entre burbujas.
        margin: const EdgeInsets.symmetric(vertical: 5),
        // Relleno interno.
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        // Estilo: color según emisor.
        decoration: BoxDecoration(
          // Verde tenue si es del usuario; panel si es del bot.
          color: m.user
              ? AppColors.accent.withOpacity(0.16)
              : AppColors.panel,
          // Esquinas redondeadas.
          borderRadius: BorderRadius.circular(12),
          // Borde de línea.
          border: Border.all(color: AppColors.line),
        ),
        // Contenido en columna (texto + fuentes + feedback).
        child: Column(
          // Alinea a la izquierda.
          crossAxisAlignment: CrossAxisAlignment.start,
          // Ocupa el mínimo.
          mainAxisSize: MainAxisSize.min,
          // Contenido.
          children: [
            // Texto del mensaje.
            Text(m.text,
                style: const TextStyle(
                    color: AppColors.txt, fontSize: 13.5, height: 1.4)),
            // Si el bot citó fuentes, las muestra.
            if (!m.user && m.sources.isNotEmpty) ...[
              // Separación.
              const SizedBox(height: 6),
              // Texto de fuentes.
              Text('Fuentes: ${m.sources.join(' · ')}',
                  style: const TextStyle(color: AppColors.mut, fontSize: 10.5)),
            ],
            // Si es del bot y hay id de consulta, muestra el feedback 👍/👎.
            if (!m.user && m.queryId != null) _feedback(m.queryId!),
          ],
        ),
      ),
    );
  }

  // Botones de feedback 👍/👎 para una respuesta del asistente.
  Widget _feedback(String queryId) {
    // Fila con los dos botones.
    return Row(
      // Ocupa el mínimo.
      mainAxisSize: MainAxisSize.min,
      // Contenido.
      children: [
        // Botón "útil" (👍).
        IconButton(
          // Ícono de pulgar arriba.
          icon: const Icon(Icons.thumb_up_alt_outlined, size: 16),
          // Color tenue.
          color: AppColors.mut,
          // Ajusta el área de toque.
          visualDensity: VisualDensity.compact,
          // Al pulsar: registra feedback positivo.
          onPressed: () => _rate(queryId, true),
        ),
        // Botón "no útil" (👎).
        IconButton(
          // Ícono de pulgar abajo.
          icon: const Icon(Icons.thumb_down_alt_outlined, size: 16),
          // Color tenue.
          color: AppColors.mut,
          // Ajusta el área de toque.
          visualDensity: VisualDensity.compact,
          // Al pulsar: registra feedback negativo.
          onPressed: () => _rate(queryId, false),
        ),
      ],
    );
  }

  // Registra el feedback y avisa al usuario.
  Future<void> _rate(String queryId, bool util) async {
    // Guarda el feedback en Supabase (bucle de aprendizaje).
    await AiService.logFeedback(queryId, util);
    // Si sigue montado, muestra confirmación.
    if (mounted) {
      // SnackBar de agradecimiento.
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡Gracias por tu feedback!')),
      );
    }
  }

  // Barra inferior con el campo de texto y el botón de enviar.
  Widget _inputBar() {
    // Contenedor con borde superior.
    return Container(
      // Relleno.
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      // Borde superior de línea.
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.line))),
      // Fila: campo + botón.
      child: Row(
        // Contenido.
        children: [
          // El campo ocupa el espacio disponible.
          Expanded(
            // Campo de texto (sin autofill de contraseña).
            child: TextField(
              // Controlador.
              controller: _input,
              // Permite varias líneas hasta un máximo.
              minLines: 1,
              // Máximo de líneas visibles.
              maxLines: 4,
              // Sin autofill.
              autofillHints: null,
              // Sugerencia.
              decoration:
                  const InputDecoration(hintText: 'Escribe tu pregunta…'),
              // Enviar al presionar Enter.
              onSubmitted: (_) => _send(),
            ),
          ),
          // Separación.
          const SizedBox(width: 8),
          // Botón de enviar (circular verde).
          FilledButton(
            // Deshabilitado mientras espera; si no, envía.
            onPressed: _busy ? null : _send,
            // Estilo circular.
            style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: const EdgeInsets.all(14)),
            // Ícono de enviar.
            child: const Icon(Icons.send, size: 18),
          ),
        ],
      ),
    );
  }
}
