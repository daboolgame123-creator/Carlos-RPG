"""PIXEL-07 character development and existing living village; stdlib only."""
from __future__ import annotations

import argparse
from http.server import BaseHTTPRequestHandler, HTTPServer
import hmac
import json
import secrets
from pathlib import Path
from urllib.parse import urlsplit
import webbrowser
import sys

ROOT = Path(__file__).resolve().parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
from market_view import MarketCommandError

ASSETS = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/index.html": ("index.html", "text/html; charset=utf-8"),
    "/style.css": ("style.css", "text/css; charset=utf-8"),
    "/market.css": ("market.css", "text/css; charset=utf-8"),
    "/workshop.css": ("workshop.css", "text/css; charset=utf-8"),
    "/news.css": ("news.css", "text/css; charset=utf-8"),
    "/game.mjs": ("game.mjs", "text/javascript; charset=utf-8"),
    "/hud.mjs": ("hud.mjs", "text/javascript; charset=utf-8"),
    "/hud.css": ("hud.css", "text/css; charset=utf-8"),
    "/simulation/src/carlos_sim/village_geometry.json": ("../simulation/src/carlos_sim/village_geometry.json", "application/json; charset=utf-8"),
    "/core.mjs": ("core.mjs", "text/javascript; charset=utf-8"),
    "/render.mjs": ("render.mjs", "text/javascript; charset=utf-8"),
    "/bridge.mjs": ("bridge.mjs", "text/javascript; charset=utf-8"),
    "/navigation.mjs": ("navigation.mjs", "text/javascript; charset=utf-8"),
    "/path_worker.mjs": ("path_worker.mjs", "text/javascript; charset=utf-8"),
    "/path_planner.mjs": ("path_planner.mjs", "text/javascript; charset=utf-8"),
    "/economy.mjs": ("economy.mjs", "text/javascript; charset=utf-8"),
    "/market.mjs": ("market.mjs", "text/javascript; charset=utf-8"),
    "/workshop.mjs": ("workshop.mjs", "text/javascript; charset=utf-8"),
    "/news.mjs": ("news.mjs", "text/javascript; charset=utf-8"),
    "/roaming.mjs": ("roaming.mjs", "text/javascript; charset=utf-8"),
    "/village_movement.mjs": ("village_movement.mjs", "text/javascript; charset=utf-8"),
    "/combat.mjs": ("combat.mjs", "text/javascript; charset=utf-8"),
    "/combat_frame.mjs": ("combat_frame.mjs", "text/javascript; charset=utf-8"),
    "/loading.mjs": ("loading.mjs", "text/javascript; charset=utf-8"),
    "/character.mjs": ("character.mjs", "text/javascript; charset=utf-8"),
    "/clock.mjs": ("clock.mjs", "text/javascript; charset=utf-8"),
    "/atlas.mjs": ("atlas.mjs", "text/javascript; charset=utf-8"),
    "/atlas_geometry.mjs": ("atlas_geometry.mjs", "text/javascript; charset=utf-8"),
    "/atlas.css": ("atlas.css", "text/css; charset=utf-8"),
    "/interaction.mjs": ("interaction.mjs", "text/javascript; charset=utf-8"),
    "/site_interaction.mjs": ("site_interaction.mjs", "text/javascript; charset=utf-8"),
    "/skills.mjs": ("skills.mjs", "text/javascript; charset=utf-8"),
    "/skills.css": ("skills.css", "text/css; charset=utf-8"),
    "/reputation.mjs": ("reputation.mjs", "text/javascript; charset=utf-8"),
    "/reputation.css": ("reputation.css", "text/css; charset=utf-8"),
    "/equipment.mjs": ("equipment.mjs", "text/javascript; charset=utf-8"),
    "/equipment.css": ("equipment.css", "text/css; charset=utf-8"),
}
ASSETS.update({f'/skill-art/{name}.png':(f'assets/skills/{name}.png','image/png')
               for name in ('arms','combo','dodge','rune','guard','tools','forge','trade','repair','deal','gather','hunt','traces','rations','treasure')})
ASSETS.update({f'/people-art/{name}.png':(f'assets/people/{name}.png','image/png')
               for name in ('salma','adel','help','trade','market')})
ASSETS.update({
    f"/market-art/{name}.png": (f"assets/market/{name}.png", "image/png")
    for name in ("salma", "shop", "bread", "wheat", "wood", "iron", "herbs", "leather", "kit")
})
ASSETS["/workshop-art/anvil.png"] = ("assets/workshop/anvil.png", "image/png")
ASSETS.update({f'/equipment-art/{name}.png':(f'assets/equipment/{name}.png','image/png')
               for name in ('avatar','sword','axe','dagger','spear','bow','staff','dawn-sword','light-armor','medium-armor','heavy-armor')})
ASSETS.update({
    f"/news-art/{name}.png": (f"assets/news/{name}.png", "image/png")
    for name in ("shop", "supply", "trade", "work")
})


