"""从四份声波 SVG 原稿生成桌面分层图标和 256px 列表预览。

用法：python scripts/build_app_icon_radio.py
依赖 Chrome 和 Pillow；可通过 CHROME_PATH 指定 Chrome。
"""

import base64
import copy
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import xml.etree.ElementTree as ET

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
MEDIA_DIRS = (
    ROOT / 'AppScope/resources/base/media',
    ROOT / 'entry/src/main/resources/base/media',
)
NAMES = ('radiofivedark', 'radiofivelight', 'radiofourdark', 'radiofourlight')
SVG_NS = 'http://www.w3.org/2000/svg'
SIZE = 1024


def main():
    chrome = Path(os.environ.get('CHROME_PATH', 'C:/Program Files/Google/Chrome/Application/chrome.exe'))
    ET.register_namespace('', SVG_NS)
    layers = {}
    for name in NAMES:
        source = ET.fromstring((ROOT / f'docs/icon-design/app_icon_{name}_source.svg').read_text(encoding='utf-8'))
        source.set('width', str(SIZE))
        source.set('height', str(SIZE))
        background = copy.deepcopy(source)
        foreground = copy.deepcopy(source)
        # 桌面背景铺满画布，图标轮廓交给系统蒙版；颗粒随前景保留。
        for child in list(background):
            if child.tag == f'{{{SVG_NS}}}defs':
                continue
            if child.attrib.get('fill') == 'url(#bg)':
                child.attrib.pop('rx', None)
            else:
                background.remove(child)
        for child in list(foreground):
            if child.tag == f'{{{SVG_NS}}}rect' and 'filter' not in child.attrib:
                foreground.remove(child)
        for kind, svg in (('background', background), ('foreground', foreground), ('legacy', source)):
            layers[f'{name}_{kind}'] = 'data:image/svg+xml;base64,' + base64.b64encode(ET.tostring(svg)).decode('ascii')
    html = '''<!doctype html><meta charset="utf-8"><pre id="exported-icons"></pre><script>
const sources = __SOURCES__;
(async () => {
  const output = {};
  for (const [name, url] of Object.entries(sources)) {
    const image = new Image();
    image.src = url;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 1024;
    canvas.getContext('2d').drawImage(image, 0, 0, 1024, 1024);
    output[name] = canvas.toDataURL('image/png');
  }
  document.getElementById('exported-icons').textContent = JSON.stringify(output);
})();
</script>'''.replace('__SOURCES__', json.dumps(layers))
    with tempfile.TemporaryDirectory(prefix='hsda-radio-icons-') as temp:
        page = Path(temp) / 'export.html'
        page.write_text(html, encoding='utf-8')
        result = subprocess.run([
            str(chrome), '--headless', '--disable-gpu',
            '--user-data-dir=' + str(Path(temp) / 'chrome'),
            '--dump-dom', '--virtual-time-budget=10000', page.as_uri(),
        ], capture_output=True, timeout=60, check=True)
        match = re.search(r'<pre id="exported-icons">(.*?)</pre>', result.stdout.decode('utf-8'), re.S)
        exported = json.loads(match.group(1))
    for name, data in exported.items():
        image = Image.open(io.BytesIO(base64.b64decode(data.split(',', 1)[1]))).convert('RGBA')
        if name.endswith('_legacy'):
            image.thumbnail((256, 256), Image.Resampling.LANCZOS)
        for directory in MEDIA_DIRS:
            image.save(directory / f'app_icon_{name}.png', optimize=True)
    for name in NAMES:
        descriptor = {'layered-image': {
            'background': f'$media:app_icon_{name}_background',
            'foreground': f'$media:app_icon_{name}_foreground',
        }}
        for directory in MEDIA_DIRS:
            (directory / f'app_icon_{name}.json').write_text(
                json.dumps(descriptor, indent=2) + '\n', encoding='utf-8')
    print('Four radio icons exported to AppScope and entry')


if __name__ == '__main__':
    main()
