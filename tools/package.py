"""Build unsigned Bidwatch release assets with Hailstone's packager."""
import argparse
from hashlib import sha256
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'dist'
VERSION = '1.1.1'
REPO = 'fryguy503/hailstone-bidwatch'
SCRIPT = f'Bidwatch-{VERSION}.zip'
REPORT = f'Bidwatch-Report-{VERSION}.zip'
MANIFEST = 'hailstone-addon.txt'


def addon_files():
    root = ROOT / 'addon'
    files = {}
    for path in root.rglob('*'):
        if path.is_symlink() or (path.is_file() and path.suffix != '.lua'):
            raise SystemExit(f'Unexpected file in the Lua add-on: {path}')
        if path.is_file():
            files[path.relative_to(root).as_posix()] = path.read_bytes()
    if not all(name in files for name in ('init.lua', 'ui/modern/bidwatch_channels.lua',
                                           'ui/gamepad/bidwatch_channels.lua')):
        raise SystemExit('Missing entry point or UI adapter')
    files['LICENSE'] = (ROOT / 'LICENSE').read_text(encoding='utf-8').encode('utf-8')
    return files


def report_files():
    return {name: (ROOT / name).read_text(encoding='utf-8').encode('utf-8')
            for name in ('LICENSE', 'README.md', 'tools/report.py')}


def write_zip(path, files):
    with ZipFile(path, 'w') as archive:
        for name, data in sorted(files.items()):
            entry = ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED)


def check_zip(path, expected):
    with ZipFile(path) as archive:
        if sorted(archive.namelist()) != sorted(expected):
            raise SystemExit(f'Unexpected contents in {path.name}')
        for name, data in expected.items():
            if archive.getinfo(name).file_size != len(data) or archive.read(name) != data:
                raise SystemExit(f'{path.name}: {name} differs from source')


def package_line(path):
    return f'package any {path.stat().st_size} {sha256(path.read_bytes()).hexdigest()} {path.name}'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('maker', nargs='?', type=Path,
                        default=ROOT.parent / 'hailstone-client' / 'tools' / 'make_addon.py')
    parser.add_argument('--out', type=Path,
                        help='release assets directory (default dist also includes a local kit)')
    args = parser.parse_args()
    maker = args.maker.resolve()
    out = (args.out or OUT).resolve()
    if not maker.is_file():
        raise SystemExit("Pass the path to Hailstone's tools/make_addon.py")
    out.mkdir(parents=True, exist_ok=True)
    files = addon_files()
    with TemporaryDirectory(dir=out) as tmp:
        package = Path(tmp) / 'Bidwatch'
        for name, data in files.items():
            (package / name).parent.mkdir(parents=True, exist_ok=True)
            (package / name).write_bytes(data)
        subprocess.run([
            sys.executable, str(maker), '--name', 'Bidwatch', '--kind', 'script',
            '--version', VERSION, '--caps', 'read,commands,chat,events,ui',
            '--author', 'Fryguy', '--required-tlos', 'none',
            '--suggested-tlos', 'Corpse,Me,FindItem,FindItemBank',
            '--autoload', '--notes', f'https://github.com/{REPO}/releases/tag/v{VERSION}',
            '--description', 'Raid loot, DKP auctions, independent officer review and player bids.',
            '--dir', str(package), '--out', str(out)
        ], check=True)
    manifest = out / MANIFEST
    if package_line(out / SCRIPT) not in manifest.read_text(encoding='utf-8').splitlines():
        raise SystemExit('Package checksum mismatch')
    check_zip(out / SCRIPT, files)
    helper = report_files()
    write_zip(out / REPORT, helper)
    check_zip(out / REPORT, helper)
    shutil.copyfile(manifest, ROOT / MANIFEST)
    if not args.out:
        write_zip(out / f'Bidwatch-{VERSION}-local-kit.zip',
                  {SCRIPT: (out / SCRIPT).read_bytes(), MANIFEST: manifest.read_bytes(), **helper})
    print('Verified unsigned package', out / SCRIPT)
    print('Verified optional companion', out / REPORT)


if __name__ == '__main__':
    main()
