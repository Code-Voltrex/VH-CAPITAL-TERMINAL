# VH Capital Terminal — compilar el .exe de Windows (una sola vez)

La APK de Android la compila Claude. El .exe de Windows solo se puede compilar **en Windows**, así que se hace en tu laptop.

## 1. Instalar (una vez, ~30 min)
1. **Flutter**: https://docs.flutter.dev/get-started/install/windows → descomprime en `C:\flutter` y agrega `C:\flutter\bin` al PATH.
2. **Visual Studio 2022 Community** (gratis) con la carga **«Desarrollo para el escritorio con C++»**.
3. Abre PowerShell y verifica: `flutter doctor` (la línea de Visual Studio debe salir en verde).

## 2. Compilar (copia y pega en PowerShell)
```powershell
cd "C:\Users\Voltrex\OneDrive\Claude\Terminal Alergico al Negativo\Flutter_App\alergico_al_negativo"
flutter create --platforms=windows .
flutter pub get
dart run flutter_launcher_icons
flutter build windows --release
```

## 3. Usarla
- La app queda en `build\windows\x64\runner\Release\`. Copia **esa carpeta completa** donde quieras (por ejemplo `C:\VH Capital`).
- Doble clic en `alergico_al_negativo.exe` → clic derecho → **Anclar a Inicio** o **Crear acceso directo** en el Escritorio.
- Si sale un error, copia el texto y pégalo en el chat.

## Datos
La app lee tus datos de Supabase (solo tu cuenta admin los ve). Para refrescarlos pide en el chat «actualiza la app» y luego, en la app, el botón ⟳.
