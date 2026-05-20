# Copyright (c) 2026 Nikolay Dachev
# SPDX-License-Identifier: Apache-2.0

from http.server import BaseHTTPRequestHandler, HTTPServer
import datetime
import os
import socket

LOGFILE = "/tmp/server.log"


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        source_ip = self.client_address[0]
        client_id = self.headers.get("X-Client-ID", "UNKNOWN")
        host_header = self.headers.get("Host", f"{socket.gethostname()}:{self.server.server_port}")
        server_hostname = socket.gethostname()

        now = datetime.datetime.now(datetime.UTC).isoformat()
        log_line = f"{now} source_ip={source_ip} client_id={client_id} path={self.path}\n"

        with open(LOGFILE, "a") as f:
            f.write(log_line)

        server_url = f"http://{host_header}{self.path}"

        response = (
            f"timestamp: {now}\n"
            f"server_hostname: {server_hostname}\n"
            f"server_url: {server_url}\n"
            f"source_ip: {source_ip}\n"
            f"client_id: {client_id}\n"
            f"path: {self.path}\n"
            f"log_line: {log_line}"
        )

        self.send_response(200)
        self.send_header("Content-Type", "text/plain; charset=utf-8")
        self.end_headers()
        self.wfile.write(response.encode("utf-8"))

    def log_message(self, format, *args):
        # silence default logging
        pass


if __name__ == "__main__":
        port = int(os.environ.get("HTTP_SRV_PORT", 8080))
        server = HTTPServer(("0.0.0.0", port), Handler)
        print(f"Listening on port {port}")
        server.serve_forever()
