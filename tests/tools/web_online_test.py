"""Prueba del partido en línea en un navegador real (dos pestañas de Chromium sin pantalla).

Requiere el servidor local:  cd server && npx wrangler dev --port 8787  (con server/public lleno por
./tools_build_web.sh cloudflare). La pestaña 1 crea la sala (#autotest-host), la 2 se une con el
código; las dos se conectan por WebRTC y el anfitrión empieza el partido solo. Pasa si el invitado
recibe fotos del estado y no hay errores en la consola.
"""
import asyncio
import re
import sys

from playwright.async_api import async_playwright

URL = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8787/"
ARGS = ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"]


async def main() -> int:
    async with async_playwright() as p:
        browser = await p.chromium.launch(args=ARGS)
        logs = {"host": [], "guest": []}
        pages = {}
        for role in ("host", "guest"):
            page = await browser.new_page(viewport={"width": 960, "height": 540})
            page.on("console", lambda m, r=role: logs[r].append(m.text))
            page.on("pageerror", lambda e, r=role: logs[r].append(f"pageerror: {e}"))
            pages[role] = page
        await pages["host"].goto(URL + "#autotest-host")
        code = None
        for _ in range(240):
            await asyncio.sleep(0.5)
            for line in logs["host"]:
                m = re.search(r"AUTOTEST ROOM ([A-Z]{4})", line)
                if m:
                    code = m.group(1)
            if code:
                break
        print("room:", code)
        if not code:
            print("\n".join(logs["host"][-20:]))
            return 1
        await pages["guest"].goto(URL + "#autotest-guest-" + code)
        ok = False
        for _ in range(360):
            await asyncio.sleep(0.5)
            if any("ONLINE snapshots 20" in line for line in logs["guest"]):
                ok = True
                break
        await asyncio.sleep(2)
        await pages["host"].screenshot(path="/tmp/web_online_host.png")
        await pages["guest"].screenshot(path="/tmp/web_online_guest.png")
        errors = [l for r in logs for l in logs[r]
                  if ("error" in l.lower() or "SCRIPT" in l) and "GL Driver" not in l]
        print("guest snapshots ok:", ok, "| errors:", len(errors))
        for line in errors[:12]:
            print(" ", line[:220])
        for line in logs["guest"]:
            if "ONLINE" in line:
                print("guest:", line)
        await browser.close()
        return 0 if ok and not errors else 1


sys.exit(asyncio.run(main()))
