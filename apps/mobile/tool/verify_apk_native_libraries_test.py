"""Testa a verificação com APKs sintéticos, um defeito por vez."""

import contextlib
import io
import pathlib
import stat
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))

import verify_apk_native_libraries as verifier  # noqa: E402

PACKAGES = ['python', 'ffmpeg']
ABIS = ['arm64-v8a', 'armeabi-v7a']


def build_elf(abi, needed=()):
    """ELF mínimo com um PT_LOAD e uma seção dinâmica com os DT_NEEDED."""
    elf_class, machine = verifier.ABI_ELF_TARGETS[abi]
    is_64_bit = elf_class == 2
    header_size, program_size = (64, 56) if is_64_bit else (52, 32)
    entry_format = '<qQ' if is_64_bit else '<iI'
    strings, offsets = b'\0', []
    for name in needed:
        offsets.append(len(strings))
        strings += name.encode() + b'\0'
    strings_at = header_size + 2 * program_size
    dynamic_at = strings_at + len(strings)
    entries = [(1, offset) for offset in offsets] + [(5, strings_at), (0, 0)]
    dynamic = b''.join(struct.pack(entry_format, *entry) for entry in entries)
    total = dynamic_at + len(dynamic)
    header = bytearray(header_size)
    header[:6] = b'\x7fELF' + bytes([elf_class, 1])
    struct.pack_into('<H', header, 18, machine)
    if is_64_bit:
        struct.pack_into('<Q', header, 32, header_size)
        struct.pack_into('<HH', header, 54, program_size, 2)
        program = (struct.pack('<IIQQQQQQ', 1, 0, 0, 0, 0, total, total, 0)
                   + struct.pack('<IIQQQQQQ', 2, 0, dynamic_at, dynamic_at, 0,
                                 len(dynamic), len(dynamic), 0))
    else:
        struct.pack_into('<I', header, 28, header_size)
        struct.pack_into('<HH', header, 42, program_size, 2)
        program = (struct.pack('<IIIIIIII', 1, 0, 0, 0, total, total, 0, 0)
                   + struct.pack('<IIIIIIII', 2, dynamic_at, dynamic_at, 0,
                                 len(dynamic), len(dynamic), 0, 0))
    return bytes(header) + program + strings + dynamic


def build_zip(files, links=None):
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, 'w') as archive:
        for name, content in files.items():
            archive.writestr(name, content)
        for name, destination in (links or {}).items():
            info = zipfile.ZipInfo(name)
            info.create_system = 3
            info.external_attr = (stat.S_IFLNK | 0o777) << 16
            archive.writestr(info, destination)
    return buffer.getvalue()


class ApkFixture:
    """APK saudável; cada teste altera um ponto antes de verificar."""

    def __init__(self):
        self.native, self.python, self.ffmpeg, self.links = {}, {}, {}, {}
        for abi in ABIS:
            self.native[abi] = {
                name: build_elf(abi, ['libavcodec.so', 'libc.so'])
                for name in verifier.EXECUTABLES}
            self.ffmpeg[abi] = {'usr/lib/libavcodec.so': build_elf(abi, ['libexpat.so.1'])}
            self.python[abi] = {'usr/lib/libexpat.so.1.9': build_elf(abi, ['libm.so'])}
            self.links[abi] = {'usr/lib/libexpat.so.1': 'libexpat.so.1.9'}

    def verify(self, packages=PACKAGES):
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory, 'app.apk')
            with zipfile.ZipFile(path, 'w') as apk:
                for abi, files in self.native.items():
                    for name, content in files.items():
                        apk.writestr(f'lib/{abi}/{name}', content)
                    if abi in self.python:
                        apk.writestr(f'lib/{abi}/libpython.zip.so',
                                     build_zip(self.python[abi], self.links[abi]))
                    if abi in self.ffmpeg:
                        apk.writestr(f'lib/{abi}/libffmpeg.zip.so', build_zip(self.ffmpeg[abi]))
            with contextlib.redirect_stdout(io.StringIO()):
                return verifier.verify_apk(path, packages, ABIS)


