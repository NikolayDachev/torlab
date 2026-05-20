# Copyright (c) 2026 Nikolay Dachev
# SPDX-License-Identifier: Apache-2.0

import random
import subprocess
import time
import os

CLIENT_ID = os.environ.get("CLIENT_ID", "unknown")

SERVERS = [
    "http://10.10.30.11:8081",
    "http://10.10.30.12:8082",
    "http://10.10.30.13:8083",
]

TARGET = random.choice(SERVERS)
print(f"[client {CLIENT_ID}] Selected target: {TARGET}", flush=True)

time.sleep(random.uniform(10, 20))  # Tor bootstrap

while True:
    burst = random.randint(1, 5)

    for _ in range(burst):
        subprocess.run(
            [
                "curl",
                "--socks5-hostname", "127.0.0.1:9050",
                "-H", f"X-Client-ID: {CLIENT_ID}",
                "-s",
                TARGET
            ],
            timeout=15
        )
        time.sleep(random.uniform(0.3, 1.5))

    time.sleep(random.uniform(5, 20))
