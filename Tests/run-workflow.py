"""Run the app queue workflow against a slow HTTP download and the packaged service."""

import hashlib
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import socket as unix_socket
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
        helper_arguments = [helpers / "DownloadService", socket, helpers / "aria2c", destination]

        socket.write_text("not a service socket")
        rejected = subprocess.run(helper_arguments, capture_output=True, timeout=5, text=True)
        if rejected.returncode == 0 or socket.read_text() != "not a service socket":
            raise RuntimeError("The download service must preserve a file occupying the socket path.")
        socket.unlink()

        with ThreadingHTTPServer(("127.0.0.1", 0), Fixture) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            service = subprocess.Popen(
                helper_arguments,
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

                with unix_socket.socket(unix_socket.AF_UNIX) as connection:
                    connection.settimeout(5)
                    connection.connect(str(socket))
                    connection.sendall(b" " * 1_048_575 + b"{}\n")
                    with connection.makefile("rb") as reply:
                        message = json.loads(reply.readline())
                if "The queue message is too large." not in message.get("failure", {}).values():
                    raise RuntimeError("The service did not reject an oversized queue message.")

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
