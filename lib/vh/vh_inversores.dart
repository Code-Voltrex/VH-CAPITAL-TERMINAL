// Buscador de inversores y vista pública de una cartera (solo porcentajes, sin montos ni cantidades).
// Material Design.
import 'package:flutter/material.dart';
// Supabase (funciones vh_buscar y vh_cartera_publica).
import 'package:supabase_flutter/supabase_flutter.dart';
// Paleta común.
import '../theme.dart';
// Modelo (técnico en vivo de Yahoo) y utilidades.
import 'vh_model.dart';
import 'vh_util.dart';

/// Pantalla: tu usuario, mostrar u ocultar tu cartera y buscar a otros inversores.
class VhInversores extends StatefulWidget {
  // Modelo compartido (usuario y visibilidad propios).
  final VhModelo m;
  // Constructor.
  const VhInversores(this.m, {super.key});
  @override
  State<VhInversores> createState() => _VhInversoresState();
}

class _VhInversoresState extends State<VhInversores> {
  // Resultados de la búsqueda y estado.
  List<String> _res = [];
  bool _buscando = false;
  String _q = '';

  // Busca usuarios que muestran su cartera.
  Future<void> _buscar(String q) async {
    setState(() { _q = q; _buscando = true; });
    try {
      final r = await Supabase.instance.client.rpc('vh_buscar', params: {'p_texto': q.trim()}) as List;
      if (mounted && q == _q) setState(() => _res = r.map((e) => '${(e as Map)['usuario']}').toList());
    } catch (_) {
      if (mounted) setState(() => _res = []);
    }
    if (mounted) setState(() => _buscando = false);
  }

  // Cambiar el usuario propio.
  Future<void> _cambiarUsuario() async {
    final t = TextEditingController(text: widget.m.usuario ?? '');
    String? err;
    await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
      title: const Text('Tu usuario'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: t, decoration: const InputDecoration(prefixText: '@', helperText: 'Letras, números, punto o guion bajo')),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: AppColors.down))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(onPressed: () async {
          final e = await widget.m.cambiarUsuario(t.text);
          if (e != null) { set(() => err = e); return; }
          if (c.mounted) Navigator.pop(c);
        }, child: const Text('Guardar')),
      ],
    )));
    if (mounted) setState(() {});
  }

  @override
  void initState() { super.initState(); _buscar(''); }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Scaffold(
      appBar: AppBar(title: const Text('Inversores')),
      body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: ListView(padding: const EdgeInsets.all(14), children: [
        // Tu perfil público.
        Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('@${m.usuario ?? '—'}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            TextButton(onPressed: _cambiarUsuario, child: const Text('Cambiar')),
          ]),
          SwitchListTile(contentPadding: EdgeInsets.zero, value: m.carteraPublica,
              onChanged: (v) async { await m.cambiarPublica(v); if (mounted) setState(() {}); },
              title: const Text('Mostrar mi cartera en el buscador', style: TextStyle(fontSize: 14)),
              subtitle: const Text('Solo en porcentajes: peso y rentabilidad de cada acción. Nunca montos ni cantidades.', style: TextStyle(fontSize: 12, color: AppColors.mut))),
        ])),
        const Titulo('Buscar inversores'),
        TextField(decoration: const InputDecoration(hintText: 'Escribe un usuario', prefixIcon: Icon(Icons.search)), onChanged: _buscar),
        const SizedBox(height: 8),
        if (_buscando) const LinearProgressIndicator(minHeight: 2),
        if (!_buscando && _res.isEmpty) const Padding(padding: EdgeInsets.all(8), child: Nota('Nadie con ese usuario muestra su cartera.')),
        ..._res.map((u) => Panel(child: ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline),
            title: Text('@$u', style: const TextStyle(fontWeight: FontWeight.w700)), trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VhCarteraPublica(u)))))),
      ]))),
    );
  }
}

/// Cartera de otro inversor en porcentajes (precios en vivo de Yahoo).
class VhCarteraPublica extends StatefulWidget {
  // Usuario a mostrar.
  final String usuario;
  // Constructor.
  const VhCarteraPublica(this.usuario, {super.key});
  @override
  State<VhCarteraPublica> createState() => _VhCarteraPublicaState();
}

