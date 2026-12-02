"""Generates Android mipmap launcher PNGs from the official Argy SVG geometry."""

from __future__ import annotations

import math
from pathlib import Path
import struct
import zlib

VIEWBOX_MIN_X = 2.1218343
VIEWBOX_MIN_Y = 2.3218222
VIEWBOX_WIDTH = 7.900293
VIEWBOX_HEIGHT = 7.9008097

CIRCLE_CX = 6.0719808
CIRCLE_CY = 6.2719686
CIRCLE_RADIUS = 3.9503675

PINK_SILHOUETTE_POLYGON: tuple[tuple[float, float], ...] = (
    (3.4101278, 10.5),
    (3.4101278, 4.7413127),
    (4.5335734, 3.2018717),
    (5.8203166, 4.7413127),
    (5.8203166, 6.1004028),
    (6.3510335, 5.3733154),
    (7.4553589, 6.6951986),
    (7.4553589, 7.7809204),
    (7.8796224, 7.2000773),
    (8.7415853, 8.2315389),
    (8.7415853, 10.5),
)

SUPERSAMPLE_GRID = 8
DARK_DISC_RGB = (13, 13, 13)
BRAND_PINK_RGB = (247, 90, 167)

ANDROID_MIPMAP_SIZES: dict[str, int] = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}


def is_point_in_polygon(
    x: float,
    y: float,
    polygon: tuple[tuple[float, float], ...],
) -> bool:
    """Ray-casting point-in-polygon check."""
    inside = False
    n = len(polygon)
    j = n - 1
    for i in range(n):
        xi, yi = polygon[i]
        xj, yj = polygon[j]
        if (yi > y) != (yj > y) and x < ((xj - xi) * (y - yi)) / (yj - yi) + xi:
            inside = not inside
        j = i
    return inside


def sample_logo_rgb(x: float, y: float) -> tuple[int, int, int] | None:
    """Returns RGB at viewBox coordinates (x, y) or None outside the disc."""
    if math.hypot(x - CIRCLE_CX, y - CIRCLE_CY) > CIRCLE_RADIUS:
        return None
    if is_point_in_polygon(x, y, PINK_SILHOUETTE_POLYGON):
        return BRAND_PINK_RGB
    return DARK_DISC_RGB


def _png_chunk(chunk_type: bytes, data: bytes) -> bytes:
    crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
    return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)


def render_argy_rgba_png(size: int) -> bytes:
    """Renders an 8-bit RGBA PNG of the Argy circular logo at size x size."""
    total_samples = SUPERSAMPLE_GRID * SUPERSAMPLE_GRID
    rows = bytearray()

    for y in range(size):
        rows.append(0)
        for x in range(size):
            r_sum = 0
            g_sum = 0
            b_sum = 0
            hits = 0
            for sy in range(SUPERSAMPLE_GRID):
                vy = VIEWBOX_MIN_Y + (
                    (y + (sy + 0.5) / SUPERSAMPLE_GRID) / size
                ) * VIEWBOX_HEIGHT
                for sx in range(SUPERSAMPLE_GRID):
                    vx = VIEWBOX_MIN_X + (
                        (x + (sx + 0.5) / SUPERSAMPLE_GRID) / size
                    ) * VIEWBOX_WIDTH
                    rgb = sample_logo_rgb(vx, vy)
                    if rgb is not None:
                        r_sum += rgb[0]
                        g_sum += rgb[1]
                        b_sum += rgb[2]
                        hits += 1
            if hits == 0:
                rows.extend((0, 0, 0, 0))
            else:
                rows.extend((
                    round(r_sum / hits),
                    round(g_sum / hits),
                    round(b_sum / hits),
                    round((hits / total_samples) * 255),
                ))

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return b"".join((
        b"\x89PNG\r\n\x1a\n",
        _png_chunk(b"IHDR", ihdr),
        _png_chunk(b"IDAT", zlib.compress(bytes(rows), level=9)),
        _png_chunk(b"IEND", b""),
    ))


def generate_android_icons(res_dir: Path) -> None:
    """Writes ic_launcher.png into all standard Android mipmap densities."""
    for folder, size in ANDROID_MIPMAP_SIZES.items():
        target_dir = res_dir / folder
        target_dir.mkdir(parents=True, exist_ok=True)
        (target_dir / "ic_launcher.png").write_bytes(render_argy_rgba_png(size))


def main() -> None:
    mobile_root = Path(__file__).resolve().parent.parent
    res_dir = mobile_root / "android" / "app" / "src" / "main" / "res"
    generate_android_icons(res_dir)


if __name__ == "__main__":
    main()
