"""Fail a release if any Android native library targets another ABI."""
from pathlib import Path
import sys
from zipfile import ZipFile


def verify(path: Path) -> None:
    with ZipFile(path) as apk:
        packages = [path for path in apk.namelist() if path.endswith('.kpack')]
        if packages != ['assets/flutter_assets/assets/harbor.kpack']:
            raise ValueError(f'Unexpected packaged catalogs: {packages}')
        libs = [f for f in apk.infolist() if f.filename.startswith('lib/')
                and f.filename.endswith('.so')]
        prefix = 'lib/arm64-v8a/'
        required = {prefix + 'libapp.so', prefix + 'libflutter.so'}
        if not required.issubset(f.filename for f in libs):
            raise ValueError('Missing arm64-v8a Flutter runtime or AOT binary')
        for f in libs:
            if not f.filename.startswith(prefix):
                raise ValueError(f'Unexpected ABI in {f.filename}')
            with apk.open(f) as stream:
                header = stream.read(20)
            # ELF64, little endian, EM_AARCH64 (183).
            if header[:6] != b'\x7fELF\x02\x01' or header[18:20] != b'\xb7\x00':
                raise ValueError(f'Expected an AArch64 library in {f.filename}')
        print(f'Verified {len(libs)} native libraries, arm64-v8a only')


if __name__ == '__main__':
    verify(Path(sys.argv[1]))
