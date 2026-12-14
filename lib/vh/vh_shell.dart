// Contenedor de la app V.H. Capital: pestañas de cartera (propias de cada cuenta) + la Terminal.
// Material Design.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
// Perfil, colores y avatar.
import 'vh_perfil.dart';
import 'vh_visual.dart';
import 'vh_ayuda.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
    (Icons.newspaper_outlined, 'Noticias'),
  ];
  // Carga los datos al abrir.
  // Reloj del modo en vivo (cada minuto).
  Timer? _reloj;
  @override
  void initState() {
    super.initState();
    // Carga el paquete y enseguida actualiza en vivo; después, cada minuto.
    if (widget.modelo == null) _m.cargar().then((_) => _m.enVivo());
    // Cada 30 segundos: precios en vivo y, si hay datos nuevos en Supabase (cartera, ranking, operaciones), se recargan solos.
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) { _m.enVivo(); _m.revisarCambios(); });
    // La barra de pestañas se redibuja cuando cambian los datos (aviso de tesis pendientes).
    _m.addListener(_alCambiar);
    // Guía de bienvenida la primera vez que se abre la app.
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) mostrarGuia(context); });
  }
  // Libera el modelo al cerrar.
  @override
  void dispose() { _reloj?.cancel(); _m.removeListener(_alCambiar); if (widget.modelo == null) _m.dispose(); super.dispose(); }
  void _alCambiar() { if (mounted) setState(() {}); }
  // Transición suave entre pestañas.
  Widget _animado() => AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, 0.015), end: Offset.zero).animate(a), child: c)),
        child: KeyedSubtree(key: ValueKey(_i), child: _cuerpo()),
      );
  // Cambia de pestaña (con una vibración suave).
  void _ir(int i) { HapticFeedback.selectionClick(); setState(() => _i = i); }

  // Ícono de la pestaña; Gatillos muestra cuántas posiciones aún no tienen tesis.
  Widget _icono(int k) {
    final ic = Icon(_dest[k].$1);
    if (k != 3 || _m.d == null) return ic;
    final sin = _m.lista('fichas').where((f) => f['estado'] == 'ABIERTA' && f['tesis'] == null && f['propia'] == true).length;
    return sin == 0 ? ic : Badge(label: Text('$sin'), child: ic);
  }

  // Contenido de la pestaña activa.
  Widget _cuerpo() {
    // La Terminal no depende del paquete de VH Capital.
    // Mercado: buscador y análisis de cualquier activo (Yahoo).
    if (_i == 6) return ListenableBuilder(listenable: _m, builder: (c, _) => VhNoticias(_m));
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
        // Inversores (perfiles públicos).
        if (widget.conTerminal) IconButton(tooltip: 'Inversores', icon: const Icon(Icons.groups_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VhInversores(_m)))),
        // Recargar desde Supabase.
        IconButton(tooltip: 'Recargar datos', icon: const Icon(Icons.refresh), onPressed: () => _m.cargar().then((_) => _m.enVivo(forzarCandidatas: true))),
        // Perfil: foto y menú.
        ListenableBuilder(listenable: _m, builder: (c, _) => PopupMenuButton<int>(
          tooltip: 'Mi cuenta',
          offset: const Offset(0, 52),
          color: AppColors.panel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.line)),
          onSelected: (v) async {
            if (v == 1) Navigator.push(context, MaterialPageRoute(builder: (_) => VhPerfil(_m)));
            if (v == 2) Navigator.push(context, MaterialPageRoute(builder: (_) => VhInversores(_m)));
            if (v == 3) {
              await (await SharedPreferences.getInstance()).setString('vh_mantener', '0');
              await Supabase.instance.client.auth.signOut();
            }
          },
          itemBuilder: (c) => [
            PopupMenuItem(enabled: false, child: Row(children: [
              AvatarUsuario(url: _m.avatarUrl, nombre: _m.nombre ?? _m.usuario ?? _m.email, tam: 38),
              const SizedBox(width: 10),
              Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_m.nombre ?? '@${_m.usuario ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.txt)),
                Text(_m.email ?? '', style: const TextStyle(fontSize: 13, color: AppColors.mut)),
              ])),
            ])),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 1, child: ListTile(dense: true, leading: Icon(Icons.person_outline), title: Text('Mi perfil y preferencias'))),
            const PopupMenuItem(value: 2, child: ListTile(dense: true, leading: Icon(Icons.groups_outlined), title: Text('Inversores'))),
            const PopupMenuDivider(),
            const PopupMenuItem(value: 3, child: ListTile(dense: true, leading: Icon(Icons.logout, color: AppColors.down), title: Text('Cerrar sesión', style: TextStyle(color: AppColors.down)))),
          ],
          child: Padding(padding: const EdgeInsets.only(right: 12, left: 4), child: AvatarUsuario(url: _m.avatarUrl, nombre: _m.nombre ?? _m.usuario ?? _m.email, tam: 34)),
        )),
      ]),
      // Cuerpo con riel lateral en pantallas anchas.
      body: ancho
          ? Row(children: [
              NavigationRail(
                backgroundColor: AppColors.bg,
                selectedIndex: _i,
                onDestinationSelected: _ir,
                labelType: NavigationRailLabelType.all,
                destinations: [for (var k = 0; k < _dest.length; k++) NavigationRailDestination(icon: _icono(k), label: Text(_dest[k].$2))],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: _animado()),
            ])
          // En el teléfono: deslizar a izquierda o derecha cambia de pestaña (los gráficos tienen prioridad sobre su zona).
          : SafeArea(child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragEnd: (d) {
                final v = d.primaryVelocity ?? 0;
                if (v < -650 && _i < _dest.length - 1) _ir(_i + 1);
                if (v > 650 && _i > 0) _ir(_i - 1);
              },
              child: _animado())),
      // Asistente IA, disponible desde todas las pestañas.
      // Botón del Motor V.H. con los colores de la app (azul y verde).
      floatingActionButton: BotonIA(onTap: () => abrirAsistente(context, _m)),
      // Barra inferior en el celular.
      bottomNavigationBar: ancho
          ? null
          : NavigationBar(
              backgroundColor: const Color(0xFF0E131D),
              selectedIndex: _i,
              onDestinationSelected: _ir,
              labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
              destinations: [for (var k = 0; k < _dest.length; k++) NavigationDestination(icon: _icono(k), label: _dest[k].$2)],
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
