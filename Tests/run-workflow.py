"""Run the app queue workflow against a slow HTTP download and the packaged service."""

import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time

NAME = "fixture.bin"
CHUNK = bytes(range(256)) * 256
REPEATS = 40
SHA256 = hashlib.sha256(CHUNK * REPEATS).hexdigest()


class Fixture(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != f"/{NAME}":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(CHUNK) * REPEATS))
        self.end_headers()
        for _ in range(REPEATS):
            self.wfile.write(CHUNK)
            time.sleep(0.065)

    def log_message(self, *_):
        pass


def run(workflow, app):
    helpers = app.resolve() / "Contents/MacOS"
    with tempfile.TemporaryDirectory(prefix="mdm-test-", dir="/tmp") as scratch:
        directory = Path(scratch)
        socket = directory / "queue.sock"
        destination = directory / "Downloads"
        destination.mkdir()

        with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            service = subprocess.Popen(
                [helpers / "DownloadService", socket, helpers / "aria2c", destination],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
            )
            try:
                for _ in range(100):
                    if socket.is_socket() or service.poll() is not None:
                        break
                    time.sleep(0.05)
                if not socket.is_socket():
                    raise RuntimeError("The packaged service did not create its queue socket.")

                subprocess.run(
                    [
                        workflow,
                        socket,
                        destination,
                        f"http://127.0.0.1:{server.server_port}/{NAME}",
                        NAME,
                        SHA256,
                    ],
                    check=True,
                    timeout=30,
                )
            finally:
                if service.poll() is None:
                    service.terminate()
                try:
                    output, _ = service.communicate(timeout=8)
                except subprocess.TimeoutExpired:
                    service.kill()
                    output, _ = service.communicate()
                if output:
                    sys.stderr.write(output)
                server.shutdown()


if __name__ == "__main__":
    run(*map(Path, sys.argv[1:]))
