# Cazando Pancitas · Distrito 01

Prototipo de exploración urbana en primera persona. Mantené la mirada en el abdomen visible de un objetivo de frente durante un segundo, a 15 metros o menos. El aro verde muestra el progreso. Si perdés la línea de visión, el aro vuelve a empezar. Cada peatón suma una sola vez por partida. La ciudad mide aproximadamente 208 × 208 m (16 manzanas); 900 peatones recorren las veredas, las calles laterales, el mercado y los pasos peatonales. Se dibujan a medida que el jugador se acerca y se desvanecen al atravesarlos.

## Abrirlo

**Juego de Windows exportado:** extraé el ZIP completo y ejecutá `JugarCazando.exe`. Dejá `JugarCazando.pck` en la misma carpeta. No requiere instalar Godot, Python ni Git.

**Desde el repositorio:** ejecutá `JugarCazando.cmd`. Busca Godot 4.7.2 junto al proyecto, en el PATH y en instalaciones habituales; también acepta la variable `GODOT_EXE` con la ruta completa de un editor Godot 4. Si no encuentra el motor, muestra el diagnóstico. Antes de jugar, importa automáticamente los recursos nuevos (incluidos los que llegaron por `git pull`) y guarda un registro si falla. Genera el pie de versión desde el commit local si Python y Git están instalados. El juego arranca en ventana; no pide pantalla completa.

**Exportar nuevamente:** con el editor Godot 4.7.2 y sus plantillas de exportación instalados, seleccioná el perfil Windows. Desde una consola, después de importar el proyecto, podés ejecutar `godot --headless --path . --export-release Windows ../Sano-Windows/JugarCazando.exe`. No se debe separar el EXE de su PCK.

- En la portada elegí Jugar con clic o Enter. Configuración permite elegir la calidad antes de entrar. En Windows también podés elegir Salir.
- W, A, S, D o flechas: caminar.
- Ratón: mirar libremente. En Windows se reactiva al volver a la ventana. Si el navegador pide autorización, hacé clic en el juego.
- Shift: correr.
- Esc pausa y reanuda la partida. Conserva el avance de la mirada y los puntos. En Configuración, Esc vuelve a la pantalla anterior. En la portada no hace nada. Si el navegador libera el ratón, un clic vuelve a capturarlo.
- Desde la pausa podés continuar, cambiar la configuración o volver al menú principal. Volver al menú termina la partida y reinicia los puntos al jugar de nuevo.

## Puntuación

La combinación de abdominales, piercing y tatuaje da **700 puntos** y tiene una fanfarria propia. Hay cuatro objetivos triples en la ciudad.

Cada detección válida suma 100 puntos por el abdomen descubierto. Se acumulan 50 por abdomen plano, 150 por abdominales marcados, 150 por piercing en el ombligo y 75 por tatuaje. La cifra junto al personaje muestra cuánto ganaste y el contador de arriba a la derecha muestra el total de la partida.

Los abdominales marcados y el piercing activan un destello dorado y un sonido especial. Si el personaje tiene ambos, se escucha una sola melodía de tres notas.

Durante la partida suena *Paseo*, una pieza instrumental original de piano eléctrico a 75 pulsos por minuto. Se reproduce en bucle a volumen bajo y se pausa con el juego.

## Opciones gráficas

Mantené **Ctrl** (o **C**) para agacharte. En web usá **C** si Ctrl + W está reservado por el navegador.

**Espacio** salta. En el celu caminás despacio automáticamente (calidad Baja de inicio): arrastrá un dedo para mirar y cambiar de dirección.

F2 abre las opciones y libera el ratón. Elegí Bajo, Medio o Alto con un clic o con las teclas 1, 2 y 3. Para cerrar las opciones, usá Esc o Volver. El perfil inicial es Auto: en PC se elige Bajo, Medio o Alto según la GPU activa, CPU y memoria disponibles, con reducción si los FPS se mantienen bajos. Si el navegador oculta la GPU, se usa Bajo por seguridad. En móvil se mantiene la adaptación por tiempo de fotograma. Los cambios se aplican al instante y cada plataforma guarda su preferencia. En el navegador la persistencia requiere almacenamiento local.

Windows usa Forward+ con respaldo de compatibilidad. Alto habilita oclusión ambiental en Forward+. El navegador usa WebGL 2.0 y límites propios de iluminación, sombras, antialiasing, filtrado de texturas y distancias de detalle. El objetivo es 120 FPS a 1080p en equipos compatibles. La sincronización de pantalla y el navegador pueden limitar la frecuencia.

## Materiales y rendimiento

Ciudad y carteles generados por código. Peatones derivados de MakeHuman (CC0), con tres niveles de detalle. Las referencias de `imagenes/` no se usan como texturas. Lotes MultiMesh por zona y alcance de sombras según el perfil.

Al cargar el mapa se calculan 22 recorridos compartidos con desvíos alrededor de edificios, árboles y mobiliario. Los peatones anticipan los cruces con sus vecinos y se apartan dentro del espacio libre. Podés atravesarlos sin frenarte. Los edificios y límites de la ciudad siguen siendo sólidos.

Para verificar importación y movimiento sin abrir una ventana:

```shell
godot --headless --path . --editor --import --quit
godot --headless --path . --script res://tests/smoke.gd
godot --headless --audio-driver Dummy --path . --script res://tests/detection.gd
godot --headless --audio-driver Dummy --path . --script res://tests/navigation.gd
godot --headless --path . --script res://tests/menu_smoke.gd
```

## DLC

Desde la portada, DLC abre el mismo distrito con los mismos 900 peatones. Buscá personajes femeninos adultos de pelo corto (bob o afro corto), apuntando al cuerpo completo a un máximo de 18 m. El contador TOMBOYS aumenta de uno en uno por personaje encontrado, sin repeticiones; los atributos del abdomen no influyen. Jugar conserva sus reglas y puntaje originales.

DLC2 abre Cazando Quesitos: buscá 72 quesos flotantes que recorren la ciudad junto a los 900 peatones. Miralos hasta completar el recuadro a 18 m o menos. El contador QUESITOS suma uno por objetivo único. Los personajes no cuentan en este modo.


DLC3 abre el modo de acción arcade: en PC mantené presionado el clic izquierdo. En pantalla táctil el personaje camina un 18% más rápido que en los demás modos y el disparo es automático mientras se juega; arrastrá para mirar. No hay botón de disparo. Un personaje cuenta solamente una vez.
