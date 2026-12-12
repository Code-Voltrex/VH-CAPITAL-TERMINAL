// Widgets de Material (Scaffold, StreamBuilder, etc.).
import 'package:flutter/material.dart';
// Tipos de estado de auth de Supabase (para el StreamBuilder).
import 'package:supabase_flutter/supabase_flutter.dart';
// Servicio de Supabase (sesión + stream de auth).
import '../services/supabase_service.dart';
// Historial de búsqueda (lo cargamos al arrancar).
import '../services/search_history.dart';
// Pantalla de login.
import 'login_screen.dart';
// Raíz tras el login: app unificada (admin) o Terminal (resto de usuarios).
import '../vh/vh_shell.dart';

/// "Portero" de la app: muestra Login o Home según haya sesión.
class AuthGate extends StatefulWidget {
  // Constructor constante.
  const AuthGate({super.key});
  // Crea el estado asociado.
  @override
  State<AuthGate> createState() => _AuthGateState();
}

// Estado del AuthGate.
class _AuthGateState extends State<AuthGate> {
  // Se ejecuta una vez al crear el widget.
  @override
  void initState() {
    // Llama al initState del padre.
    super.initState();
    // Carga el historial de búsqueda guardado en el dispositivo.
    SearchHistory.instance.load();
  }

  // Construye la UI reaccionando a los cambios de sesión.
  @override
  Widget build(BuildContext context) {
    // StreamBuilder escucha el flujo de auth de Supabase.
    return StreamBuilder<AuthState>(
      // Fuente: cambios de login/logout.
      stream: SupabaseService.onAuthChange,
      // Reconstruye cada vez que cambia la sesión.
      builder: (context, snapshot) {
        // ¿Hay sesión activa ahora mismo?
        final logged = SupabaseService.isLogged;
        // Si hay sesión -> app unificada o Terminal según el rol; si no -> Login.
        return logged ? const RaizSesion() : const LoginScreen();
      },
    );
  }
}
