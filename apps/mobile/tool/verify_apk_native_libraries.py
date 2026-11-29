#!/usr/bin/env python3
"""Confere se o ffmpeg e o ffprobe do APK encontram todas as bibliotecas.

Lê os cabeçalhos ELF sem extrair nem executar nada. Os pacotes pesquisados vêm
de `FFMPEG_LIBRARY_PACKAGES` na ponte nativa, a mesma lista do LD_LIBRARY_PATH.
"""

import io
import pathlib
import re
import struct
import sys
import zipfile

BRIDGE_SOURCE = (
    pathlib.Path(__file__).resolve().parent.parent
    / 'android/app/src/main/kotlin/dev/mastrien/argy/tools/NativeMediaToolsBridge.kt'
)
EXECUTABLES = ('libffmpeg.so', 'libffprobe.so')
# Bibliotecas que o linker do Android fornece a qualquer processo.
ANDROID_SYSTEM_LIBRARIES = frozenset({
    'libEGL.so', 'libGLESv2.so', 'libOpenSLES.so', 'libaaudio.so',
    'libandroid.so', 'libc.so', 'libcamera2ndk.so', 'libdl.so',
    'libjnigraphics.so', 'liblog.so', 'libm.so', 'libmediandk.so', 'libz.so',
})
PT_LOAD, PT_DYNAMIC, DT_NEEDED, DT_STRTAB = 1, 2, 1, 5


def read_search_packages():
    source = BRIDGE_SOURCE.read_text(encoding='utf-8')
    match = re.search(r'^\s*private val FFMPEG_LIBRARY_PACKAGES = listOf\(([^)]*)\)',
                      source, re.MULTILINE)
    if match is None:
        sys.exit('FFMPEG_LIBRARY_PACKAGES não encontrado na ponte nativa.')
    return re.findall(r'"([^"]+)"', match.group(1))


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


class AbiLibraries:
    """Bibliotecas de uma ABI: as nativas do APK e as dos pacotes pesquisados."""

    def __init__(self, apk, abi, packages):
        prefix = f'lib/{abi}/'
        self.apk = apk
        self.native = {name[len(prefix):]: name for name in apk.namelist()
                       if name.startswith(prefix)}
        self.packaged = {}
        for package in packages:
            archive_name = self.native.get(f'lib{package}.zip.so')
            if archive_name is None:
                sys.exit(f'{abi}: pacote {package} ausente do APK.')
            archive = zipfile.ZipFile(io.BytesIO(apk.read(archive_name)))
            for entry in archive.namelist():
                if entry.startswith('usr/lib/'):
                    self.packaged.setdefault(entry.rsplit('/', 1)[-1], (archive, entry))

    def load(self, name):
        if name in self.native:
            return self.apk.read(self.native[name])
        if name not in self.packaged:
            return None
        archive, entry = self.packaged[name]
        content = archive.read(entry)
        if content.startswith(b'\x7fELF'):
            return content
        # Link simbólico: a entrada guarda só o nome do destino.
        return self.load(content.decode().rsplit('/', 1)[-1])

    def missing_dependencies(self, executable):
        if executable not in self.native:
            return {executable: 'APK'}
        pending, visited, missing = [executable], set(), {}
        while pending:
            current = pending.pop()
            for dependency in needed_libraries(self.load(current)):
                if dependency in ANDROID_SYSTEM_LIBRARIES or dependency in visited:
                    continue
                visited.add(dependency)
                if self.load(dependency) is None:
                    missing[dependency] = current
                else:
                    pending.append(dependency)
        return missing


def verify_apk(path, packages):
    failures = []
    with zipfile.ZipFile(path) as apk:
        abis = sorted({name.split('/')[1] for name in apk.namelist()
                       if name.startswith('lib/') and name.endswith('/libffmpeg.so')})
        if not abis:
            return ['nenhuma ABI do APK contém libffmpeg.so']
        for abi in abis:
            libraries = AbiLibraries(apk, abi, packages)
            for executable in EXECUTABLES:
                missing = libraries.missing_dependencies(executable)
                failures += [f'{abi}: {executable} não encontra {name} (pedida por {by})'
                             for name, by in sorted(missing.items())]
            print(f'{abi}: conferida')
    return failures


def main():
    if len(sys.argv) != 2:
        sys.exit('uso: verify_apk_native_libraries.py <arquivo.apk>')
    packages = read_search_packages()
    print('pacotes pesquisados:', ', '.join(packages))
    failures = verify_apk(sys.argv[1], packages)
    if failures:
        print('\n'.join(failures))
        sys.exit(1)
    print('Todas as dependências do ffmpeg e do ffprobe foram encontradas.')


if __name__ == '__main__':
    main()
