// Widgets de Material Design (Scaffold, botones, textos…).
import 'package:flutter/material.dart';
// Colores del tema oscuro de la app.
import '../theme.dart';
// Servicio de IA: aquí guardamos la decisión de consentimiento.
import '../services/ai_service.dart';

/// Pantalla de consentimiento de IA (Fase 0).
/// Pide permiso para usar datos de uso (anónimos/agregados) y mejorar la app.
class ConsentScreen extends StatefulWidget {
  // Constructor constante.
  const ConsentScreen({super.key});
  // Crea el estado asociado.
  @override
  State<ConsentScreen> createState() => _ConsentScreenState();
}

// Estado de la pantalla de consentimiento.
class _ConsentScreenState extends State<ConsentScreen> {
  // Indica si hay una operación en curso (para deshabilitar botones).
  bool _busy = false;

  // Guarda la decisión del usuario (aceptar o no) y cierra la pantalla.
  Future<void> _decide(bool acepta) async {
    // Marca "ocupado" para evitar doble toque.
    setState(() => _busy = true);
    // Protege la escritura de red.
    try {
      // Registra el consentimiento (true/false) en Supabase.
      await AiService.setConsent(acepta);
      // Ignora errores de red: no debe bloquear al usuario.
    } catch (_) {}
    // Si el widget sigue montado, cierra la pantalla.
    if (mounted) Navigator.pop(context);
  }

  // Construye la interfaz.
  @override
  Widget build(BuildContext context) {
    // Estructura base con barra y cuerpo.
    return Scaffold(
      // Barra superior con título.
      appBar: AppBar(title: const Text('Mejorar con IA')),
      // Cuerpo desplazable con margen.
      body: SingleChildScrollView(
        // Margen alrededor del contenido.
        padding: const EdgeInsets.all(22),
        // Columna con el texto y los botones.
        child: Column(
          // Alinea el contenido a la izquierda.
          crossAxisAlignment: CrossAxisAlignment.start,
          // Lista de widgets.
          children: [
            // Ícono ilustrativo (red neuronal / IA).
            const Icon(Icons.auto_awesome, color: AppColors.accent, size: 40),
            // Separación.
            const SizedBox(height: 14),
            // Título principal.
            const Text('Ayuda a que la app sea más inteligente',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.txt)),
            // Separación.
            const SizedBox(height: 10),
            // Explicación de qué se usa y para qué.
            const Text(
                'Con tu permiso, usamos tus consultas y uso de forma anónima y '
                'agregada para mejorar los análisis y las señales para todos. '
                'Nunca compartimos datos personales ni los mostramos a otros usuarios.',
                style:
                    TextStyle(color: AppColors.mut, fontSize: 13.5, height: 1.5)),
            // Separación.
            const SizedBox(height: 14),
            // Lista breve de garantías (fila por punto).
            _punto('Anónimo y agregado: solo estadísticas, no datos personales.'),
            // Punto sobre control del usuario.
            _punto('Puedes cambiar tu decisión cuando quieras en tu perfil.'),
            // Punto sobre seguridad.
            _punto('Tus datos están protegidos por permisos por usuario (RLS).'),
            // Separación grande antes de los botones.
            const SizedBox(height: 26),
            // Botón principal: aceptar.
            SizedBox(
              // Ocupa todo el ancho.
              width: double.infinity,
              // Botón relleno verde.
              child: FilledButton(
                // Deshabilitado mientras guarda; si no, acepta.
                onPressed: _busy ? null : () => _decide(true),
                // Contenido con relleno.
                child: const Padding(
                  // Relleno vertical.
                  padding: EdgeInsets.symmetric(vertical: 12),
                  // Texto del botón.
                  child: Text('Acepto ayudar',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            // Separación.
            const SizedBox(height: 8),
            // Botón secundario: ahora no.
            SizedBox(
              // Ocupa todo el ancho.
              width: double.infinity,
              // Botón de texto.
              child: TextButton(
                // Deshabilitado mientras guarda; si no, rechaza.
                onPressed: _busy ? null : () => _decide(false),
                // Texto del botón.
                child: const Text('Ahora no',
                    style: TextStyle(color: AppColors.mut)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Construye una línea de garantía con viñeta verde.
  Widget _punto(String t) => Padding(
        // Margen vertical entre puntos.
        padding: const EdgeInsets.symmetric(vertical: 5),
        // Fila con viñeta + texto.
        child: Row(
          // Alinea arriba por si el texto ocupa dos líneas.
          crossAxisAlignment: CrossAxisAlignment.start,
          // Contenido de la fila.
          children: [
            // Viñeta de check verde.
            const Icon(Icons.check_circle_outline,
                color: AppColors.accent, size: 16),
            // Separación.
            const SizedBox(width: 9),
            // Texto de la garantía (se expande).
            Expanded(
              // El texto.
              child: Text(t,
                  style: const TextStyle(
                      color: AppColors.txt, fontSize: 12.5, height: 1.4)),
            ),
          ],
        ),
      );
}
