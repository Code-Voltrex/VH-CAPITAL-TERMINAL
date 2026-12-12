// Vista de prueba de las pestañas VH Capital (sin login ni Supabase). Solo la usa la revisión visual de GitHub.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';
import 'vh/vh_model.dart';
import 'vh/vh_shell.dart';

Future<void> main() async {
  // Prepara Flutter.
  WidgetsFlutterBinding.ensureInitialized();
  // Lee el paquete de datos incluido en la compilación de prueba.
  final m = VhModelo()..cargarDemo(jsonDecode(await rootBundle.loadString('assets/demo.json')));
  // Muestra la app sin la Terminal.
  runApp(MaterialApp(debugShowCheckedModeBanner: false, theme: buildTheme(), home: VhShell(modelo: m, conTerminal: false)));
}
