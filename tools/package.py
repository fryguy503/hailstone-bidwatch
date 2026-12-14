"""Produce the unsigned local script package with Hailstone's packager."""
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'dist'
VERSION = '0.4.0'


def main():
    maker = (Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else
             ROOT.parent / 'hailstone-client' / 'tools' / 'make_addon.py')
    if not maker.is_file():
        raise SystemExit("Pass the path to Hailstone's tools/make_addon.py")
    with TemporaryDirectory() as tmp:
        package = Path(tmp) / 'Bidwatch'
        shutil.copytree(ROOT / 'addon', package)
        # Git can check the license out with platform-specific line endings.
        license_text = (ROOT / 'LICENSE').read_text(encoding='utf-8')
        (package / 'LICENSE').write_bytes(license_text.encode('utf-8'))
        subprocess.run([
            sys.executable, str(maker), '--name', 'Bidwatch', '--kind', 'script',
            '--version', VERSION, '--caps', 'read,commands,chat,events,ui',
            '--author', 'Fryguy', '--required-tlos', 'none',
            '--suggested-tlos', 'Corpse,Me,FindItem,FindItemBank',
            '--description', 'Raid loot, DKP auctions, independent officer review and player bids.',
            '--dir', str(package), '--out', str(OUT)
        ], check=True)
        file = OUT / f'Bidwatch-{VERSION}.zip'
        manifest = OUT / 'hailstone-addon.txt'
        if sha256(file.read_bytes()).hexdigest() not in manifest.read_text(encoding='utf-8').lower():
            raise SystemExit('Package checksum mismatch')
        with ZipFile(file) as archive:
            sources = {p.relative_to(package).as_posix(): p for p in package.rglob('*') if p.is_file()}
            if archive.testzip() or set(archive.namelist()) != set(sources):
                raise SystemExit('Unexpected archive contents')
            for name, p in sources.items():
                if archive.read(name) != p.read_bytes():
                    raise SystemExit('Package differs from source')
        shutil.copy2(manifest, ROOT / 'hailstone-addon.txt')
        kit = OUT / f'Bidwatch-{VERSION}-local-kit.zip'
        with ZipFile(kit, 'w') as archive:
            for entry in [file, manifest, ROOT / 'README.md', ROOT / 'LICENSE', ROOT / 'tools' / 'report.py']:
                archive.write(entry, 'tools/report.py' if entry.name == 'report.py' else entry.name)
        print('Verified unsigned package', file)


if __name__ == '__main__':
    main()
