# Peatones del Distrito 01

16 perfiles adultos con 12 atuendos y 528 peatones activos. Cada instancia tiene
altura, contextura, fase de marcha y aspecto. Los atributos pancita_visible,
abdominales, piercing y tatuaje son deterministas e independientes. No hay
detección, selección ni puntuación. La imagen y los atributos usan la misma
selección de rasgos.

Modelado, texturas procedurales y animación originales. Las imágenes de
referencia no se usan como texturas. Dos niveles de malla con transiciones
estables, sombras detalladas próximas y descarte a 56 m. Las instancias
comparten mallas, materiales y animación mediante MultiMesh.

## Regenerar y verificar desde la carpeta del proyecto

    godot --headless --path . --script res://scripts/bake_pedestrians.gd
    godot --headless --path . --script res://tests/skins_gallery.gd
    godot --headless --path . --script res://tests/smoke.gd

La galería visual ejecuta tests/skins_gallery.gd con render y recibe una carpeta
de salida por el argumento -- RUTA. Guarda diez pares cerca/lejos: proporciones,
rostros, cabello, manos, calzado, ropa, abdomen, adornos, marcha y detalle a
distancia. Los recursos incluidos evitan regenerar el arte en cada inicio.