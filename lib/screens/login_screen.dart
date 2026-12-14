// Widgets de Material Design.
import 'package:flutter/material.dart';
// TextInput.finishAutofillContext para guardar credenciales tras login.
import 'package:flutter/services.dart';
// Colores del tema.
import '../theme.dart';
// Servicio de autenticación (Supabase).
import '../services/supabase_service.dart';
// Recordar «mantener sesión abierta».
import 'package:shared_preferences/shared_preferences.dart';

/// Ventana de login/registro. ES EL ÚNICO lugar con autocompletado de
/// contraseña (AutofillHints). Ningún otro campo declara autofill, por lo que
/// el gestor NO ofrecerá la contraseña guardada fuera de aquí (tu regla).
class LoginScreen extends StatefulWidget {
  // Constructor constante.
  const LoginScreen({super.key});
  // Crea el estado.
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

// Estado de la pantalla de login.
class _LoginScreenState extends State<LoginScreen> {
  // Controlador del campo de correo.
  final _email = TextEditingController();
  // Controlador del campo de contraseña.
  final _pass = TextEditingController();
  // ¿Estamos en modo registro (true) o login (false)?
  bool _register = false;
  // ¿Mostrar la contraseña en texto plano?
  bool _show = false;
  // ¿Hay una operación en curso (para deshabilitar el botón)?
  bool _busy = false;
  // Mensaje de estado a mostrar (o null).
  String? _msg;
  // ¿El mensaje es de error (rojo) o de éxito (verde)?
  bool _err = false;
  // ¿Mantener la sesión abierta al cerrar la app?
  bool _mantener = false;

  // Ejecuta login o registro según el modo actual.
  Future<void> _submit() async {
    // Marca ocupado y limpia mensajes previos.
    setState(() {
      // Activa el indicador de carga.
      _busy = true;
      // Limpia el mensaje.
      _msg = null;
    });
    // Protege la operación de red con try/catch/finally.
    try {
      // Si es registro, crea la cuenta.
      if (_register) {
        // Llama al registro de Supabase.
        await SupabaseService.signUp(_email.text.trim(), _pass.text);
        // Informa que revise su correo para confirmar.
        _set('Cuenta creada. Revisa tu correo para confirmar.', false);
        // Si es login, inicia sesión.
      } else {
        // Llama al login de Supabase.
        await SupabaseService.signIn(_email.text.trim(), _pass.text);
        // Recuerda si la sesión debe seguir abierta la próxima vez que se abra la app.
        (await SharedPreferences.getInstance()).setString('vh_mantener', _mantener ? '1' : '0');
        // Cierra el contexto de autofill para que el gestor ofrezca guardar.
        TextInput.finishAutofillContext();
      }
      // Si algo falla, muestra el error de forma legible.
    } catch (e) {
      // Muestra el mensaje de error.
      _set('No se pudo: ${e.toString().replaceAll('Exception: ', '')}', true);
      // Pase lo que pase, quita el estado "ocupado".
    } finally {
      // Solo actualiza si el widget sigue montado.
      if (mounted) setState(() => _busy = false);
    }
  }

  // Envía el correo de recuperación de contraseña.
  Future<void> _recover() async {
    // Si no hay correo escrito, pide que lo escriba.
    if (_email.text.trim().isEmpty) {
      // Mensaje de aviso.
      _set('Escribe tu correo para enviarte el enlace de recuperación.', true);
      // Sale sin hacer nada más.
      return;
    }
    // Protege la llamada de red.
    try {
      // Pide a Supabase que envíe el correo de restablecimiento.
      await SupabaseService.resetPassword(_email.text.trim());
      // Confirma el envío.
      _set('Te enviamos un correo para restablecer la contraseña.', false);
      // Maneja errores.
    } catch (e) {
      // Muestra error genérico.
      _set('Error al enviar el correo.', true);
    }
  }

  // Actualiza el mensaje y su color (helper).
  void _set(String m, bool err) =>
      // setState para redibujar con el nuevo mensaje.
      setState(() {
        // Guarda el texto.
        _msg = m;
        // Guarda si es error.
        _err = err;
      });

  // Calcula un puntaje de fuerza de contraseña (0..4).
  int _strength(String p) {
    // Puntaje inicial.
    int s = 0;
    // +1 si tiene 8+ caracteres.
    if (p.length >= 8) s++;
    // +1 si tiene mayúsculas.
    if (RegExp(r'[A-Z]').hasMatch(p)) s++;
    // +1 si tiene dígitos.
    if (RegExp(r'[0-9]').hasMatch(p)) s++;
    // +1 si tiene símbolos.
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
    // Devuelve el puntaje.
    return s;
  }

