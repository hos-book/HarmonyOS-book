"""Build the JianTing plugin archives and their selectable bundle."""

import json
import shutil
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'plugins'
OUTPUT = ROOT / 'output/plugin-packages/v2'
NARRATION = 'ebook-speech'


def package(name, plugin_id, group, sources, dependency='', version='1'):
    target = OUTPUT / f'{name}.jtplugin'
    entries = {}
    if sources[0].endswith('.jtplugin'):
        for source in sources:
            raw = (SOURCE / source).read_bytes()
            document = json.loads(raw)
            entries[f'resources/{document["id"]}.json'] = raw
            if len(sources) == 1:
                version = str(document['version'])
        mode = 'w'
        resources = list(entries)
    else:
        # Keep native model chunks, licenses and voice directories at the archive root.
        shutil.copyfile(SOURCE / sources[0], target)
        mode = 'a'
        resources = ['model-pack.json']
    with zipfile.ZipFile(target, mode, compression=zipfile.ZIP_STORED) as archive:
        if plugin_id == 'matcha':
            resources = [path for path in archive.namelist() if path.endswith('/tts.json')]
        manifest = {
            'format': 2, 'id': plugin_id, 'name': name, 'version': version, 'group': group,
            'dependencies': [dependency] if dependency else [], 'resources': resources,
        }
        archive.writestr('manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2).encode('utf-8'))
        for path, raw in entries.items():
            archive.writestr(path, raw)
    return target


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    packages = [
        package('简简', 'jianjian', 'reading', ['简简.jtplugin']),
        package('电子书朗读', NARRATION, 'audio', ['电子书朗读.jtplugin']),
        package('多角色朗读', 'role-speech', 'audio', ['多角色朗读.jtplugin'], NARRATION),
        package('情感音色', 'matcha', 'audio', ['情感音色-八合一.zip'], NARRATION),
        package('声桥', 'shengqiao', 'audio', ['坤坤-声桥.jtplugin'], NARRATION),
        package('智能字幕', 'audio-subtitle-v1', 'audio', ['AI字幕.zip']),
        package('漫画去水印', 'comic-cleanup', 'comics', ['漫画去水印.jtplugin', '包子去水印.jtplugin']),
        package('漫画上色', 'comic-color-v1', 'comics', ['AI上色.jtmodel']),
        package('全网榜单', 'network-rankings', 'discovery', ['全网榜单.jtplugin']),
        package('书源聚合榜单', 'source-rankings', 'discovery', ['书源聚合榜单.jtplugin']),
    ]
    with zipfile.ZipFile(OUTPUT / '简听全量插件包.zip', 'w', compression=zipfile.ZIP_STORED) as bundle:
        for path in packages:
            bundle.write(path, path.name)
    print(OUTPUT)


if __name__ == '__main__':
    main()
