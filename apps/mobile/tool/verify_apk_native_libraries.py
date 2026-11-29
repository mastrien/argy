#!/usr/bin/env python3
"""Confere se o ffmpeg e o ffprobe do APK encontram todas as bibliotecas.

Reproduz o que o linker do Android enxerga: só os diretórios `usr/lib` dos
pacotes que a ponte põe no LD_LIBRARY_PATH, mais as bibliotecas de sistema. O
diretório de bibliotecas nativas do app não entra nessa busca. Nada é extraído
nem executado.
"""

import io
import pathlib
import posixpath
import re
import stat
import struct
import sys
import zipfile

ANDROID_ROOT = pathlib.Path(__file__).resolve().parent.parent / 'android'
BRIDGE_SOURCE = ANDROID_ROOT / 'app/src/main/kotlin/dev/mastrien/argy/tools/NativeMediaToolsBridge.kt'
GRADLE_SOURCE = ANDROID_ROOT / 'app/build.gradle.kts'
EXECUTABLES = ('libffmpeg.so', 'libffprobe.so')
# Públicas do NDK já na API 24 (minSdk); libaaudio, por exemplo, só existe na 26.
ANDROID_SYSTEM_LIBRARIES = frozenset({
    'libEGL.so', 'libGLESv2.so', 'libOpenSLES.so', 'libandroid.so', 'libc.so',
    'libcamera2ndk.so', 'libdl.so', 'libjnigraphics.so', 'liblog.so',
    'libm.so', 'libmediandk.so', 'libz.so',
})
# (classe ELF, e_machine) que cada ABI carrega.
ABI_ELF_TARGETS = {
    'arm64-v8a': (2, 183),
    'armeabi-v7a': (1, 40),
    'x86': (1, 3),
    'x86_64': (2, 62),
}
PT_LOAD, PT_DYNAMIC, DT_NEEDED, DT_STRTAB = 1, 2, 1, 5
LIBRARY_DIRECTORY = 'usr/lib'


def read_quoted_list(source_path, pattern, description):
    match = re.search(pattern, source_path.read_text(encoding='utf-8'), re.MULTILINE)
    if match is None:
        sys.exit(f'{description} não encontrado em {source_path.name}.')
    return re.findall(r'"([^"]+)"', match.group(1))


def read_search_packages():
    return read_quoted_list(
        BRIDGE_SOURCE,
        r'^\s*private val FFMPEG_LIBRARY_PACKAGES = listOf\(([^)]*)\)',
        'FFMPEG_LIBRARY_PACKAGES')


def read_required_abis():
    return read_quoted_list(
        GRADLE_SOURCE, r'^\s*abiFilters \+= listOf\(([^)]*)\)', 'abiFilters')


def read_segments(blob):
    """Devolve (segmentos carregáveis, trecho dinâmico, formato da entrada)."""
    is_64_bit = blob[4] == 2
    if is_64_bit:
        table = struct.unpack_from('<Q', blob, 32)[0]
        entry_size, count = struct.unpack_from('<HH', blob, 54)
    else:
        table = struct.unpack_from('<I', blob, 28)[0]
        entry_size, count = struct.unpack_from('<HH', blob, 42)
    loads, dynamic = [], None
    for index in range(count):
        position = table + index * entry_size
        if is_64_bit:
            kind, _, offset, address, _, size = struct.unpack_from('<IIQQQQ', blob, position)
        else:
            kind, offset, address, _, size = struct.unpack_from('<IIIII', blob, position)
        if kind == PT_LOAD:
            loads.append((address, offset, size))
        elif kind == PT_DYNAMIC:
            dynamic = (offset, size)
    return loads, dynamic, '<qQ' if is_64_bit else '<iI'


def needed_libraries(blob):
    loads, dynamic, entry_format = read_segments(blob)
    if dynamic is None:
        return []
    step = struct.calcsize(entry_format)
    entries = [struct.unpack_from(entry_format, blob, dynamic[0] + position)
               for position in range(0, dynamic[1], step)]
    address = next(value for tag, value in entries if tag == DT_STRTAB)
    strings = next(offset + address - start for start, offset, size in loads
                   if start <= address < start + size)
    names = []
    for tag, value in entries:
        if tag == DT_NEEDED:
            end = blob.index(b'\0', strings + value)
            names.append(blob[strings + value:end].decode())
    return names


