# QuickCapture

App nativa de macOS para capturar pantalla, recortar y anotar. Vive en la barra de menú y está pensada para un flujo rápido de captura y edición.

## Funciones

- Captura de **región** (selección con el mouse)
- Captura de **pantalla completa**
- Si hay **varias pantallas**, puedes elegir cuál capturar
- Editor posterior a la captura:
  - **Recortar** con asas en esquinas y lados
  - **Fondo** rectangular o circular (oscurece el resto)
  - **Resaltador** con cuadrado, círculo o trazo libre (color y grosor)
- Copiar al portapapeles y guardar PNG
- Deshacer con **⌘Z**
- Inicio automático al iniciar sesión (**opcional**)

## Atajos

| Atajo | Acción |
|-------|--------|
| ⌘⇧2 | Capturar región |
| ⌘⇧3 | Capturar pantalla (bajo el cursor / pantalla única) |
| ⌘Z | Deshacer |
| ⌘C | Copiar |
| ⌘S | Guardar |
| Esc | Cancelar / cerrar |

## Requisitos

- macOS reciente (el proyecto apunta a macOS 26.5+)
- Xcode
- Permiso de **Grabación de pantalla** (Privacidad y seguridad)

## Configuración del Team ID (local)

El Team ID de Apple **no se versiona**. Cada desarrollador usa un archivo local:

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Edita `Config/Local.xcconfig` y pon tu Team ID:

```
DEVELOPMENT_TEAM = TU_TEAM_ID
```

## Compilar e instalar

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
cd /ruta/a/QuickCapture

xcodebuild -scheme QuickCapture -configuration Release \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$PWD/build" \
  clean build

cp -R "$PWD/build/Build/Products/Release/QuickCapture.app" /Applications/
open /Applications/QuickCapture.app
```

También puedes abrir `QuickCapture.xcodeproj` en Xcode y ejecutar o archivar desde ahí.

## Primer uso

1. Abre QuickCapture desde Aplicaciones (icono en la barra de menú).
2. Concede **Grabación de pantalla** cuando macOS lo pida (o desde el menú → “Abrir permiso de pantalla…”).
3. Opcional: activa **Abrir al iniciar sesión**.
4. Usa ⌘⇧2 o el menú para capturar.

## Estructura

```
QuickCapture/
├── Capture/          # Overlay, captura y coordinación
├── Editor/           # Recorte, fondo y resaltador
├── Export/           # Portapapeles y PNG
├── HotKey/           # Atajos globales
├── LaunchAtLogin/    # Inicio automático (opcional)
└── Config/           # xcconfig (Team ID local)
```

## Licencia

Uso personal / proyecto propio. Ajusta esta sección si publicas el código con otra licencia.
