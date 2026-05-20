#!/usr/bin/env bash
# Copyright (c) 2026 Nikolay Dachev
# SPDX-License-Identifier: Apache-2.0

set -euo pipefail

echo "[entrypoint] ROLE=${ROLE:-undefined}"

if [[ -z "${ROLE:-}" ]]; then
  echo "[entrypoint] ERROR: ROLE not set"
  exit 1
fi

# Ensure writable dirs exist
mkdir -p /tmp /var/lib/tor || true

# bring up lab interfaces & assign IPs from env
for dev in eth1 eth2; do
  ip link show "$dev" >/dev/null 2>&1 && ip link set "$dev" up || true
done
if [[ -n "${LAB_IP:-}" ]]; then
  ip addr add "${LAB_IP}" dev eth1 2>/dev/null || true
fi
if [[ -n "${LAB_IP2:-}" ]]; then
  ip addr add "${LAB_IP2}" dev eth2 2>/dev/null || true
fi

# ===== Server role =====
if [[ "${ROLE}" == "server" ]]; then
  exec python3 /srv/server.py
fi

# ===== Build DirAuthority line (ALWAYS) =====
if [[ -z "${DA_NAME:-}" || -z "${DA_IP:-}" || -z "${DA_DIRPORT:-}" || -z "${DA_ORPORT:-}" || -z "${DA_V3IDENT:-}" ]]; then
  echo "[entrypoint] ERROR: Missing DA variables (need DA_NAME, DA_IP, DA_DIRPORT, DA_ORPORT, DA_V3IDENT)"
  exit 1
fi

if [[ -n "${DA_FP:-}" ]]; then
  export TOR_DIRAUTH_LINE="DirAuthority ${DA_NAME} orport=${DA_ORPORT} no-v2 v3ident=${DA_V3IDENT} ${DA_IP}:${DA_DIRPORT} ${DA_FP}"
else
  export TOR_DIRAUTH_LINE="DirAuthority ${DA_NAME} orport=${DA_ORPORT} no-v2 v3ident=${DA_V3IDENT} ${DA_IP}:${DA_DIRPORT}"
fi

# ===== Render template =====
tmpl="/etc/tor/torrc-${ROLE}.tmpl"
[[ -f "$tmpl" ]] || tmpl="/srv/torrc-${ROLE}.tmpl"

if [[ ! -f "$tmpl" ]]; then
  echo "[entrypoint] ERROR: Template torrc-${ROLE}.tmpl not found in /etc/tor or /srv"
  echo "[entrypoint] DEBUG: ls -la /etc/tor /srv"
  ls -la /etc/tor || true
  ls -la /srv || true
  exit 1
fi

out="/tmp/torrc-${ROLE}.conf"
envsubst < "$tmpl" > "$out"
chmod 0644 "$out" || true

echo "[entrypoint] Using template: $tmpl"
echo "[entrypoint] Final torrc: $out"
cat "$out"
echo "-----------------------------------"

exec tor -f "$out"
