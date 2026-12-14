// Inversores V.H. Capital: perfiles públicos (foto, nombre, bio) y su cartera en porcentajes (sin montos ni cantidades).
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Paleta común.
import '../theme.dart';
// Módulo V.H. Capital.
import 'vh_model.dart';
import 'vh_perfil.dart';
import 'vh_util.dart';
import 'vh_visual.dart';

/// Pantalla: tu tarjeta de perfil y los perfiles de otros inversores.
class VhInversores extends StatefulWidget {
  final VhModelo m;
  const VhInversores(this.m, {super.key});
  @override
  State<VhInversores> createState() => _VhInversoresState();
}

class _VhInversoresState extends State<VhInversores> {
  List<Map<String, dynamic>> _res = [];
  bool _buscando = false;
  String _q = '';

  Future<void> _buscar(String q) async {
    setState(() { _q = q; _buscando = true; });
    try {
      final r = await Supabase.instance.client.rpc('vh_buscar', params: {'p_texto': q.trim()}) as List;
      if (mounted && q == _q) setState(() => _res = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {
      if (mounted) setState(() => _res = []);
    }
    if (mounted) setState(() => _buscando = false);
  }

  @override
  void initState() { super.initState(); _buscar(''); }

  static String _anios(Object? desde) {
    final d = DateTime.tryParse('${desde ?? ''}');
    if (d == null) return '';
    final a = (DateTime.now().difference(d).inDays / 365.25);
    return a < 1 ? 'invirtiendo hace menos de 1 año' : '${nf(a, 1)} años invirtiendo';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Scaffold(
      appBar: AppBar(title: const Text('Inversores')),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: ListenableBuilder(listenable: m, builder: (c, _) => ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 30), children: [
        // Tu tarjeta.
        Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(colors: [Color(0xFF13233D), Color(0xFF10151F)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              border: Border.all(color: const Color(0xFF1E2736))),
          child: Row(children: [
            AvatarUsuario(url: m.avatarUrl, nombre: m.nombre ?? m.usuario, tam: 64),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.nombre ?? '@${m.usuario ?? ''}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('@${m.usuario ?? '—'} · ${m.pos.length} inversiones', style: const TextStyle(color: Color(0xFF6FB3FF), fontSize: 13)),
              const SizedBox(height: 4),
              Text(m.carteraPublica ? 'Tu cartera es visible en porcentajes' : 'Tu cartera es privada',
                  style: TextStyle(fontSize: 12, color: m.carteraPublica ? AppColors.up : AppColors.mut)),
            ])),
            FilledButton.tonal(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VhPerfil(m))), child: const Text('Editar perfil')),
          ]),
        ),
        const Titulo('Perfiles'),
        const Nota('Descubre a otros inversores V.H. Capital. Solo ves porcentajes: pesos, rentabilidad y rendimiento.'),
        const SizedBox(height: 8),
        TextField(decoration: const InputDecoration(hintText: 'Buscar por nombre o usuario', prefixIcon: Icon(Icons.search)), onChanged: _buscar),
        const SizedBox(height: 8),
        if (_buscando) const LinearProgressIndicator(minHeight: 2),
        if (!_buscando && _res.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Nota('Nadie con ese nombre muestra su cartera todavía.')),
        LayoutBuilder(builder: (c, k) {
          final cols = k.maxWidth >= 640 ? 2 : 1;
          final w = (k.maxWidth - (cols - 1) * 10) / cols;
          return Wrap(spacing: 10, children: [
            for (final u in _res) SizedBox(width: w, child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VhCarteraPublica('${u['usuario']}'))),
              child: Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AvatarUsuario(url: u['avatar_url'] as String?, nombre: (u['nombre'] ?? u['usuario']) as String?, tam: 50),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${u['nombre'] ?? '@${u['usuario']}'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  Text('@${u['usuario']}', style: const TextStyle(color: Color(0xFF6FB3FF), fontSize: 12.5)),
                  if ((u['bio'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                      child: Text('${u['bio']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: AppColors.mut))),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    if (_anios(u['desde']).isNotEmpty) Etiqueta(_anios(u['desde'])),
                    Etiqueta('${u['posiciones'] ?? 0} posiciones', tono: Tono.pos),
                  ]),
                ])),
                const Icon(Icons.chevron_right, color: AppColors.mut),
              ])),
            )),
          ]);
        }),
      ])))),
    );
  }
}

/// Cartera de otro inversor en porcentajes (precios en vivo de Yahoo).
class VhCarteraPublica extends StatefulWidget {
  final String usuario;
  const VhCarteraPublica(this.usuario, {super.key});
  @override
  State<VhCarteraPublica> createState() => _VhCarteraPublicaState();
}

class _VhCarteraPublicaState extends State<VhCarteraPublica> {
  List<Map<String, dynamic>> _filas = [];
  Map<String, dynamic> _perfil = {};
  double? _total, _hoy;
  String? _error;
  bool _cargando = true;
  DateTime? _hora;

  @override
  void initState() { super.initState(); _cargar(); }

