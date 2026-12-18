#!/usr/bin/env bash
# Exporta la versión web y la adapta al hosting:
#   ./tools_build_web.sh             → host de artefactos de Claude (hasta 32 MiB por archivo, sin .pck):
#                                      .wasm en 2 partes y el .pck en base64 (game-pck.txt).
#   ./tools_build_web.sh cloudflare  → Cloudflare (hasta 25 MiB por archivo): .wasm en 2 partes y el
#                                      .pck tal cual. El loader del head_include del preset "Web" une
#                                      las partes en el navegador y acepta las dos formas del .pck.
set -euo pipefail
cd "$(dirname "$0")"
GODOT="${GODOT:-godot}"
TARGET="${1:-artifact}"
rm -rf build/web && mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html
cd build/web
TARGET="$TARGET" python3 - <<'PY'
import base64, os
d = open('index.wasm', 'rb').read(); h = len(d) // 2
open('engine-1.wasm', 'wb').write(d[:h]); open('engine-2.wasm', 'wb').write(d[h:])
if os.environ['TARGET'] != 'cloudflare':
    open('game-pck.txt', 'w').write(base64.b64encode(open('index.pck', 'rb').read()).decode())
    os.remove('index.pck')
PY
rm -f index.wasm ./*.import
ls -la
