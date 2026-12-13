// Contenedor de la app V.H. Capital: pestañas de cartera (propias de cada cuenta) + la Terminal.
// Material Design.
import 'dart:async';
import 'package:flutter/material.dart';
// Paleta común.
import '../theme.dart';
// Pantalla original de la Terminal (búsqueda, macro, cartera, watchlist, comparador, IA).
// Modelo y pestañas de VH Capital.
import 'vh_model.dart';
import 'vh_paginas.dart';
// Buscador de inversores.
import 'vh_inversores.dart';
// Mercado y análisis.
import 'vh_mercado.dart';
// Asistente IA.
import 'vh_asistente.dart';

/// Barra de navegación con 7 destinos: 6 de VH Capital y la Terminal.
class VhShell extends StatefulWidget {
  // Modelo externo (solo la vista de prueba) y si se muestra la Terminal real.
  final VhModelo? modelo;
  final bool conTerminal;
  // ¿Cuenta de Victor? (su V.H. Capital sale de sus archivos; la de los demás, de sus operaciones).
  final bool admin;
  // Constructor.
  const VhShell({super.key, this.modelo, this.conTerminal = true, this.admin = true});
  @override
  State<VhShell> createState() => _VhShellState();
}

class _VhShellState extends State<VhShell> {
  // Modelo compartido por todas las pestañas.
  late final VhModelo _m = widget.modelo ?? VhModelo(admin: widget.admin);
  // Pestaña activa.
  int _i = 0;
  // Destinos: ícono y nombre.
  static const _dest = [
    (Icons.home_outlined, 'Inicio'),
    (Icons.pie_chart_outline, 'Cartera'),
    (Icons.savings_outlined, 'Aporte'),
    (Icons.warning_amber_outlined, 'Gatillos'),
    (Icons.manage_search, 'Ranking'),
    (Icons.receipt_long_outlined, 'Historial'),
    (Icons.candlestick_chart_outlined, 'Mercado'),
  ];
  // Carga los datos al abrir.
  // Reloj del modo en vivo (cada minuto).
  Timer? _reloj;
  @override
  void initState() {
    super.initState();
    // Carga el paquete y enseguida actualiza en vivo; después, cada minuto.
    if (widget.modelo == null) _m.cargar().then((_) => _m.enVivo());
    _reloj = Timer.periodic(const Duration(minutes: 1), (_) => _m.enVivo());
  }
  // Libera el modelo al cerrar.
  @override
  void dispose() { _reloj?.cancel(); if (widget.modelo == null) _m.dispose(); super.dispose(); }
  // Cambia de pestaña.
  void _ir(int i) => setState(() => _i = i);

  // Contenido de la pestaña activa.
  Widget _cuerpo() {
    // La Terminal no depende del paquete de VH Capital.
    // Mercado: buscador y análisis de cualquier activo (Yahoo).
    if (_i == 6) return ListenableBuilder(listenable: _m, builder: (c, _) => VhMercado(_m));
    // Escucha los cambios del modelo.
    return ListenableBuilder(listenable: _m, builder: (c, _) {
      // Primera carga sin datos: indicador o error.
      if (_m.d == null) {
        return Center(child: Padding(padding: const EdgeInsets.all(24), child: _m.cargando
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_m.error ?? 'Sin datos', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: _m.cargar, child: const Text('Reintentar')),
              ])));
      }
      // Pestañas de VH Capital.
      switch (_i) {
        case 0: return VhInicio(_m, _ir);
        case 1: return VhCartera(_m);
        case 2: return VhAporte(_m);
        case 3: return VhGatillos(_m);
        case 4: return VhCandidatas(_m);
        default: return VhHistorial(_m);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // En pantallas anchas (Windows) usa riel lateral; en el celular, barra inferior.
    final ancho = MediaQuery.of(context).size.width >= 900;
    // Título: logo rectangular V.H. Capital.
    final titulo = Image.asset('assets/vh_logo.png', height: 42);
    return Scaffold(
      // La Terminal trae su propia barra superior.
      appBar: AppBar(toolbarHeight: 62, title: titulo, actions: [
        // Buscar inversores y tu perfil público.
        if (widget.conTerminal) IconButton(tooltip: 'Inversores', icon: const Icon(Icons.groups_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VhInversores(_m)))),
        // Recargar desde Supabase.
        IconButton(tooltip: 'Recargar datos', icon: const Icon(Icons.refresh), onPressed: () => _m.cargar().then((_) => _m.enVivo(forzarCandidatas: true))),
      ]),
      // Cuerpo con riel lateral en pantallas anchas.
      body: ancho
          ? Row(children: [
              NavigationRail(
                backgroundColor: AppColors.bg,
                selectedIndex: _i,
                onDestinationSelected: _ir,
                labelType: NavigationRailLabelType.all,
                destinations: [for (final d in _dest) NavigationRailDestination(icon: Icon(d.$1), label: Text(d.$2))],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _cuerpo()),
            ])
          : SafeArea(child: _cuerpo()),
      // Asistente IA, disponible desde todas las pestañas.
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'ia',
        backgroundColor: const Color(0xFFE3B341),
        foregroundColor: Colors.black,
        onPressed: () => abrirAsistente(context, _m),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('IA', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      // Barra inferior en el celular.
      bottomNavigationBar: ancho
          ? null
          : NavigationBar(
              backgroundColor: const Color(0xFF0E131D),
              selectedIndex: _i,
              onDestinationSelected: _ir,
              labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [for (final d in _dest) NavigationDestination(icon: Icon(d.$1), label: d.$2)],
            ),
    );
  }
}

/// Decide la pantalla tras el login: todos ven V.H. Capital (admin con sus archivos; resto con sus operaciones).
class RaizSesion extends StatefulWidget {
  // Constructor.
  const RaizSesion({super.key});
  @override
  State<RaizSesion> createState() => _RaizSesionState();
}

class _RaizSesionState extends State<RaizSesion> {
  // Consulta del rol hecha una sola vez (no se repite en cada refresco de sesión).
  late final Future<bool> _admin = esAdmin();
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        // Consulta el rol en profiles.
        future: _admin,
        builder: (c, s) {
          // Mientras consulta, indicador de carga.
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          // Todos tienen V.H. Capital: el admin con sus archivos; los demás, con sus operaciones.
          return VhShell(admin: s.data!);
        },
      );
}