class GameHTTPServer(HTTPServer):
    """Own SQLite, clock pulses and commands in the same single thread."""
    request_queue_size=32 # Cold ES-module imports may fill Windows' tiny backlog.
    def __init__(self, address, handler= None):
        super().__init__(address, handler or GameHandler)
        self.read_token = secrets.token_urlsafe(32)
        self.bridge = None

    def serve_forever(self, poll_interval=.5):
        from engine_bridge import EngineReadSession
        self.bridge = EngineReadSession(economic_play=True,world_content=True)
        try:
            super().serve_forever(.05)
        finally:
            self.bridge.close()
            self.bridge = None

    def service_actions(self):
        if self.bridge is not None:
            try:self.bridge.locomotion.pump()
            except Exception as exc:
                self.bridge.locomotion.error=str(exc)
                self.bridge.locomotion.suspend()
            self.bridge.pump()
            try:self.bridge.combat.pump()
            except Exception as exc:
                self.bridge.combat.error=str(exc)
                self.bridge.error=f'Combat: {type(exc).__name__}: {exc}'
                self.bridge.paused=True

    def get_request(self):
        # Chrome can open a speculative idle connection. Bound its header wait
        # without moving SQLite/engine ownership to request worker threads.
        connection,address=super().get_request()
        connection.settimeout(.5)
        return connection,address


class GameHandler(BaseHTTPRequestHandler):
    def authorized(self):
        port=self.server.server_port
        host=self.headers.get('Host')
        token=getattr(self.server,'read_token','')
        return (host in (f'127.0.0.1:{port}',f'localhost:{port}')
                and bool(token) and hmac.compare_digest(self.headers.get('X-Carlos-Read','').encode(),token.encode())
                and self.headers.get('Sec-Fetch-Site')!='cross-site'
                and self.headers.get('Origin') in (None,f'http://127.0.0.1:{port}',f'http://localhost:{port}'))

    def do_POST(self):
        if self.path not in ('/api/control','/api/combat/input','/api/movement/input'):
            self.send_error(404);return
        if not self.authorized():
            self.send_error(403);return
        try:
            size=int(self.headers.get('Content-Length','0'))
        except ValueError:
            size=0
        if not 0<size<=2048 or self.headers.get('Transfer-Encoding') is not None:
            self.send_error(413);return
        if self.headers.get('Content-Type')!='application/json':
            self.send_error(415);return
        self.connection.settimeout(3)
        try:
            command=json.loads(self.rfile.read(size))
            result=(self.server.bridge.locomotion.input(command) if self.path=='/api/movement/input' else self.server.bridge.combat.input(command,compact=self.headers.get('X-Carlos-Combat-View')=='frame-v1') if self.path=='/api/combat/input'
                    else self.server.bridge.control(command))
        except MarketCommandError as exc:
            self.send_payload(json.dumps({'market_error':exc.code}).encode(),
                              'application/json; charset=utf-8',status=exc.status)
            return
        except (ValueError,TypeError,UnicodeError) as exc:
            self.send_error(400,'Invalid local control');return
        except Exception:
            self.send_error(409,'Engine rejected command');return
        self.send_payload(json.dumps(result,ensure_ascii=False).encode(),'application/json; charset=utf-8')

    def do_GET(self):
        self._serve()

    def do_HEAD(self):
        self._serve(head=True)

    def _serve(self, head=False):
        # Explicit Host allowlist; never expose the repository, saves or source server.
        port = self.server.server_port
        if self.headers.get("Host") not in (f"127.0.0.1:{port}", f"localhost:{port}"):
            self.send_error(403)
            return
        parsed = urlsplit(self.path)
        if parsed.path in ('/api/scene','/api/character','/api/atlas','/api/relationships'):
            if not self.authorized():
                self.send_error(403)
                return
            if parsed.query:
                self.send_error(400)
                return
            if getattr(self.server, 'bridge', None) is None:
                self.send_error(503)
                return
            view=(self.server.bridge.relationships_view() if parsed.path=='/api/relationships' else
                  self.server.bridge.atlas_view() if parsed.path=='/api/atlas' else
                  self.server.bridge.combat.view() if parsed.path=='/api/character' else
                  self.server.bridge.snapshot(verify=False))
            payload = json.dumps(view, ensure_ascii=False).encode('utf-8')
            content_type = 'application/json; charset=utf-8'
        else:
            asset = ASSETS.get(parsed.path)
            if asset is None:
                self.send_error(404)
                return
            filename, content_type = asset
            payload = (ROOT / filename).read_bytes()
            if filename == 'index.html':
                payload = payload.replace(b'__READ_TOKEN__', getattr(self.server, 'read_token', '').encode())
        self.send_payload(payload,content_type,head)

    def send_payload(self,payload,content_type,head=False,*,status=200):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'")
        self.end_headers()
        if not head:
            try:
                self.wfile.write(payload)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass  # A browser can abandon an asset request when navigating.

    def log_message(self, format, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description="Carlos PIXEL-06 local game")
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--no-browser", action="store_true")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535:
        parser.error("port must be between 1 and 65535")
    try:
        server = GameHTTPServer(("127.0.0.1", args.port))
    except OSError as exc:
        parser.exit(1, f"Cannot start local game on port {args.port}: {exc}. Try --port 8766\n")
    url = f"http://127.0.0.1:{server.server_port}/"
    print(f"Carlos PIXEL-06: {url}\nStop: Ctrl+C", flush=True)
    if not args.no_browser:
        webbrowser.open(url)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
