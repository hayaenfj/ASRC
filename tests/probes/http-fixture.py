"""Loopback-only synthetic server with cooperative shutdown (no signal rights)."""
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import threading


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory="/work/www", **kwargs)

    def do_POST(self):
        if self.path != "/__asrc_shutdown":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", "0")
        self.end_headers()
        self.wfile.flush()
        threading.Thread(target=self.server.shutdown, daemon=True).start()


with ThreadingHTTPServer(("127.0.0.1", 8765), Handler) as server:
    server.serve_forever(poll_interval=0.1)
