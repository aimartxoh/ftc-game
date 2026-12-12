# AGENTS.md

Memoria del proyecto para cualquier agente o persona que trabaje en él.

## Qué es

Juego de PC para un jugador, inspirado en FIRST Tech Challenge. Temporada 1: el juego de campo **ABISAL**, basado en INTO THE DEEP (2024-2025). El diseño completo está en el GDD del proyecto.

## Stack

- Godot **4.7.1** (el usuario lo usa en una Mac con Apple Silicon). GDScript con tipos estáticos.
- Física 3D: **Jolt** (`project.godot` → `3d/physics_engine="Jolt Physics"`).
- Textos en español e inglés: `scripts/autoload/i18n.gd` (las traducciones se registran en código).
- Entrada: `scripts/autoload/game_input.gd` registra las acciones de teclado y gamepad al arrancar.

## Comandos

```bash
# Importar (necesario en un checkout nuevo; .godot/ no se versiona)
godot --headless --path . --import

# Pruebas (salen con código 1 si algo falla)
godot --headless --fixed-fps 60 --path . --script res://tests/test_runner.gd

# Prueba de humo del match (buscar "SCRIPT ERROR" o "ERROR:" en el log)
godot --headless --fixed-fps 60 --path . --quit-after 600 res://scenes/match/match.tscn

# Captura de pantalla en Linux sin pantalla
xvfb-run -a godot --rendering-driver opengl3 --fixed-fps 60 --resolution 1600x900 --path . \
  --script res://tests/tools/capture.gd -- /tmp/captura.png [overhead]

# Lint (configuración en gdlintrc, líneas de hasta 120 caracteres)
pip install "gdtoolkit==4.*" && gdlint scripts tests
```

## Estructura

| Carpeta | Contenido |
| --- | --- |
| `scripts/rules/` | Reglas puras y medidas: `FieldSpec`, `MatchClock`, `AllianceScore`. Sin nodos, fáciles de probar. |
| `scripts/field/` | Construcción del campo por código, muestras y zonas de puntuación. |
| `scripts/robot/` | Robot holonómico y sus estadísticas (`RobotStats`). |
| `scripts/match/` | Orquestador del match y HUD. |
| `scenes/match/` | Escena principal (solo un nodo con script). |
| `tests/` | Pruebas headless y herramienta de captura. |

## Decisiones tomadas

- Nombres ficticios: liga Liga Engranaje, juego ABISAL, tiendas VOLT Robotics (estilo REV) y Gear Tork (estilo goBILDA). Nombres de trabajo; pueden cambiar.
- El rol se elige al inicio de cada temporada y queda fijo hasta que termina.
- Medidas y puntos tomados del Competition Manual de INTO THE DEEP (sección 9 y tabla 10-4). Lo que el texto del manual no dice está marcado `APROX` en `field_spec.gd` y `field_builder.gd`: altura del muro, profundidad de las canastas, esquinas de canastas y zonas de observación, lado de ascenso de cada alianza y colocación inicial de las muestras. Hay que verificarlo con los dibujos oficiales del campo.
- El robot no tiene fricción: las ruedas se simulan con control de velocidad en `_integrate_forces`. Con fricción el robot quedaba clavado.
- Simplificaciones del prototipo: muestras en la zona de red y posición del robot se evalúan al final del autónomo y al final del match; la zona de observación es un rectángulo; todavía no hay especímenes, cámaras de especímenes, human player, ascensos de nivel 2 y 3, faltas automáticas ni robots de la IA.
- La cámara del driver está baja y pegada al muro, en diagonal, según el video de referencia del usuario (driver en un torneo real).

## Pendiente conocido

- `WARNING: Jolt Physics job system exceeded the maximum number of jobs` aparece en las pruebas que cargan varios matches seguidos; no aparece en la prueba de humo de un solo match.
- Las muestras del sumergible deben ir amontonadas en varias capas (así se ve en el video de referencia); ahora van en una sola capa. Medir rendimiento antes de cambiarlo.
