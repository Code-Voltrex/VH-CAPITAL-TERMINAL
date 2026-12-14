// Perfil V.H. Capital: foto, nombre, usuario, bio, preferencias de la cuenta, privacidad, contraseña y sesión.
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// Paleta común.
import '../theme.dart';
// Módulo V.H. Capital.
import 'vh_model.dart';
import 'vh_util.dart';
import 'vh_visual.dart';
import 'vh_importar.dart';
import 'vh_ayuda.dart';

/// Pantalla de perfil.
class VhPerfil extends StatefulWidget {
  final VhModelo m;
  const VhPerfil(this.m, {super.key});
  @override
  State<VhPerfil> createState() => _VhPerfilState();
}

class _VhPerfilState extends State<VhPerfil> {
  late final _nombre = TextEditingController(text: widget.m.nombre ?? '');
  late final _usuario = TextEditingController(text: widget.m.usuario ?? '');
  late final _bio = TextEditingController(text: widget.m.bio ?? '');
  late final _aporte = TextEditingController(text: widget.m.aporteClp == null ? '' : nf(widget.m.aporteClp, 0));
  bool _guardando = false, _subiendo = false, _mantener = false, _consiente = false;
  String? _msg;
  bool _err = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((sp) { if (mounted) setState(() => _mantener = sp.getString('vh_mantener') == '1'); });
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid != null && !widget.m.demo) {
      Supabase.instance.client.from('ia_consent').select('consentido').eq('user_id', uid).maybeSingle().then((r) {
        if (mounted) setState(() => _consiente = r?['consentido'] == true);
      }).catchError((_) {});
    }
  }

  @override
  void dispose() { _nombre.dispose(); _usuario.dispose(); _bio.dispose(); _aporte.dispose(); super.dispose(); }

  void _aviso(String t, {bool error = false}) => setState(() { _msg = t; _err = error; });

  // Guarda nombre, usuario, bio y aporte.
  Future<void> _guardar() async {
    setState(() => _guardando = true);
    final m = widget.m;
    String? e;
    if (_usuario.text.trim() != (m.usuario ?? '')) e = await m.cambiarUsuario(_usuario.text);
    final ap = double.tryParse(_aporte.text.replaceAll('.', '').replaceAll(',', '.').trim());
    e ??= await m.guardarPerfil({'nombre': _nombre.text.trim().isEmpty ? null : _nombre.text.trim(), 'bio': _bio.text.trim().isEmpty ? null : _bio.text.trim(),
      'aporte_clp': ap});
    if (ap != null) await m.guardarLocal('vh_clp', ap.toStringAsFixed(0));
    if (mounted) { setState(() => _guardando = false); _aviso(e ?? 'Perfil guardado.', error: e != null); }
  }

  // Elige y sube la foto.
  Future<void> _foto() async {
    final f = await openFile(acceptedTypeGroups: const [XTypeGroup(label: 'Imágenes', extensions: ['jpg', 'jpeg', 'png', 'webp'])]);
    if (f == null) return;
    setState(() => _subiendo = true);
    final e = await widget.m.subirFoto(await f.readAsBytes(), f.name.split('.').last);
    if (mounted) { setState(() => _subiendo = false); _aviso(e ?? 'Foto actualizada.', error: e != null); }
  }

  // Cambio de contraseña: pide la actual y la nueva dos veces.
  Future<void> _contrasena() async {
    final actual = TextEditingController(), nueva = TextEditingController(), otra = TextEditingController();
    String? err;
    await showDialog(context: context, builder: (c) => StatefulBuilder(builder: (c, set) => AlertDialog(
          title: const Text('Cambiar contraseña'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: actual, obscureText: true, decoration: const InputDecoration(labelText: 'Contraseña actual')),
            const SizedBox(height: 8),
            TextField(controller: nueva, obscureText: true, decoration: const InputDecoration(labelText: 'Nueva contraseña (mín. 8)')),
            const SizedBox(height: 8),
            TextField(controller: otra, obscureText: true, decoration: const InputDecoration(labelText: 'Repite la nueva')),
            if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err!, style: const TextStyle(color: AppColors.down))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(onPressed: () async {
              if (nueva.text.length < 8) { set(() => err = 'Usa al menos 8 caracteres.'); return; }
              if (nueva.text != otra.text) { set(() => err = 'Las contraseñas nuevas no coinciden.'); return; }
              try {
                final a = Supabase.instance.client.auth;
                // Comprueba la contraseña actual antes de cambiarla.
                await a.signInWithPassword(email: a.currentUser!.email!, password: actual.text);
                await a.updateUser(UserAttributes(password: nueva.text));
                if (c.mounted) Navigator.pop(c);
                _aviso('Contraseña cambiada.');
              } catch (_) {
                set(() => err = 'La contraseña actual no es correcta o la nueva no es válida.');
              }
            }, child: const Text('Cambiar')),
          ],
        )));
  }

  Future<void> _cerrarSesion() async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
          title: const Text('¿Cerrar sesión?'),
          actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
            FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.down), onPressed: () => Navigator.pop(c, true), child: const Text('Cerrar sesión'))],
        ));
    if (ok != true) return;
    await (await SharedPreferences.getInstance()).setString('vh_mantener', '0');
    await Supabase.instance.client.auth.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Widget _seccion(String t, List<Widget> hijos) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Titulo(t),
        Panel(child: Column(children: hijos)),
      ]);

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return ListenableBuilder(listenable: m, builder: (c, _) => Scaffold(
          appBar: AppBar(title: const Text('Mi perfil')),
          body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
            // Cabecera: foto, nombre y usuario.
            Panel(child: Row(children: [
              Stack(children: [
                AvatarUsuario(url: m.avatarUrl, nombre: m.nombre ?? m.usuario ?? m.email, tam: 78),
                Positioned(right: 0, bottom: 0, child: Material(color: AppColors.accent, shape: const CircleBorder(),
                    child: InkWell(customBorder: const CircleBorder(), onTap: _subiendo ? null : _foto,
                        child: Padding(padding: const EdgeInsets.all(6), child: _subiendo
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                            : const Icon(Icons.photo_camera, size: 16, color: Colors.black))))),
              ]),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.nombre ?? m.usuario ?? 'Inversor', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                Text('@${m.usuario ?? '—'}${m.admin ? ' · V.H. Capital' : ''}', style: const TextStyle(color: Color(0xFF6FB3FF))),
                const SizedBox(height: 4),
                Text('${m.pos.length} inversiones${m.desde != null ? ' · invirtiendo desde ${m.desde!.year}' : ''}', style: const TextStyle(color: AppColors.mut, fontSize: 12.5)),
              ])),
            ])),
            if (_msg != null) Aviso(_msg!, color: _err ? AppColors.down : AppColors.up),
            // Perfil público.
            _seccion('Perfil público', [
              TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre visible')),
              const SizedBox(height: 10),
              TextField(controller: _usuario, decoration: const InputDecoration(labelText: 'Usuario', prefixText: '@')),
              const SizedBox(height: 10),
              TextField(controller: _bio, maxLines: 3, maxLength: 160, decoration: const InputDecoration(labelText: 'Sobre ti (lo ven otros inversores)')),
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Invierto desde'),
                  subtitle: Text(m.desde == null ? 'Sin indicar' : '${m.desde!.year}'),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final a = await showDialog<int>(context: context, builder: (c) => SimpleDialog(title: const Text('¿Desde qué año inviertes?'), children: [
                          SizedBox(height: 300, width: 200, child: ListView(children: [
                            for (var y = DateTime.now().year; y >= 1980; y--) SimpleDialogOption(onPressed: () => Navigator.pop(c, y), child: Text('$y')),
                          ])),
                        ]));
                    if (a != null) await m.guardarPerfil({'desde': '$a-01-01'});
                  }),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: m.carteraPublica, onChanged: (v) => m.cambiarPublica(v),
                  title: const Text('Mostrar mi cartera a otros inversores'),
                  subtitle: const Text('Otros inversores solo ven porcentajes (pesos, rentabilidad y rendimiento), nunca montos.')),
              Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: _guardando ? null : _guardar,
                  icon: const Icon(Icons.save_outlined, size: 18), label: Text(_guardando ? 'Guardando…' : 'Guardar perfil'))),
            ]),
            // Preferencias.
            _seccion('Preferencias', [
              ListTile(contentPadding: EdgeInsets.zero, title: const Text('Moneda de los montos'), subtitle: const Text('Valor de la cartera y ganancias'),
                  trailing: SegmentedButton<String>(segments: const [ButtonSegment(value: 'USD', label: Text('USD')), ButtonSegment(value: 'CLP', label: Text('CLP'))],
                      selected: {m.moneda}, showSelectedIcon: false, onSelectionChanged: (s) => m.guardarPerfil({'moneda': s.first}))),
              const SizedBox(height: 4),
              TextField(controller: _aporte, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Aporte mensual en CLP', helperText: 'Lo usan la pestaña Aporte y el Motor V.H.')),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: _consiente,
                  onChanged: (v) async {
                    setState(() => _consiente = v);
                    final uid = Supabase.instance.client.auth.currentUser?.id;
                    if (uid != null) {
                      await Supabase.instance.client.from('ia_consent').upsert({'user_id': uid, 'consentido': v, 'alcance': 'agregado_anonimo', 'actualizado_en': DateTime.now().toIso8601String()});
                    }
                  },
                  title: const Text('Ayudar a que el Motor V.H. aprenda'), subtitle: const Text('Comparte tus 👍 y búsquedas, de forma anónima')),
            ]),
            // Seguridad y sesión.
            _seccion('Datos del bróker', [
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.upload_file, color: Color(0xFF6FB3FF)),
                  title: const Text('Importar'),
                  subtitle: Text(m.admin ? 'Actualiza tus depósitos con el historial de tu bróker' : 'Sube el historial de tu bróker: posiciones, costos, depósitos y dividendos'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => VhImportar(m)))),
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.help_outline, color: Color(0xFF6FB3FF)),
                  title: const Text('Ver la guía de la app'), subtitle: const Text('Qué hace cada pestaña, en 1 minuto'),
                  trailing: const Icon(Icons.chevron_right), onTap: () => mostrarGuia(context, forzar: true)),
            ]),
            _seccion('Cuenta y seguridad', [
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.mail_outline), title: const Text('Correo'), subtitle: Text(m.email ?? '—')),
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.lock_outline), title: const Text('Cambiar contraseña'),
                  trailing: const Icon(Icons.chevron_right), onTap: _contrasena),
              SwitchListTile(contentPadding: EdgeInsets.zero, secondary: const Icon(Icons.login), value: _mantener,
                  onChanged: (v) async { setState(() => _mantener = v); await (await SharedPreferences.getInstance()).setString('vh_mantener', v ? '1' : '0'); },
                  title: const Text('Mantener sesión abierta'), subtitle: const Text('Si está apagado, la sesión se cierra al cerrar la app')),
              const Divider(),
              ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.logout, color: AppColors.down),
                  title: const Text('Cerrar sesión', style: TextStyle(color: AppColors.down, fontWeight: FontWeight.w700)), onTap: _cerrarSesion),
            ]),
            const SizedBox(height: 12),
            const Center(child: Nota('V.H. Capital · Víctor Henríquez')),
          ]))),
        ));
  }
}
