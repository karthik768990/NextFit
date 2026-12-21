"""Sits between the browser and Flutter's preview server, for slow connections such as VS Code's port forwarding.
It compresses everything, and tells the browser to keep the ~2,000 library files that a change to the app never touches."""
import gzip
import http.client
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN, FLUTTER = int(sys.argv[1]), int(sys.argv[2])
cache = {}


def keeps(path):
    p = path.split("?")[0]
    return (p.startswith("/packages/") and not p.startswith("/packages/nextfit/")) or p in ("/dart_sdk.js", "/sqlite3.wasm") or p.startswith(("/canvaskit/", "/sample/"))


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        path, kept = self.path, keeps(self.path)
        if path not in cache or not kept:
            c = http.client.HTTPConnection("127.0.0.1", FLUTTER, timeout=120)
            try:
                c.request("GET", path)
                r = c.getresponse()
                body, kind = r.read(), r.getheader("Content-Type", "application/octet-stream")
            except OSError:
                return self.reply(503, "text/plain", b"The preview is still starting. Reload in a moment.", False, False)
            finally:
                c.close()
            small = len(body) > 500 and not kind.startswith("image/")
            answer = (r.status, kind, gzip.compress(body, 5) if small else body, small)
            if not (kept and r.status == 200):
                return self.reply(*answer, False)
            cache[path] = answer
        self.reply(*cache[path], True)

    def reply(self, status, kind, body, zipped, kept):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "max-age=86400" if kept else "no-store")
        if zipped:
            self.send_header("Content-Encoding", "gzip")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


ThreadingHTTPServer.daemon_threads = True
ThreadingHTTPServer(("127.0.0.1", LISTEN), Handler).serve_forever()