  // Construye la interfaz de la pantalla.
  @override
  Widget build(BuildContext context) {
    // Puntaje actual de la contraseña (para la barra de fuerza).
    final st = _strength(_pass.text);
    // Estructura base de la pantalla.
    return Scaffold(
      // Centra el contenido.
      body: Center(
        // Permite scroll si el teclado achica el espacio.
        child: SingleChildScrollView(
          // Margen alrededor.
          padding: const EdgeInsets.all(22),
          // Limita el ancho para que se vea bien en web/tablet.
          child: ConstrainedBox(
            // Ancho máximo del formulario.
            constraints: const BoxConstraints(maxWidth: 380),
            // AutofillGroup marca este bloque como formulario de credenciales.
            child: AutofillGroup(
              // Columna con los elementos del formulario.
              child: Column(
                // Ocupa solo el alto necesario.
                mainAxisSize: MainAxisSize.min,
                // Estira los hijos al ancho disponible.
                crossAxisAlignment: CrossAxisAlignment.stretch,
                // Lista de widgets hijos.
                children: [
                  // Logo de la app.
                  _logo(),
                  // Separación.
                  const SizedBox(height: 8),
                  // Subtítulo.
                  const Text('Tu terminal financiero personal',
                      // Centrado.
                      textAlign: TextAlign.center,
                      // Estilo apagado.
                      style: TextStyle(color: AppColors.mut, fontSize: 13)),
                  // Separación.
                  const SizedBox(height: 22),
                  // Pestañas Entrar / Crear cuenta.
                  _tabs(),
                  // Separación.
                  const SizedBox(height: 16),
                  // Campo de correo (con autofill de usuario/correo).
                  TextField(
                    // Controlador del correo.
                    controller: _email,
                    // Teclado tipo email.
                    keyboardType: TextInputType.emailAddress,
                    // Pistas de autofill: usuario y correo (solo aquí).
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email
                    ],
                    // Texto de sugerencia.
                    decoration:
                        const InputDecoration(hintText: 'Correo electrónico'),
                    // Color del texto.
                    style: const TextStyle(color: AppColors.txt),
                  ),
                  // Separación.
                  const SizedBox(height: 12),
                  // Campo de contraseña (con autofill de contraseña, solo aquí).
                  TextField(
                    // Controlador de la contraseña.
                    controller: _pass,
                    // Oculta el texto salvo que _show sea true.
                    obscureText: !_show,
                    // Redibuja al escribir (para la barra de fuerza).
                    onChanged: (_) => setState(() {}),
                    // Autofill: nueva contraseña si registra, actual si entra.
                    autofillHints: [
                      _register
                          ? AutofillHints.newPassword
                          : AutofillHints.password
                    ],
                    // Decoración con botón de mostrar/ocultar.
                    decoration: InputDecoration(
                      // Texto de sugerencia.
                      hintText: 'Contraseña',
                      // Ícono para alternar visibilidad.
                      suffixIcon: IconButton(
                        // Ícono según el estado.
                        icon: Icon(
                            _show ? Icons.visibility_off : Icons.visibility,
                            color: AppColors.mut),
                        // Alterna mostrar/ocultar.
                        onPressed: () => setState(() => _show = !_show),
                      ),
                    ),
                    // Color del texto.
                    style: const TextStyle(color: AppColors.txt),
                    // Enviar al presionar Enter.
                    onSubmitted: (_) => _submit(),
                  ),
                  // Si es registro, muestra la barra de fuerza de contraseña.
                  if (_register) ...[
                    // Separación.
                    const SizedBox(height: 8),
                    // Barra de fuerza.
                    _strengthBar(st),
                  ],
                  // Mantener la sesión abierta (si no, se cierra al cerrar la app).
                  if (!_register) CheckboxListTile(
                    contentPadding: EdgeInsets.zero, dense: true, controlAffinity: ListTileControlAffinity.leading,
                    value: _mantener, onChanged: (v) => setState(() => _mantener = v ?? false),
                    title: const Text('Mantener sesión abierta'),
                    subtitle: const Text('Si no lo marcas, la sesión se cierra al cerrar la app.', style: TextStyle(fontSize: 12)),
                  ),
                  // Separación.
                  const SizedBox(height: 16),
                  // Botón principal (Entrar / Crear cuenta).
                  FilledButton(
                    // Deshabilitado mientras está ocupado.
                    onPressed: _busy ? null : _submit,
                    // Contenido del botón.
                    child: Padding(
                      // Relleno vertical del botón.
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      // Muestra spinner si está ocupado, si no el texto.
                      child: _busy
                          // Indicador de carga.
                          ? const SizedBox(
                              // Alto del spinner.
                              height: 18,
                              // Ancho del spinner.
                              width: 18,
                              // El propio indicador.
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.black))
                          // Texto según el modo.
                          : Text(_register ? 'Crear cuenta' : 'Entrar',
                              // Estilo en negrita.
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  // En modo login, muestra el enlace de recuperación.
                  if (!_register)
                    // Botón de texto para recuperar contraseña.
                    TextButton(
                      // Acción: enviar correo de recuperación.
                      onPressed: _recover,
                      // Texto del enlace.
                      child: const Text('¿Olvidaste tu contraseña?',
                          style: TextStyle(color: AppColors.mut)),
                    ),
                  // Si hay mensaje, lo muestra con el color según error/éxito.
                  if (_msg != null)
                    // Relleno superior.
                    Padding(
                      // Margen arriba.
                      padding: const EdgeInsets.only(top: 8),
                      // Texto del mensaje.
                      child: Text(_msg!,
                          // Centrado.
                          textAlign: TextAlign.center,
                          // Color rojo si error, verde si éxito.
                          style: TextStyle(
                              color: _err ? AppColors.down : AppColors.accent,
                              fontSize: 12.5)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Dibuja el logo (cuadro con ícono de tendencia).
  Widget _logo() => Center(
        // Logo rectangular V.H. Capital (el cuadrado es solo el ícono de la app).
        child: Image.asset('assets/vh_logo.png', height: 64),
      );

  // Dibuja las pestañas Entrar / Crear cuenta.
  Widget _tabs() => Container(
        // Fondo y bordes del contenedor de pestañas.
        decoration: BoxDecoration(
            // Fondo de cabecera.
            color: AppColors.head,
            // Esquinas redondeadas.
            borderRadius: BorderRadius.circular(10)),
        // Relleno interno.
        padding: const EdgeInsets.all(4),
        // Fila con las dos pestañas.
        child: Row(children: [
          // Pestaña "Entrar" (activa si no es registro).
          _tab('Entrar', !_register, () => setState(() => _register = false)),
          // Pestaña "Crear cuenta" (activa si es registro).
          _tab('Crear cuenta', _register, () => setState(() => _register = true)),
        ]),
      );

  // Construye una pestaña individual.
  Widget _tab(String t, bool active, VoidCallback onTap) => Expanded(
        // Detecta toques.
        child: GestureDetector(
          // Acción al tocar.
          onTap: onTap,
          // Contenedor con estilo según esté activa.
          child: Container(
            // Relleno vertical.
            padding: const EdgeInsets.symmetric(vertical: 9),
            // Fondo verde si activa, transparente si no.
            decoration: BoxDecoration(
                // Color según estado.
                color: active ? AppColors.accent : Colors.transparent,
                // Esquinas redondeadas.
                borderRadius: BorderRadius.circular(8)),
            // Texto de la pestaña.
            child: Text(t,
                // Centrado.
                textAlign: TextAlign.center,
                // Color negro si activa, apagado si no.
                style: TextStyle(
                    color: active ? Colors.black : AppColors.mut,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
        ),
      );

  // Barra visual de fuerza de contraseña.
  Widget _strengthBar(int s) {
    // Colores por nivel (débil->fuerte).
    final colors = [
      AppColors.down,
      AppColors.warn,
      AppColors.warn,
      AppColors.accent
    ];
    // Etiquetas por nivel.
    final labels = ['Débil', 'Aceptable', 'Buena', 'Fuerte'];
    // Fila con la barra y la etiqueta.
    return Row(children: [
      // La barra ocupa el espacio disponible.
      Expanded(
        // Redondea las esquinas de la barra.
        child: ClipRRect(
          // Radio de las esquinas.
          borderRadius: BorderRadius.circular(4),
          // Barra de progreso proporcional al puntaje.
          child: LinearProgressIndicator(
            // Valor 0..1 según el puntaje.
            value: s / 4,
            // Alto de la barra.
            minHeight: 6,
            // Fondo de la barra.
            backgroundColor: AppColors.head,
            // Color según el nivel (o fondo si 0).
            color: s == 0 ? AppColors.head : colors[s - 1],
          ),
        ),
      ),
      // Separación.
      const SizedBox(width: 8),
      // Etiqueta del nivel.
      Text(s == 0 ? '' : labels[s - 1],
          style: const TextStyle(color: AppColors.mut, fontSize: 11)),
    ]);
  }
}
