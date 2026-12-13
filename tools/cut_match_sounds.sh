#!/usr/bin/env bash
# Corta los sonidos del match de la grabación de referencia que dio el usuario
# (timer de match de DECODE, MP3 de 2:56). Tiempos medidos con la envolvente de volumen.
# Uso: tools/cut_match_sounds.sh <timer.mp3> assets/audio
set -euo pipefail
src="$1"; out="$2"; mkdir -p "$out"
cut() {  # nombre inicio fin
  local len; len=$(python3 -c "print($3 - $2)")
  ffmpeg -loglevel error -y -ss "$2" -t "$len" -i "$src" \
    -af "afade=t=in:d=0.01,afade=t=out:st=$(python3 -c "print(max($len - 0.05, 0))"):d=0.05" \
    -c:a libvorbis -q:a 5 "$out/$1.ogg"
  echo "$1.ogg ${len}s"
}
cut match_start_charge 1.55 6.15
cut auto_end_buzzers 34.25 36.38
cut announcer 36.38 42.25        # "Drivers, pick up your controllers" + 3, 2, 1 (acaba justo al empezar el manual)
cut teleop_start_bells 42.25 44.55
cut endgame_whistle 142.35 144.6
cut match_end_buzzer 162.35 165.5
