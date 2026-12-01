# Moscow Vector Tiles (`moscow.pmtiles`)

[![Monthly PMTiles Build](https://github.com/Hype-App-Team/moscow-tiles/actions/workflows/build-tiles.yml/badge.svg)](https://github.com/Hype-App-Team/moscow-tiles/actions/workflows/build-tiles.yml)
[![Latest Release](https://img.shields.io/github/v/release/Hype-App-Team/moscow-tiles?label=latest%20build&color=2563eb)](https://github.com/Hype-App-Team/moscow-tiles/releases/latest)
[![Schema](https://img.shields.io/badge/schema-OpenMapTiles%20v3-10b981)](#specifications)
[![License: MIT / ODbL](https://img.shields.io/badge/license-MIT%20%2F%20ODbL-f59e0b)](./LICENSE)

**Self-hosted OpenMapTiles v3 vector basemap of Greater Moscow & Central Russia in a single `.pmtiles` file — zero API keys, zero tile-server backend, automated monthly builds.**

> Built & maintained by **[Где хайп? (gdehype.ru)](https://gdehype.ru)** — an interactive live map of Moscow's trending spots, openings, and events inside Telegram (**[@where_is_hype_bot](https://t.me/where_is_hype_bot)**).
>
> *Готовая самохостящаяся векторная подложка Москвы и Подмосковья (OpenMapTiles v3 / PMTiles) одним файлом без платных API-ключей Яндекса/Google и без отдельного тайл-сервера — с автоматической ежемесячной пересборкой и проверкой SHA-256.*

---

## Why PMTiles?

Serving a fast, smooth 60 fps vector map of Moscow usually forces a painful trade-off: pay per-tile bills to commercial map APIs, or maintain a heavy PostGIS + Tegola/Martin tile stack.

With **[PMTiles](https://docs.protomaps.com/pmtiles/)** + **[MapLibre GL JS](https://maplibre.org/)**:
- **Single static file (`moscow.pmtiles`)** served directly by Nginx, Caddy, or any S3/CDN supporting HTTP `Range` requests.
- **Zero backend runtime** — no tile database, no Node/Go tile server, predictable sub-50 ms edge latency.
- **Standard OpenMapTiles v3 schema** — drop-in compatible with OpenFreeMap, Liberty, Positron, Bright, Dark Matter, and custom MapLibre styles.
- **Automated monthly rebuilds** from fresh OpenStreetMap data via [Geofabrik](https://download.geofabrik.de/russia/central-fed-district.html) + [Osmium](https://osmcode.org/osmium-tool/) + [Planetiler](https://github.com/onthegomap/planetiler), verified with `pmtiles verify` and `SHA256SUMS`.

```mermaid
flowchart LR
    OSM["Geofabrik OSM PBF<br/>Central Fed District"] --> Osmium["osmium extract<br/>35.2,54.4,40.0,57.0"]
    Osmium --> Planetiler["Planetiler z0–z15<br/>OpenMapTiles v3"]
    Planetiler --> Verify["pmtiles verify +<br/>SHA256SUMS + meta.json"]
    Verify --> Release["GitHub Release<br/>(Monthly / Latest)"]
    Release -->|"sync-tiles.sh<br/>(SHA-256 + atomic mv)"| Edge["Your Nginx / Caddy<br/>/tiles/moscow.pmtiles"]
    Edge -->|"HTTP Range"| Client["MapLibre GL JS"]
```

---

## Specifications

| Parameter | Value |
|---|---|
| **Region** | Greater Moscow, Moscow Oblast & surrounding Central Russia |
| **Bounding Box (`W,S,E,N`)** | `35.2, 54.4, 40.0, 57.0` |
| **Schema** | `openmaptiles-v3` (Planetiler) |
| **Zoom Levels** | `z0` – `z15` |
| **Format** | Single-file `PMTiles v3` (~550–600 MB) |
| **Update Cadence** | Monthly (1st of each month, `03:00 UTC`) + manual dispatch |
| **Release Artifacts** | `moscow.pmtiles`, `meta.json`, `SHA256SUMS` |

> **Important:** Please **download and self-host** `moscow.pmtiles` on your own server/CDN. Do **not** hotlink GitHub Releases URLs directly from browser clients (GitHub Releases is for distribution, not browser tile CDN traffic).

---

## Quick Start

### 1. Download & verify the latest build

```bash
# Atomic download + SHA-256 verification (skips download if already up to date)
curl -fsSL https://raw.githubusercontent.com/Hype-App-Team/moscow-tiles/main/scripts/sync-tiles.sh \
  | TILES_DIR=/srv/tiles bash
```

Or pull manually from the [latest release](https://github.com/Hype-App-Team/moscow-tiles/releases/latest):

```bash
curl -fSLO https://github.com/Hype-App-Team/moscow-tiles/releases/latest/download/moscow.pmtiles
curl -fSLO https://github.com/Hype-App-Team/moscow-tiles/releases/latest/download/meta.json
curl -fSLO https://github.com/Hype-App-Team/moscow-tiles/releases/latest/download/SHA256SUMS
sha256sum -c SHA256SUMS
```

### 2. Serve with Nginx or Caddy

Drop-in production configs with proper `Range` handling, `gzip off` for `.pmtiles` (already compressed internally — never double-compress!), and long-lived cache headers:

- **Caddy:** [`examples/Caddyfile`](./examples/Caddyfile)
- **Nginx:** [`examples/nginx.conf`](./examples/nginx.conf)

### 3. Connect in MapLibre GL JS

See [`examples/maplibre-snippet.ts`](./examples/maplibre-snippet.ts) for a complete `pmtiles` + `maplibre-gl` setup:

```ts
import maplibregl from 'maplibre-gl';
import { Protocol } from 'pmtiles';

const protocol = new Protocol();
maplibregl.addProtocol('pmtiles', protocol.tile);

const map = new maplibregl.Map({
  container: 'map',
  center: [37.6173, 55.7558],
  zoom: 12,
  style: {
    version: 8,
    sources: {
      openmaptiles: {
        type: 'vector',
        url: 'pmtiles://https://your-domain.example/tiles/moscow.pmtiles',
      },
    },
    glyphs: 'https://your-domain.example/tiles/fonts/{fontstack}/{range}.pbf',
    sprite: 'https://your-domain.example/tiles/sprites/ofm_f384/ofm',
    layers: [/* OpenMapTiles v3 layers */],
  },
});
```

### 4. Auto-update on your server (systemd timer)

Install [`scripts/sync-tiles.sh`](./scripts/sync-tiles.sh) once and run it monthly via cron or `systemd`:

```bash
sudo install -m 0755 scripts/sync-tiles.sh /usr/local/bin/sync-moscow-tiles.sh
# Checks meta.json first (~250 bytes); downloads only if SHA-256 changed, swaps atomically.
sudo TILES_DIR=/srv/tiles /usr/local/bin/sync-moscow-tiles.sh
```

---

## Build Locally (Custom Bbox / Zoom)

Requirements: `docker`, `osmium-tool`, `curl`, `sha256sum` (and optional `pmtiles` CLI for verification).

```bash
BOUNDS="35.2,54.4,40.0,57.0" MAXZOOM=15 JAVA_XMX="6g" ./scripts/build.sh
```

Output lands in `./dist/`: `moscow.pmtiles`, `meta.json`, and `SHA256SUMS`.

---

## Attribution & License

- **Build scripts, workflow & examples:** [MIT License](./LICENSE).
- **Map Data:** `© OpenStreetMap contributors`, available under the [Open Database License (ODbL)](https://www.openstreetmap.org/copyright). Make sure your map UI displays OpenStreetMap attribution when rendering these tiles.
- **Basemap compiler:** [Planetiler](https://github.com/onthegomap/planetiler) (Apache 2.0) & [OpenMapTiles](https://openmaptiles.org/) schema.

---

<p align="center">
  If this saved you hours of tile-server ops, leave a ⭐ on the repo!<br/>
  Explore Moscow's live spots map on <a href="https://gdehype.ru"><b>gdehype.ru</b></a> or in Telegram <a href="https://t.me/where_is_hype_bot"><b>@where_is_hype_bot</b></a>.
</p>
