"""Fail-closed source adaptation for the reviewed M3 build script."""
import argparse
from pathlib import Path
import re
import subprocess


def prepare(root: Path, source_patch: Path) -> None:
    path = root / 'scripts/build-desktop-artifact.ts'
    source = path.read_text(encoding='utf-8')
    old = 'buildConfig.publish = [publishConfig];'
    if source.count(old) != 1:
        raise RuntimeError('Updater patch anchor changed; review upstream before publishing')
    if 'const DESKTOP_APP_ID = "com.t3tools.t3code";' not in source:
        raise RuntimeError('Application identity changed; review migration before publishing')
    for flag in ('build-version', 'output-dir'):
        if not re.search(r'Flag\.String\("' + flag + r'"\)', source):
            raise RuntimeError(f'Build flag changed: {flag}')
    source = source.replace(old, 'buildConfig.publish = null;')
    path.write_text(source, encoding='utf-8')
    subprocess.run(['git', '-C', str(root), 'apply', '--check', str(source_patch)], check=True)
    subprocess.run(['git', '-C', str(root), 'apply', str(source_patch)], check=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('root', type=Path)
    parser.add_argument(
        '--source-patch',
        type=Path,
        default=Path(__file__).resolve().parents[1] / 'patches/strata-bridge.patch',
    )
    args = parser.parse_args()
    prepare(args.root, args.source_patch.resolve())
