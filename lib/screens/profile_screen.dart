// Widgets de Material Design.
import 'package:flutter/material.dart';
// Colores del tema.
import '../theme.dart';
// Servicio de Supabase (perfil + cambio de contraseña).
import '../services/supabase_service.dart';
// Pantalla de consentimiento de IA (gestionable desde el perfil).
import 'consent_screen.dart';

/// Pantalla de perfil: edita datos del usuario y permite cambiar la contraseña.
class ProfileScreen extends StatefulWidget {
  // Constructor constante.
  const ProfileScreen({super.key});
  // Crea el estado.
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

// Estado de la pantalla de perfil.
class _ProfileScreenState extends State<ProfileScreen> {
  // Controlador del nombre.
  final _nombre = TextEditingController();
  // Controlador del país.
  final _pais = TextEditingController();
  // Controlador de la ciudad.
  final _ciudad = TextEditingController();
  // Controlador del horizonte de inversión.
  final _horizonte = TextEditingController();
  // Controlador de la bio/enfoque.
  final _desc = TextEditingController();
  // Controlador de la nueva contraseña.
  final _newPass = TextEditingController();
  // ¿Se está cargando el perfil?
  bool _loading = true;
  // Mensaje de estado (o null).
  String? _msg;
  // ¿El mensaje es de error?
  bool _err = false;

  // Al iniciar, carga el perfil.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga los datos del perfil.
    _load();
  }

  // Carga el perfil del usuario desde Supabase.
  Future<void> _load() async {
    // Obtiene el perfil (o null).
    final p = await SupabaseService.getProfile();
    // Si hay perfil, rellena los campos.
    if (p != null) {
      // Nombre.
      _nombre.text = (p['nombre'] ?? '').toString();
      // País.
      _pais.text = (p['pais'] ?? '').toString();
      // Ciudad.
      _ciudad.text = (p['ciudad'] ?? '').toString();
      // Horizonte.
      _horizonte.text = (p['horizonte'] ?? '').toString();
      // Descripción/bio.
      _desc.text = (p['descripcion'] ?? '').toString();
    }
    // Quita el estado de carga (si el widget sigue montado).
    if (mounted) setState(() => _loading = false);
  }

  // Guarda los cambios del perfil.
  Future<void> _save() async {
    // Protege la operación.
    try {
      // Envía los campos a Supabase (upsert).
      await SupabaseService.saveProfile({
        // Nombre.
        'nombre': _nombre.text.trim(),
        // País.
        'pais': _pais.text.trim(),
        // Ciudad.
        'ciudad': _ciudad.text.trim(),
        // Horizonte.
        'horizonte': _horizonte.text.trim(),
        // Descripción.
        'descripcion': _desc.text.trim(),
      });
      // Mensaje de éxito.
      _set('Perfil guardado.', false);
      // Maneja errores.
    } catch (e) {
      // Mensaje de error.
      _set('Error al guardar: $e', true);
    }
  }

  // Cambia la contraseña del usuario.
  Future<void> _changePass() async {
    // Valida longitud mínima.
    if (_newPass.text.length < 8) {
      // Aviso si es muy corta.
      _set('La contraseña debe tener al menos 8 caracteres.', true);
      // Sale.
      return;
    }
    // Protege la operación.
    try {
      // Actualiza la contraseña en Supabase.
      await SupabaseService.changePassword(_newPass.text);
      // Limpia el campo.
      _newPass.clear();
      // Mensaje de éxito.
      _set('Contraseña actualizada.', false);
      // Maneja errores.
    } catch (e) {
      // Mensaje de error.
      _set('Error: $e', true);
    }
  }

  // Helper para fijar el mensaje y su color.
  void _set(String m, bool err) => setState(() {
        // Texto del mensaje.
        _msg = m;
        // ¿Es error?
        _err = err;
      });

