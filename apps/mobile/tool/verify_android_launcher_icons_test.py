"""Verifies generated Android launcher PNGs, adaptive icon XMLs, and splash resources."""

from __future__ import annotations

from pathlib import Path
import struct
import unittest
import xml.etree.ElementTree as ET
import zlib

from generate_android_launcher_icons import ANDROID_MIPMAP_SIZES

ANDROID_NS = "{http://schemas.android.com/apk/res/android}"
MOBILE_ROOT = Path(__file__).resolve().parent.parent
RES_DIR = MOBILE_ROOT / "android" / "app" / "src" / "main" / "res"


def _read_png_rgba(path: Path) -> tuple[int, int, bytes]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise AssertionError(f"Invalid PNG signature in {path}")
    pos = 8
    width = 0
    height = 0
    idat_parts: list[bytes] = []
    while pos < len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        chunk_type = data[pos + 4 : pos + 8]
        chunk_data = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if chunk_type == b"IHDR":
            width, height, bit_depth, color_type, *_ = struct.unpack(
                ">IIBBBBB", chunk_data
            )
            if bit_depth != 8 or color_type != 6:
                raise AssertionError(
                    f"Expected 8-bit RGBA in {path}, got depth={bit_depth} type={color_type}"
                )
        elif chunk_type == b"IDAT":
            idat_parts.append(chunk_data)
        elif chunk_type == b"IEND":
            break
    raw = zlib.decompress(b"".join(idat_parts))
    stride = width * 4 + 1
    rgba = bytearray()
    for row in range(height):
        start = row * stride
        if raw[start] != 0:
            raise AssertionError(f"Unexpected PNG filter {raw[start]} in {path}")
        rgba.extend(raw[start + 1 : start + stride])
    return width, height, bytes(rgba)


def _pixel_at(rgba: bytes, width: int, x: int, y: int) -> tuple[int, int, int, int]:
    idx = (y * width + x) * 4
    return (rgba[idx], rgba[idx + 1], rgba[idx + 2], rgba[idx + 3])


class AndroidLauncherIconsTest(unittest.TestCase):
    """Checks all Android launcher mipmap PNGs and XML vector assets."""

    def test_mipmap_pngs_match_expected_sizes_and_colors(self) -> None:
        for folder, expected_size in ANDROID_MIPMAP_SIZES.items():
            png_path = RES_DIR / folder / "ic_launcher.png"
            self.assertTrue(png_path.is_file(), f"Missing {png_path}")
            width, height, rgba = _read_png_rgba(png_path)
            self.assertEqual((width, height), (expected_size, expected_size))

            self.assertEqual(_pixel_at(rgba, width, 0, 0)[3], 0)
            upper_disc = _pixel_at(rgba, width, width // 2, round(height * 0.14))
            self.assertEqual(upper_disc, (13, 13, 13, 255))
            lower_pink = _pixel_at(rgba, width, width // 2, round(height * 0.72))
            self.assertEqual(lower_pink, (247, 90, 167, 255))

    def test_adaptive_icon_xml_references_background_foreground_and_monochrome(
        self,
    ) -> None:
        adaptive_path = RES_DIR / "mipmap-anydpi-v26" / "ic_launcher.xml"
        root = ET.fromstring(adaptive_path.read_text(encoding="utf-8"))
        self.assertEqual(root.tag, "adaptive-icon")

        children = {child.tag: child.attrib.get(f"{ANDROID_NS}drawable") for child in root}
        self.assertEqual(children.get("background"), "@color/argy_background")
        self.assertEqual(children.get("foreground"), "@drawable/ic_launcher_foreground")
        self.assertEqual(children.get("monochrome"), "@drawable/ic_launcher_monochrome")

    def test_vector_drawables_and_launch_backgrounds_parse_cleanly(self) -> None:
        fg_root = ET.fromstring(
            (RES_DIR / "drawable" / "ic_launcher_foreground.xml").read_text(
                encoding="utf-8"
            )
        )
        self.assertEqual(fg_root.tag, "vector")
        fg_paths = fg_root.findall("path")
        self.assertEqual(len(fg_paths), 1)
        self.assertEqual(fg_paths[0].attrib.get(f"{ANDROID_NS}fillColor"), "#F75AA7")

        mono_root = ET.fromstring(
            (RES_DIR / "drawable" / "ic_launcher_monochrome.xml").read_text(
                encoding="utf-8"
            )
        )
        self.assertEqual(mono_root.tag, "vector")
        mono_paths = mono_root.findall("path")
        self.assertEqual(len(mono_paths), 1)
        self.assertEqual(mono_paths[0].attrib.get(f"{ANDROID_NS}fillColor"), "#FFFFFF")

        splash_logo = ET.fromstring(
            (RES_DIR / "drawable" / "ic_argy_logo.xml").read_text(encoding="utf-8")
        )
        self.assertEqual(splash_logo.tag, "vector")
        splash_fills = [
            node.attrib.get(f"{ANDROID_NS}fillColor")
            for node in splash_logo.findall("path")
        ]
        self.assertEqual(splash_fills, ["#0D0D0D", "#F75AA7"])

        for folder in ("drawable", "drawable-v21"):
            launch_root = ET.fromstring(
                (RES_DIR / folder / "launch_background.xml").read_text(
                    encoding="utf-8"
                )
            )
            drawables = [
                item.attrib.get(f"{ANDROID_NS}drawable")
                for item in launch_root.findall("item")
            ]
            self.assertIn("@color/argy_background", drawables)
            self.assertIn("@drawable/ic_argy_logo", drawables)


if __name__ == "__main__":
    unittest.main()
