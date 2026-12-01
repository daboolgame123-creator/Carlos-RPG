"""PIXEL-02 loopback assets + read-only player projection; stdlib only."""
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
ASSETS = {
    "/": ("index.html", "text/html; charset=utf-8"),
    "/index.html": ("index.html", "text/html; charset=utf-8"),
    "/style.css": ("style.css", "text/css; charset=utf-8"),
    "/game.mjs": ("game.mjs", "text/javascript; charset=utf-8"),
    "/core.mjs": ("core.mjs", "text/javascript; charset=utf-8"),
    "/render.mjs": ("render.mjs", "text/javascript; charset=utf-8"),
    "/bridge.mjs": ("bridge.mjs", "text/javascript; charset=utf-8"),
}


class GameHTTPServer(HTTPServer):
    """Own SQLite in the same single thread that serves read requests."""
    def __init__(self, address, handler= None):
        super().__init__(address, handler or GameHandler)
        self.read_token = secrets.token_urlsafe(32)
        self.bridge = None

    def serve_forever(self, poll_interval=.5):
        from engine_bridge import EngineReadSession
        self.bridge = EngineReadSession()
        try:
            super().serve_forever(poll_interval)
        finally:
            self.bridge.close()
            self.bridge = None


class GameHandler(BaseHTTPRequestHandler):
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
        if parsed.path == '/api/scene':
            origin = self.headers.get('Origin')
            valid_origins = (f'http://127.0.0.1:{port}', f'http://localhost:{port}')
            token = getattr(self.server, 'read_token', '')
            if (not token or not hmac.compare_digest(self.headers.get('X-Carlos-Read', '').encode(), token.encode())
                    or self.headers.get('Sec-Fetch-Site') == 'cross-site'
                    or (origin is not None and origin not in valid_origins)):
                self.send_error(403)
                return
            if parsed.query:
                self.send_error(400)
                return
            if getattr(self.server, 'bridge', None) is None:
                self.send_error(503)
                return
            payload = json.dumps(self.server.bridge.snapshot(), ensure_ascii=False).encode('utf-8')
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
        self.send_response(200)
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
    parser = argparse.ArgumentParser(description="Carlos PIXEL-02 local game")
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
    print(f"Carlos PIXEL-02: {url}\nStop: Ctrl+C", flush=True)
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
