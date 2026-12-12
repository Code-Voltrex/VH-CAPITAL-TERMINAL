// SDK de Supabase (Auth + base de datos) — el "Back" del diagrama.
import 'package:supabase_flutter/supabase_flutter.dart';

/// Envoltura de Supabase: autenticación y perfil (tabla `profiles`).
class SupabaseService {
  // Acceso corto al cliente de Supabase ya inicializado.
  static SupabaseClient get _c => Supabase.instance.client;

  // Sesión actual (null si no hay usuario logueado).
  static Session? get session => _c.auth.currentSession;
  // Usuario actual (null si no hay sesión).
  static User? get user => _c.auth.currentUser;
  // Atajo booleano: ¿hay sesión activa?
  static bool get isLogged => session != null;

  // Flujo de cambios de autenticación (login/logout) para reaccionar en la UI.
  static Stream<AuthState> get onAuthChange => _c.auth.onAuthStateChange;

  // ---------------------- Autenticación ----------------------

  // Inicia sesión con correo y contraseña.
  static Future<void> signIn(String email, String password) async {
    // Llama al método de Supabase para login por contraseña.
    await _c.auth.signInWithPassword(email: email, password: password);
  }

  // Registra un nuevo usuario con correo y contraseña.
  static Future<void> signUp(String email, String password) async {
    // Llama al método de Supabase para crear la cuenta.
    await _c.auth.signUp(email: email, password: password);
  }

  // Cierra la sesión actual.
  static Future<void> signOut() => _c.auth.signOut();

  // Envía un correo para restablecer la contraseña.
  static Future<void> resetPassword(String email) =>
      // Delegado directo al método de Supabase.
      _c.auth.resetPasswordForEmail(email);

  // Cambia la contraseña del usuario logueado.
  static Future<void> changePassword(String newPassword) async {
    // Actualiza el atributo password del usuario.
    await _c.auth.updateUser(UserAttributes(password: newPassword));
  }

  // Cambia el correo del usuario (envía confirmación al nuevo correo).
  static Future<void> changeEmail(String newEmail) async {
    // Actualiza el atributo email del usuario.
    await _c.auth.updateUser(UserAttributes(email: newEmail));
  }

  // ---------------------- Perfil (tabla profiles) ----------------------

  // Lee el perfil del usuario actual desde la tabla `profiles`.
  static Future<Map<String, dynamic>?> getProfile() async {
    // Obtiene el id del usuario (o null si no hay sesión).
    final uid = user?.id;
    // Sin usuario no hay perfil que leer.
    if (uid == null) return null;
    // Consulta la fila cuyo id coincide con el usuario (o null si no existe).
    final data =
        await _c.from('profiles').select().eq('id', uid).maybeSingle();
    // Devuelve el mapa del perfil (o null).
    return data;
  }

  // Guarda/actualiza el perfil del usuario (upsert por id).
  static Future<void> saveProfile(Map<String, dynamic> fields) async {
    // Id del usuario actual.
    final uid = user?.id;
    // Sin usuario no se guarda nada.
    if (uid == null) return;
    // Une el id con los campos a guardar.
    final payload = {'id': uid, ...fields};
    // Inserta o actualiza la fila del perfil.
    await _c.from('profiles').upsert(payload);
  }
}
