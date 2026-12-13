# Moai Pad (`moai_pad`)

App compañera en Flutter para usar el teléfono Android como **touchpad nativo de baja latencia** en las aventuras gráficas de **Moai TV (`moai3`)**.

## Cómo funciona
- **Cero permisos raros:** solo declara `android.permission.INTERNET` (permiso normal de instalación, sin popups ni permisos de navegador/Bluetooth).
- **Auto-descubrimiento en la Wi-Fi:** `moai3` anuncia la aventura activa por UDP en el puerto `41234` y responde a `MOAI_PAD_DISCOVER`. Al abrir **Moai Pad**, encuentra el TV y conecta automáticamente.
- **Baja latencia:**
  - Movimiento del cursor (`dx, dy`) por **UDP directo** (`<token> m <dx> <dy>`), con respaldo por WebSocket.
  - Clics (`b <mask>`) y acciones rápidas (`a skip` para saltear escenas, `a menu` para Guardar/Cargar) por **WebSocket**.
- **Pantalla siempre encendida:** `FLAG_KEEP_SCREEN_ON` mientras jugás.

## Compilar APK release
```bash
flutter pub get
flutter test
flutter build apk --release
```
El APK queda en `build/app/outputs/flutter-apk/app-release.apk`.

## Estado actual (2026-12-12)
- Probado en hardware real (**Pixel 9 Pro XL** ↔ **Chromecast con Google TV `armeabi-v7a`**): auto-descubrimiento, conexión automática y respuesta del cursor funcionando.
- **Pendiente:** en la prueba real el cursor solo recorre la mitad de la pantalla en el TV (revisar interacción con `RETRO_DEVICE_MOUSE` / resolución en `moai3/android/app/src/main/cpp/arcade_runner.cpp`).