class _VhCarteraPublicaState extends State<VhCarteraPublica> {
  // Filas calculadas: ticker, peso, rentabilidad, cambio del día, RSI y color.
  List<Map<String, dynamic>> _filas = [];
  double? _total, _hoy;
  String? _error;
  bool _cargando = true;
  DateTime? _hora;
  static const _pal = [Color(0xFF6FB3FF), Color(0xFFE3B341), Color(0xFF3FB950), Color(0xFFC724B1), Color(0xFF00BCD4), Color(0xFFF85149), Color(0xFFA67C52), Color(0xFF8ED1FC)];

  @override
  void initState() { super.initState(); _cargar(); }

  // Lee la proporción de cada acción y calcula los porcentajes con el precio de hoy.
  Future<void> _cargar() async {
    setState(() => _cargando = true);
    try {
      final r = await Supabase.instance.client.rpc('vh_cartera_publica', params: {'p_usuario': widget.usuario});
      if (r == null) { setState(() { _error = 'Este inversor ya no muestra su cartera.'; _cargando = false; }); return; }
      final pos = ((r as Map)['posiciones'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      // Técnico en vivo de cada acción (en paralelo).
      final tec = await Future.wait(pos.map((p) => VhModelo.tecnico('${p['tk']}')));
      final filas = <Map<String, dynamic>>[];
      var suma = 0.0;
      for (var i = 0; i < pos.length; i++) {
        final q = toD(pos[i]['q']) ?? 0, costo = toD(pos[i]['costo']) ?? 0, t = tec[i];
        final px = toD(t?['px']) ?? costo;
        // Valor relativo (sin montos): proporción × precio.
        final v = q * px; suma += v;
        filas.add({'tk': pos[i]['tk'], 'v': v, 'ret': costo == 0 ? null : px / costo - 1, 'ch': toD(t?['ch']), 'rsi': toD(t?['rsi']), 'c': _pal[i % _pal.length]});
      }
      // Pesos y totales: la suma de proporción × costo es 1, así que la suma de hoy − 1 es la rentabilidad total.
      for (final f in filas) { f['w'] = suma == 0 ? 0.0 : (f['v'] as double) / suma; }
      filas.sort((a, b) => (b['w'] as double).compareTo(a['w'] as double));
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
            : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: ListView(padding: const EdgeInsets.all(14), children: [
                if (_error != null) Aviso(_error!, color: AppColors.down),
                if (_error == null) ...[
                  Nota('Solo porcentajes · precios en vivo de Yahoo ${_hora == null ? '' : '${_hora!.hour.toString().padLeft(2, '0')}:${_hora!.minute.toString().padLeft(2, '0')}'} · ${_filas.length} posiciones'),
                  const SizedBox(height: 8),
                  Grilla([
                    Panel(child: Dato('Rentabilidad total sobre el costo', pct(_total), color: colorDe(_total))),
                    Panel(child: Dato('Rendimiento de hoy', pct(_hoy, 2), color: colorDe(_hoy))),
                  ]),
                  const Titulo('Posiciones'),
                  Panel(child: Wrap(spacing: 18, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Dona(_filas.map((f) => f['w'] as double).toList(), _filas.map((f) => f['c'] as Color).toList(), tam: 140),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: _filas.map((f) => Padding(padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 10, height: 10, color: f['c'] as Color), const SizedBox(width: 6),
                          Text('${f['tk']} ${nf((f['w'] as double) * 100, 1)}%', style: const TextStyle(fontSize: 13))]))).toList()),
                  ])),
                  ..._filas.map((f) => Panel(child: Row(children: [
                        SizedBox(width: 70, child: Text('${f['tk']}', style: TextStyle(color: f['c'] as Color, fontWeight: FontWeight.w800, fontSize: 16))),
                        Expanded(child: Grilla([
                          Dato('Peso', '${nf((f['w'] as double) * 100, 1)}%'),
                          Dato('Rentabilidad', pct(f['ret'] as double?), color: colorDe(f['ret'] as double?)),
                          Dato('Hoy', pct(f['ch'] as double?, 2), color: colorDe(f['ch'] as double?)),
                          Dato('RSI 14', nf(f['rsi'] as double?, 1)),
                        ])),
                      ]))),
                ],
              ]))),
      );
}
