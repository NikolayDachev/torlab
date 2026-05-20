#!/bin/bash
# Copyright (c) 2026 Nikolay Dachev
# SPDX-License-Identifier: Apache-2.0

set -e

DA_NAME=${1:-da1}
DA_IP=${2:-10.10.20.40}
DA_ORPORT=${3:-9001}
DA_DIRPORT=${4:-9030}

DATA_DIR="/var/lib/tor"
KEY_DIR="${DATA_DIR}/keys"

TOR_UID="${TARGET_UID:-100}"
TOR_GID="${TARGET_GID:-100}"

log() { echo "[generate-da-keys] $*"; }

# Fix permissions upfront
if [ "$(id -u)" -eq 0 ]; then
    mkdir -p "${DATA_DIR}" "${KEY_DIR}"
    chown -R "${TOR_UID}:${TOR_GID}" "${DATA_DIR}"
    chmod -R u+rwX,g+rwX "${DATA_DIR}"
else
    mkdir -p "${DATA_DIR}" "${KEY_DIR}" || true
fi

save_fingerprints() {
    local v3ident="$1"
    local rsa_fp="$2"
    cat > "${DATA_DIR}/fingerprints.txt" <<EOF
DA_NAME: "${DA_NAME}"
DA_IP: "${DA_IP}"
DA_ORPORT: "${DA_ORPORT}"
DA_DIRPORT: "${DA_DIRPORT}"
DA_V3IDENT: "${v3ident}"
DA_RSA_FP: "${rsa_fp}"
EOF
    sync || true
    log "Fingerprints saved to ${DATA_DIR}/fingerprints.txt"
    log "=== fingerprints.txt contents ==="
    cat "${DATA_DIR}/fingerprints.txt"
    log "================================="
}

fix_perms() {
    if [ "$(id -u)" -eq 0 ]; then
        chown -R "${TOR_UID}:${TOR_GID}" "${DATA_DIR}"
        chmod -R u+rwX,g+rwX "${DATA_DIR}"
    fi
}

run_tor_briefly() {
    if [ "$(id -u)" -eq 0 ]; then
        su-exec "${TOR_UID}" tor \
            --DataDirectory "${DATA_DIR}" \
            --OrPort "${DA_ORPORT}" \
            --ExitPolicy "reject *:*" \
            --Log "notice stdout" >&2 &
    else
        tor \
            --DataDirectory "${DATA_DIR}" \
            --OrPort "${DA_ORPORT}" \
            --ExitPolicy "reject *:*" \
            --Log "notice stdout" >&2 &
    fi
}

get_rsa_fingerprint() {
    if [ -f "${DATA_DIR}/fingerprint" ]; then
        awk '{print $2}' "${DATA_DIR}/fingerprint" | tr -d '[:space:]'
        return 0
    fi

    log "Starting tor briefly to generate RSA fingerprint..." >&2
    run_tor_briefly
    TOR_PID=$!

    for i in $(seq 1 30); do
        if [ -f "${DATA_DIR}/fingerprint" ]; then
            break
        fi
        sleep 1
    done

    kill "${TOR_PID}" 2>/dev/null || true
    wait "${TOR_PID}" 2>/dev/null || true

    if [ ! -f "${DATA_DIR}/fingerprint" ]; then
        log "ERROR: tor did not generate fingerprint file within 30 seconds" >&2
        exit 1
    fi

    awk '{print $2}' "${DATA_DIR}/fingerprint" | tr -d '[:space:]'
}

log "Running as: $(id)"
log "DATA_DIR=${DATA_DIR}"
log "KEY_DIR=${KEY_DIR}"

if ! command -v tor-gencert >/dev/null 2>&1; then
    log "ERROR: tor-gencert not found in container PATH"
    exit 1
fi

if ! command -v su-exec >/dev/null 2>&1; then
    log "ERROR: su-exec not found in container PATH"
    exit 1
fi

# --- Case 1: Everything already done, just print ---
if [ -f "${KEY_DIR}/authority_identity_key" ] && \
   [ -f "${KEY_DIR}/authority_certificate" ] && \
   [ -f "${DATA_DIR}/fingerprint" ] && \
   [ -f "${DATA_DIR}/fingerprints.txt" ]; then
    log "All keys and fingerprints already exist, nothing to do."
    fix_perms
    log "=== fingerprints.txt contents ==="
    cat "${DATA_DIR}/fingerprints.txt"
    log "================================="
    exit 0
fi

# --- Case 2: Keys exist but fingerprints.txt missing ---
if [ -f "${KEY_DIR}/authority_identity_key" ] && [ -f "${KEY_DIR}/authority_certificate" ]; then
    log "Keys already exist, fetching RSA fingerprint only."
    V3IDENT="$(awk '/^fingerprint[[:space:]]+/ {print $2; exit}' "${KEY_DIR}/authority_certificate" | tr -d '[:space:]')"
    RSA_FP="$(get_rsa_fingerprint)"
    log "=== Existing Keys ==="
    log "V3 Identity: ${V3IDENT}"
    log "RSA Fingerprint: ${RSA_FP}"
    save_fingerprints "${V3IDENT}" "${RSA_FP}"
    fix_perms
    exit 0
fi

# --- Case 3: Generate everything from scratch ---
log "Generating Directory Authority keys..."
log "Name: ${DA_NAME}"
log "Address: ${DA_IP}:${DA_DIRPORT}"
echo ""

PASSPHRASE="$(tr -dc A-Za-z0-9 </dev/urandom | head -c 16)"

log "Invoking tor-gencert..."
tor-gencert \
    --create-identity-key \
    -m 12 \
    -a "${DA_IP}:${DA_DIRPORT}" \
    --passphrase-fd 0 \
    -i "${KEY_DIR}/authority_identity_key" \
    -s "${KEY_DIR}/authority_signing_key" \
    -c "${KEY_DIR}/authority_certificate" \
    <<< "${PASSPHRASE}"

log "tor-gencert exit code: $?"

log "Listing ${KEY_DIR}:"
ls -la "${KEY_DIR}"

if [ ! -f "${KEY_DIR}/authority_certificate" ]; then
    log "ERROR: authority_certificate not created"
    exit 1
fi

V3IDENT="$(awk '/^fingerprint[[:space:]]+/ {print $2; exit}' "${KEY_DIR}/authority_certificate" | tr -d '[:space:]')"
if [ -z "${V3IDENT}" ]; then
    log "ERROR: could not extract fingerprint from authority_certificate"
    log "First lines of authority_certificate:"
    sed -n '1,80p' "${KEY_DIR}/authority_certificate" || true
    exit 1
fi

# Fix perms before starting tor so it can write fingerprint file
fix_perms

RSA_FP="$(get_rsa_fingerprint)"
if [ -z "${RSA_FP}" ]; then
    log "ERROR: could not obtain RSA relay fingerprint"
    exit 1
fi

log "=== Keys Generated Successfully ==="
log "V3 Identity: ${V3IDENT}"
log "RSA Fingerprint: ${RSA_FP}"

save_fingerprints "${V3IDENT}" "${RSA_FP}"
fix_perms
