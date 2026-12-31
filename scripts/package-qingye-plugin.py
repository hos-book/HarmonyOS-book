"""Package a read-only Qingye plugin checkout as a .qyplugin archive."""

import argparse
import json
import posixpath
import zipfile
from pathlib import Path


EXCLUDED_PARTS = {'.git', 'node_modules', 'dist', 'build'}


def safe_archive_path(root: Path, path: Path) -> str:
    relative = path.relative_to(root).as_posix()
    normalized = posixpath.normpath(relative)
    if normalized in ('', '.') or normalized.startswith('../') or '/..' in normalized:
        raise ValueError(f'unsafe archive path: {relative}')
    return normalized


def load_manifest(source: Path) -> dict:
    path = source / 'manifest.json'
    if not path.is_file():
        raise ValueError(f'missing manifest.json: {path}')
    manifest = json.loads(path.read_text(encoding='utf-8'))
    if manifest.get('format') != 'qyplugin':
        raise ValueError('manifest.format must be "qyplugin"')
    plugin_id = manifest.get('id')
    if not isinstance(plugin_id, str) or not plugin_id or not all(c.isalnum() or c in '._-' for c in plugin_id):
        raise ValueError('manifest.id is invalid')
    if not isinstance(manifest.get('main'), str) or not manifest['main']:
        raise ValueError('manifest.main is required')
    for key in ('domains', 'permissions'):
        value = manifest.get(key, [])
        if not isinstance(value, list) or not all(isinstance(item, str) and item for item in value):
            raise ValueError(f'manifest.{key} must be a string array')
    return manifest


def package(source: Path, output: Path) -> None:
    manifest = load_manifest(source)
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_suffix(output.suffix + '.partial')
    if temporary.exists():
        temporary.unlink()
    with zipfile.ZipFile(temporary, 'w', compression=zipfile.ZIP_STORED) as archive:
        for path in sorted(source.rglob('*')):
            if not path.is_file() or any(part in EXCLUDED_PARTS for part in path.relative_to(source).parts):
                continue
            resolved_path = path.resolve()
            if resolved_path == output or resolved_path == temporary:
                continue
            archive.write(path, safe_archive_path(source, path))
    temporary.replace(output)
    print(f'{output}: {manifest["id"]} {manifest.get("version", "")}')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    package(args.source.resolve(), args.output.resolve())


if __name__ == '__main__':
    main()
