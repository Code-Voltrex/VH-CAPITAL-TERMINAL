# agent.md — Guía para el agente de código

Este archivo le da contexto a un agente de IA (Claude / Cursor / Codex) para
**seguir construyendo este proyecto de forma consistente**. Léelo completo antes
de tocar código.

---

## 1. Qué es el proyecto

App **Flutter** (un solo código base) que corre en **Android, iOS/Apple y Web**.
Es la migración del "Terminal Alérgico al Negativo": un terminal financiero para
un inversor retail con horizonte de 20 años.

## 2. Arquitectura (según el diagrama del dueño)

```
        ┌───────────────── FRONT (Flutter) ─────────────────┐
        │   Android        Apple (iOS)        Web            │
        │        \             |              /              │
        │         └──── una sola base de código ────┘        │
        └───────────────┬──────────────────┬────────────────┘
                        │                  │
             (API / proxy con .env)   (Supabase)
                        │                  │
                 datos de mercado     AUTH  ──  DB
```

- **Front = Flutter** (`lib/`). UI + lógica de presentación.
- **Back = Supabase** (`services/supabase_service.dart`): **Auth** + **DB** (tabla `profiles`, RLS).
- **API = proxy** (`services/api_client.dart` + `services/market_service.dart`):
  reenvía a las fuentes de datos ocultando las API keys en el **servidor**.
  El proxy vive en Vercel (`/api/market`) y/o como **Supabase Edge Function**
  (`supabase/functions/market/index.ts`).
- **`.env`**: solo valores públicos (URL de Supabase, anon key, URL del proxy).
  Las API keys reales (Finnhub, etc.) NO van en la app: viven en el proxy.

## 3. Fuentes de datos (REALES, nada de mock)

Las mismas que usa el terminal web, vía proxy:
- **Finnhub** → acciones: `quote`, `stock/profile2` (nombre/logo), `stock/metric` (fundamentales).
- **Yahoo Finance** (passthrough `?u=`) → históricos + volumen (sin key).
- **CryptoCompare** → cripto: `pricemultifull` + `histoday`.
- **FMP** → acciones: `stable/quote` (precio exacto + timestamp para validación
  cruzada) y `stable/key-metrics-ttm` (**Número de Graham**).

Contrato del proxy:
- `?provider=finnhub&path=<ruta sin key>`
- `?provider=fmp&path=<ruta sin key>`
- `?provider=crypto&path=<ruta>`
- `?u=<URL completa de Yahoo>`

> REGLA: **nunca** uses datos simulados/mock. Si no hay datos en vivo, muestra error.

## 4. Reglas del producto (preferencias del dueño — respétalas)

- Idioma de la UI y textos: **español**.
- Todo análisis de un activo incluye **RSI, volumen y contexto macro**.
- **Tema oscuro** `#0B0E14` (ver `theme.dart`); no cambiarlo sin pedirlo.
- **Autocompletado de contraseña SOLO en la pantalla de login**
  (`login_screen.dart` usa `AutofillHints`; ningún otro campo declara autofill).
- **Historial de búsqueda**: cada activo con su **icono**, clickeable, con una
  **"×"** para borrarlo individualmente + "Borrar todo" (`search_history*.dart`).
- Perfil editable en Supabase; cambio de contraseña **sin** autofill.

## 5. Convención de código (IMPORTANTE)

- **Cada línea de código lleva un comentario** que explica qué hace. Mantén ese
  estilo al agregar código nuevo (el dueño lo pidió para entender todo).
- Dart null-safety; parseo defensivo de JSON (las APIs pueden faltar campos).
- Widgets pequeños y reutilizables en `widgets/`.

## 6. Estructura de carpetas

```
lib/
  config.dart              Lee el .env (Supabase + proxy)
  theme.dart               Tema oscuro + colores
  main.dart                Arranque: carga .env, init Supabase
  models/                  quote, analysis, search_item
  services/
    api_client.dart        Cliente HTTP hacia el proxy
    market_service.dart    Finnhub/Yahoo/CryptoCompare -> Analysis
    indicators.dart        RSI(14), SMA
    search_history.dart    Historial local (shared_preferences)
    supabase_service.dart  Auth + perfil
  screens/                 auth_gate, login, home, stock, crypto, profile
  widgets/                 asset_logo, search_history_list, kpi_card
supabase/functions/market/ Edge Function proxy (opcional)
.env / .env.example        Config (solo valores públicos)
```

## 7. Cómo extender (backlog sugerido, portado del web)

Añade cada módulo como una nueva `screen/` reutilizando `MarketService` y
`SupabaseService`. Pendientes de portar del terminal web:
- ✅ Watchlist (tabla `watchlist` + alertas de precio/RSI) — HECHO
  (`screens/watchlist_screen.dart`, `services/watchlist_service.dart`).
- ✅ Portafolio + journal DCA (tablas `holdings`/`transactions`) — HECHO
  (`screens/portfolio_screen.dart`, `services/portfolio_service.dart`).
- ✅ Macro y geopolítica (Yahoo indicadores/curva + noticias Finnhub) — HECHO
  (`screens/macro_screen.dart`, `services/macro_service.dart`).
- ✅ Top del día (mayores subidas/caídas, Yahoo screener) — HECHO
  (`screens/movers_screen.dart`, `MarketService.movers`).
- ✅ Comparador (hasta 4 acciones lado a lado) — HECHO (`screens/compare_screen.dart`).
- Screener (filtros por P/E, ROE sobre un universo). ← siguiente
- Macro y geopolítica (nueva fuente/endpoint).
- Screener, comparador, Top del día.
- Exportar/compartir análisis.

Al crear un endpoint nuevo: añade un método en `MarketService` que llame a
`ApiClient.provider(...)` o `ApiClient.passthrough(...)`. **No** metas API keys
en el cliente; agrégalas al proxy.

## 8. Seguridad

- Solo claves públicas en `.env` (Supabase anon, URL del proxy).
- `service_role` de Supabase y keys de proveedores: **solo en el servidor**.
- RLS activo en todas las tablas: cada usuario ve solo lo suyo.
