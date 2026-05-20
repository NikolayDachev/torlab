# Copyright (c) 2026 Nikolay Dachev
# SPDX-License-Identifier: Apache-2.0
FROM alpine:3.20

# ---- Install packages ----
RUN apk add --no-cache \
    tor \
    gettext \
    curl \
    python3 \
    bash \
    iproute2 \
    tcpdump \
    su-exec

# ---- Create required directories ----
RUN mkdir -p /etc/tor \
    /var/lib/tor \
    /var/log/tor \
    /srv && \
    chown -R tor:tor /var/lib/tor /var/log/tor /srv

# ---- Copy application files ----
COPY server.py  /srv/server.py
COPY traffic.py /srv/traffic.py

# -- Copy DA key generation script ----
COPY generate-da-keys.sh /srv/generate-da-keys.sh
RUN chmod +x /srv/generate-da-keys.sh

# ---- Copy Tor config templates ----
COPY torrc-*.tmpl /etc/tor/

# ---- Copy entrypoint ----
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

# ---- Switch to non-root ----
USER tor

ENTRYPOINT ["/entrypoint.sh"]
