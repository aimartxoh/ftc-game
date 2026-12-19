# ftc-game

Juego de PC (Godot 4) inspirado en las competencias de robótica juvenil tipo FIRST Tech Challenge: temporadas con regionales, nacional y mundial; en cada evento primero mejoras el robot en el taller de ingeniería (piezas con arrastrar y soltar, presupuesto y reglas de tamaño), luego programas el autónomo con bloques y al final compites como driver. Ganas dinero para piezas según cómo te vaya en cada evento.

## Estado

Borrador 1 (mockup): 16 personas animadas (drive teams, human players y árbitros); temporada 1 (ABISAL) con 3 regionales, nacional y mundial; la temporada 2 (CIFRA) aparece pero su campo aún no está construido. Cada evento: autónomo por bloques con campo de práctica y un match de ABISAL en un pabellón con luz de atardecer y acabado pintado. Campo con medidas reales, 80 muestras con física, tu robot y 3 robots de la IA, reloj de 30 s + 8 s + 2:00 y marcador con los puntos oficiales. Textos en español e inglés.

## Cómo correrlo

1. Instala Godot 4.7.1 desde [godotengine.org](https://godotengine.org/).
2. Abre Godot → **Import** → elige el archivo `project.godot` de esta carpeta.
3. Pulsa **Run** (F5).

Controles (se pueden cambiar en Menú → Configuración): WASD mover (relativo a la cámara), flechas izquierda/derecha girar, Espacio recoger, F soltar, bajar el brazo sobre la barra cuelga el espécimen, Retroceso detener el match, flechas arriba/abajo elevador, E/Q estirar/recoger el brazo, T/G subir/bajar el gancho trasero (colgarse), C cambiar cámara (transmisión, persecución, driver, robot, general), V quitar/poner el acabado pintado, L cambiar idioma, Enter empezar. Con control: stick izquierdo mover, stick derecho girar, A recoger, B soltar, RB/LB elevador, RT/LT estirar/recoger el brazo, cruceta arriba/abajo gancho, Back cámara, Start empezar o ver resultados, Y detener el match. Cada fase del match tiene su sonido (carga, zumbidos, voz 3-2-1, campanas, silbato, sirena).

## Desarrollo

Comandos, estructura y decisiones en [AGENTS.md](AGENTS.md). Assets y licencias en [CREDITS.md](CREDITS.md).