  // Lee la proporción de cada acción y calcula los porcentajes con el precio de hoy.
  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final r = await Supabase.instance.client.rpc('vh_cartera_publica', params: {'p_usuario': widget.usuario});
      if (r == null) { setState(() { _error = 'Este inversor ya no muestra su cartera.'; _cargando = false; }); return; }
      _perfil = Map<String, dynamic>.from(r as Map);
      final pos = (r['posiciones'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final tec = await Future.wait(pos.map((p) => VhModelo.tecnico('${p['tk']}')));
      final filas = <Map<String, dynamic>>[];
      var suma = 0.0;
      for (var i = 0; i < pos.length; i++) {
        final q = toD(pos[i]['q']) ?? 0, costo = toD(pos[i]['costo']) ?? 0, t = tec[i];
        final px = toD(t?['px']) ?? costo;
        final v = q * px; suma += v;
        filas.add({'tk': pos[i]['tk'], 'v': v, 'ret': costo == 0 ? null : px / costo - 1, 'ch': toD(t?['ch']), 'rsi': toD(t?['rsi'])});
      }
      for (final f in filas) { f['w'] = suma == 0 ? 0.0 : (f['v'] as double) / suma; }
      filas.sort((a, b) => (b['w'] as double).compareTo(a['w'] as double));
      Colores.asignar(filas.map((f) => '${f['tk']}'));
      Fund.cargar(filas.map((f) => '${f['tk']}'));
      setState(() {
        _filas = filas; _total = suma - 1;
        _hoy = filas.fold<double>(0, (a, f) => a + (f['w'] as double) * ((f['ch'] as double?) ?? 0));
        _error = null; _cargando = false; _hora = DateTime.now();
      });
    } catch (e) {
      setState(() { _error = 'No se pudo cargar: $e'; _cargando = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('@${widget.usuario}'), actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _cargar)]),
        body: _cargando
            ? const Center(child: CircularProgressIndicator())
            : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 820), child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 30), children: [
                if (_error != null) Aviso(_error!, color: AppColors.down),
                if (_error == null) ...[
                  // Perfil.
                  Panel(child: Row(children: [
                    AvatarUsuario(url: _perfil['avatar_url'] as String?, nombre: (_perfil['nombre'] ?? widget.usuario) as String?, tam: 62),
                    const SizedBox(width: 14),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${_perfil['nombre'] ?? '@${widget.usuario}'}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      Text('@${widget.usuario} · ${_filas.length} posiciones', style: const TextStyle(color: Color(0xFF6FB3FF), fontSize: 13)),
                      if ((_perfil['bio'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${_perfil['bio']}', style: const TextStyle(fontSize: 13, color: AppColors.mut))),
                    ])),
                  ])),
                  Grilla([
                    Panel(child: Dato('Rentabilidad sobre el costo', pct(_total), color: colorDe(_total))),
                    Panel(child: Dato('Hoy', pct(_hoy, 2), color: colorDe(_hoy))),
                  ]),
                  const Titulo('Asignación'),
                  Panel(child: Wrap(spacing: 22, runSpacing: 14, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Dona(_filas.map((f) => f['w'] as double).toList(), _filas.map((f) => Colores.de('${f['tk']}')).toList(), tam: 150),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: _filas.map((f) => Padding(padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 10, height: 10, decoration: BoxDecoration(color: Colores.de('${f['tk']}'), shape: BoxShape.circle)),
                          const SizedBox(width: 6), LogoActivo('${f['tk']}', tam: 20), const SizedBox(width: 6),
                          Text('${f['tk']} ${nf((f['w'] as double) * 100, 1)}%', style: const TextStyle(fontSize: 13))]))).toList()),
                  ])),
                  const Titulo('Posiciones'),
                  Panel(child: Column(children: [
                    for (final f in _filas) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(children: [
                      Row(children: [
                        LogoActivo('${f['tk']}', tam: 34),
                        const SizedBox(width: 10),
                        Expanded(child: Text('${f['tk']}', style: TextStyle(color: Colores.de('${f['tk']}'), fontWeight: FontWeight.w800, fontSize: 15))),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(pct(f['ret'] as double?), style: TextStyle(fontWeight: FontWeight.w800, color: colorDe(f['ret'] as double?))),
                          Text('${pct(f['ch'] as double?, 2)} hoy · RSI ${nf(f['rsi'] as double?, 1)}', style: TextStyle(fontSize: 11.5, color: colorDe(f['ch'] as double?))),
                        ]),
                      ]),
                      const SizedBox(height: 6),
                      Row(children: [
                        const SizedBox(width: 44),
                        Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: f['w'] as double, minHeight: 6,
                            backgroundColor: AppColors.head, color: Colores.de('${f['tk']}')))),
                        const SizedBox(width: 8),
                        Text('${nf((f['w'] as double) * 100, 1)}%', style: const TextStyle(fontSize: 12, color: AppColors.mut)),
                      ]),
                    ])),
                  ])),
                  Nota('Solo porcentajes · precios de Yahoo ${_hora == null ? '' : '${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}'}'),
                ],
              ]))),
      );
}
