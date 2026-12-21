# Peatones del Distrito 01

528 adultos, 20 perfiles, 10 conjuntos base, 3 niveles de detalle. Cinco perfiles femeninos llevan top deportivo y cinco llevan el abdomen cubierto. Las edades del catálogo son valores de diseño, con morfologías joven y mayor. Las contexturas combinan objetivos de peso, proporción corporal y escalas por instancia.

## Procedencia

La [malla hm08](https://github.com/makehumancommunity/makehuman/blob/a8bc2d54ff0ac92e78ff71431b1023eda42bf482/makehuman/data/3dobjs/base.obj), los [recursos de sistema de MakeHuman](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) y los [pesos del rig Game Engine](https://github.com/makehumancommunity/mpfb2/blob/30c159e4632ce72a6c0c6ec9650987cf432608cc/src/mpfb/data/rigs/standard/weights.game_engine.json) se distribuyen bajo CC0. Se usan objetivos corporales de MPFB, ojos, cejas, pestañas, pelo, piel, calzado y ropa de los recursos de sistema. Créditos a MakeHuman Community, Data Collection AB, Joel Palmius y Jonas Hauquier. Las referencias de imagenes/ quedan fuera de las texturas.

## Ejecución

Godot importa los glTF durante la preparación. Las mallas .res almacenan los dos pesos dominantes por vértice. UV2 codifica el perfil, los índices de hueso, el peso y la superficie. El shader interpola matrices de 15 huesos entre 32 muestras de un ciclo de marcha compartido, con velocidad y fase individuales. La textura walk.res contiene tres filas por matriz y una fila de textura por muestra de cada cuerpo. No hay 528 AnimationPlayers en ejecución.

Los MultiMesh usan las mismas texturas y material. Se cambia de nivel a 7,5 y 23 metros con histéresis de un metro. A más de 56 metros solo se simula la ruta. Cerca hay unas 30 mil caras por persona, en el nivel intermedio unas 5200 y lejos unas 980. Las sombras dinámicas de peatones se limitan al primer nivel.

En walkers, age, presentation, abdomen_expuesto, pancita_visible, abdomen_plano, abdominales, piercing y tatuaje están disponibles sin leer el shader. La definición muscular, la tinta y la joyería se sombrean en coordenadas de reposo. El canal alfa de cada instancia contiene los mismos atributos que usa la puntuación. Los bits 0 y 1 codifican tinta, 2 y 3 joyería, 4 abdominales, 5 abdomen plano y 6 visibilidad. Se conserva la distribución de 1.015, con variación de contorno y tono dentro de cada grupo.

Para regenerar el relieve compartido de 256 × 256 ejecutá `godot --headless --script scripts/bake_abdomen.gd`. El mapa guarda pendientes, volumen y oclusión. Las vistas de galería `formas`, `perfil` y `natural` permiten comparar las variantes con cámara fija. La última incluye un control sin ninguno de los dos bonos de forma.

## Regeneración opcional con Windows, Python 3.12, Node 24 y Godot 4.7.2

Usar un directorio de trabajo externo al juego. Extraer el [paquete CC0](https://files.makehumancommunity.org/asset_packs/makehuman_system_assets/makehuman_system_assets_cc0.zip) en C:/tmp/sano/mh con clothes, skins y hair directamente dentro. Desde la raíz del proyecto ejecutar los siguientes comandos.

    python -m pip install numpy scipy pillow
    npm install --prefix C:/tmp/sano meshoptimizer@1.3.0
    python scripts/humans.py C:/tmp/sano 20
    godot --headless --script scripts/import_people.gd -- C:/tmp/sano 20
    godot --headless --import
    godot --headless --script tests/skins_gallery.gd
    godot --headless --script tests/smoke.gd

Los .gltf y .bin generados se conservan en la carpeta externa. Para probar dos en una copia de trabajo cambiar 20 por 2 en ambos comandos y pasar -- CARPETA pilot a tests/skins_gallery.gd. Para las capturas completas ejecutar con render y -- CARPETA. La carpeta debe existir. tests/bench_people.gd mide dos ubicaciones sin límite de FPS.

## Revisión visual

1. Sustitución de las mallas geométricas por anatomía hm08 y adaptación de la ropa.
2. Corrección de la lectura de pesos en MultiMesh tras la prueba de perfil.
3. Reducción de la apertura de piernas y relajación de los codos.
4. Ajuste de dedos y muñecas.
5. Corrección del apoyo del talón y la punta durante la marcha.
6. Ajuste de cintura, medias y bordes del pantalón.
7. Equilibrio del sombreado de piel y pelo, cejas y ojos.
8. Reubicación de piercings sobre el ombligo y suavizado del relieve abdominal.
9. Oclusión ambiental de las prendas, tintes y filtrado de la trama.
10. Corrección del orden de los índices en los dos niveles simplificados.

Los niveles simplificados se diseñaron para su distancia de uso. Al ampliarlos se aprecian pérdidas en bordes de ropa, ojos y cabello. En algunas poses pueden cruzarse manos y prendas.

## Revisión de peatones 1.011

Las veinte mallas cercanas guardan en CUSTOM0 el desplazamiento de párpados y pestañas. El generador usa los [objetivos de expresión de MPFB](https://github.com/makehumancommunity/mpfb2/tree/30c159e4632ce72a6c0c6ec9650987cf432608cc/src/mpfb/data/targets/expression/units) de la misma revisión que el rig. Los archivos intermedios *-blink.raw deben permanecer junto a los glTF durante la importación.

El ciclo de marcha usa cinemática inversa de dos segmentos y plantado del pie. La cadencia depende de la velocidad de la ruta y del largo de zancada ajustado por la escala. El movimiento de manos y hombros se desfasa respecto de la pelvis. La corrección de altura usa los dos pesos dominantes de cada vértice del calzado en las 32 muestras. Entre muestras se interpolan las matrices.

En Windows Alto el shader reconstruye la base tangente de la superficie animada y lee relieve.webp. Los canales rojo y verde codifican relieve y el azul guarda contraste local. Se aprovechan los mapas normales de las prendas que los incluyen. La versión web excluye esta textura y conserva los tres LOD. La joyería y la tinta siguen siendo efectos de material en coordenadas de reposo.

La galería admite los argumentos de usuario CARPETA review con render. Congela el reloj en 2,35 segundos. Se pueden añadir los nombres de las vistas para repetir una comparación. La cámara y el tiempo son constantes, aunque el cambio en la cadencia modifica la pose.

| Iteración | Vista | Cambio |
|---|---|---|
| 1 | eyes | Iris, pupila y brillo corneal |
| 2 | face | Comisuras, cejas y parpadeo |
| 3 | hair | Brillo de mechones y movimiento de puntas |
| 4 | hand | Flexión individual desde los nudillos |
| 5 | fit | Separación de brazos, holgura de prendas y puños |
| 6 | cloth | Trama, contraste y relieve de pliegues |
| 7 | shoe, face | Sombreado de piel, cuero y suelas |
| 8 | torso | Ombligo, abdomen, joyas y tinta |
| 9 | stride | Rodillas, talón y despegue de la punta |
| 10 | walk | Contrarrotación, postura, mirada y cadencia |

La distancia mínima entre vértices de la mano y la ropa del torso es una comprobación parcial. No garantiza ausencia de cruces entre triángulos, mangas o niveles simplificados.
