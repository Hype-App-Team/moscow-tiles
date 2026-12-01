#!/usr/bin/env bash
# Reproducible OpenMapTiles v3 PMTiles build for Greater Moscow & Central Russia.
# Usage: BOUNDS="35.2,54.4,40.0,57.0" MAXZOOM=15 JAVA_XMX="8g" ./scripts/build.sh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-${ROOT_DIR}/work}"
SOURCES_DIR="${SOURCES_DIR:-${ROOT_DIR}/sources}"
DIST_DIR="${DIST_DIR:-${ROOT_DIR}/dist}"

BOUNDS="${BOUNDS:-35.2,54.4,40.0,57.0}"
MAXZOOM="${MAXZOOM:-15}"
JAVA_XMX="${JAVA_XMX:-8g}"
PLANETILER_IMAGE="${PLANETILER_IMAGE:-ghcr.io/onthegomap/planetiler:latest}"
PBF_URL="${PBF_URL:-https://download.geofabrik.de/russia/central-fed-district-latest.osm.pbf}"
MIN_SIZE_BYTES="${MIN_SIZE_BYTES:-100000000}"   # 100 MB sanity floor
MAX_SIZE_BYTES="${MAX_SIZE_BYTES:-1500000000}"  # 1.5 GB sanity ceiling

mkdir -p "${WORK_DIR}" "${SOURCES_DIR}" "${DIST_DIR}"

PBF_FILE="${WORK_DIR}/central-fed-district-latest.osm.pbf"
CLIPPED_PBF="${WORK_DIR}/moscow-region.osm.pbf"
OUT_PMTILES="${DIST_DIR}/moscow.pmtiles"

echo "[1/4] Downloading Geofabrik OSM extract: ${PBF_URL}"
if [ -f "${PBF_FILE}" ]; then
  curl -fSL --retry 3 --retry-delay 5 -z "${PBF_FILE}" "${PBF_URL}" -o "${PBF_FILE}"
else
  curl -fSL --retry 3 --retry-delay 5 "${PBF_URL}" -o "${PBF_FILE}"
fi

OSM_MTIME="$(date -u -r "${PBF_FILE}" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || date -u +"%Y-%m-%dT%H:%M:%SZ")"

echo "[2/4] Clipping Greater Moscow & Central Russia (${BOUNDS}) with osmium..."
rm -f "${CLIPPED_PBF}"
osmium extract -b "${BOUNDS}" --strategy=complete_ways -O \
  -o "${CLIPPED_PBF}" \
  "${PBF_FILE}"

# Free source PBF in space-constrained CI runners if requested
if [ "${CLEAN_SOURCE_PBF:-0}" = "1" ]; then
  rm -f "${PBF_FILE}"
fi

echo "[3/4] Compiling OpenMapTiles v3 (z0-z${MAXZOOM}) with Planetiler (-Xmx${JAVA_XMX})..."
rm -rf "${WORK_DIR}/tmp" "${OUT_PMTILES}"
mkdir -p "${WORK_DIR}/tmp"

docker run --rm \
  -u "$(id -u):$(id -g)" \
  -e "JAVA_TOOL_OPTIONS=-Xmx${JAVA_XMX}" \
  -v "${WORK_DIR}:/work" \
  -v "${SOURCES_DIR}:/data" \
  -v "${DIST_DIR}:/dist" \
  "${PLANETILER_IMAGE}" \
  --osm-path=/work/moscow-region.osm.pbf \
  --download-dir=/data/sources \
  --tmpdir=/work/tmp \
  --bounds="${BOUNDS}" \
  --maxzoom="${MAXZOOM}" \
  --download \
  --download-threads=4 \
  --download-chunk-size-mb=100 \
  --output=/dist/moscow.pmtiles \
  --force

rm -rf "${WORK_DIR}/tmp"

echo "[4/4] Verifying archive integrity & writing metadata..."
MAGIC="$(head -c 7 "${OUT_PMTILES}" | tr -d '\0')"
[ "${MAGIC}" = "PMTiles" ] || { echo "Invalid PMTiles magic header: ${MAGIC}" >&2; exit 1; }

SIZE_BYTES="$(wc -c < "${OUT_PMTILES}" | tr -d ' ')"
if [ "${SIZE_BYTES}" -lt "${MIN_SIZE_BYTES}" ] || [ "${SIZE_BYTES}" -gt "${MAX_SIZE_BYTES}" ]; then
  echo "Unexpected PMTiles size: ${SIZE_BYTES} bytes (expected ${MIN_SIZE_BYTES}..${MAX_SIZE_BYTES})" >&2
  exit 1
fi

if command -v pmtiles >/dev/null 2>&1; then
  pmtiles verify "${OUT_PMTILES}"
  pmtiles show "${OUT_PMTILES}" | head -n 25
fi

SHA256="$( (sha256sum "${OUT_PMTILES}" 2>/dev/null || shasum -a 256 "${OUT_PMTILES}") | awk '{print $1}' )"
BUILT_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

cat > "${DIST_DIR}/meta.json" <<JSON
{
  "file": "moscow.pmtiles",
  "schema": "openmaptiles-v3",
  "bounds": "${BOUNDS}",
  "maxzoom": ${MAXZOOM},
  "size_bytes": ${SIZE_BYTES},
  "sha256": "${SHA256}",
  "built_at": "${BUILT_AT}",
  "osm_source_mtime": "${OSM_MTIME}",
  "attribution": "© OpenMapTiles © OpenStreetMap contributors (ODbL)",
  "source_repo": "https://github.com/Hype-App-Team/moscow-tiles"
}
JSON

printf '%s  moscow.pmtiles\n' "${SHA256}" > "${DIST_DIR}/SHA256SUMS"
echo "✓ Build verified: ${OUT_PMTILES} (${SIZE_BYTES} bytes, sha256=${SHA256:0:16}...)"
