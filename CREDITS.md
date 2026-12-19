# Créditos y licencias de assets

| Asset | Autor | Licencia | Uso |
| --- | --- | --- | --- |
| Godot Engine 4.7 | Godot Engine contributors | MIT | Motor del juego |
| Fuente por defecto de Godot | Incluida en Godot | La que distribuye el motor | Textos del HUD (provisional) |

| `art_source/characters/person_0..11.glb` → `assets/characters/rigged/` | Generados por el usuario con TRELLIS.2 (Microsoft, MIT) a partir de imágenes hechas con IA; esqueleto, pesos y animaciones hechos por código con Blender (GPL, como herramienta; el resultado no queda bajo GPL) | Modelos, texturas y animaciones generados con IA o por código | Personas del pabellón (12 modelos) |
| `art_source/characters/person_12..15.glb` → `assets/characters/rigged/` | Árbitros generados por el usuario con TRELLIS.2 (Microsoft, MIT) (sample_13..16.glb, 2026-12-13); esqueleto y animaciones por código como los demás | Generados con IA | Los 4 árbitros del partido |
| `assets/props/gamepad.glb` | Control generado por el usuario con TRELLIS.2 (sample_12.glb, 2026-12-13); aligerado de 35.5k a 4.2k triángulos y textura a 512 px con Blender por código | Generado con IA | Controles de los drivers |
| `art_source/characters/student_blue_hoodie.glb` | Generado por el usuario con TRELLIS.2 | Generado con IA | Ya no se usa en el juego |

Semilla de TRELLIS del personaje: no registrada (lo generó el usuario en la web del Space).

Campo, robots, muestras, pabellón y lona están hechos por código en este repositorio. El evento («Copa Engranaje»), los equipos y sus números son ficticios.

**Contenido generado con IA que llega al jugador:** el personaje de arriba (modelo 3D y textura). Steam pide declararlo.

Referencias consultadas (no se incluyen en el juego): Competition Manuals de FIRST Tech Challenge INTO THE DEEP 2024-2025 (medidas y puntos de la temporada 1) y DECODE 2025-2026 (notas para la temporada 2 en `docs/decode.md`). El juego no usa nombres, logotipos ni modelos de FIRST, REV Robotics ni goBILDA.

## Audio

| Archivo | Origen | Licencia | Uso |
| --- | --- | --- | --- |
| `assets/audio/*.ogg` de las señales del match (no los `crowd_*`, `ref_*` ni `robot_*`) | Cortados de una grabación de un timer de match de FIRST Tech Challenge DECODE que dio el usuario (sonidos oficiales de FIRST, publicados por el equipo Electric Quahogs) | © FIRST. Sin licencia para redistribuir: solo uso personal hasta tener permiso | Señales del match |
| `assets/audio/match_stopped_foghorn.wav` | Sintetizado por código (`tools/make_match_sounds.py`) | Propio del proyecto | Match detenido |
| `assets/audio/crowd_murmur.ogg`, `crowd_cheer_loop.ogg`, `crowd_swell.ogg`, `crowd_roar.ogg`, `crowd_cheer.ogg`, `crowd_pop_1..3.ogg` | Grabaciones que dio el usuario (2026-12-17), por sus nombres de Pixabay: "Crowd Noise" de jarasnat (284490), "Crowd Cheers" (314919) y "Crowd Cheers Sound" (493596) de storegraphic; originales en `art_source/audio/`, cortadas con `tools/cut_crowd_recordings.py` | Licencia de contenido de Pixabay (uso en el juego sin atribución obligatoria; no se pueden revender sueltas). Confirmar en la página de cada sonido | Público: murmullo fuera del partido, festejo a medio partido, anotaciones, final y ganador |
| `assets/audio/venue_lobby.ogg`, `crowd_ovation.ogg`, `crowd_clapping.ogg` | Grabaciones que dio el usuario (2026-12-18), de Mixkit: "Hotel lobby with dining area ambience" (453), "Small crowd ovation" (437) y "Small young crowd clapping" (3036); originales en `art_source/audio/`, cortadas con `tools/cut_crowd_recordings.py` | Licencia gratuita de efectos de sonido de Mixkit (uso en el juego sin atribución obligatoria; no se pueden redistribuir sueltas). Confirmar en mixkit.co | Ambiente del pit, ovación de logros y aplausos para todos al terminar cada partido |
| `assets/audio/ref_whistle.ogg`, `robot_crunch_1..3.ogg` | Sintetizados por código (`tools/make_field_sfx.py`): silbato de árbitro y choque que rompe una pieza; sin grabaciones | Propio del proyecto | Faltas y piezas rotas a medio partido |

## Fuentes

| Archivo | Autor | Licencia | Uso |
| --- | --- | --- | --- |
| `assets/fonts/barlow-condensed-latin-{700,900}-italic.woff2` | The Barlow Project Authors (Jeremy Tribby), vía el paquete npm `@fontsource/barlow-condensed` 5.3.1 | SIL Open Font License 1.1 (`assets/fonts/OFL-barlow-condensed.txt`); uso comercial permitido | Anuncio del ganador |

| `assets/fonts/Barlow-*.ttf`, `assets/fonts/BarlowCondensed-*.ttf` | Barlow y Barlow Condensed (The Barlow Project Authors), descargadas de github.com/google/fonts | SIL Open Font License 1.1 (`assets/fonts/OFL-barlow.txt`, `OFL-barlow-condensed.txt`) | Textos, títulos y botones de todas las pantallas |
| `assets/fonts/SymbolsFallback-DejaVuSansBold.ttf` | DejaVu Sans Bold (DejaVu fonts, basada en Bitstream Vera), subconjunto de 17 símbolos hecho con `pyftsubset` | Licencia de Bitstream Vera / DejaVu (libre, uso comercial permitido; https://dejavu-fonts.github.io/License.html) | Flechas y símbolos de respaldo (cuadro de playoffs, controles, avisos) |
| `assets/flags/*.svg` (28 banderas) | flag-icons 7.9.0 (Panayiotis Lipiridis y colaboradores), paquete npm `flag-icons` | MIT (`assets/flags/LICENSE-flag-icons.txt`) | Banderas de los países en el Mundial |
| `assets/audio/ui/*.ogg` | Sintetizados por código (`tools/make_ui_sounds.py`) | Propios | Sonidos de interfaz (pasar el ratón, clic, confirmar, compra, error, montar pieza) |
