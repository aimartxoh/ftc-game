# Temporada 2: CIFRA (basada en DECODE 2025-26)

Análisis para construir la temporada 2 con el mismo esquema que la temporada 1 (ingeniería → programar el autónomo → competir como driver; 3 regionales → nacional → mundial). Fuentes: Competition Manual de DECODE (V2 y Team Updates, versión HTML archivada en ftc-resources.firstinspires.org: secciones 9, 10, 11, 12, 13 y glosario) y la lista de aceptación del campo (field-check), consultadas el 2026-12-18. Lo que el texto no dice con números va marcado APROX en `scripts/rules/decode_spec.gd`.

## 1. El juego

- Alianzas de 2 robots. Tiempos iguales a la temporada 1: autónomo 30 s, transición 8 s, manual 2:00 (el `MatchClock` sirve igual).
- Piezas (ARTIFACTS): pelotas de 5 in. 36 por partido: 24 moradas y 12 verdes.
  - 6 marcas (SPIKE MARKS, 3 por lado) con 3 pelotas: cerca GPP, en medio PGP, lejos PPG.
  - Cada zona de carga empieza con 3 (2 moradas y 1 verde).
  - Cada área de alianza tiene 6 (4 moradas y 2 verdes). Cada robot puede precargar hasta 3.
- MOTIF: lo elige al azar el obelisco antes del partido (AprilTag 21 = GPP, 22 = PGP, 23 = PPG). Se repite 3 veces en las 9 posiciones de la rampa.
- Portería (GOAL) de cada alianza en una esquina del fondo, de unas 27 × 27 × 54 in.
  - Se anota lanzando por la abertura de arriba (labio a 38.75 in).
  - La pelota baja, sale por el arco y pasa por el SQUARE: si llega directo a la rampa queda CLASSIFIED; si no, es OVERFLOW.
- Clasificador: la rampa guarda 9 pelotas; la décima en adelante rebosa (OVERFLOW).
  - La compuerta (GATE) las retiene. El robot la empuja para soltarlas y seguir clasificando.
  - Las que salen van al túnel secreto contrario y vuelven al juego.
- Zonas de lanzamiento: solo se puede lanzar dentro de una (G416).
  - Triángulo grande del fondo: vértice al centro del campo, 6 × 3 losetas.
  - Triángulo chico del público: 2 × 1 losetas.
- Human player: mete pelotas al campo solo en su zona de carga y solo en el manual (G432). Fuera de juego puede tener máximo 6 (G434).
- Final: regresar a la base (18 × 18 in). Completa si el robot solo se apoya en esa loseta, parcial si en parte.
  - Para que quepan los dos, uno sube sobre el otro: se permite crecer hasta 38 in en los últimos 20 s, fuera de las zonas de lanzamiento (G415).

## 2. Puntos (manual 10.5)

| Acción | Autónomo | Manual |
| --- | --- | --- |
| LEAVE (ya no sobre ninguna línea de lanzamiento al terminar el autónomo) | 3 | – |
| CLASSIFIED | 3 | 3 |
| OVERFLOW | 1 | 1 |
| DEPOT (sobre la cinta al pie de la portería, al final) | – | 1 |
| PATTERN (2 por pelota de la rampa que coincide con el MOTIF en su lugar) | 2 | 2 |
| BASE parcial / completa | – | 5 / 10 |
| Los 2 robots completos en la base | – | +10 |

Cuándo se evalúa cada cosa:
- PATTERN se cuenta al final del autónomo y otra vez al final del partido (las pelotas del autónomo siguen en la rampa).
- LEAVE se evalúa al final del autónomo y BASE al final del partido.
- Lanzar a la portería antes de que acabe el autónomo (empezarlo tarde) quita el PATTERN del autónomo (G401).

Faltas: menor 5 y mayor 15 puntos para la otra alianza, como en la temporada 1.

## 3. Puntos de ranking (cambio importante para `Tournament`)

- Ganar 3, empatar 1.
- Hay 3 RP extra por umbrales:

| Evento | MOVEMENT (LEAVE + BASE) | GOAL (pelotas por el SQUARE) | PATTERN (puntos de patrón) |
| --- | --- | --- | --- |
| Regional (otros eventos) | 16 | 36 | 18 |
| Nacional (como Regional Championship) | 21 | 42 | 22 |
| Mundial | 21 | 67 | 22 |

En la temporada 1 el juego usa 2/1 por ganar/empatar. La temporada 2 debe usar `DecodeRules.ranking_points`.

## 4. Campo (en el juego: público en +X, muro rojo en +Z)

