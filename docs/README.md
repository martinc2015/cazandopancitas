# Export para navegador

Esta carpeta recibe el juego web de escritorio exportado por Godot.
Los binarios no se guardan en Git: GitHub Actions usa el mismo código de cada commit y publica el artefacto en Pages. En Settings → Pages, usar **GitHub Actions** como fuente.

Para generar `docs/index.html` y sus archivos en una copia local con Godot 4.7.2 y las plantillas de exportación instaladas:

```shell
python scripts/stamp_version.py
godot --headless --path . --editor --import --quit
godot --headless --path . --export-release Web docs/index.html
node scripts/prepare_web.mjs docs
python -m http.server 8000 --bind 127.0.0.1 --directory docs
```

Abrir `http://127.0.0.1:8000` en un navegador de escritorio con WebGL 2. Native Windows sigue usando su lanzador habitual. El preset web usa Compatibility sin threads; no requiere cabeceras COOP/COEP.

El cargador muestra la descarga real y las etapas de preparación. Prioriza un motor Brotli verificado y conserva el archivo estándar para navegadores o conexiones que no puedan usarlo.
