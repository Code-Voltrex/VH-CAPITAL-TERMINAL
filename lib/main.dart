// Framework de UI de Flutter (widgets, Material, runApp, etc.).
import 'package:flutter/material.dart';
// Lector de variables de entorno desde el archivo .env.
import 'package:flutter_dotenv/flutter_dotenv.dart';
// SDK de Supabase para inicializar Auth + base de datos.
import 'package:supabase_flutter/supabase_flutter.dart';

// Configuración central (lee del .env): URLs y claves públicas.
import 'config.dart';
// Tema visual oscuro de la app.
import 'theme.dart';
// Pantalla que decide entre Login y Home según la sesión.
import 'screens/auth_gate.dart';

// Punto de entrada de la app; async porque cargamos .env e iniciamos Supabase.
Future<void> main() async {
  // Asegura que el binding de Flutter esté listo antes de usar plugins.
  WidgetsFlutterBinding.ensureInitialized();
  // Carga las variables del archivo .env (SUPABASE_URL, ANON_KEY, PROXY_BASE).
  await dotenv.load(fileName: '.env');
  // Inicializa Supabase con la URL y la anon key leídas del .env.
  await Supabase.initialize(
    // URL del proyecto Supabase.
    url: Config.supabaseUrl,
    // Clave pública anon (segura en cliente).
    anonKey: Config.supabaseAnonKey,
  );
  // Arranca la app montando el widget raíz.
  runApp(const AlergicoApp());
}

/// Acceso global al cliente de Supabase ya inicializado.
final supabase = Supabase.instance.client;

/// Widget raíz de la aplicación (configura tema, título y pantalla inicial).
class AlergicoApp extends StatelessWidget {
  // Constructor constante (buena práctica de rendimiento en Flutter).
  const AlergicoApp({super.key});

  // Construye el árbol de widgets de la app.
  @override
  Widget build(BuildContext context) {
    // MaterialApp provee navegación, tema y estructura base.
    return MaterialApp(
      // Título de la app (usado por el SO en algunas vistas).
      title: 'VH Capital Terminal',
      // Oculta la cinta "debug" en la esquina.
      debugShowCheckedModeBanner: false,
      // Aplica el tema oscuro definido en theme.dart.
      theme: buildTheme(),
      // Pantalla inicial: el "portero" que elige Login o Home.
      home: const AuthGate(),
    );
  }
}