Con las juntas del field-check (V junto al muro rojo … Z junto al azul; 1 junto al público … 5 al fondo):

- **Porterías:** la roja está al fondo del lado azul y la azul al fondo del lado rojo. Su rampa corre por ese muro hasta la compuerta en la junta 3 (centro).
- **Túnel secreto** (46.5 × 6.125 in): junto al muro, de la junta 3 a la 1. Ahí caen las pelotas que suelta la compuerta de la rampa de ese muro.
- **Zona de carga:** en la esquina del público, junto al área de su alianza. Queda del mismo lado del campo que la portería rival, así que hay que cruzar.
- **Base:** pegada a la junta W (roja) o Y (azul) y a la 1. APROX: de qué lado de la junta exactamente.
- **Obelisco:** fuera del muro del fondo, al centro.
- **Pendiente de los dibujos oficiales:** largo y pendiente de la rampa, posición exacta de las bases y de las marcas, y la forma de la abertura de la portería.

## 5. Lo que necesita el robot (y qué cambia en el taller)

En la temporada 1 el robot era elevador + corredera + garra + gancho. En DECODE los robots reales llevaban:

| Mecanismo | Para qué | Piezas nuevas del catálogo (ideas) |
| --- | --- | --- |
| Chasis mecanum + odometría | moverse y apuntar rápido | se reutilizan |
| Intake de rodillos (activo) | tragar pelotas del piso, de las marcas y de la zona de carga | intake de rodillos simple / doble / de banda |
| Indexador (guarda 3) | llevar hasta 3 (G408) y elegir el orden | rampa interna, carrusel con sensor de color |
| Lanzador | meter la pelota por arriba de la portería a distancia | flywheel simple, doble flywheel, capucha (hood) ajustable, torreta |
| Sensor de color | ordenar para el MOTIF | sensor de color en el indexador |
| Cámara / AprilTag | leer el obelisco (MOTIF) y apuntar a la portería (tags 20 y 24) | cámara (ya existe), Limelight-like |
| Empujador de compuerta | abrir la GATE sin soltar pelotas al rival | brazo corto o el propio chasis |
| Elevador de final | que los dos robots quepan completos en la base (uno sube al otro) | rampa o elevador de 38 in |

Referencias que mandó el usuario (2026-12-18). Son fotos y renders de robots reales y no se copian: solo sirven para sacar los tipos de robot que la IA y el taller deben poder armar.

| Tipo | Cómo es | Uso en el juego |
| --- | --- | --- |
| Flywheel con capucha | Una rueda arriba de la pelota con capucha curva (hood) ajustable. Intake de rodillos al frente, chasis mecanum de marco abierto. | Lanzador "bueno/élite": tiro con arco, distancia ajustable. |
| Doble rueda horizontal | Dos ruedas naranjas lado a lado; canasta de malla arriba para 3 pelotas. Omni + ruedas de tracción. | Robot "débil/medio", tipo robot de inicio; tiro casi fijo. |
| Rampa con rodillos de liga | Rodillos de tubo de goma suben las pelotas por una rampa con cadena y un brazo largo. | Intake de banda (rápido, toma del piso en movimiento). |
| Catapulta / brazo | Brazo que golpea la pelota hacia arriba. | Lanzador barato y poco preciso. |
| Caja compacta con indexador | Todo encerrado, con torreta o rueda lateral. | Robot élite: carrusel con sensor de color para el MOTIF. |
| Orugas / tanque con canasta | Guarda 3 pelotas arriba; lanzador al fondo. | Variante de tracción (no se desplaza de lado). |

Las garras, las correderas y el gancho de la temporada 1 no sirven. Cada temporada empieza con el chasis base y lo ahorrado, como ya pasa.

## 6. Plan de construcción (mismo esquema que la temporada 1)

1. **Hecho (2026-12-18):**
   - Elegir temporada desde el menú.
   - Al acabar una temporada: seguir con la siguiente o repetirla. El programa del autónomo se guarda por temporada.
   - `DecodeSpec` (medidas), `DecodeRules` (puntos, rampa, patrón, base, RP) con pruebas.
   - `DecodeFieldBuilder` (campo 3D) y captura `tests/tools/decode_field_shot.gd`.
