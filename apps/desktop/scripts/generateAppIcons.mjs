// Generates supersampled RGBA PNGs and a multi-resolution Windows ICO from the official Argy SVG geometry.
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { deflateSync } from "node:zlib";

const scriptDir = dirname(fileURLToPath(import.meta.url));
const iconsDir = resolve(scriptDir, "../src-tauri/icons");

const VIEWBOX_MIN_X = 2.1218343;
const VIEWBOX_MIN_Y = 2.3218222;
const VIEWBOX_WIDTH = 7.900293;
const VIEWBOX_HEIGHT = 7.9008097;

const CIRCLE_CX = 6.0719808;
const CIRCLE_CY = 6.2719686;
const CIRCLE_RADIUS = 3.9503675;

const PINK_SILHOUETTE_POLYGON = [
  [3.4101278, 10.5],
  [3.4101278, 4.7413127],
  [4.5335734, 3.2018717],
  [5.8203166, 4.7413127],
  [5.8203166, 6.1004028],
  [6.3510335, 5.3733154],
  [7.4553589, 6.6951986],
  [7.4553589, 7.7809204],
  [7.8796224, 7.2000773],
  [8.7415853, 8.2315389],
  [8.7415853, 10.5],
];

const SUPERSAMPLE_GRID = 8;
const DARK_DISC_RGB = [13, 13, 13];
const BRAND_PINK_RGB = [247, 90, 167];

function buildCrcTable() {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n += 1) {
    let c = n;
    for (let k = 0; k < 8; k += 1) {
      c = (c & 1) !== 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    }
    table[n] = c >>> 0;
  }
  return table;
}

const CRC_TABLE = buildCrcTable();

function crc32(buffer) {
  let c = 0xffffffff;
  for (const byte of buffer) {
    c = CRC_TABLE[(c ^ byte) & 0xff] ^ (c >>> 8);
  }
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const length = Buffer.alloc(4);
  length.writeUInt32BE(data.length, 0);
  const typeBuffer = Buffer.from(type, "ascii");
  const crcInput = Buffer.concat([typeBuffer, data]);
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(crcInput), 0);
  return Buffer.concat([length, typeBuffer, data, crc]);
}

function isPointInPolygon(x, y, polygon) {
  let inside = false;
  for (let i = 0, j = polygon.length - 1; i < polygon.length; j = i, i += 1) {
    const [xi, yi] = polygon[i];
    const [xj, yj] = polygon[j];
    const intersects =
      yi > y !== yj > y && x < ((xj - xi) * (y - yi)) / (yj - yi) + xi;
    if (intersects) {
      inside = !inside;
    }
  }
  return inside;
}

function sampleLogoRgba(x, y) {
  if (Math.hypot(x - CIRCLE_CX, y - CIRCLE_CY) > CIRCLE_RADIUS) {
    return null;
  }
  return isPointInPolygon(x, y, PINK_SILHOUETTE_POLYGON)
    ? BRAND_PINK_RGB
    : DARK_DISC_RGB;
}

function createArgyRgbaPng(size) {
  const raw = Buffer.alloc(size * (size * 4 + 1));
  const totalSamples = SUPERSAMPLE_GRID * SUPERSAMPLE_GRID;

  for (let y = 0; y < size; y += 1) {
    const rowOffset = y * (size * 4 + 1);
    raw[rowOffset] = 0;
    for (let x = 0; x < size; x += 1) {
      let rSum = 0;
      let gSum = 0;
      let bSum = 0;
      let hitCount = 0;

      for (let sy = 0; sy < SUPERSAMPLE_GRID; sy += 1) {
        const vy =
          VIEWBOX_MIN_Y +
          ((y + (sy + 0.5) / SUPERSAMPLE_GRID) / size) * VIEWBOX_HEIGHT;
        for (let sx = 0; sx < SUPERSAMPLE_GRID; sx += 1) {
          const vx =
            VIEWBOX_MIN_X +
            ((x + (sx + 0.5) / SUPERSAMPLE_GRID) / size) * VIEWBOX_WIDTH;
          const rgb = sampleLogoRgba(vx, vy);
          if (rgb !== null) {
            rSum += rgb[0];
            gSum += rgb[1];
            bSum += rgb[2];
            hitCount += 1;
          }
        }
      }

      const px = rowOffset + 1 + x * 4;
      if (hitCount === 0) {
        raw[px] = 0;
        raw[px + 1] = 0;
        raw[px + 2] = 0;
        raw[px + 3] = 0;
      } else {
        raw[px] = Math.round(rSum / hitCount);
        raw[px + 1] = Math.round(gSum / hitCount);
        raw[px + 2] = Math.round(bSum / hitCount);
        raw[px + 3] = Math.round((hitCount / totalSamples) * 255);
      }
    }
  }

  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0);
  ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8;
  ihdr[9] = 6; // RGBA color type required by tauri-build

  const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  return Buffer.concat([
    signature,
    pngChunk("IHDR", ihdr),
    pngChunk("IDAT", deflateSync(raw)),
    pngChunk("IEND", Buffer.alloc(0)),
  ]);
}

function createIcoFromPngEntries(entries) {
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(entries.length, 4);

  const directory = Buffer.alloc(16 * entries.length);
  let offset = 6 + directory.length;

  for (let i = 0; i < entries.length; i += 1) {
    const { size, png } = entries[i];
    const base = i * 16;
    directory[base] = size >= 256 ? 0 : size;
    directory[base + 1] = size >= 256 ? 0 : size;
    directory[base + 2] = 0;
    directory[base + 3] = 0;
    directory.writeUInt16LE(1, base + 4);
    directory.writeUInt16LE(32, base + 6);
    directory.writeUInt32LE(png.length, base + 8);
    directory.writeUInt32LE(offset, base + 12);
    offset += png.length;
  }

  return Buffer.concat([
    header,
    directory,
    ...entries.map((entry) => entry.png),
  ]);
}

mkdirSync(iconsDir, { recursive: true });
const png32 = createArgyRgbaPng(32);
const png48 = createArgyRgbaPng(48);
const png128 = createArgyRgbaPng(128);
const png256 = createArgyRgbaPng(256);

writeFileSync(join(iconsDir, "32x32.png"), png32);
writeFileSync(join(iconsDir, "128x128.png"), png128);
writeFileSync(join(iconsDir, "128x128@2x.png"), png256);
writeFileSync(
  join(iconsDir, "icon.ico"),
  createIcoFromPngEntries([
    { size: 32, png: png32 },
    { size: 48, png: png48 },
    { size: 128, png: png128 },
    { size: 256, png: png256 },
  ]),
);
