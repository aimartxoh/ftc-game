# Créditos y licencias de assets

| Asset | Autor | Licencia | Uso |
| --- | --- | --- | --- |
| Godot Engine 4.7 | Godot Engine contributors | MIT | Motor del juego |
| Fuente por defecto de Godot | Incluida en Godot | La que distribuye el motor | Textos del HUD (provisional) |

| `art_source/characters/person_0..11.glb` → `assets/characters/rigged/` | Generados por el usuario con TRELLIS.2 (Microsoft, MIT) a partir de imágenes hechas con IA; esqueleto, pesos y animaciones hechos por código con Blender (GPL, como herramienta; el resultado no queda bajo GPL) | Modelos, texturas y animaciones generados con IA o por código | Personas del pabellón (12 modelos) |
| `art_source/characters/student_blue_hoodie.glb` | Generado por el usuario con TRELLIS.2 | Generado con IA | Ya no se usa en el juego |

Semilla de TRELLIS del personaje: no registrada (lo generó el usuario en la web del Space).

Campo, robots, muestras, pabellón y lona están hechos por código en este repositorio. El evento («Copa Engranaje»), los equipos y sus números son ficticios.

**Contenido generado con IA que llega al jugador:** el personaje de arriba (modelo 3D y textura). Steam pide declararlo.

Referencias consultadas (no se incluyen en el juego): Competition Manuals de FIRST Tech Challenge INTO THE DEEP 2024-2025 (medidas y puntos de la temporada 1) y DECODE 2025-2026 (notas para la temporada 2 en `docs/decode.md`). El juego no usa nombres, logotipos ni modelos de FIRST, REV Robotics ni goBILDA.

## Audio

| Archivo | Origen | Licencia | Uso |
| --- | --- | --- | --- |
| `assets/audio/*.wav` (salvo la voz) | Sintetizados por código con `tools/make_match_sounds.py` (numpy). La melodía de la carga es el toque de corneta tradicional «Charge», de dominio público | Propios del proyecto | Señales del match |
| `assets/audio/announcer_en.wav`, `announcer_es.wav` | Voz sintética de espeak-ng (GPL-3.0, usada como herramienta; el audio generado no queda bajo GPL) a través de `espeakng-loader` | Propios del proyecto | Aviso de la transición |

Referencia escuchada pero no incluida: un timer de match de DECODE que compartió el usuario (sonidos oficiales de FIRST, con derechos de FIRST).