2. **Física de las pelotas (hecho, 2026-12-18, pedido del usuario):**
   - `GameArtifact`: pelota con física de verdad y CCD.
   - Rebotes medidos en las pruebas:
     - Contra el foami: e ≈ 0.5, rebota 15-40 % de la altura.
     - Pelota contra pelota: la quieta sale a ~0.9 m/s cuando le pega una a 1.5.
     - Contra el muro y los paneles de la portería: e ≈ 0.6.
     - Un robot que no se la traga la golpea y la manda rodando.
   - Godot suma el rebote de los dos cuerpos que chocan, así que cada superficie tiene el suyo.
   - Portería física: paneles, embudo inclinado adentro y arco abajo junto a la rampa.
   - Rampa como en las fotos del campo real: canal de aluminio que cae fuerte (13 in, APROX) hasta la compuerta, con faldón del color de la alianza.
   - `DecodeClassifier`:
     - Cuenta lo que pasa por el SQUARE: CLASSIFIED si hay menos de 9 en la rampa, OVERFLOW si está llena (rueda sobre la fila, pasa sobre la compuerta y cae).
     - Lee el orden de colores para el patrón.
     - La compuerta se abre y la rampa se vacía.
   - `GameArtifact.launch_velocity` calcula el tiro con el frenado del aire. 12 de 12 tiros desde la zona de lanzamiento entraron.
3. **Partido jugable:**
   - Pelotas con física (`GameArtifact`).
   - Robot con intake, indexador de 3 y lanzador (apuntar, potencia, solo en zona de lanzamiento).
   - La portería clasifica a la rampa y la compuerta se abre al empujarla.
   - Overflow, depot, leave, base.
   - El obelisco muestra el MOTIF.
   - Marcador como el de la transmisión real (fotos del usuario):
     - MOTIF del partido (3 pelotas de color) bajo el reloj.
     - Pelotas por el SQUARE "n/36" (el umbral del RP de GOAL), LEAVE/BASE con ✓/✕ por robot y puntos de patrón.
   - Revisión de fin de periodo.
4. **Taller y bloques:** piezas de DECODE en `PartsCatalog`, según la temporada. Bloques nuevos del autónomo:
   - «Leer obelisco», «Encender intake», «Lanzar», «Apuntar a la portería», «Abrir compuerta», «Ir a la base».
   - Programa de ejemplo de la temporada 2.
5. **IA y torneo:**
   - `RobotAI` para DECODE: tomar pelotas → zona de lanzamiento → lanzar → abrir compuerta cuando la rampa está llena → base al final.
   - Perfiles de `TeamProfile` calibrados con resultados reales de DECODE (ftc-events: regionales 50-200, élite 300+).
   - RP de DECODE en `Tournament`.
6. **Human player, faltas y daños:**
   - Human player que mete pelotas por la zona de carga.
   - Faltas G408 (más de 3), G416 (lanzar fuera de zona), G417 (compuerta rival), G418, G427 (base en los últimos 20 s) y G425/G426 (túnel y zona de carga).
   - Daños por choque.
7. **Cerrar:** `SEASONS[1].playable = true`, menú de fondo con el campo de la temporada 2, pruebas de partido completo, build web.

## Programación (para las dos temporadas)

Pedido del usuario (2026-12-18): acercar la programación por bloques a lo que se encuentra en un equipo real de FTC (Blocks del SDK, Road Runner), sin hacerla tan difícil.

Hecho:
- «A la vez»: un bloque corre junto con el de abajo (como `ParallelAction`). Ejemplos:
  - Avanzar + desplazar = diagonal.
  - Moverse y girar a la vez.
  - Moverse mientras sube o baja el brazo.

Propuestas, en orden, en el mismo estilo de bloques:
1. **Potencia por movimiento** (0.2 a 1.0), como `setPower` en Blocks: más lento es más preciso.
2. **Telemetría en la práctica**: un panel con lo que el robot "sabe" (posición de odometría, giro, altura del elevador, qué ve la cámara). Es como `Telemetry.addData` y sirve para depurar.
3. **Si / si no con sensores**: «si la cámara ve…», «si el sensor de color es…», «si el obelisco dice…». Introduce condicionales sin texto.
4. **Ir a (x, y, giro)** con odometría: la idea de las trayectorias de Road Runner o Pedro Pathing, sin matemáticas para el alumno.
5. **Mis bloques**: guardar una secuencia con nombre y reusarla (funciones).

Bloques de CIFRA (temporada 2), cuando exista su robot:
- Sistema de pelotas: «Encender intake / apagar intake», «Lanzar (n) pelotas», «Lanzar la verde / la morada» (con indexador y sensor de color) y «Lanzar en el orden del MOTIF».
- Lanzador y portería: «Velocidad del lanzador», «Apuntar a la portería» (AprilTag 20/24, gira sobre su eje) y «Abrir compuerta».
- Obelisco y final: «Leer obelisco» (guarda el MOTIF para los «si») e «Ir a la base».