  // Construye la UI.
  @override
  Widget build(BuildContext context) {
    // Mientras carga, muestra un spinner.
    if (_loading) {
      // Spinner centrado.
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Estructura con AppBar y cuerpo.
    return Scaffold(
      // Barra superior.
      appBar: AppBar(title: const Text('Configurar perfil')),
      // Cuerpo desplazable.
      body: ListView(
        // Margen.
        padding: const EdgeInsets.all(18),
        // Contenido.
        children: [
          // Correo del usuario (solo lectura).
          Text(SupabaseService.user?.email ?? '',
              style: const TextStyle(color: AppColors.mut)),
          // Separación.
          const SizedBox(height: 16),
          // Campo: nombre.
          _field('Nombre o apodo', _nombre),
          // Campo: país.
          _field('País', _pais),
          // Campo: ciudad.
          _field('Ciudad', _ciudad),
          // Campo: horizonte.
          _field('Horizonte (ej. 20 años)', _horizonte),
          // Campo: bio (3 líneas).
          _field('Enfoque / bio', _desc, lines: 3),
          // Separación.
          const SizedBox(height: 8),
          // Botón guardar perfil.
          FilledButton(
            // Acción: guardar.
            onPressed: _save,
            // Texto con relleno.
            child: const Padding(
              // Relleno.
              padding: EdgeInsets.symmetric(vertical: 12),
              // Texto.
              child: Text('Guardar perfil',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
          // Separación grande.
          const SizedBox(height: 26),
          // Título de sección.
          const Text('Cambiar contraseña',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          // Separación.
          const SizedBox(height: 10),
          // Campo de nueva contraseña (SIN autofill: no ofrece la guardada).
          TextField(
            // Controlador.
            controller: _newPass,
            // Oculta el texto.
            obscureText: true,
            // Sin autocorrección.
            autocorrect: false,
            // Sin sugerencias.
            enableSuggestions: false,
            // Sin autofill de contraseña (tu regla: solo en login).
            autofillHints: null,
            // Sugerencia.
            decoration:
                const InputDecoration(hintText: 'Nueva contraseña (mín. 8)'),
          ),
          // Separación.
          const SizedBox(height: 10),
          // Botón para actualizar la contraseña.
          OutlinedButton(
            // Acción: cambiar contraseña.
            onPressed: _changePass,
            // Texto con relleno.
            child: const Padding(
              // Relleno.
              padding: EdgeInsets.symmetric(vertical: 10),
              // Texto.
              child: Text('Actualizar contraseña'),
            ),
          ),
          // Separación antes de la sección de datos e IA.
          const SizedBox(height: 26),
          // Título de la sección de datos e IA.
          const Text('Datos e IA',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          // Separación.
          const SizedBox(height: 10),
          // Botón que abre la pantalla de consentimiento para gestionarlo.
          OutlinedButton(
            // Acción: abrir la pantalla de consentimiento de IA.
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ConsentScreen())),
            // Contenido con relleno.
            child: const Padding(
              // Relleno vertical.
              padding: EdgeInsets.symmetric(vertical: 10),
              // Texto del botón.
              child: Text('Gestionar consentimiento de IA'),
            ),
          ),
          // Si hay mensaje, lo muestra con color según error/éxito.
          if (_msg != null)
            // Relleno superior.
            Padding(
              // Margen arriba.
              padding: const EdgeInsets.only(top: 14),
              // Texto del mensaje.
              child: Text(_msg!,
                  style: TextStyle(
                      color: _err ? AppColors.down : AppColors.accent)),
            ),
        ],
      ),
    );
  }

  // Construye un campo de texto genérico del perfil (sin autofill).
  Widget _field(String hint, TextEditingController c, {int lines = 1}) =>
      // Relleno inferior entre campos.
      Padding(
        // Margen inferior.
        padding: const EdgeInsets.only(bottom: 12),
        // Campo de texto.
        child: TextField(
          // Controlador.
          controller: c,
          // Cantidad de líneas.
          maxLines: lines,
          // Sin autofill.
          autofillHints: null,
          // Sugerencia.
          decoration: InputDecoration(hintText: hint),
        ),
      );
}