def elf_target(blob):
    if len(blob) < 20 or not blob.startswith(b'\x7fELF'):
        return None
    return blob[4], struct.unpack_from('<H', blob, 18)[0]


class AbiLibraries:
    """O que o linker alcança em uma ABI: os pacotes do LD_LIBRARY_PATH."""

    def __init__(self, apk, abi, packages):
        self.apk = apk
        self.prefix = f'lib/{abi}/'
        self.target = ABI_ELF_TARGETS.get(abi)
        self.entries = {}
        self.missing_packages = []
        for package in packages:
            self._index_package(package)

    def _index_package(self, package):
        try:
            content = self.apk.read(f'{self.prefix}lib{package}.zip.so')
        except KeyError:
            self.missing_packages.append(package)
            return
        archive = zipfile.ZipFile(io.BytesIO(content))
        for info in archive.infolist():
            # O linker não desce em subpastas.
            if posixpath.dirname(info.filename) == LIBRARY_DIRECTORY and not info.is_dir():
                self.entries.setdefault(posixpath.basename(info.filename), (archive, info))

    def load_library(self, name, followed=frozenset()):
        """Conteúdo ELF da ABI certa, ou None se o linker não o carregaria."""
        if name not in self.entries or name in followed:
            return None
        archive, info = self.entries[name]
        content = archive.read(info)
        if not stat.S_ISLNK(info.external_attr >> 16):
            return content if elf_target(content) == self.target else None
        destination = posixpath.normpath(content.decode())
        # Só links dentro de usr/lib continuam válidos depois de extraídos.
        if '/' in destination:
            return None
        return self.load_library(destination, followed | {name})

    def load_executable(self, name):
        try:
            content = self.apk.read(self.prefix + name)
        except KeyError:
            return None
        return content if elf_target(content) == self.target else None

    def missing_dependencies(self, executable):
        """Mapeia cada dependência ausente a quem a pede."""
        root = self.load_executable(executable)
        pending, visited, missing = [(executable, root)], set(), {}
        while pending:
            current, blob = pending.pop()
            for dependency in needed_libraries(blob):
                if dependency in ANDROID_SYSTEM_LIBRARIES or dependency in visited:
                    continue
                visited.add(dependency)
                found = self.load_library(dependency)
                if found is None:
                    missing[dependency] = current
                else:
                    pending.append((dependency, found))
        return missing


def verify_abi(apk, abi, packages):
    libraries = AbiLibraries(apk, abi, packages)
    if libraries.missing_packages:
        return [f'{abi}: pacote {name} ausente do APK'
                for name in libraries.missing_packages]
    failures = []
    for executable in EXECUTABLES:
        if libraries.load_executable(executable) is None:
            failures.append(f'{abi}: {executable} ausente ou de outra arquitetura')
            continue
        missing = libraries.missing_dependencies(executable)
        failures += [f'{abi}: {executable} não carrega {name} (pedida por {wanted_by})'
                     for name, wanted_by in sorted(missing.items())]
    return failures


def verify_apk(path, packages, required_abis):
    with zipfile.ZipFile(path) as apk:
        present = {name.split('/')[1] for name in apk.namelist()
                   if name.startswith('lib/') and name.count('/') == 2}
        failures = []
        for abi in sorted(present | set(required_abis)):
            if abi not in ABI_ELF_TARGETS:
                failures.append(f'{abi}: ABI desconhecida')
                continue
            failures += verify_abi(apk, abi, packages)
            print(f'{abi}: conferida')
    return failures


def main():
    if len(sys.argv) != 2:
        sys.exit('uso: verify_apk_native_libraries.py <arquivo.apk>')
    packages = read_search_packages()
    print('pacotes pesquisados:', ', '.join(packages))
    failures = verify_apk(sys.argv[1], packages, read_required_abis())
    if failures:
        print('\n'.join(failures))
        sys.exit(1)
    print('Todas as dependências do ffmpeg e do ffprobe foram encontradas.')


if __name__ == '__main__':
    main()
