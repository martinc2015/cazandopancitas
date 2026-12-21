# Cazando Pancitas · Distrito 01

Prototipo de exploración urbana en primera persona. No incluye misiones, combate, tráfico controlable ni interacción con peatones. La ciudad mide aproximadamente 208 × 208 m (16 manzanas); 352 peatones recorren las veredas, las calles laterales, el mercado y los pasos peatonales; 96 usan las veredas del corredor principal. Se dibujan a medida que el jugador se acerca y se apartan un poco si te acercás.

## Abrirlo

Ejecutá `JugarCazando.cmd` en Windows o importá `project.godot` en Godot 4.4 o posterior y presioná F5. El lanzador genera el pie de versión automáticamente desde el commit local si Python está instalado. El proyecto arranca en ventana; no pide pantalla completa.

- Jugar (clic o Enter): entrar al distrito y tomar el control.
- W, A, S, D o flechas: caminar.
- Ratón: mirar libremente. Se captura al entrar; si cambiás de ventana, se vuelve a capturar al regresar.
- Shift: correr.
- Esc: cerrar el juego, tanto desde la portada como en la partida.

## Materiales y rendimiento

Geometría, carteles y peatones originales generados por código. Las referencias de `imagenes/` no se usan como texturas. Renderizador Compatibility, lotes MultiMesh por zona y sombras limitadas a los 81 m más próximos. Las colisiones son simples. El movimiento sigue la dirección de las teclas y el ratón: podés atravesar a los peatones sin frenarte. Los edificios y límites de la ciudad siguen siendo sólidos.

Para verificar importación y movimiento sin abrir una ventana:

```shell
godot --headless --path . --editor --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --path . --script res://tests/menu_smoke.gd
```
