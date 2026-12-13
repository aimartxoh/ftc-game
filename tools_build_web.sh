#!/usr/bin/env bash
# Exporta la versión web y la adapta al host de artefactos (archivos de hasta 32 MiB, sin .pck).
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
rm -rf build/web && mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
cd build/web
python3 - <<'PY'
import base64
d = open('index.wasm', 'rb').read(); h = len(d) // 2
open('engine-1.wasm', 'wb').write(d[:h]); open('engine-2.wasm', 'wb').write(d[h:])
open('game-pck.txt', 'w').write(base64.b64encode(open('index.pck', 'rb').read()).decode())
PY
rm index.wasm index.pck
ls -la
