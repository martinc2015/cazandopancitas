# Sano: El Caza Pancitas

Estas instrucciones se aplican a todo el repositorio.

## Motor, jugabilidad y personajes

- Usá Godot 4 y mantené la perspectiva en primera persona.
- Conservá la jugabilidad y mantené sincronizadas las funciones y versiones de Windows y web.
- Mantené los modelos semirrealistas derivados de MakeHuman y sus animaciones esqueléticas.
- Conservá como base los 528 peatones y los 20 perfiles actuales.
- Preservá los atributos individuales de cada personaje y su correspondencia visual. Mantené por separado la visibilidad del abdomen, el abdomen plano, los abdominales, el piercing y el tatuaje.
- Usá únicamente recursos con licencias compatibles con el proyecto y su distribución en ambas plataformas.

## Calidad gráfica y rendimiento

- Priorizá la mejora gráfica continua.
- Usá perfiles gráficos independientes para Windows y navegador. Las restricciones de la web no deben limitar la calidad gráfica de Windows.
- Apuntá a 120 FPS a 1920 × 1080 en hardware compatible.
- Optimizá los tiempos de carga y el uso de CPU, GPU y memoria.

## Pruebas y comunicación

- Ejecutá las pruebas en segundo plano, sin sonido, sin quitar el foco ni interferir con el escritorio.
- Abrí el juego en una ventana visible únicamente cuando el usuario lo solicite. Usá una ventana pequeña en la esquina superior izquierda.
- Durante tareas prolongadas, mostrá una barra de progreso y actualizala periódicamente.
- Nunca inventes resultados de pruebas. Informá qué verificaste, en qué condiciones y qué quedó sin comprobar.

## Versionado y publicación

- Conservá el mecanismo de versionado del proyecto y los datos de fecha y autor del commit en ambas versiones.
- Validá las mejoras en Windows y en el navegador antes de publicar ambas versiones sincronizadas.
- Nunca uses `git push --force`, `--force-with-lease` ni otras formas de push forzado.
