# VH Capital Terminal

App de **VH Capital · Víctor Henríquez** que une el seguimiento de la cartera VH Capital con la Terminal Alérgico al Negativo.
Flutter (Android y Windows; iPhone listo para compilar con Mac) + Supabase (login y datos).

- **Descargar la app:** pestaña **Releases** de este repositorio (APK para Android e instalador para Windows).
- Cada cambio en `lib/` compila una versión nueva sola (`.github/workflows/compilar.yml`).
- Cada cambio en `datos/` sube los datos de la cartera a Supabase (`.github/workflows/datos.yml`); solo la cuenta admin los ve en la app.
- Repositorio privado: contiene la firma de la APK (`firma/`) y el token de subida de datos (`config/`). No lo hagas público.
