"""Check signed release files against this checkout and install into a disposable Hailstone profile."""
import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from zipfile import ZipFile

from package import (MANIFEST, REPO, REPORT, ROOT, SCRIPT, VERSION, addon_files,
                     check_zip, package_line, report_files)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path, help='directory with the three release assets')
    parser.add_argument('--signer', required=True, help='path to hailstone_sign')
    parser.add_argument('--public-key', required=True, help='expected Ed25519 public key in hex')
    parser.add_argument('--installer', required=True, help='path to hailstone_addon_install_local')
    parser.add_argument('--lua', action='append', default=[], help='Lua interpreter to test the installed scripts')
    args = parser.parse_args()
    if not re.fullmatch(r'[0-9a-f]{64}', args.public_key):
        parser.error('Expected a lowercase hexadecimal public key.')
    folder = args.folder.resolve()
    manifest = folder / MANIFEST
    archive = folder / SCRIPT
    subprocess.run([args.signer, 'verify', args.public_key, manifest], check=True)
    metadata = manifest.read_text(encoding='utf-8').splitlines()
    template = (ROOT / MANIFEST).read_text(encoding='utf-8').splitlines()
    if template[-1].startswith('signature '):
        subprocess.run([args.signer, 'verify', args.public_key, ROOT / MANIFEST], check=True)
        url = f'https://github.com/{REPO}/releases/download/v{VERSION}/{SCRIPT}'
        template = [line.replace(url, SCRIPT) if line.startswith('package ') else line for line in template[:-2]]
    expected = {f'version {VERSION}', 'min_client 0.7.5-beta', 'name Bidwatch', 'kind script', 'autoload 1',
                'caps read,commands,chat,events,ui', package_line(archive)}
    if metadata[:-2] != template or metadata[-2] != f'key {args.public_key}' or not expected.issubset(template):
        raise SystemExit('Signed manifest differs from the checkout, package or pinned key')
    files = addon_files()
    check_zip(archive, files)
    check_zip(folder / REPORT, report_files())
    with TemporaryDirectory(prefix='bidwatch-check-') as tmp:
        root = Path(tmp)
        profile = root / 'profile'
        subprocess.run([args.installer, '--root', profile, '--source', REPO,
                        '--package', archive, '--manifest', manifest], check=True)
        registry = (profile / 'addons/installed.txt').read_text(encoding='utf-8').splitlines()
        for line in ('addon Bidwatch script', f'source {REPO}', f'version {VERSION}', 'autoload 1',
                     'enabled 1', f'key {args.public_key}', 'caps read,commands,chat,events,ui'):
            if line not in registry:
                raise SystemExit(f'Missing Add-ons registry entry: {line}')
        installed = profile / 'scripts/lua/Bidwatch'
        restored = {p.relative_to(installed).as_posix(): p.read_bytes()
                    for p in installed.rglob('*') if p.is_file()}
        if restored != files:
            raise SystemExit('Installed add-on differs from source')
        print(f'Checked signed Bidwatch {VERSION}, fresh install and all {len(files)} files', flush=True)
        # Test harnesses expect the same relative paths as the source checkout.
        shutil.copytree(installed, root / 'addon')
        for lua in args.lua:
            interpreter = Path(shutil.which(lua) or lua).resolve()
            for suite in sorted((ROOT / 'tests').glob('*.lua')):
                subprocess.run([interpreter, suite], cwd=root, check=True)
        helper = root / 'tools/report.py'
        helper.parent.mkdir()
        with ZipFile(folder / REPORT) as companion:
            helper.write_bytes(companion.read('tools/report.py'))
        suite = root / 'tests/report.py'
        suite.parent.mkdir()
        shutil.copyfile(ROOT / 'tests/report.py', suite)
        subprocess.run([sys.executable, '-B', suite], cwd=root, check=True)
    print('Verified', package_line(archive))


if __name__ == '__main__':
    main()