class VerifyApkTest(unittest.TestCase):
    def setUp(self):
        self.apk = ApkFixture()

    def assert_fails_with(self, fragment, failures):
        self.assertTrue(any(fragment in line for line in failures), failures)

    def test_healthy_apk_passes_in_32_and_64_bits(self):
        self.assertEqual(self.apk.verify(), [])

    def test_searching_only_ffmpeg_package_fails(self):
        self.assert_fails_with('não carrega libexpat.so.1', self.apk.verify(['ffmpeg']))

    def test_library_only_in_native_directory_does_not_count(self):
        library = self.apk.python['arm64-v8a'].pop('usr/lib/libexpat.so.1.9')
        self.apk.links['arm64-v8a'].clear()
        self.apk.native['arm64-v8a']['libexpat.so.1'] = library

        self.assert_fails_with('arm64-v8a: libffmpeg.so não carrega libexpat.so.1',
                               self.apk.verify())

    def test_library_in_subdirectory_does_not_count(self):
        files = self.apk.python['arm64-v8a']
        files['usr/lib/sub/libexpat.so.1'] = files.pop('usr/lib/libexpat.so.1.9')
        self.apk.links['arm64-v8a'].clear()

        self.assert_fails_with('não carrega libexpat.so.1', self.apk.verify())

    def test_abi_without_ffmpeg_executable_fails(self):
        del self.apk.native['arm64-v8a']['libffmpeg.so']

        self.assert_fails_with('arm64-v8a: libffmpeg.so ausente', self.apk.verify())

    def test_missing_ffprobe_has_its_own_message(self):
        del self.apk.native['armeabi-v7a']['libffprobe.so']

        self.assert_fails_with('armeabi-v7a: libffprobe.so ausente', self.apk.verify())

    def test_abi_present_without_any_tool_fails(self):
        self.apk.native['x86_64'] = {'libflutter.so': build_elf('x86_64')}

        self.assert_fails_with('x86_64: pacote python ausente', self.apk.verify())

    def test_required_abi_missing_entirely_fails(self):
        del self.apk.native['armeabi-v7a']

        self.assert_fails_with('armeabi-v7a: pacote python ausente', self.apk.verify())

    def test_dangling_or_outside_link_fails(self):
        for destination in ('/does/not/exist/libexpat.so.1.9', 'ausente.so',
                            '../libexpat.so.1.9', 'libexpat.so.1'):
            self.apk.links['arm64-v8a']['usr/lib/libexpat.so.1'] = destination

            self.assert_fails_with('não carrega libexpat.so.1', self.apk.verify())

    def test_plain_text_in_place_of_a_library_fails(self):
        self.apk.links['arm64-v8a'].clear()
        self.apk.python['arm64-v8a']['usr/lib/libexpat.so.1'] = b'libexpat.so.1.9'

        self.assert_fails_with('não carrega libexpat.so.1', self.apk.verify())

    def test_library_from_another_architecture_fails(self):
        self.apk.python['arm64-v8a'] = self.apk.python['armeabi-v7a']

        self.assert_fails_with('arm64-v8a: libffmpeg.so não carrega libexpat.so.1',
                               self.apk.verify())


class CommandLineTest(unittest.TestCase):
    def test_reads_the_lists_from_the_android_sources(self):
        self.assertEqual(verifier.read_search_packages(), PACKAGES)
        self.assertIn('arm64-v8a', verifier.read_required_abis())

    def test_broken_apk_exits_with_failure(self):
        with tempfile.TemporaryDirectory() as directory:
            path = pathlib.Path(directory, 'vazio.apk')
            with zipfile.ZipFile(path, 'w') as apk:
                apk.writestr('classes.dex', b'')
            result = subprocess.run(
                [sys.executable, verifier.__file__, str(path)], capture_output=True)

        self.assertEqual(result.returncode, 1)


if __name__ == '__main__':
    unittest.main()
