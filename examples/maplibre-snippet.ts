/**
 * Minimal MapLibre GL JS + PMTiles integration for Greater Moscow (`moscow.pmtiles`).
 * Dependencies: `npm install maplibre-gl pmtiles`
 */
import maplibregl from 'maplibre-gl';
import 'maplibre-gl/dist/maplibre-gl.css';
import { Protocol } from 'pmtiles';

export function createMoscowMap(container: HTMLElement | string, tilesOrigin: string) {
  const protocol = new Protocol();
  maplibregl.addProtocol('pmtiles', protocol.tile);

  const base = tilesOrigin.replace(/\/+$/, '');

  const map = new maplibregl.Map({
    container,
    center: [37.6173, 55.7558],
    zoom: 12,
    maxBounds: [
      [35.2, 54.4],
      [40.0, 57.0],
    ],
    attributionControl: { compact: true },
    style: {
      version: 8,
      sources: {
        openmaptiles: {
          type: 'vector',
          url: `pmtiles://${base}/tiles/moscow.pmtiles`,
          attribution: '© <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors',
        },
      },
      glyphs: `${base}/tiles/fonts/{fontstack}/{range}.pbf`,
      sprite: `${base}/tiles/sprites/ofm_f384/ofm`,
      layers: [
        { id: 'background', type: 'background', paint: { 'background-color': '#f4f3ef' } },
        { id: 'water', type: 'fill', source: 'openmaptiles', 'source-layer': 'water', paint: { 'fill-color': '#cadff2' } },
        { id: 'park', type: 'fill', source: 'openmaptiles', 'source-layer': 'park', paint: { 'fill-color': '#d8ebd2' } },
        { id: 'building', type: 'fill', source: 'openmaptiles', 'source-layer': 'building', paint: { 'fill-color': '#e7e4dc' } },
        { id: 'roads', type: 'line', source: 'openmaptiles', 'source-layer': 'transportation', paint: { 'line-color': '#ffffff', 'line-width': 1.5 } },
      ],
    },
  });

  return {
    map,
    destroy: () => {
      map.remove();
      maplibregl.removeProtocol('pmtiles');
    },
  };
}
