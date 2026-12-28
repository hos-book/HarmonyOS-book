#!/usr/bin/env python3
"""把首页「为你推荐更多精品好书」标题用的思源宋体裁剪到实际用到的字符。

HomePage.ets 只把 SourceHanSerifCN 用在 home_more_recommendations 这一行标题上，
完整 OTF 有 11.5MB。裁剪后只保留中英文案用到的字形，字体族名和文件路径不变，
页面注册字体的代码无需调整。

用法（需要 fonttools）：
  py -3.11 tools/fonts/subset_home_title_font.py --source <完整 SourceHanSerifCN-Bold.otf>
  py -3.11 tools/fonts/subset_home_title_font.py --check

源字体：Adobe Source Han Serif CN Bold（OFL-1.1），许可文件见
entry/src/main/resources/rawfile/fonts/LICENSE.SourceHanSerif.txt。
"""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TARGET = ROOT / 'entry/src/main/resources/rawfile/fonts/SourceHanSerifCN-Bold.otf'
STRING_FILES = (
    ROOT / 'entry/src/main/resources/base/element/string.json',
    ROOT / 'entry/src/main/resources/en/element/string.json',
)
STRING_NAME = 'home_more_recommendations'


def required_unicodes():
    texts = []
    for path in STRING_FILES:
        data = json.loads(path.read_text(encoding='utf-8-sig'))
        texts.extend(item['value'] for item in data['string'] if item.get('name') == STRING_NAME)
    if not texts:
        raise SystemExit(f'未找到文案 {STRING_NAME}')
    # 完整 ASCII 防止英文/数字文案微调后缺字，额外体积可以忽略。
    unicodes = set(range(0x20, 0x7F))
    for text in texts:
        unicodes.update(ord(ch) for ch in text)
    return texts, unicodes


def check_font(path, unicodes):
    from fontTools.ttLib import TTFont
    font = TTFont(path)
    cmap = font.getBestCmap()
    missing = sorted(chr(code) for code in unicodes if code not in cmap)
    if missing:
        raise SystemExit(f'{path} 缺少字形: {"".join(missing)}')
    display = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
    print(f'{display}: {path.stat().st_size:,} bytes, glyphs={len(font.getGlyphOrder())}, '
          f'family={font["name"].getDebugName(1)}')


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--source', type=Path, help='完整思源宋体 OTF；省略时只校验输出字体覆盖情况')
    parser.add_argument('--output', type=Path, default=TARGET)
    parser.add_argument('--check', action='store_true', help='只校验输出字体覆盖情况，不重新生成')
    args = parser.parse_args()
    texts, unicodes = required_unicodes()
    print('文案:', ' | '.join(texts))
    if args.source and not args.check:
        from fontTools.subset import Options, Subsetter
        from fontTools.ttLib import TTFont
        font = TTFont(args.source)
        options = Options()
        options.layout_features = ['*']
        options.name_IDs = ['*']
        options.name_legacy = True
        options.name_languages = ['*']
        subsetter = Subsetter(options=options)
        subsetter.populate(unicodes=unicodes)
        subsetter.subset(font)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        font.save(args.output)
    check_font(args.output, unicodes)


if __name__ == '__main__':
    main()