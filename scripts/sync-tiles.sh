#!/usr/bin/env bash
# Atomic, SHA-256-verified sync of moscow.pmtiles from GitHub Releases.
# Skips the 560+ MB download completely if local meta.json already matches remote sha256.
#
# Usage:
#   TILES_DIR=/srv/hype/tiles ./sync-tiles.sh
#   FORCE_DOWNLOAD=1 TILES_DIR=/srv/hype/tiles ./sync-tiles.sh
set -euo pipefail

REPO="${REPO:-Hype-App-Team/moscow-tiles}"
RELEASE_BASE="${RELEASE_BASE:-https://github.com/${REPO}/releases/latest/download}"
TILES_DIR="${TILES_DIR:-/srv/hype/tiles}"
FORCE_DOWNLOAD="${FORCE_DOWNLOAD:-0}"
CURL_CONNECT_TO="${CURL_CONNECT_TO:-}"
CURL_EXTRA=()
[ -n "${CURL_CONNECT_TO}" ] && CURL_EXTRA+=(--connect-to "${CURL_CONNECT_TO}")

mkdir -p "${TILES_DIR}"
TMP_DIR="$(mktemp -d "${TILES_DIR}/.sync.XXXXXX")"
trap 'rm -rf "${TMP_DIR}"' EXIT

echo "[moscow-tiles] Checking latest release metadata from ${RELEASE_BASE}/meta.json..."
curl -fsSL "${CURL_EXTRA[@]}" --retry 3 --retry-delay 3 --connect-timeout 10 --max-time 30 \
  "${RELEASE_BASE}/meta.json" -o "${TMP_DIR}/meta.json"

REMOTE_SHA="$(sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([0-9a-fA-F]\{64\}\)".*/\1/p' "${TMP_DIR}/meta.json" | head -n 1)"
[ -n "${REMOTE_SHA}" ] || { echo "Failed to parse sha256 from remote meta.json" >&2; exit 1; }

LOCAL_SHA=""
if [ -f "${TILES_DIR}/meta.json" ] && [ -f "${TILES_DIR}/moscow.pmtiles" ]; then
  LOCAL_SHA="$(sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([0-9a-fA-F]\{64\}\)".*/\1/p' "${TILES_DIR}/meta.json" | head -n 1 || true)"
fi

if [ "${FORCE_DOWNLOAD}" != "1" ] && [ -n "${LOCAL_SHA}" ] && [ "${LOCAL_SHA}" = "${REMOTE_SHA}" ]; then
  echo "[moscow-tiles] Already up to date (sha256=${LOCAL_SHA:0:16}...), nothing to download."
  exit 0
fi

echo "[moscow-tiles] Downloading moscow.pmtiles (target sha256=${REMOTE_SHA:0:16}...)..."
curl -fSL "${CURL_EXTRA[@]}" --retry 4 --retry-delay 5 --connect-timeout 15 --max-time 900 \
  "${RELEASE_BASE}/moscow.pmtiles" -o "${TMP_DIR}/moscow.pmtiles"

MAGIC="$(head -c 7 "${TMP_DIR}/moscow.pmtiles" | tr -d '\0')"
[ "${MAGIC}" = "PMTiles" ] || { echo "Downloaded file is not a valid PMTiles archive (magic=${MAGIC})" >&2; exit 1; }

ACTUAL_SHA="$( (sha256sum "${TMP_DIR}/moscow.pmtiles" 2>/dev/null || shasum -a 256 "${TMP_DIR}/moscow.pmtiles") | awk '{print $1}' )"
if [ "${ACTUAL_SHA}" != "${REMOTE_SHA}" ]; then
  echo "SHA-256 mismatch! expected=${REMOTE_SHA} actual=${ACTUAL_SHA}" >&2
  exit 1
fi

chmod 0644 "${TMP_DIR}/moscow.pmtiles" "${TMP_DIR}/meta.json"
mv -f "${TMP_DIR}/moscow.pmtiles" "${TILES_DIR}/moscow.pmtiles"
mv -f "${TMP_DIR}/meta.json" "${TILES_DIR}/meta.json"

SIZE_MB="$(( $(wc -c < "${TILES_DIR}/moscow.pmtiles") / 1048576 ))"
echo "✓ [moscow-tiles] Updated ${TILES_DIR}/moscow.pmtiles (${SIZE_MB} MB, sha256=${ACTUAL_SHA:0:16}...)"
