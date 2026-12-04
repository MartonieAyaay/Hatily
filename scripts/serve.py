"""Serve the web build on your network without browser caching, so a plain
refresh always shows the latest build.

    python scripts/serve.py            # http://localhost:8080
    python scripts/serve.py 9000       # another port
"""

import functools
import http.server
import pathlib
import sys

WEB = pathlib.Path(__file__).resolve().parent.parent / "build" / "web"


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8080
    handler = functools.partial(NoCacheHandler, directory=str(WEB))
    print(f"Serving {WEB} on http://localhost:{port} (no caching)")
    http.server.ThreadingHTTPServer(("0.0.0.0", port), handler).serve_forever()
