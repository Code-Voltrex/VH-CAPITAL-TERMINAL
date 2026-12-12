# Alérgico al Negativo — App Flutter (Android · iOS/Apple · Web)

Migración del terminal a **Flutter**: un solo código base para **Android**,
**iOS (Apple)** y **Web**. Arquitectura del diagrama: **Front (Flutter) →
API/proxy (con `.env`) + Supabase (Auth + DB)**. Datos **reales** (sin mock),
tomados de las mismas fuentes que el terminal web (**Finnhub, Yahoo Finance,
CryptoCompare y FMP** vía proxy). FMP aporta precio exacto (con hora), validación
cruzada de fuentes y el Número de Graham.

> Todo el código está **comentado línea por línea** para que sepas qué hace cada
> parte. Para un agente de IA que continúe el proyecto, lee **`agent.md`**.

---

## Qué incluye

- **Login/registro Supabase** con recuperación. Único lugar con autocompletado de
  contraseña (el gestor no la ofrece en ningún otro campo).
- **Buscador** de acción/cripto con **historial** (cada activo con su **icono**,
  clickeable, con **"×"** para borrarlo y "Borrar todo").
- **Análisis técnico**: **RSI(14)**, **volumen**, **SMA 50/200**, tendencia,
  veredicto y notas con **contexto macro**. Fundamentales (P/E, ROE…) en acciones.
- **Perfil** editable (Supabase) + cambio de contraseña.
- **Tema oscuro** `#0B0E14`, multiplataforma.

## Requisitos

- **Flutter SDK**: https://flutter.dev/ → `flutter doctor`.
- Android: Android Studio (SDK + emulador).
- Apple (iOS): **Mac** con **Xcode**.
- Web: Chrome (recomendado para debug).

## Puesta en marcha

```bash
cd alergico_al_negativo
# Genera las carpetas nativas (no borra lib/): android/, ios/, web/
flutter create .
# Descarga dependencias
flutter pub get
```

### Configura tus recursos — `.env`
Copia `.env.example` a `.env` y rellena (solo valores públicos):
```
SUPABASE_URL=https://TU-PROYECTO.supabase.co
SUPABASE_ANON_KEY=TU_ANON_KEY
MARKET_PROXY_BASE=https://alergico-al-negativo.vercel.app/api/market
```
- Supabase: Project Settings → API (usa la **anon** key; nunca la `service_role`).
- `MARKET_PROXY_BASE`: tu proxy de Vercel **o** la Supabase Edge Function
  (`supabase/functions/market/`). Las API keys reales viven en el proxy.

### Base de datos (Supabase)
La tabla `profiles` ya existe (del terminal web) con RLS. Si es nuevo:
```sql
create table if not exists profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  nombre text, pais text, ciudad text, horizonte text, descripcion text,
  updated_at timestamptz default now()
);
alter table profiles enable row level security;
create policy "propio perfil" on profiles for all
  using (auth.uid() = id) with check (auth.uid() = id);
```

## Ejecutar

```bash
flutter run -d chrome           # Web
flutter run -d android          # Android (emulador o dispositivo)
flutter run -d ios              # iOS (solo en Mac con Xcode)
```

## Compilar para publicar

```bash
flutter build apk --release          # Android APK (instalación directa)
flutter build appbundle --release    # Android AAB (Google Play)
flutter build ipa --release          # iOS/Apple (Mac + Xcode + Apple Dev)
flutter build web --release          # Web (publica build/web/)
```

## (Opcional) Proxy en Supabase Edge Function
```bash
supabase login
supabase link --project-ref TU_REF
supabase secrets set FINNHUB_KEY=tu_key
supabase functions deploy market --no-verify-jwt
```
Luego en `.env`: `MARKET_PROXY_BASE=https://TU-REF.functions.supabase.co/market`

## Subir a GitHub
```bash
git init
git add .
git commit -m "App Flutter: Android, iOS y Web (proxy + Supabase)"
git branch -M main
git remote add origin https://github.com/TU_USUARIO/alergico-flutter.git
git push -u origin main
```
> El `.env` se **incluye** en el repo (es un asset que la app necesita para
> compilar) y **solo lleva valores públicos** (URL de Supabase, anon key, URL del
> proxy). Nunca pongas ahí secretos reales (service_role o API keys): esos van en
> el proxy del servidor.

## Estructura y cómo extender
Ver **`agent.md`** (arquitectura, reglas del producto, backlog y convenciones).
